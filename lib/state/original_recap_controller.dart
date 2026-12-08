import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/nara/nara_voice.dart';
import '../core/original_recap.dart';
import '../core/recap_to_recap.dart' show recapFileName;
import '../core/timeline.dart';
import '../data/ai_settings_repo.dart';
import '../data/backend_link_repo.dart';
import '../data/handoff_repo.dart';
import '../data/video_info.dart';
import '../platform/audio_channel.dart';
import '../platform/contact_sheet_bridge.dart';
import '../platform/handoff_channel.dart';
import '../platform/offline_speech.dart';
import '../platform/original_recap_renderer.dart';
import '../platform/original_recap_service.dart';
import '../platform/render_channel.dart';
import '../platform/video_import.dart';

/// What a finished render gives the person.
class OriginalResult {
  const OriginalResult({
    required this.masterPath,
    required this.masterBytes,
    this.shortsPath,
    this.shortsBytes = 0,
    this.thumbnails = const [],
    this.viralTitles = const [],
    this.thumbnailTexts = const [],
    this.notes = const [],
  });

  final String masterPath;
  final int masterBytes;
  final String? shortsPath;
  final int shortsBytes;
  final List<OriginalThumbnail> thumbnails;
  final List<String> viralTitles;
  final List<String> thumbnailTexts;
  final List<String> notes;
}

Future<String> _loadGeminiKey() async => (await AiSettingsRepo().load()).apiKey;

Future<String> _loadLinked() async => (await BackendLinkRepo().load())?.originalUrl ?? '';

Future<String?> _readClipboard() async => (await Clipboard.getData(Clipboard.kTextPlain))?.text;

Future<Directory> _outputDir() async {
  final base = await getApplicationDocumentsDirectory();
  final dir = Directory('${base.path}/dramaflow_original_outputs');
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

/// All the state and actions of the Original Recap Studio wizard. The screen only draws it.
class OriginalRecapController extends ChangeNotifier {
  OriginalRecapController({
    OriginalRecapService? service,
    OriginalRecapRenderer? renderer,
    ContactSheetBridge? contactSheet,
    HandoffRepo? docs,
    this.pickVideo = VideoImport.pick,
    this.pickText = HandoffChannel.pickTextFile,
    this.pickAudio = AudioChannel.pickAudio,
    this.readClipboard = _readClipboard,
    this.exportFile = AudioChannel.export,
    this.saveGallery = RenderChannel.saveToGallery,
    this.outputDir = _outputDir,
    this.loadGeminiKey = _loadGeminiKey,
    this.loadLinked = _loadLinked,
  })  : service = service ?? OriginalRecapService(),
        renderer = renderer ?? OriginalRecapRenderer(),
        contactSheet = contactSheet ?? ContactSheetBridge(),
        docs = docs ?? HandoffRepo();

  static const draftKind = 'original_recap_draft';
  static const seriesKind = 'original_recap_series';
  static const _pid = -1;

  final OriginalRecapService service;
  final OriginalRecapRenderer renderer;
  final ContactSheetBridge contactSheet;
  final HandoffRepo docs;
  final Future<VideoInfo?> Function() pickVideo;
  final Future<PickedText?> Function() pickText;
  final Future<AudioFile?> Function() pickAudio;
  final Future<String?> Function() readClipboard;
  final Future<bool?> Function(String path, String name, String mime) exportFile;
  final Future<String?> Function(String path, String name) saveGallery;
  final Future<Directory> Function() outputDir;

  /// The last error was "no offline voice": the screen shows the Nara download button next to it.
  bool needsNaraDownload = false;

  /// The Gemini key from Settings (the server writes the story with it) and the Original Recap address made from the one Colab address.
  final Future<String> Function() loadGeminiKey;
  final Future<String> Function() loadLinked;

  OriginalDraft draft = const OriginalDraft();
  SeriesLibrary library = const SeriesLibrary();
  bool loaded = false;
  String geminiKey = '';

  /// Goes up when the whole series memory is replaced from outside (picked, deleted, applied) so the text boxes reload.
  int seriesRevision = 0;

  bool backendOnline = false;
  bool checking = false;
  bool busy = false;
  String status = '';
  double progress = 0;
  String? error;
  String? info;
  String? sheetPath;
  MusicTrack? bgm;
  SeriesMemory? pendingMemory;
  String? clipboardOffer;
  OriginalResult? result;

  bool _cancel = false;
  bool _disposed = false;
  String _lastOffer = '';
  Timer? _saveTimer;
  Timer? _libTimer;

  bool get online => draft.mode == OriginalMode.online;
  bool get canceled => _cancel;
  List<String> get problems => checkOriginalScenes(draft.scenes, draft.localMs / 1000);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    if (_libTimer?.isActive ?? false) {
      _libTimer!.cancel();
      flushLibrary();
    }
    if (loaded) unawaited(docs.setDoc(_pid, draftKind, draft.encode()).catchError((_) {}));
    super.dispose();
  }

  // ---------------------------------------------------------------- load / save

  /// Loads the draft, the saved series, the Gemini key and the address made from the one Colab address in Settings.
  Future<void> init() async {
    var raw = '';
    var lib = '';
    var linkedUrl = '';
    try {
      raw = await docs.getDoc(_pid, draftKind) ?? '';
      lib = await docs.getDoc(_pid, seriesKind) ?? '';
    } catch (_) {}
    try {
      geminiKey = (await loadGeminiKey()).trim();
    } catch (_) {}
    try {
      linkedUrl = await loadLinked();
    } catch (_) {}
    draft = OriginalDraft.decode(raw);
    library = SeriesLibrary.decode(lib);
    // The one Colab address changes every run: an empty address, or one that came from it (ends in /orig), follows the saved one.
    final have = draft.backendUrl.trim();
    if (linkedUrl.isNotEmpty && (have.isEmpty || have.endsWith('/orig'))) draft = draft.copyWith(backendUrl: linkedUrl);
    loaded = true;
    _notify();
    if (draft.mode == OriginalMode.online && draft.backendUrl.trim().isNotEmpty) unawaited(checkBackend());
  }

  void update(OriginalDraft d) {
    draft = d;
    _notify();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), flush);
  }

  /// Writes the draft now (also called when the person leaves).
  void flush() {
    if (!loaded) return;
    unawaited(docs.setDoc(_pid, draftKind, draft.encode()).catchError((_) {}));
  }

  void setStep(int i) => update(draft.copyWith(step: i.clamp(0, 3).toInt()));

  // ---------------------------------------------------------------- busy / errors

  void _begin(String s) {
    busy = true;
    _cancel = false;
    error = null;
    needsNaraDownload = false;
    info = null;
    status = s;
    progress = 0;
    _notify();
  }

  void _end() {
    busy = false;
    status = '';
    _notify();
  }

  void _fail(Object e) {
    busy = false;
    status = '';
    error = e is PlatformException ? (e.message ?? e.code) : e.toString().replaceFirst('Exception: ', '');
    needsNaraDownload = e is NaraDownloadNeededException;
    _notify();
  }

  void _progress(double p, String s) {
    progress = p;
    status = s;
    _notify();
  }

  void cancel() {
    _cancel = true;
    if (!online) unawaited(renderer.cancel().catchError((_) {}));
    _notify();
  }

  void clearMessages() {
    error = null;
    info = null;
    _notify();
  }

  // ---------------------------------------------------------------- series memory

  /// Keeps the memory in the draft and, when it has a name, in the library of series.
  void setSeries(SeriesMemory m) {
    if (m.seriesName.trim().isNotEmpty) {
      library = library.put(m);
      _libTimer?.cancel();
      _libTimer = Timer(const Duration(milliseconds: 800), flushLibrary);
    }
    update(draft.copyWith(series: m));
  }

  void flushLibrary() => unawaited(docs.setDoc(_pid, seriesKind, library.encode()).catchError((_) {}));

  void selectSeries(String name) {
    final m = library.items[name];
    if (m != null) {
      seriesRevision++;
      update(draft.copyWith(series: m));
    }
  }

  void deleteSeries(String name) {
    library = library.remove(name);
    flushLibrary();
    if (draft.series.seriesName == name) {
      seriesRevision++;
      update(draft.copyWith(series: const SeriesMemory()));
    } else {
      _notify();
    }
  }

  /// The series notes Gemini or the server wrote for the next episode: used only when the person taps.
  void applyPendingMemory() {
    final m = pendingMemory;
    if (m == null) return;
    final name = m.seriesName.trim().isEmpty ? draft.series.seriesName : m.seriesName;
    pendingMemory = null;
    seriesRevision++;
    setSeries(m.copyWith(seriesName: name));
  }

  void dismissPendingMemory() {
    pendingMemory = null;
    _notify();
  }

  // ---------------------------------------------------------------- source

  Future<void> checkBackend() async {
    checking = true;
    _notify();
    final ok = await service.checkHealth(draft.backendUrl);
    backendOnline = ok;
    checking = false;
    _notify();
  }

  Future<void> pickLocalVideo() async {
    try {
      final v = await pickVideo();
      if (v == null) return;
      sheetPath = null;
      update(draft.copyWith(
        localUri: v.uri,
        localName: v.name,
        localMs: v.durationMs,
        localAspect: v.height > 0 ? v.width / v.height : 16 / 9,
        title: draft.title.isEmpty ? v.name.replaceAll(RegExp(r'\.[^.]+$'), '') : draft.title,
      ));
      error = null;
      info = 'Video ရွေးပြီးပါပြီ';
      _notify();
    } on PlatformException catch (e) {
      _fail(e);
    }
  }

  /// Reads an `.srt` and puts the short form of it into the notes (the person can still edit them).
  Future<void> pickSrt() async {
    try {
      final p = await pickText();
      if (p == null) return;
      final short = compressSrtForPrompt(p.text);
      if (short.isEmpty) {
        error = 'ဒီဖိုင်ထဲမှာ စာတန်း မတွေ့ပါ (.srt ဖိုင် မှန်လား စစ်ပါ)';
        _notify();
        return;
      }
      update(draft.copyWith(srtName: p.name, notes: short));
      error = null;
      info = '${p.name}: ${short.split('\n').length} ကြောင်း ယူပြီး';
      _notify();
    } on PlatformException catch (e) {
      _fail(e);
    }
  }

  Future<void> makeContactSheet() async {
    if (draft.localUri.isEmpty) {
      error = 'Video အရင် ရွေးပါ';
      _notify();
      return;
    }
    _begin('4x4 ပုံစာရွက် လုပ်နေတယ်…');
    try {
      sheetPath = await contactSheet.generate(video: draft.localUri);
      info = 'ပုံစာရွက် ရပါပြီ — Gemini chat မှာ ပုံကို ကိုယ်တိုင် attach လုပ်ပါ';
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  Future<bool> saveContactSheet() async {
    final p = sheetPath;
    if (p == null) return false;
    try {
      final ok = await exportFile(p, p.split('/').last, 'image/jpeg');
      if (ok == true) {
        info = 'ပုံစာရွက် သိမ်းပြီးပါပြီ';
        _notify();
      }
      return ok == true;
    } catch (e) {
      _fail(e);
      return false;
    }
  }

  // ---------------------------------------------------------------- script

  String masterPrompt() => buildOriginalMasterPrompt(
        personaId: draft.personaId,
        customStyle: draft.customStyle,
        language: draft.language,
        lengthMinutes: draft.lengthMin,
        coldOpen: draft.coldOpen,
        dualVoice: draft.dualVoice,
        hasContactSheet: sheetPath != null,
        series: draft.series,
        sourceNotes: draft.notes.trim().isEmpty ? '(ဗီဒီယိုထဲက စကား / SRT / ဇာတ်လမ်းအကျဉ်းကို ဒီနေရာမှာ ထည့်ပါ)' : draft.notes.trim(),
        durationSeconds: draft.localMs > 0 ? draft.localMs / 1000 : null,
      );

  Future<void> copyPrompt() async {
    await Clipboard.setData(ClipboardData(text: masterPrompt()));
    info = 'Gemini စာ ကူးပြီးပါပြီ — Gemini chat မှာ paste လုပ်ပါ';
    error = null;
    _notify();
  }

  void _applyPlan(OriginalScriptPlan plan) {
    final mem = plan.updatedSeries;
    pendingMemory = mem == null || mem.isEmpty ? null : mem;
    result = null;
    update(draft.copyWith(
      scenes: plan.scenes,
      title: plan.title.isNotEmpty ? plan.title : draft.title,
      viralTitles: plan.viralTitles,
      thumbnailTexts: plan.thumbnailTexts,
      sourceId: plan.sourceId ?? draft.sourceId,
      localMs: online && plan.durationSec > 0 ? (plan.durationSec * 1000).round() : draft.localMs,
    ));
    error = null;
    info = 'Scene ${plan.scenes.length} ခု ရပါပြီ — Next နှိပ်ပြီး ဆက်သွားပါ';
    _notify();
  }

  /// Offline: the pasted Gemini answer. Returns false (and shows the reason) when it is not a script.
  bool applyPastedJson(String text) {
    try {
      _applyPlan(parseOriginalPlanJson(text));
      return true;
    } on FormatException catch (e) {
      error = e.message;
      info = null;
      _notify();
      return false;
    }
  }

  Future<void> pasteFromClipboard() async {
    final t = await readClipboard();
    if (t == null || t.trim().isEmpty) {
      error = 'Clipboard ထဲမှာ စာ မရှိပါ';
      _notify();
      return;
    }
    applyPastedJson(t);
  }

  /// When the person comes back from Gemini: offers the script if the clipboard holds one (never applies it by itself).
  Future<void> checkClipboard() async {
    if (online || busy || draft.step != 1) return;
    String? t;
    try {
      t = await readClipboard();
    } catch (_) {
      return;
    }
    if (t == null || t == _lastOffer || !looksLikeOriginalPlan(t)) return;
    _lastOffer = t;
    clipboardOffer = t;
    _notify();
  }

  void acceptClipboardOffer() {
    final t = clipboardOffer;
    clipboardOffer = null;
    if (t != null) applyPastedJson(t);
    _notify();
  }

  void dismissClipboardOffer() {
    clipboardOffer = null;
    _notify();
  }

  Future<void> analyzeOnline() async {
    if (draft.url.trim().isEmpty) {
      // Server v2.1.0 reads a YouTube link or a file already on the server; it cannot take the video from the phone, and the
      // subtitles alone (without a video) are not enough for it.
      error = 'YouTube link ထည့်ပါ (Online မှာ Server က video ကို ကိုယ်တိုင် ဒေါင်းတယ်၊ ဖုန်းထဲက MP4 ကို Offline မှာ သုံးပါ)';
      _notify();
      return;
    }
    flush();
    _begin('Server မှာ video ကြည့်ပြီး Script ရေးနေတယ် (ကြာနိုင်တယ်)…');
    try {
      final plan = await service.analyze(
        baseUrl: draft.backendUrl,
        youtubeUrl: draft.url,
        srtText: draft.notes,
        language: draft.language,
        personaId: draft.personaId,
        customStyle: draft.customStyle,
        lengthMinutes: draft.lengthMin,
        coldOpen: draft.coldOpen,
        dualVoice: draft.dualVoice,
        visionSheet: draft.visionSheet,
        series: draft.series,
        geminiApiKey: geminiKey,
      );
      backendOnline = true;
      _applyPlan(plan);
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  // ---------------------------------------------------------------- scenes

  void setScenes(List<OriginalScene> l) => update(draft.copyWith(scenes: renumberOriginal(l)));

  /// Applied to the CURRENT scene list, so a change typed a moment ago is never lost.
  void editScene(int i, OriginalScene Function(OriginalScene) edit) {
    final l = [...draft.scenes];
    if (i < 0 || i >= l.length) return;
    l[i] = edit(l[i]);
    update(draft.copyWith(scenes: renumberOriginal(l)));
  }

  void moveScene(int from, int to) {
    final l = [...draft.scenes];
    if (from < 0 || from >= l.length) return;
    l.insert(to.clamp(0, l.length - 1).toInt(), l.removeAt(from));
    setScenes(l);
  }

  void deleteScene(int i) {
    final l = [...draft.scenes];
    if (i < 0 || i >= l.length) return;
    l.removeAt(i);
    setScenes(l);
  }

  void addScene() {
    final l = draft.scenes;
    if (l.length >= maxOriginalScenes) return;
    final last = l.isEmpty ? 0.0 : l.last.sourceEnd;
    setScenes([...l, OriginalScene(id: l.length + 1, sourceStart: last, sourceEnd: last + 6, text: '')]);
  }

  // ---------------------------------------------------------------- render

  Future<void> pickBgmTrack() async {
    try {
      final a = await pickAudio();
      if (a == null) return;
      bgm = MusicTrack(source: a.source, name: a.name.isEmpty ? 'BGM' : a.name, durationMs: a.durationMs);
      _notify();
    } on PlatformException catch (e) {
      _fail(e);
    }
  }

  void clearBgm() {
    bgm = null;
    _notify();
  }

  Future<void> render() async {
    if (busy) return;
    flush();
    final bad = problems.where((p) => p.contains('ကြာချိန်') || p.contains('Scene မရှိ')).toList();
    if (bad.isNotEmpty) {
      error = bad.first;
      _notify();
      return;
    }
    await (online ? _renderOnline() : _renderOffline());
  }

  Future<void> _renderOnline() async {
    if (draft.sourceId.isEmpty) {
      error = 'Script ကို Server နဲ့ အရင် ရေးခိုင်းပါ (Step 2)';
      _notify();
      return;
    }
    _begin('Server ကို ပို့နေတယ်…');
    try {
      final job = await service.startRender(
        baseUrl: draft.backendUrl,
        sourceId: draft.sourceId,
        language: draft.language,
        engine: draft.engine,
        mainVoice: draft.mainVoice,
        sidekickVoice: draft.sidekickVoice,
        dualVoice: draft.dualVoice,
        vertical: draft.vertical,
        burnSubtitles: draft.burnSubtitles,
        blurLowerThird: draft.blurLowerThird,
        enhanceColor: draft.enhanceColor,
        autoSfx: draft.autoSfx,
        moodBgm: draft.moodBgm,
        generateShorts: draft.autoShorts,
        generateThumbnails: draft.autoThumbs,
        scenes: draft.scenes,
      );
      final last = await service.waitForRender(
        baseUrl: draft.backendUrl,
        jobId: job,
        canceled: () => _cancel,
        onUpdate: (s) => _progress(s.progress / 100 * 0.8, s.step.isEmpty ? 'Render လုပ်နေတယ်…' : s.step),
      );
      final dir = await outputDir();
      final base = '${dir.path}/${recapFileName(draft.title)}_$job';
      final out = last.outputs;
      final notes = <String>[];

      _progress(0.82, 'Master MP4 ဒေါင်းနေတယ်…');
      final masterUrl = service.resolveUrl(draft.backendUrl, out.masterUrl ?? service.defaultDownloadUrl(draft.backendUrl, job));
      final masterPath = '$base.mp4';
      await service.download(url: masterUrl, savePath: masterPath, onProgress: (p) => _progress(0.82 + 0.08 * p, 'Master MP4 ဒေါင်းနေတယ်…'));

      String? shortsPath;
      if (draft.autoShorts && out.shortsUrls.isNotEmpty) {
        _progress(0.9, 'Short ဒေါင်းနေတယ်…');
        try {
          shortsPath = '${base}_short.mp4';
          await service.download(url: service.resolveUrl(draft.backendUrl, out.shortsUrls.first), savePath: shortsPath, onProgress: (_) {});
        } catch (e) {
          shortsPath = null;
          notes.add('Short ဒေါင်းမရပါ: ${e.toString().replaceFirst('Exception: ', '')}');
        }
      } else if (draft.autoShorts) {
        notes.add('Server က Short မပေးပါ');
      }

      final thumbs = <OriginalThumbnail>[];
      if (draft.autoThumbs) {
        final texts = out.thumbnailTexts.isNotEmpty ? out.thumbnailTexts : draft.thumbnailTexts;
        for (var i = 0; i < out.thumbnailUrls.length && i < 3; i++) {
          _progress(0.95, 'Thumbnail ဒေါင်းနေတယ်…');
          try {
            final p = '${base}_thumb_${i + 1}.jpg';
            await service.download(url: service.resolveUrl(draft.backendUrl, out.thumbnailUrls[i]), savePath: p, onProgress: (_) {});
            thumbs.add(OriginalThumbnail(path: p, text: i < texts.length ? texts[i] : ''));
          } catch (e) {
            notes.add('Thumbnail ${i + 1} ဒေါင်းမရပါ');
          }
        }
      }

      result = OriginalResult(
        masterPath: masterPath,
        masterBytes: await File(masterPath).length(),
        shortsPath: shortsPath,
        shortsBytes: shortsPath == null ? 0 : await File(shortsPath).length(),
        thumbnails: thumbs,
        viralTitles: out.viralTitles.isNotEmpty ? out.viralTitles : draft.viralTitles,
        thumbnailTexts: out.thumbnailTexts.isNotEmpty ? out.thumbnailTexts : draft.thumbnailTexts,
        notes: notes,
      );
      progress = 1;
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _renderOffline() async {
    if (draft.localUri.isEmpty) {
      error = 'Video အရင် ရွေးပါ (Step 1)';
      _notify();
      return;
    }
    _begin('အသံထုတ်နေတယ်…');
    try {
      final r = await renderer.render(
        name: recapFileName(draft.title),
        videoUri: draft.localUri,
        sourceMs: draft.localMs,
        sourceAspect: draft.localAspect,
        scenes: renumberOriginal(draft.scenes),
        vertical: draft.vertical,
        burnSubtitles: draft.burnSubtitles,
        blurLowerThird: draft.blurLowerThird,
        enhanceColor: draft.enhanceColor,
        moodBgm: draft.moodBgm,
        videoHasSound: true,
        makeShorts: draft.autoShorts,
        thumbnailTexts: draft.autoThumbs ? draft.thumbnailTexts : const [],
        bgm: bgm,
        mainVoice: NaraVoice.fromId(draft.naraMain) ?? NaraVoice.defaultMain,
        sidekickVoice: NaraVoice.fromId(draft.naraSide) ?? NaraVoice.defaultSide,
        dualVoice: draft.dualVoice,
        canceled: () => _cancel,
        onProgress: _progress,
      );
      result = OriginalResult(
        masterPath: r.master.path,
        masterBytes: r.master.sizeBytes,
        shortsPath: r.shorts?.path,
        shortsBytes: r.shorts?.sizeBytes ?? 0,
        thumbnails: r.thumbnails,
        viralTitles: draft.viralTitles,
        thumbnailTexts: draft.thumbnailTexts,
        notes: r.notes,
      );
      progress = 1;
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  /// Saves a finished MP4 to the gallery (or asks where to save when the phone needs that).
  Future<bool> saveVideo(String path) async {
    final base = path.split('/').last.replaceAll(RegExp(r'\.mp4$'), '');
    try {
      try {
        await saveGallery(path, base);
        return true;
      } on PlatformException catch (e) {
        if (e.code != 'use_export') rethrow;
        return await exportFile(path, '$base.mp4', 'video/mp4') == true;
      }
    } catch (e) {
      _fail(e);
      return false;
    }
  }
}
