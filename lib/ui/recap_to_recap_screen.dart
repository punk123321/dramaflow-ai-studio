import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../core/nara/nara_voice.dart';
import '../core/recap_to_recap.dart';
import '../core/timeline.dart';
import '../data/ai_settings_repo.dart';
import '../data/backend_link_repo.dart';
import '../data/handoff_repo.dart';
import '../platform/audio_channel.dart';
import '../platform/offline_recap_renderer.dart';
import '../platform/offline_speech.dart';
import '../platform/offline_youtube_downloader.dart';
import '../platform/recap_to_recap_service.dart';
import '../platform/render_channel.dart';
import '../platform/video_import.dart';
import 'nara_voice_card.dart';

/// Recap to Recap, start to finish in one screen: a YouTube video (or an MP4 on the phone) -> a new recap plan with commentary
/// -> editable scenes -> the finished MP4. Online = the person's own Colab server; Offline = everything on the phone.
class RecapToRecapScreen extends StatefulWidget {
  const RecapToRecapScreen({super.key, this.service, this.downloader, this.renderer, this.docs, this.loadGeminiKey, this.loadBackendUrl});

  final RecapToRecapService? service;
  final OfflineYouTubeDownloader? downloader;
  final OfflineRecapRenderer? renderer;
  final HandoffRepo? docs;

  /// Where the Gemini key comes from (Settings). Replaceable in tests.
  final Future<String> Function()? loadGeminiKey;

  /// The Recap to Recap address made from the ONE Colab address saved in Settings (`…/r2r`); empty when none. Replaceable in tests.
  final Future<String> Function()? loadBackendUrl;

  @override
  State<RecapToRecapScreen> createState() => _RecapToRecapScreenState();
}

class _RecapToRecapScreenState extends State<RecapToRecapScreen> {
  static const draftKind = 'recap_to_recap_draft';
  static const _pid = -1;

  late final HandoffRepo _docs = widget.docs ?? HandoffRepo();
  late final RecapToRecapService _service = widget.service ?? RecapToRecapService();
  late final OfflineYouTubeDownloader _downloader = widget.downloader ?? OfflineYouTubeDownloader();
  late final OfflineRecapRenderer _renderer = widget.renderer ?? OfflineRecapRenderer();

  static const _bg = Color(0xFF0D0F14);
  static const _card = Color(0xFF171A23);
  static const _border = Color(0xFF262B38);
  static const _accent = Color(0xFFFF3B5C);
  static const _purple = Color(0xFF7B61FF);

  RecapDraft _d = const RecapDraft();
  bool _loaded = false;

  final _url = TextEditingController();
  final _backend = TextEditingController();
  final _custom = TextEditingController();
  final _notes = TextEditingController();
  final _paste = TextEditingController();

  // The scene cards keep their own text boxes; a stable number per card keeps them when the list is reordered.
  List<int> _uids = [];
  int _nextUid = 1;

  bool _backendOnline = false;
  bool _checking = false;
  bool _busy = false;
  bool _cancel = false;
  String _status = '';
  double _progress = 0;
  String? _error;
  bool _needsNara = false; // the last error was "no offline voice": show the download button next to it
  String? _info;
  bool _keepSound = false;
  MusicTrack? _bgm;
  String _geminiKey = '';

  String? _outPath;
  int _outBytes = 0;
  VideoPlayerController? _srcPlayer;
  VideoPlayerController? _outPlayer;
  Timer? _saveTimer;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _flushDraft();
    _url.dispose();
    _backend.dispose();
    _custom.dispose();
    _notes.dispose();
    _paste.dispose();
    _srcPlayer?.dispose();
    _outPlayer?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- draft

  Future<void> _init() async {
    var raw = '';
    var key = '';
    try {
      raw = await _docs.getDoc(_pid, draftKind) ?? '';
    } catch (_) {}
    try {
      key = (await (widget.loadGeminiKey?.call() ?? AiSettingsRepo().load().then((g) => g.apiKey))).trim();
    } catch (_) {}
    var linked = '';
    try {
      linked = await (widget.loadBackendUrl?.call() ?? BackendLinkRepo().load().then((l) => l?.r2rUrl ?? ''));
    } catch (_) {}
    if (!mounted) return;
    var d = RecapDraft.decode(raw);
    // The one Colab address changes every run: an address that came from it (empty, or ending in /r2r) follows the saved one.
    if (linked.isNotEmpty && (d.backendUrl.trim().isEmpty || d.backendUrl.trim().endsWith('/r2r'))) d = d.copyWith(backendUrl: linked);
    setState(() {
      _d = d;
      _geminiKey = key;
      _url.text = d.url;
      _backend.text = d.backendUrl;
      _custom.text = d.customStyle;
      _notes.text = d.notes;
      _uids = [for (var i = 0; i < d.scenes.length; i++) _nextUid++];
      _loaded = true;
    });
    if (d.backendUrl.isNotEmpty) unawaited(_checkBackend());
    if (d.mode == RecapMode.offline && d.sourceUri.isNotEmpty) unawaited(_openSourcePreview(d.sourceUri));
  }

  void _change(RecapDraft d) {
    setState(() => _d = d);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _flushDraft);
  }

  void _flushDraft() {
    if (!_loaded) return;
    final d = _d.copyWith(url: _url.text, backendUrl: _backend.text, customStyle: _custom.text, notes: _notes.text);
    unawaited(_docs.setDoc(_pid, draftKind, d.encode()).catchError((_) {}));
  }

  void _setScenes(List<RecapScene> l, {List<int>? uids, String? title}) {
    final n = renumberScenes(l);
    _uids = uids ?? _uids;
    while (_uids.length < n.length) {
      _uids.add(_nextUid++);
    }
    if (_uids.length > n.length) _uids = _uids.sublist(0, n.length);
    _change(_d.copyWith(scenes: n, title: title));
  }

  void _newPlan(List<RecapScene> l, String title) {
    _uids = [for (var i = 0; i < l.length; i++) _nextUid++];
    _setScenes(l, title: title.isEmpty ? _d.title : title);
  }

  // ---------------------------------------------------------------- helpers

  bool get _online => _d.mode == RecapMode.online;

  void _snack(String t, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), backgroundColor: error ? Colors.red.shade700 : null));
  }

  void _fail(Object e) {
    if (!mounted) return;
    final t = e.toString().replaceFirst('Exception: ', '');
    setState(() {
      _busy = false;
      _error = t;
      _needsNara = e is NaraDownloadNeededException;
      _status = '';
    });
  }

  void _begin(String status) {
    setState(() {
      _busy = true;
      _cancel = false;
      _error = null;
      _needsNara = false;
      _info = null;
      _status = status;
      _progress = 0;
    });
  }

  void _end() {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = '';
    });
  }

  Future<void> _pasteInto(TextEditingController c, {void Function()? then}) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim() ?? '';
    if (t.isEmpty) return;
    c.text = t;
    then?.call();
    setState(() {});
  }

  Future<void> _checkBackend() async {
    setState(() => _checking = true);
    final ok = await _service.checkHealth(_backend.text);
    if (!mounted) return;
    setState(() {
      _backendOnline = ok;
      _checking = false;
    });
  }

  // ---------------------------------------------------------------- source preview

  Future<void> _openSourcePreview(String uri) async {
    final old = _srcPlayer;
    _srcPlayer = null;
    await old?.dispose();
    try {
      final c = uri.startsWith('content://')
          ? VideoPlayerController.contentUri(Uri.parse(uri))
          : VideoPlayerController.file(File(uri.startsWith('file://') ? Uri.parse(uri).toFilePath() : uri));
      await c.initialize();
      await c.setVolume(0);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _srcPlayer = c);
    } catch (_) {
      // The preview is only a convenience; rendering reads the file itself.
    }
  }

  // ---------------------------------------------------------------- online

  Future<void> _analyzeOnline() async {
    if (_url.text.trim().isEmpty) return _snack('YouTube link ထည့်ပါ', error: true);
    if (_backend.text.trim().isEmpty) return _snack('Backend URL ထည့်ပါ', error: true);
    _flushDraft();
    _begin('Server မှာ video ဒေါင်းပြီး စာသား ဖတ်နေတယ် (ကြာနိုင်တယ်)…');
    try {
      final r = await _service.analyze(
        baseUrl: _backend.text,
        youtubeUrl: _url.text,
        language: _d.language,
        style: _d.style,
        customStyle: _custom.text,
        enableHook: _d.autoHook,
        geminiApiKey: _geminiKey,
      );
      if (!mounted) return;
      _newPlan(r.scenes, r.title);
      _change(_d.copyWith(sourceId: r.sourceId, sourceMs: (r.durationSec * 1000).round(), sourceName: r.title, url: _url.text, backendUrl: _backend.text));
      setState(() => _backendOnline = true);
      _info = 'Scene ${r.scenes.length} ခု ရပါပြီ — စာသား/အချိန် ပြင်ပြီး Render လုပ်ပါ';
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _renderOnline() async {
    if (_d.sourceId.isEmpty) return _snack('Analyze အရင် လုပ်ပါ', error: true);
    final scenes = _d.scenes;
    _begin('Server ကို ပို့နေတယ်…');
    try {
      final job = await _service.startRender(
        baseUrl: _backend.text,
        sourceId: _d.sourceId,
        language: _d.language,
        scenes: scenes,
        vertical: _d.vertical,
        burnSubtitles: _d.burnSubtitles,
        blurLowerThird: _d.blurLowerThird,
        enhanceColor: _d.enhanceColor,
        bgmDucking: _d.bgmDucking,
      );
      await _service.waitForRender(
        baseUrl: _backend.text,
        jobId: job,
        canceled: () => _cancel,
        onUpdate: (s) {
          if (!mounted) return;
          setState(() {
            _progress = s.progress / 100 * 0.9;
            _status = s.step.isEmpty ? 'Render လုပ်နေတယ်…' : s.step;
          });
        },
      );
      final dir = await _outputDir();
      final path = '${dir.path}/${recapFileName(_d.title)}_$job.mp4';
      setState(() => _status = 'ဖုန်းထဲ ဒေါင်းနေတယ်…');
      await _service.download(
        baseUrl: _backend.text,
        jobId: job,
        savePath: path,
        onProgress: (p) {
          if (mounted) setState(() => _progress = 0.9 + p * 0.1);
        },
      );
      await _showOutput(path, await File(path).length());
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  // ---------------------------------------------------------------- offline

  Future<void> _downloadOffline() async {
    if (_url.text.trim().isEmpty) return _snack('YouTube link ထည့်ပါ', error: true);
    _flushDraft();
    _begin('YouTube ကနေ ဒေါင်းနေတယ်…');
    try {
      final r = await _downloader.download(
        youtubeUrl: _url.text.trim(),
        keepOriginalSound: _keepSound,
        onProgress: (p, s) {
          if (mounted) setState(() {
            _progress = p;
            _status = s;
          });
        },
      );
      if (!mounted) return;
      _notes.text = offlineSourceNotes(r);
      _change(_d.copyWith(
        sourceUri: 'file://${r.videoPath}',
        sourceName: r.title,
        sourceMs: (r.durationSec * 1000).round(),
        sourceHasSound: r.hasSound,
        title: _d.title.isEmpty ? r.title : _d.title,
        notes: _notes.text,
      ));
      await _openSourcePreview(r.videoPath);
      final p = _srcPlayer;
      if (p != null) {
        final sz = p.value.size;
        _change(_d.copyWith(sourceAspect: sz.height > 0 ? sz.width / sz.height : 16 / 9, sourceMs: p.value.duration.inMilliseconds));
      }
      _info = '${r.resolutionLabel} ဒေါင်းပြီး — အောက်က Gemini စာကို ကူးပြီး Gemini chat မှာ ထည့်ပါ';
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _pickLocal() async {
    try {
      final v = await VideoImport.pick();
      if (v == null) return;
      _change(_d.copyWith(
        sourceUri: v.uri,
        sourceName: v.name,
        sourceMs: v.durationMs,
        sourceAspect: v.height > 0 ? v.width / v.height : 16 / 9,
        sourceHasSound: true,
        title: _d.title.isEmpty ? v.name.replaceAll(RegExp(r'\.[^.]+$'), '') : _d.title,
      ));
      await _openSourcePreview(v.uri);
      setState(() {
        _error = null;
        _info = 'MP4 ရွေးပြီး — Gemini စာကို ကူးပြီး ဗီဒီယိုထဲက စကားကို Gemini ကို ပေးပါ';
      });
    } on PlatformException catch (e) {
      _fail(e.message ?? e.code);
    }
  }

  String get _prompt => buildGeminiOfflinePrompt(
        targetLanguage: _d.language,
        commentatorStyle: _d.style,
        customStyle: _custom.text,
        enableHook: _d.autoHook,
        maxScenes: 10,
        sourceNotes: _notes.text.trim().isEmpty ? '(ဗီဒီယိုက စကား / ဇာတ်လမ်းအကျဉ်းကို ဒီနေရာမှာ ထည့်ပါ)' : _notes.text.trim(),
        durationSeconds: _d.sourceMs > 0 ? _d.sourceMs / 1000 : null,
      );

  Future<void> _copyPrompt() async {
    await Clipboard.setData(ClipboardData(text: _prompt));
    _snack('Gemini စာ ကူးပြီးပါပြီ — Gemini chat မှာ paste လုပ်ပါ');
  }

  void _readPasted() {
    try {
      final plan = parseGeminiJsonResponse(_paste.text);
      _newPlan(plan.scenes, plan.title);
      setState(() {
        _error = null;
        _info = 'Scene ${plan.scenes.length} ခု ဖတ်ပြီးပါပြီ';
      });
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _pickBgm() async {
    try {
      final a = await AudioChannel.pickAudio();
      if (a == null) return;
      setState(() => _bgm = MusicTrack(source: a.source, name: a.name.isEmpty ? 'BGM' : a.name, durationMs: a.durationMs));
    } on PlatformException catch (e) {
      _fail(e.message ?? e.code);
    }
  }

  Future<void> _renderOffline() async {
    if (_d.sourceUri.isEmpty) return _snack('Video အရင် ရွေးပါ / ဒေါင်းပါ', error: true);
    _begin('အသံထုတ်နေတယ်…');
    try {
      final r = await _renderer.render(
        name: recapFileName(_d.title),
        videoUri: _d.sourceUri,
        sourceMs: _d.sourceMs,
        sourceAspect: _d.sourceAspect,
        scenes: _d.scenes,
        vertical: _d.vertical,
        burnSubtitles: _d.burnSubtitles,
        blurLowerThird: _d.blurLowerThird,
        enhanceColor: _d.enhanceColor,
        bgmDucking: _d.bgmDucking,
        videoHasSound: _d.sourceHasSound,
        bgm: _bgm,
        naraVoice: NaraVoice.fromId(_d.naraVoice) ?? NaraVoice.defaultMain,
        canceled: () => _cancel,
        onProgress: (p, s) {
          if (mounted) setState(() {
            _progress = p;
            _status = s;
          });
        },
      );
      await _showOutput(r.path, r.sizeBytes);
      if (r.skipped.isNotEmpty) _info = 'Scene ${r.skipped.join(', ')} ကို ချန်ထားတယ် (တိုလွန်း / video အဆုံးကျော်)';
      _end();
    } catch (e) {
      _fail(e);
    }
  }

  // ---------------------------------------------------------------- render + output

  Future<Directory> _outputDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/dramaflow_recap_outputs');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  List<String> get _problems => checkRecapScenes(_d.scenes, _d.sourceMs / 1000);

  Future<void> _render() async {
    if (_busy) return;
    _flushDraft();
    final bad = _problems.where((p) => p.contains('ကြာချိန်') || p.contains('Scene မရှိ')).toList();
    if (bad.isNotEmpty) {
      setState(() => _error = bad.first);
      return;
    }
    await (_online ? _renderOnline() : _renderOffline());
  }

  Future<void> _showOutput(String path, int bytes) async {
    final old = _outPlayer;
    _outPlayer = null;
    await old?.dispose();
    VideoPlayerController? c;
    try {
      c = VideoPlayerController.file(File(path));
      await c.initialize();
      await c.setLooping(true);
      await c.play();
    } catch (_) {
      await c?.dispose();
      c = null;
    }
    if (!mounted) {
      await c?.dispose();
      return;
    }
    setState(() {
      _outPath = path;
      _outBytes = bytes;
      _outPlayer = c;
      _progress = 1;
    });
  }

  Future<void> _saveOutput() async {
    final path = _outPath;
    if (path == null) return;
    final base = path.split('/').last.replaceAll(RegExp(r'\.mp4$'), '');
    try {
      try {
        await RenderChannel.saveToGallery(path, base);
        _snack('Gallery ထဲ သိမ်းပြီးပါပြီ');
      } on PlatformException catch (e) {
        if (e.code != 'use_export') rethrow;
        final ok = await AudioChannel.export(path, '$base.mp4', 'video/mp4');
        if (ok == true) _snack('သိမ်းပြီးပါပြီ');
      }
    } catch (e) {
      _snack('သိမ်းလို့ မရပါ: $e', error: true);
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _bg,
        colorScheme: Theme.of(context).colorScheme.copyWith(brightness: Brightness.dark, primary: _accent, secondary: _purple),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF10131A),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
          isDense: true,
        ),
      ),
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          foregroundColor: Colors.white,
          titleSpacing: 0,
          title: const Text('Recap to Recap', style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SegmentedButton<RecapMode>(
                key: const Key('r2r-mode'),
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: RecapMode.online, label: Text('Online')),
                  ButtonSegment(value: RecapMode.offline, label: Text('Offline')),
                ],
                selected: {_d.mode},
                onSelectionChanged: _busy ? null : (s) => _change(_d.copyWith(mode: s.first)),
              ),
            ),
          ],
        ),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  _sourceCard(),
                  const SizedBox(height: 12),
                  _previewCard(),
                  const SizedBox(height: 12),
                  _styleCard(),
                  const SizedBox(height: 12),
                  _polishCard(),
                  const SizedBox(height: 12),
                  _scenesCard(),
                  const SizedBox(height: 12),
                  _renderCard(),
                  const SizedBox(height: 12),
                  _fairUseNote(),
                ],
              ),
      ),
    );
  }

  Widget _box({required String title, IconData? icon, Widget? trailing, required List<Widget> children}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _border)),
        // The switches are ListTiles: they need their own Material to paint on inside this coloured box.
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                if (icon != null) ...[Icon(icon, size: 18, color: _accent), const SizedBox(width: 6)],
                Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15))),
                if (trailing != null) trailing,
              ]),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      );

  Widget _hint(String t) => Padding(padding: const EdgeInsets.only(top: 6), child: Text(t, style: const TextStyle(color: Colors.white54, fontSize: 12, height: 1.4)));

  Widget _sourceCard() {
    final linkField = TextField(
      key: const Key('r2r-url'),
      controller: _url,
      style: const TextStyle(color: Colors.white),
      onChanged: (v) => _change(_d.copyWith(url: v)),
      decoration: InputDecoration(
        hintText: 'YouTube link',
        suffixIcon: IconButton(icon: const Icon(Icons.content_paste_rounded, size: 20), onPressed: _busy ? null : () => _pasteInto(_url, then: () => _change(_d.copyWith(url: _url.text)))),
      ),
    );
    if (_online) {
      return _box(
        title: 'Online (Colab server)',
        icon: Icons.cloud_outlined,
        trailing: _checking
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : Chip(
                visualDensity: VisualDensity.compact,
                label: Text(_backendOnline ? 'online' : 'မချိတ်ရသေး', style: const TextStyle(fontSize: 11)),
                backgroundColor: _backendOnline ? Colors.green.shade900 : _border,
              ),
        children: [
          TextField(
            key: const Key('r2r-backend'),
            controller: _backend,
            style: const TextStyle(color: Colors.white),
            keyboardType: TextInputType.url,
            onChanged: (v) => _change(_d.copyWith(backendUrl: v)),
            decoration: InputDecoration(
              hintText: 'Backend URL (Settings ထဲက တစ်ခုတည်း URL ဆိုရင် အလိုလို ပြည့်မယ်)',
              suffixIcon: IconButton(icon: const Icon(Icons.wifi_tethering_rounded, size: 20), tooltip: 'စစ်ကြည့်', onPressed: _busy ? null : _checkBackend),
            ),
          ),
          const SizedBox(height: 10),
          linkField,
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const Key('r2r-analyze'),
            onPressed: _busy ? null : _analyzeOnline,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Analyze — Scene ရေးခိုင်းမယ်'),
          ),
          _hint('Server က YouTube ကို ဒေါင်းပြီး စာသား ဖတ်ကာ scene တွေ ရေးပေးတယ်။ Colab မဖွင့်ထားရင် Offline ကို ပြောင်းပါ။'),
        ],
      );
    }
    return _box(
      title: 'Offline (ဖုန်းထဲမှာပဲ)',
      icon: Icons.phone_android_rounded,
      children: [
        linkField,
        const SizedBox(height: 6),
        SwitchListTile(
          key: const Key('r2r-keep-sound'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('မူရင်း SFX / အသံ ထားမယ်', style: TextStyle(color: Colors.white, fontSize: 13)),
          subtitle: const Text('YouTube က အသံပါတဲ့ stream ကို ၇၂၀p အထိပဲ ပေးတယ်', style: TextStyle(color: Colors.white54, fontSize: 11)),
          value: _keepSound,
          onChanged: _busy ? null : (v) => setState(() => _keepSound = v),
        ),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              key: const Key('r2r-download'),
              onPressed: _busy ? null : _downloadOffline,
              icon: const Icon(Icons.download_rounded),
              label: const Text('ဒေါင်းမယ် (≤1080p)'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('r2r-pick'),
              onPressed: _busy ? null : _pickLocal,
              icon: const Icon(Icons.video_file_outlined),
              label: const Text('ဖုန်းထဲက MP4'),
            ),
          ),
        ]),
        if (_d.sourceUri.isNotEmpty) _hint('Video: ${_d.sourceName.isEmpty ? _d.sourceUri : _d.sourceName} · ${formatRecapTime(_d.sourceMs / 1000)}${_d.sourceHasSound ? ' · အသံပါ' : ' · ပုံသက်သက်'}'),
        const SizedBox(height: 10),
        NaraVoiceCard(
          key: const Key('r2r-nara-card'),
          enabled: !_busy,
          pickers: [NaraPicker(key: 'r2r-nara-voice', label: 'အသံ', value: _d.naraVoice, onChanged: (v) => _change(_d.copyWith(naraVoice: v)))],
        ),
        const Divider(height: 24, color: _border),
        const Text('Gemini chat နဲ့ Scene ရေးခိုင်းမယ်', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          key: const Key('r2r-notes'),
          controller: _notes,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          minLines: 2,
          maxLines: 5,
          onChanged: (v) => _change(_d.copyWith(notes: v)),
          decoration: const InputDecoration(hintText: 'ဗီဒီယိုထဲက စကား / timestamp / မှတ်စု (ဒေါင်းရင် captions အလိုလို ဝင်တယ်)'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(key: const Key('r2r-copy-prompt'), onPressed: _copyPrompt, icon: const Icon(Icons.copy_rounded), label: const Text('Gemini စာ ကူးမယ်')),
        const SizedBox(height: 8),
        TextField(
          key: const Key('r2r-paste'),
          controller: _paste,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          minLines: 3,
          maxLines: 6,
          decoration: InputDecoration(
            hintText: 'Gemini ပြန်ပေးတဲ့ JSON ကို ဒီမှာ paste လုပ်ပါ',
            suffixIcon: IconButton(icon: const Icon(Icons.content_paste_rounded, size: 20), onPressed: () => _pasteInto(_paste)),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(key: const Key('r2r-read-json'), onPressed: _readPasted, icon: const Icon(Icons.playlist_add_check_rounded), label: const Text('JSON ဖတ်မယ်')),
      ],
    );
  }

  Widget _previewCard() {
    final vertical = _d.vertical;
    final ratio = vertical ? 9 / 16 : 16 / 9;
    final p = _srcPlayer;
    return _box(
      title: 'Preview',
      icon: Icons.smart_display_outlined,
      trailing: SegmentedButton<bool>(
        key: const Key('r2r-aspect'),
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const [ButtonSegment(value: false, label: Text('16:9')), ButtonSegment(value: true, label: Text('9:16'))],
        selected: {vertical},
        onSelectionChanged: (s) => _change(_d.copyWith(vertical: s.first)),
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: vertical ? 320 : 220),
            child: AspectRatio(
              aspectRatio: ratio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ColoredBox(
                  color: Colors.black,
                  child: p != null && p.value.isInitialized
                      ? FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: p.value.size.width, height: p.value.size.height, child: VideoPlayer(p)))
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              _online ? (_d.sourceName.isEmpty ? 'Analyze ပြီးရင် ဒီမှာ video အချက်အလက် ပေါ်မယ်' : _d.sourceName) : 'Video ရွေးရင် / ဒေါင်းရင် ဒီမှာ ပေါ်မယ်',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white38, fontSize: 12),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
        if (p != null && p.value.isInitialized)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => p.value.isPlaying ? p.pause() : p.play()),
              icon: Icon(p.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
              label: Text(p.value.isPlaying ? 'ရပ်' : 'ကြည့်'),
            ),
          ),
        _hint('${vertical ? '9:16' : '16:9'} အတိုင်း ထုတ်မယ် — ပုံကို အလယ်ကနေ ဖြတ်ယူတယ်။'),
      ],
    );
  }

  Widget _styleCard() {
    return _box(
      title: 'Commentator Style',
      icon: Icons.mic_external_on_outlined,
      children: [
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final e in recapStyles.entries)
            ChoiceChip(
              key: Key('r2r-style-${e.key}'),
              label: Text(e.value),
              selected: _d.style == e.key,
              onSelected: _busy ? null : (_) => _change(_d.copyWith(style: e.key)),
            ),
        ]),
        if (_d.style == 'custom') ...[
          const SizedBox(height: 8),
          TextField(
            key: const Key('r2r-custom'),
            controller: _custom,
            style: const TextStyle(color: Colors.white),
            onChanged: (v) => _change(_d.copyWith(customStyle: v)),
            decoration: const InputDecoration(hintText: 'ဥပမာ — ရယ်စရာ၊ မြန်မာ့ရိုးရာ ပြောပုံ'),
          ),
        ],
        const SizedBox(height: 12),
        Row(children: [
          const Text('Target Language', style: TextStyle(color: Colors.white70, fontSize: 13)),
          const Spacer(),
          DropdownButton<String>(
            key: const Key('r2r-lang'),
            value: _d.language,
            dropdownColor: _card,
            underline: const SizedBox.shrink(),
            style: const TextStyle(color: Colors.white),
            items: [for (final e in recapLanguages.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: _busy ? null : (v) => v == null ? null : _change(_d.copyWith(language: v)),
          ),
        ]),
        SwitchListTile(
          key: const Key('r2r-hook'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Auto Hook (ပထမ scene ကို ဆွဲဆောင်မှုရှိအောင်)', style: TextStyle(color: Colors.white, fontSize: 13)),
          value: _d.autoHook,
          onChanged: _busy ? null : (v) => _change(_d.copyWith(autoHook: v)),
        ),
      ],
    );
  }

  Widget _polishCard() {
    Widget sw(String key, String title, String sub, bool v, RecapDraft Function(bool) f) => SwitchListTile(
          key: Key(key),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 13)),
          subtitle: Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          value: v,
          onChanged: _busy ? null : (b) => _change(f(b)),
        );
    return _box(
      title: 'Motion & Visual Polish',
      icon: Icons.auto_fix_high_rounded,
      children: [
        const Text('Smart Motion', style: TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          ActionChip(key: const Key('r2r-motion-smart_mix'), label: const Text('Smart Mix'), onPressed: _busy ? null : () => _setScenes(applyMotionPreset(_d.scenes, 'smart_mix'))),
          for (final e in recapMotions.entries.where((e) => e.key != 'none'))
            ActionChip(key: Key('r2r-motion-${e.key}'), label: Text(e.value), onPressed: _busy ? null : () => _setScenes(applyMotionPreset(_d.scenes, e.key))),
        ]),
        _hint('ရွေးရင် scene အားလုံးကို ပြောင်းမယ်၊ scene တစ်ခုချင်းလည်း ပြင်လို့ရတယ်။'),
        const SizedBox(height: 6),
        sw('r2r-blur', 'Lower-Third Soft Blur', 'အောက်ခြေ ၁၄% ကို ဖျော့ထားပြီး စာတန်းဖတ်လို့လွယ်အောင်', _d.blurLowerThird, (b) => _d.copyWith(blurLowerThird: b)),
        sw('r2r-color', 'Subtle Color Enhancement', 'အရောင် အနည်းငယ် ပြေပြစ်အောင်', _d.enhanceColor, (b) => _d.copyWith(enhanceColor: b)),
        sw('r2r-subs', 'စာတန်း ထည့်မယ်', 'Commentator စာသားကို ဗီဒီယိုပေါ် ရိုက်ထည့်', _d.burnSubtitles, (b) => _d.copyWith(burnSubtitles: b)),
        sw('r2r-duck', 'Auto BGM Ducking', _online ? 'BGM ကို Offline mode မှာ ထည့်လို့ရတယ်' : 'BGM ရှိမှ သက်ရောက်တယ် — အသံပြောတဲ့အတွက် BGM ကို အဆင့်နိမ့်ထားတယ်', _d.bgmDucking, (b) => _d.copyWith(bgmDucking: b)),
        if (!_online)
          Row(children: [
            OutlinedButton.icon(key: const Key('r2r-bgm'), onPressed: _busy ? null : _pickBgm, icon: const Icon(Icons.library_music_outlined, size: 18), label: Text(_bgm == null ? 'BGM ရွေး' : _bgm!.name, overflow: TextOverflow.ellipsis)),
            if (_bgm != null) IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => setState(() => _bgm = null)),
          ]),
      ],
    );
  }

  Widget _scenesCard() {
    final scenes = _d.scenes;
    return _box(
      title: 'Scenes (${scenes.length})',
      icon: Icons.view_list_rounded,
      trailing: TextButton.icon(
        key: const Key('r2r-add-scene'),
        onPressed: _busy || scenes.length >= maxRecapScenes
            ? null
            : () {
                final last = scenes.isEmpty ? 0.0 : scenes.last.sourceEnd;
                _setScenes([...scenes, RecapScene(id: scenes.length + 1, sourceStart: last, sourceEnd: last + 6, text: '')]);
              },
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('ထည့်'),
      ),
      children: [
        if (scenes.isEmpty) const Text('Scene မရှိသေးပါ — Analyze (Online) သို့ Gemini JSON (Offline) ကနေ ယူပါ။', style: TextStyle(color: Colors.white54, fontSize: 12)),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: scenes.length,
          onReorder: (a, b) {
            if (b > a) b -= 1;
            final l = [..._d.scenes];
            final u = [..._uids];
            l.insert(b, l.removeAt(a));
            u.insert(b, u.removeAt(a));
            _setScenes(l, uids: u);
          },
          itemBuilder: (_, i) => _SceneCard(
            key: ValueKey('scene-${_uids[i]}'),
            index: i,
            scene: scenes[i],
            enabled: !_busy,
            // Always from the current list: a change typed a moment ago must not be lost by a stale copy.
            onChanged: (edit) {
              final l = [..._d.scenes];
              if (i >= l.length) return;
              l[i] = edit(l[i]);
              _setScenes(l);
            },
            onDelete: () {
              final l = [..._d.scenes];
              if (i >= l.length) return;
              l.removeAt(i);
              final u = [..._uids]..removeAt(i);
              _setScenes(l, uids: u);
            },
          ),
        ),
      ],
    );
  }

  Widget _renderCard() {
    final warns = _problems;
    final out = _outPlayer;
    return _box(
      title: 'Render MP4',
      icon: Icons.movie_creation_outlined,
      children: [
        FilledButton.icon(
          key: const Key('r2r-render'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _busy || _d.scenes.isEmpty ? null : _render,
          icon: const Icon(Icons.rocket_launch_rounded),
          label: Text(_online ? 'Render MP4 (server မှာ)' : 'Render MP4 (ဖုန်းထဲမှာ)'),
        ),
        if (_busy) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: _progress > 0 ? _progress.clamp(0.0, 1.0).toDouble() : null, color: _accent, backgroundColor: _border),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text('${(_progress * 100).round()}% · $_status', style: const TextStyle(color: Colors.white70, fontSize: 12))),
            TextButton(
              key: const Key('r2r-cancel'),
              onPressed: () {
                setState(() => _cancel = true);
                if (!_online) _renderer.cancel();
              },
              child: const Text('ရပ်'),
            ),
          ]),
        ],
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, key: const Key('r2r-error'), style: TextStyle(color: Colors.red.shade300, fontSize: 13))),
        if (_needsNara && _error != null && !_online)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: NaraVoiceCard(
              key: const Key('r2r-nara-prompt'),
              enabled: !_busy,
              pickers: [NaraPicker(key: 'r2r-nara-voice2', label: 'အသံ', value: _d.naraVoice, onChanged: (v) => _change(_d.copyWith(naraVoice: v)))],
            ),
          ),
        if (_info != null && _error == null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_info!, key: const Key('r2r-info'), style: const TextStyle(color: Colors.greenAccent, fontSize: 13))),
        for (final w in warns.where((w) => !w.contains('Scene မရှိ')).take(3)) _hint('⚠ $w'),
        if (_outPath != null) ...[
          const SizedBox(height: 12),
          if (out != null && out.value.isInitialized)
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: _d.vertical ? 320 : 220),
                child: AspectRatio(aspectRatio: out.value.aspectRatio, child: ClipRRect(borderRadius: BorderRadius.circular(10), child: VideoPlayer(out))),
              ),
            ),
          _hint('${_outPath!.split('/').last} · ${(_outBytes / 1048576).toStringAsFixed(1)} MB'),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: FilledButton.icon(key: const Key('r2r-save'), onPressed: _saveOutput, icon: const Icon(Icons.save_alt_rounded), label: const Text('Gallery / သိမ်း'))),
          ]),
        ],
      ],
    );
  }

  Widget _fairUseNote() => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          'မှတ်ချက် — တစ်ဦးတစ်ယောက်ရဲ့ video ကို သုံးရင် ကိုယ်ပိုင် commentary / ဝေဖန်ချက် / ဇာတ်လမ်းအကျဉ်း ပါမှ Fair Use နဲ့ ပိုနီးစပ်တယ်။ '
          'ပုံကို လှန်ပြောင်း (mirror) လုပ်တာမျိုး ဒီ app မှာ မပါဘူး။ ပိုင်ရှင်ရဲ့ ခွင့်ပြုချက် / platform စည်းမျဉ်း ကို ကိုယ်တိုင် စစ်ပါ။',
          style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.5),
        ),
      );
}

/// One editable scene: words, start and end in the source video, and how the picture moves.
class _SceneCard extends StatefulWidget {
  const _SceneCard({super.key, required this.index, required this.scene, required this.enabled, required this.onChanged, required this.onDelete});

  final int index;
  final RecapScene scene;
  final bool enabled;
  final void Function(RecapScene Function(RecapScene)) onChanged;
  final VoidCallback onDelete;

  @override
  State<_SceneCard> createState() => _SceneCardState();
}

class _SceneCardState extends State<_SceneCard> {
  late final _text = TextEditingController(text: widget.scene.text);
  late final _start = TextEditingController(text: formatRecapTime(widget.scene.sourceStart));
  late final _end = TextEditingController(text: formatRecapTime(widget.scene.sourceEnd));

  @override
  void dispose() {
    _text.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Widget _time(String key, String label, TextEditingController c, void Function(double) set) => Expanded(
        child: TextField(
          key: Key(key),
          controller: c,
          enabled: widget.enabled,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          keyboardType: TextInputType.text,
          decoration: InputDecoration(labelText: label, labelStyle: const TextStyle(fontSize: 11)),
          onChanged: (v) {
            final t = parseRecapTimestamp(v, -1);
            if (t >= 0) set(t);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.scene;
    final i = widget.index;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      decoration: BoxDecoration(color: const Color(0xFF10131A), borderRadius: BorderRadius.circular(12), border: Border.all(color: s.isHook ? const Color(0xFFFF3B5C) : const Color(0xFF262B38))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            ReorderableDragStartListener(index: i, child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.drag_indicator_rounded, color: Colors.white54))),
            Text('Scene ${i + 1}${s.isHook ? ' · HOOK' : ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            const Spacer(),
            Text('${s.length.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white38, fontSize: 12)),
            IconButton(key: Key('r2r-del-$i'), tooltip: 'ဖျက်', icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.white54), onPressed: widget.enabled ? widget.onDelete : null),
          ]),
          TextField(
            key: Key('r2r-text-$i'),
            controller: _text,
            enabled: widget.enabled,
            minLines: 2,
            maxLines: 6,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: const InputDecoration(hintText: 'Commentator စာသား'),
            onChanged: (v) => widget.onChanged((s) => s.copyWith(text: v)),
          ),
          const SizedBox(height: 8),
          Row(children: [
            _time('r2r-start-$i', 'စ (m:ss)', _start, (t) => widget.onChanged((s) => s.copyWith(sourceStart: t))),
            const SizedBox(width: 8),
            _time('r2r-end-$i', 'ဆုံး (m:ss)', _end, (t) => widget.onChanged((s) => s.copyWith(sourceEnd: t))),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 2, children: [
            for (final e in recapMotions.entries)
              ChoiceChip(
                key: Key('r2r-motion-$i-${e.key}'),
                visualDensity: VisualDensity.compact,
                label: Text(e.value, style: const TextStyle(fontSize: 11)),
                selected: s.motion == e.key,
                onSelected: widget.enabled ? (_) => widget.onChanged((s) => s.copyWith(motion: e.key)) : null,
              ),
          ]),
        ],
      ),
    );
  }
}
