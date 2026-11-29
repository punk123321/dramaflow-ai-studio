import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/gemini_tts.dart';
import '../core/nursery.dart';
import '../core/studio.dart';
import '../core/theme.dart';
import '../data/ai_settings_repo.dart';
import '../data/handoff_repo.dart';
import '../data/recap_backend_repo.dart';
import '../platform/audio_channel.dart';
import '../platform/background_work.dart';
import '../platform/gemini_open.dart';
import '../platform/gemini_tts_client.dart';
import '../platform/handoff_channel.dart';
import '../platform/render_channel.dart';
import '../platform/studio_client.dart';
import 'widgets.dart';

/// Children's song video studio, laid out like the user's own KidsTube page: five tabs
/// Setup · Scenes · Assets · Render · Saved. It writes the prompts for the AI tools (the song, the pictures, the scene
/// clips, the upload text), keeps the plan, and joins the finished song and pictures into one video on the Colab backend
/// with karaoke lyrics. The app does not make the song or the pictures itself; those come from the AI tools the person uses.
class NurseryScreen extends StatefulWidget {
  const NurseryScreen({super.key});

  @override
  State<NurseryScreen> createState() => _NurseryScreenState();
}

class _NurseryScreenState extends State<NurseryScreen> {
  static const _pid = -1;
  static const _kind = 'nursery';
  static const _savedKind = 'nursery_saved';
  static const _maxMedia = 24 * 1024 * 1024;
  final _docs = HandoffRepo();
  final _topic = TextEditingController();
  final _heroC = TextEditingController();
  final _lyrics = TextEditingController();
  final _twist = TextEditingController();
  final _paste = TextEditingController();
  NurseryDraft _d = const NurseryDraft();
  List<NurserySaved> _saved = const [];
  bool _loaded = false;
  bool _colab = false;
  Timer? _saveT;
  GeminiTtsSettings _ai = const GeminiTtsSettings();
  String? _msg;
  bool _err = false;

  // the backend job
  bool _busy = false;
  String _stage = '';
  int _pct = 0;
  String _what = '';
  String? _jobId;
  StudioClient? _client;
  String? _out; // finished video in the backend library
  bool _saving = false;
  String _mode = 'lyrics'; // karaoke sync: lyrics (proportional) | whisper
  int _tab = 0; // 0 setup, 1 scenes, 2 assets, 3 render, 4 saved
  int _presetIdx = -1;
  final Map<int, String> _localPics = {}; // scene number -> a picture picked from the phone this session (for the preview only)

  // the live beat simulator
  Timer? _beat;
  bool _beating = false;
  String _now = '';
  String _next = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _saveT?.cancel();
    _beat?.cancel();
    _flush();
    _topic.dispose();
    _heroC.dispose();
    _lyrics.dispose();
    _twist.dispose();
    _paste.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _d = NurseryDraft.decode(await _docs.getDoc(_pid, _kind));
      _saved = decodeSaved(await _docs.getDoc(_pid, _savedKind));
      _ai = await AiSettingsRepo().load();
      _colab = (await RecapBackendRepo().load()).ready;
    } catch (_) {}
    _topic.text = _d.topic;
    _heroC.text = _d.heroCustom;
    _lyrics.text = _d.lyrics;
    _twist.text = _d.twist;
    if (mounted) setState(() => _loaded = true);
  }

  void _flush() {
    if (!_loaded) return;
    _d = _d.copyWith(topic: _topic.text, heroCustom: _heroC.text, lyrics: _lyrics.text, twist: _twist.text);
    _docs.setDoc(_pid, _kind, _d.encode()).catchError((_) {});
  }

  void _changed([NurseryDraft? d]) {
    if (d != null) _d = d;
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 600), _flush);
    setState(() {});
  }

  void _say(String m, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _msg = m;
      _err = error;
    });
  }

  void _goTab(int i) {
    if (_tab == 1 && i != 1) _stopBeat();
    setState(() => _tab = i);
  }

  // ---- what the prompts are made from ----
  NurseryLang get _lang => NurseryLang.values[_d.lang];
  NurseryStyle get _style => NurseryStyle.values[_d.style];
  String get _tempo => nurseryTempos[_d.tempo];
  String get _tool => nurseryVideoTools[_d.tool];
  String _castDesc(int i) => i >= 0 && i < nurseryCharacters.length ? nurseryCharacters[i].desc : '';
  String get _hero => _d.hero >= 0 ? _castDesc(_d.hero) : _heroC.text.trim();
  String get _cast => castText(_hero, _castDesc(_d.friend1), _castDesc(_d.friend2));
  String get _castNames => [
        if (_hero.isNotEmpty) NurseryCharacter('', _hero).shortName,
        if (_d.friend1 >= 0) NurseryCharacter('', _castDesc(_d.friend1)).shortName,
        if (_d.friend2 >= 0) NurseryCharacter('', _castDesc(_d.friend2)).shortName,
      ].join(', ');
  List<NurseryScene> get _lyricScenes => splitScenes(_lyrics.text);
  NurseryGenre get _genre => NurseryGenre.values[_d.genre];
  NurseryPromptMode get _promptMode => NurseryPromptMode.values[_d.mode];

  /// The upload text: what an AI gave back (if any), else the app's own ideas.
  NurserySeo get _seo {
    final base = buildSeo(topic: _topic.text, hero: _hero, cast: _cast, style: _style);
    return NurserySeo(
      titles: _d.seoTitles.isNotEmpty ? _d.seoTitles : base.titles,
      tags: _d.seoTags.trim().isNotEmpty ? _d.seoTags : base.tags,
      description: _d.seoDesc.trim().isNotEmpty ? _d.seoDesc : base.description,
      thumbs: base.thumbs,
    );
  }

  /// A new scene plan from the settings and the lyrics (a Verse / Chorus each when the lyrics are there).
  List<NurseryPackScene> _buildPack() {
    final ls = _lyricScenes;
    return buildPackScenes(
      topic: _topic.text,
      hero: _hero,
      friend1: _castDesc(_d.friend1),
      friend2: _castDesc(_d.friend2),
      count: ls.isEmpty ? _d.scenes : ls.length,
      minCount: ls.isEmpty ? 4 : 1,
      maxCount: ls.isEmpty ? 12 : 40,
      style: _style,
      ratio: _d.ratio,
      videoTool: _tool,
      lyricScenes: ls,
    );
  }

  List<NurseryPackScene> get _scenes => _d.pack;

  String get _masterPrompt => buildMasterPrompt(
        mode: _promptMode,
        topic: _topic.text,
        cast: _promptMode == NurseryPromptMode.songwriter ? _castNames : _cast,
        lang: _lang,
        genre: _genre,
        tempo: _tempo,
        style: _style,
        scenes: _d.scenes,
        ratio: _d.ratio,
        twist: _twist.text,
      );

  // The style text the text AI wrote for the song AI, or the one the app builds.
  String get _musicPrompt => _d.songStyle.trim().isNotEmpty ? _d.songStyle.trim() : buildMusicPrompt(lang: _lang, bpm: bpmOf(_tempo), genre: _genre);
  List<NurseryCastSheet> get _castSheets => buildCastSheets(hero: _hero, friend1: _castDesc(_d.friend1), friend2: _castDesc(_d.friend2), style: _style);

  List<(double, double)> get _spans => planSceneTimes(_scenes, songSec: _d.songMs / 1000, weights: renderWeights(_scenes, _lyricScenes));

  String _allPrompts() {
    final sc = _scenes;
    final b = StringBuffer();
    b.writeln('=== 1. SONG PROMPT (Suno / Udio) ===\n$_musicPrompt\n');
    for (final c in _castSheets) {
      b.writeln('=== 2. CHARACTER SHEET · ${c.role} · ${c.name} (image AI) ===\n${c.prompt}\n');
    }
    b.writeln('=== NEGATIVE PROMPT (for AIs that have the box) ===\n$nurseryNegativePrompt\n');
    for (final s in sc) {
      b.writeln('=== SCENE ${s.number} · IMAGE PROMPT ===\n${s.imagePrompt}\n');
    }
    for (final s in sc) {
      b.writeln('=== SCENE ${s.number} · VIDEO PROMPT (${s.line}) ===\n${s.videoPrompt}\n');
    }
    final seo = _seo;
    b.writeln('=== TITLES ===\n${seo.titles.join('\n')}\n\n=== TAGS ===\n${seo.tags}\n\n=== DESCRIPTION ===\n${seo.description}');
    for (final t in seo.thumbs) {
      b.writeln('\n=== THUMBNAIL · ${t.concept} (add the words "${t.overlay}" afterwards) ===\n${t.prompt}');
    }
    return b.toString().trim();
  }

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    _say('$what ကို Copy လုပ်ပြီး ✓');
  }

  /// Copies [text] and opens [url] (a site that has no way to take a prompt from another app).
  Future<void> _copyAndOpen(String text, String what, String url, String site) async {
    await Clipboard.setData(ClipboardData(text: text));
    final ok = await HandoffChannel.openUrl(url);
    _say(ok ? '$what ကို Copy လုပ်ပြီး $site ဖွင့်ထားတယ် — ထဲမှာ paste လုပ်ပါ' : '$what ကို Copy လုပ်ပြီး — $site ကို ကိုယ်တိုင်ဖွင့်ပါ ($url)', error: !ok);
  }

  Future<void> _gemini(String prompt) async => _say(await openInGemini(prompt));

  // ---- the plan, the AI's answer, saved episodes ----
  bool _writing = false;
  Future<void> _writeWithKey() async {
    setState(() => _writing = true);
    try {
      final t = await geminiWrite(_ai, _masterPrompt);
      _applyText(t, fromKey: true);
    } on GeminiTtsException catch (e) {
      _say(e.message, error: true);
    } catch (e) {
      _say('$e', error: true);
    }
    if (mounted) setState(() => _writing = false);
  }

  /// An AI's answer to the master prompt: a whole-episode JSON (lyrics, scenes, upload text) or a song (the "SUNO STYLE"
  /// part goes to the song prompt, the lyrics to the Lyrics box). A plain song with no headings is all lyrics.
  void _applyText(String raw, {bool fromKey = false}) {
    final ep = parseEpisodeJson(raw);
    if (ep == null) {
      final a = splitSongAnswer(raw);
      _lyrics.text = a.lyrics;
      _changed(_d.copyWith(songStyle: a.style.isNotEmpty ? a.style : _d.songStyle));
      final pack = _buildPack();
      _changed(_d.copyWith(pack: pack));
      _goTab(1);
      _saveEpisode(quiet: true);
      _say('${a.style.isEmpty ? 'Lyrics ထည့်ပြီး' : 'Song style + Lyrics ခွဲထည့်ပြီး'} · Scene ${pack.length} ခု ပြန်ခွဲပြီး ✓${fromKey ? '\nGemini ရေးတာ — ဖတ်ပြီး ကိုယ်တိုင်ပြင်ပါ (AI စာသားမို့ ရှိပြီးသား သီချင်းနဲ့ ဆင်တူမှု မရှိဘူးလို့ အာမမခံဘူး)' : ''}');
      return;
    }
    if (ep.lyrics.isNotEmpty) _lyrics.text = ep.lyrics;
    var d = _d.copyWith(
      songStyle: ep.style.isNotEmpty ? ep.style : _d.songStyle,
      seoTitles: ep.titles.isNotEmpty ? ep.titles : _d.seoTitles,
      seoTags: ep.tags.isNotEmpty ? ep.tags : _d.seoTags,
      seoDesc: ep.description.isNotEmpty ? ep.description : _d.seoDesc,
    );
    if (ep.scenes.isNotEmpty) d = d.copyWith(pack: ep.scenes, scenes: ep.scenes.length.clamp(4, 12).toInt());
    _changed(d);
    if (ep.scenes.isEmpty) _changed(_d.copyWith(pack: _buildPack()));
    _goTab(1);
    _saveEpisode(quiet: true);
    _say('AI episode ထည့်ပြီး ✓ — Scene ${_d.pack.length} ခု၊ Lyrics၊ Song style၊ Upload စာသား (Assets tab) ပါ');
  }

  void _applyPaste() {
    final t = _paste.text.trim();
    if (t.isEmpty) {
      _say('Gemini / ChatGPT ရေးပေးတဲ့ စာသားကို အရင် paste လုပ်ပါ', error: true);
      return;
    }
    _applyText(t);
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text?.trim() ?? '';
    if (t.isEmpty) {
      _say('Clipboard ထဲ စာ မရှိဘူး — AI ရဲ့ အဖြေကို အရင် Copy လုပ်ပါ', error: true);
      return;
    }
    setState(() => _paste.text = t);
  }

  void _randomIdea() {
    _topic.text = nurserySongIdeas[Random().nextInt(nurserySongIdeas.length)];
    _changed(_d.copyWith(theme: NurseryTheme.custom.index));
  }

  void _preset(NurseryPreset p) {
    _topic.text = p.topic;
    _heroC.clear();
    _changed(_d.copyWith(
      theme: NurseryTheme.custom.index,
      hero: p.hero,
      friend1: p.friend1 ?? -1,
      friend2: p.friend2 ?? -1,
      lang: p.lang.index,
      tempo: nurseryTempos.contains(p.tempo) ? nurseryTempos.indexOf(p.tempo) : 0,
      tool: nurseryVideoTools.contains(p.videoTool) ? nurseryVideoTools.indexOf(p.videoTool) : 0,
      scenes: p.scenes,
      style: p.style.index,
    ));
  }

  Future<void> _generate() async {
    final pack = _buildPack();
    _changed(_d.copyWith(pack: pack));
    await _saveEpisode(quiet: true);
    _goTab(1);
    _say('Production Pack ထုတ်ပြီး ✓ — Scene ${pack.length} ခု (Episode ကိုလည်း Saved ထဲ သိမ်းထားတယ်)');
  }

  Future<void> _saveEpisode({bool quiet = false}) async {
    _flush();
    final id = _d.episodeId != 0 ? _d.episodeId : DateTime.now().millisecondsSinceEpoch;
    _d = _d.copyWith(episodeId: id);
    final e = NurserySaved(id: id, title: episodeTitle(_topic.text, _hero), updated: DateTime.now().millisecondsSinceEpoch, draft: _d.encode());
    _saved = upsertSaved(_saved, e);
    try {
      await _docs.setDoc(_pid, _savedKind, encodeSaved(_saved));
      await _docs.setDoc(_pid, _kind, _d.encode());
    } catch (_) {}
    if (mounted) setState(() {});
    if (!quiet) _say('Episode သိမ်းပြီး ✓');
  }

  void _openSaved(NurserySaved e) {
    _stopBeat();
    final d = NurseryDraft.decode(e.draft).copyWith(episodeId: e.id);
    _localPics.clear();
    _topic.text = d.topic;
    _heroC.text = d.heroCustom;
    _lyrics.text = d.lyrics;
    _twist.text = d.twist;
    _out = null;
    _changed(d);
    _goTab(1);
    _say('Episode ဖွင့်ပြီး ✓ (${e.title})');
  }

  Future<void> _deleteSaved(NurserySaved e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ဒီ episode ကို ဖျက်မလား?'),
        content: Text(e.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('မဖျက်ဘူး')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ဖျက်မယ်')),
        ],
      ),
    );
    if (ok != true) return;
    _saved = [for (final x in _saved) if (x.id != e.id) x];
    if (_d.episodeId == e.id) _d = _d.copyWith(episodeId: 0);
    try {
      await _docs.setDoc(_pid, _savedKind, encodeSaved(_saved));
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _remix(NurseryPackScene s) async {
    final c = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Scene ${s.number} · Remix'),
        content: TextField(controller: c, autofocus: true, minLines: 1, maxLines: 3, decoration: const InputDecoration(hintText: 'ကိုယ့်အကြံ (English) — အလွတ်ထားရင် အလိုလို ပြောင်းမယ်')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('မလုပ်တော့ဘူး')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Remix')),
        ],
      ),
    );
    if (note == null) return;
    final r = remixScene(s, note: note, round: Random().nextInt(1000));
    _changed(_d.copyWith(pack: [for (final x in _d.pack) x.number == s.number ? r : x]));
    _say('Scene ${s.number} ကို Remix လုပ်ပြီး ✓ (Image / Video prompt အသစ်ရပြီ)');
  }

  // ---- the beat simulator ----
  void _startBeat() {
    _stopBeat();
    final lines = karaokeLines(_lyrics.text);
    final bpm = bpmOf(_tempo);
    var beat = 0;
    var idx = 0;
    void tick() {
      HapticFeedback.selectionClick();
      SystemSound.play(SystemSoundType.click);
      if (beat % 4 == 0) {
        final now = lines[idx % lines.length];
        final next = lines[(idx + 1) % lines.length];
        idx++;
        if (mounted) {
          setState(() {
            _now = now;
            _next = next;
          });
        }
      }
      beat++;
    }

    tick();
    _beat = Timer.periodic(Duration(milliseconds: beatMs(bpm)), (_) => tick());
    setState(() => _beating = true);
  }

  void _stopBeat() {
    _beat?.cancel();
    _beat = null;
    if (_beating && mounted) setState(() => _beating = false);
  }

  // ---- exports ----
  Future<void> _exportText(String name, String text, String mime) async {
    final f = File('${Directory.systemTemp.path}/${DateTime.now().millisecondsSinceEpoch}_$name');
    try {
      await f.writeAsString(text);
      final ok = await AudioChannel.export(f.path, name, mime);
      if (ok == true) _say('$name သိမ်းပြီး ✓');
    } on PlatformException catch (e) {
      _say('သိမ်းမရဘူး: ${e.message ?? e.code}', error: true);
    } catch (e) {
      _say('သိမ်းမရဘူး: $e', error: true);
    } finally {
      try {
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  void _exportBible() {
    if (_scenes.isEmpty) {
      _say('Scene မရှိသေးဘူး — Setup မှာ Pack အရင်ထုတ်ပါ', error: true);
      return;
    }
    _exportText('Nursery_Production_Bible.txt', buildBible(style: _musicPrompt, lyrics: _lyrics.text, scenes: _scenes, spans: _spans, seo: _seo), 'text/plain');
  }

  void _exportSrt() {
    if (_scenes.isEmpty) {
      _say('Scene မရှိသေးဘူး — Setup မှာ Pack အရင်ထုတ်ပါ', error: true);
      return;
    }
    _exportText('Nursery_Draft_Subtitles.srt', buildDraftSrt(_scenes, _spans), 'application/x-subrip');
  }

  // ---- the backend ----
  Future<StudioClient?> _connect() async {
    final s = await RecapBackendRepo().load();
    if (!s.ready) {
      _say('Colab backend ချိတ်ထားတာ မရှိသေးဘူး (Studio ထဲမှာ URL#TOKEN ထည့်ပါ)', error: true);
      return null;
    }
    return StudioClient(s);
  }

  /// Runs one backend job with a progress line. [onDone] gets the finished job.
  Future<void> _run(String title, Map<String, Object?> request, Future<void> Function(StudioJob) onDone) async {
    if (_busy) return;
    final c = await _connect();
    if (c == null) return;
    _client = c;
    setState(() {
      _busy = true;
      _what = title;
      _stage = 'စတင်နေတယ်';
      _pct = 0;
      _jobId = null;
      _msg = null;
    });
    await BackgroundWork.begin('DramaFlow · $title', 'စတင်နေတယ်');
    try {
      final j = await c.run(request, (j) {
        BackgroundWork.update('$title: ${j.stage}', percent: j.progress);
        if (mounted) {
          setState(() {
            _stage = j.stage;
            _pct = j.progress;
          });
        }
      }, onId: (id) => _jobId = id);
      if (j.state == StudioState.done) {
        await onDone(j);
      } else if (j.state == StudioState.canceled) {
        _say('ရပ်လိုက်ပြီ');
      } else {
        _say('မအောင်ဘူး: ${j.error.isEmpty ? j.errors.join('\n') : j.error}', error: true);
      }
    } on StudioCanceled {
      _say('ရပ်လိုက်ပြီ');
    } on HttpException catch (e) {
      _say(e.message, error: true);
    } catch (e) {
      _say('$e', error: true);
    } finally {
      _client = null;
      await BackgroundWork.end();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    final c = _client;
    final id = _jobId;
    if (c == null) return;
    try {
      if (id != null) await c.control(id, 'cancel');
    } catch (_) {}
    c.cancel();
  }

  Future<void> _pickSong() async {
    try {
      final f = await AudioChannel.pickAudio();
      if (f == null) return;
      if (f.sizeBytes > _maxMedia) {
        _say('သီချင်းဖိုင်က ${formatBytes(f.sizeBytes)} — ${_maxMedia ~/ 1048576} MB ထက် မကြီးရဘူး (MP3 နဲ့ ပြောင်းပါ)', error: true);
        return;
      }
      final low = (f.name.isEmpty ? f.source : f.name).toLowerCase();
      final ext = ['.mp3', '.wav', '.m4a', '.aac', '.ogg', '.opus'].firstWhere(low.endsWith, orElse: () => '');
      if (ext.isEmpty) {
        _say('သီချင်းက .mp3 / .wav / .m4a / .aac / .ogg / .opus ဖြစ်ရမယ်', error: true);
        return;
      }
      final c = await _connect();
      if (c == null) return;
      _say('သီချင်း တင်နေတယ် (${formatBytes(f.sizeBytes)}) …');
      final stored = await c.upload('nursery_song_${DateTime.now().millisecondsSinceEpoch ~/ 1000}$ext', await File(f.source).readAsBytes());
      _changed(_d.copyWith(song: stored, songMs: f.durationMs, karaoke: ''));
      _say('သီချင်း တင်ပြီး ($stored · ${_dur(f.durationMs)})');
    } on HttpException catch (e) {
      _say(e.message, error: true);
    } catch (e) {
      _say('$e', error: true);
    }
  }

  Future<void> _karaoke() async {
    if (_d.song.isEmpty) return;
    if (_mode == 'lyrics' && _lyrics.text.trim().isEmpty) {
      _say('Karaoke စာတန်းအတွက် သီချင်းစာသား (Lyrics) ကို Scenes tab မှာ ထည့်ပါ', error: true);
      return;
    }
    await _run(
      'Karaoke စာတန်း ထုတ်နေတယ်',
      studioKaraokeRequest(file: _d.song, lyrics: _lyrics.text, mode: _mode, ratio: _d.ratio, whisperModel: nurseryWhisperSizes[_d.whisper]),
      (j) async {
        final ass = j.files.firstWhere((f) => f.toLowerCase().endsWith('.ass'), orElse: () => '');
        if (ass.isEmpty) {
          _say('စာတန်းဖိုင် မထွက်ဘူး', error: true);
          return;
        }
        _changed(_d.copyWith(karaoke: ass));
        _say('Karaoke စာတန်း ပြီး ($ass)${j.notes.isEmpty ? '' : '\n${j.notes.join('\n')}'}');
      },
    );
  }

  Future<void> _pickScene(int n) async {
    try {
      final path = await AudioChannel.pickImage();
      if (path == null) return;
      final c = await _connect();
      if (c == null) return;
      final ext = path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      final stored = await c.upload('nursery_s${n}_${DateTime.now().millisecondsSinceEpoch ~/ 1000}.$ext', await File(path).readAsBytes());
      _localPics[n] = path;
      _changed(_d.copyWith(sceneFiles: {..._d.sceneFiles, n: stored}));
      _say('Scene $n ပုံ တင်ပြီး');
    } on HttpException catch (e) {
      _say(e.message, error: true);
    } catch (e) {
      _say('$e', error: true);
    }
  }

  Future<void> _libScene(int n) async {
    try {
      final c = await _connect();
      if (c == null) return;
      final lib = await c.library();
      final names = [for (final f in lib.files) if (f.isImage || f.isVideo) f.name];
      if (!mounted) return;
      if (names.isEmpty) {
        _say('Library ထဲ ပုံ / clip မရှိသေးဘူး (Drive library ထဲ ထည့်ထားပါ)', error: true);
        return;
      }
      final pick = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Scene $n — Library ကရွေး'),
          children: [for (final f in names) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, f), child: Text(f, overflow: TextOverflow.ellipsis))],
        ),
      );
      if (pick != null) {
        _localPics.remove(n);
        _changed(_d.copyWith(sceneFiles: {..._d.sceneFiles, n: pick}));
      }
    } catch (e) {
      _say('Library ဖတ်မရဘူး: $e', error: true);
    }
  }

  Future<void> _make() async {
    final sc = _scenes;
    if (sc.isEmpty) {
      _say('Scene မရှိသေးဘူး — Setup မှာ Pack အရင်ထုတ်ပါ', error: true);
      return;
    }
    final missing = [for (final s in sc) if (!_d.sceneFiles.containsKey(s.number)) s.number];
    if (_d.song.isEmpty) {
      _say('သီချင်း အရင်တင်ပါ (Step 1)', error: true);
      return;
    }
    if (missing.isNotEmpty) {
      _say('ပုံ / clip မရွေးရသေးတဲ့ scene: ${missing.join(', ')} (Scenes tab မှာ ထည့်ပါ)', error: true);
      return;
    }
    await _run(
      'သီချင်းဗီဒီယို ထုတ်နေတယ်',
      studioNurseryRequest(
        file: _d.song,
        files: [for (final s in sc) _d.sceneFiles[s.number]!],
        lyricsFile: _d.karaoke,
        durations: renderWeights(sc, _lyricScenes),
        ratio: _d.ratio,
        res: nurseryResolutions[_d.res],
        speed: nurserySpeeds[_d.speed],
        kenBurns: _d.kenBurns,
        loudnorm: _d.loudnorm,
        fades: _d.fades,
      ),
      (j) async {
        if (j.files.isEmpty) {
          _say('ဗီဒီယို မထွက်ဘူး', error: true);
          return;
        }
        setState(() => _out = j.files.first);
        _say('ဗီဒီယို ပြီး ✓ (${j.files.first})${j.notes.isEmpty ? '' : '\n${j.notes.join('\n')}'}');
      },
    );
  }

  Future<void> _toPhone() async {
    final name = _out;
    if (name == null || _saving) return;
    final c = await _connect();
    if (c == null) return;
    setState(() => _saving = true);
    await BackgroundWork.begin('DramaFlow · ဖိုင် ဖုန်းထဲ ယူနေတယ်', 'စတင်နေတယ်');
    final tmp = File('${Directory.systemTemp.path}/nursery_${DateTime.now().millisecondsSinceEpoch}.mp4');
    try {
      await c.downloadFile(name, tmp, (got, total) {
        BackgroundWork.update('ဖုန်းထဲ ယူနေတယ်', percent: total > 0 ? (got * 100 / total).round() : 0);
      });
      final base = name.toLowerCase().endsWith('.mp4') ? name.substring(0, name.length - 4) : name;
      try {
        await RenderChannel.saveToGallery(tmp.path, base);
      } on PlatformException catch (e) {
        if (e.code != 'use_export') rethrow;
        await AudioChannel.export(tmp.path, name, 'video/mp4');
      }
      _say('Gallery (Movies/DramaFlow) ထဲ သိမ်းပြီး ✓');
    } catch (e) {
      _say('ဖုန်းထဲ မရဘူး: $e', error: true);
    } finally {
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      await BackgroundWork.end();
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _dur(int ms) => '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

  static String _stamp(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    String p(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${p(t.month)}-${p(t.day)} ${p(t.hour)}:${p(t.minute)}';
  }

  // ---- layout helpers ----
  static const _gap = SizedBox(height: 14);

  /// A titled card with the content as the third argument.
  Widget _card(String title, IconData icon, List<Widget> children, {String? hint, Widget? trailing, Color? border}) => _cardN(title, icon, children: children, hint: hint, trailing: trailing, border: border);

  /// The same card with every option named (used when a card has a hint, a trailing button or a border colour).
  Widget _cardN(String title, IconData icon, {required List<Widget> children, String? hint, Widget? trailing, Color? border}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: DfColors.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border ?? DfColors.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, size: 20, color: DfColors.accent),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
          if (trailing != null) trailing,
        ]),
        if (hint != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint, style: const TextStyle(fontSize: 12, color: DfColors.muted))),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }

  /// A rounded tonal button with an icon (the one button style of this screen).
  Widget _pill(String label, IconData icon, VoidCallback? onTap, {bool strong = false}) {
    const shape = StadiumBorder();
    final style = ButtonStyle(shape: const WidgetStatePropertyAll(shape), visualDensity: VisualDensity.compact, minimumSize: const WidgetStatePropertyAll(Size(0, 38)));
    final text = Text(label, overflow: TextOverflow.ellipsis);
    return strong
        ? FilledButton.icon(onPressed: onTap, icon: Icon(icon, size: 17), label: text, style: style)
        : FilledButton.tonalIcon(onPressed: onTap, icon: Icon(icon, size: 17), label: text, style: style);
  }

  Widget _badge(String text, {Color? color, bool filled = false}) {
    final c = color ?? DfColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? c : c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c.withValues(alpha: filled ? 0 : 0.5)),
      ),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: filled ? DfColors.onAccent : c)),
    );
  }

  Widget _drop<T>(String label, T value, List<DropdownMenuItem<T>> items, void Function(T?) onChanged) => DropdownButtonFormField<T>(
        key: ValueKey('$label$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
        items: items,
        onChanged: onChanged,
      );

  Widget _two(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);

  Widget _t(String s) => Text(s, overflow: TextOverflow.ellipsis);

  List<DropdownMenuItem<int>> _castItems(String none) => [
        DropdownMenuItem(value: -1, child: _t(none)),
        for (var i = 0; i < nurseryCharacters.length; i++) DropdownMenuItem(value: i, child: _t(nurseryCharacters[i].label)),
      ];

  Widget _mono(String text, {double maxHeight = 110}) => Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: maxHeight),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: DfColors.raise, borderRadius: BorderRadius.circular(12), border: Border.all(color: DfColors.line)),
        child: SingleChildScrollView(child: SelectableText(text, style: const TextStyle(fontSize: 12, fontFamily: 'monospace'))),
      );

  Widget _label(String s) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(s, style: const TextStyle(fontSize: 12.5, color: DfColors.muted, fontWeight: FontWeight.w600)));

  Widget _empty(String text, {String? action, VoidCallback? onTap}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: const TextStyle(fontSize: 13, color: DfColors.muted)),
        if (action != null) ...[const SizedBox(height: 10), _pill(action, Icons.arrow_forward_rounded, onTap, strong: true)],
      ]);

  static String _two2(int n) => n.toString().padLeft(2, '0');

  String _timeText(int i) {
    final sp = _spans;
    if (i >= sp.length) return '';
    return '${nurseryClock(sp[i].$1)} – ${nurseryClock(sp[i].$2)}';
  }

  // ---- screen ----
  @override
  Widget build(BuildContext context) {
    if (!_loaded) return Scaffold(appBar: AppBar(title: const Text('Nursery Studio')), body: const Center(child: CircularProgressIndicator()));
    final body = switch (_tab) {
      0 => _setupTab(),
      1 => _scenesTab(),
      2 => _assetsTab(),
      3 => _renderTab(),
      _ => _savedTab(),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nursery Studio'),
        actions: [
          Padding(padding: const EdgeInsets.only(right: 2), child: _badge(_colab ? '● Colab' : '○ Colab မချိတ်ရသေး', color: _colab ? DfColors.ok : DfColors.warn)),
          IconButton(tooltip: 'ဒီ screen က ဘာလုပ်ပေးလဲ', icon: const Icon(Icons.info_outline), onPressed: _about),
        ],
      ),
      body: Column(children: [
        if (_msg != null) _banner(),
        Expanded(child: body),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _goTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.tune), label: 'Setup'),
          NavigationDestination(icon: Icon(Icons.movie_filter_outlined), selectedIcon: Icon(Icons.movie_filter), label: 'Scenes'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Assets'),
          NavigationDestination(icon: Icon(Icons.movie_creation_outlined), selectedIcon: Icon(Icons.movie_creation), label: 'Render'),
          NavigationDestination(icon: Icon(Icons.bookmark_border), selectedIcon: Icon(Icons.bookmark), label: 'Saved'),
        ],
      ),
    );
  }

  Widget _banner() {
    final c = _err ? DfColors.danger : DfColors.ok;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: c.withValues(alpha: 0.5))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(_err ? Icons.error_outline : Icons.check_circle_outline, size: 18, color: c),
        const SizedBox(width: 8),
        Expanded(child: SelectableText(_msg!, style: TextStyle(fontSize: 12.5, color: c))),
        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _msg = null)),
      ]),
    );
  }

  void _about() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nursery Studio'),
        content: const Text(
          'ကိုယ်ပိုင် (original) ကလေးသီချင်း ဗီဒီယိုအတွက် prompt တွေ ထုတ်ပေးပြီး၊ ပြီးသား သီချင်း + ပုံတွေကို Colab မှာ karaoke စာတန်းနဲ့ ပေါင်းပေးတယ်။\n\n'
          'Setup → Scenes → Assets → Render → Saved ဆိုပြီး KidsTube page အတိုင်း tab ၅ ခု။\n\n'
          'သီချင်း / ပုံ / animation ကို App က မဖန်တီးဘူး — Suno၊ Gemini၊ Veo / Kling စတဲ့ AI tool တွေမှာ ကိုယ်တိုင် ဖန်တီးရမယ်။',
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  // ---- tab 1: setup ----
  Widget _setupTab() {
    final lyr = _lyricScenes;
    final songwriter = _promptMode == NurseryPromptMode.songwriter;
    return ListView(
      key: const PageStorageKey('nursery_setup'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _card('1. Episode Preset & Topic', Icons.auto_awesome, [
          _drop<int>('Quick Episode Template', _presetIdx, [
            const DropdownMenuItem(value: -1, child: Text('— template ရွေးပါ —')),
            for (var i = 0; i < nurseryPresets.length; i++) DropdownMenuItem(value: i, child: _t(nurseryPresets[i].label)),
          ], (v) {
            final i = v ?? -1;
            setState(() => _presetIdx = i);
            if (i >= 0) _preset(nurseryPresets[i]);
          }),
          _gap,
          TextField(
            controller: _topic,
            minLines: 1,
            maxLines: 3,
            onChanged: (_) => _changed(),
            decoration: InputDecoration(
              labelText: 'Song Title / Topic',
              hintText: 'English ကောင်း',
              suffixIcon: IconButton(tooltip: '🎲 Random Idea', icon: const Icon(Icons.casino_outlined), onPressed: _randomIdea),
            ),
          ),
          _gap,
          _drop<int>('Music Genre & Vibe', _d.genre, [for (final g in NurseryGenre.values) DropdownMenuItem(value: g.index, child: _t(g.label))], (v) => _changed(_d.copyWith(genre: v))),
        ]),
        _card('2. Multi-Character Cast (${nurseryCharacters.length})', Icons.groups_2_outlined, [
          _drop<int>('⭐ Hero', _d.hero, [const DropdownMenuItem(value: -1, child: Text('— ကိုယ်ပိုင် (အောက်မှာ ရေး) —')), ..._castItems('').skip(1)], (v) => _changed(_d.copyWith(hero: v))),
          if (_d.hero < 0) ...[
            _gap,
            TextField(controller: _heroC, minLines: 1, maxLines: 3, onChanged: (_) => _changed(), decoration: const InputDecoration(labelText: 'Hero ပုံစံ (English)', hintText: 'a cute little fox cub with a green scarf')),
          ],
          _gap,
          _two(
            _drop<int>('🤝 Friend 1', _d.friend1, _castItems('— မရှိ —'), (v) => _changed(_d.copyWith(friend1: v))),
            _drop<int>('🎈 Friend 2', _d.friend2, _castItems('— မရှိ —'), (v) => _changed(_d.copyWith(friend2: v))),
          ),
          _gap,
          _two(
            _drop<int>('Art Style', _d.style, [for (final s in NurseryStyle.values) DropdownMenuItem(value: s.index, child: _t(s.label))], (v) => _changed(_d.copyWith(style: v))),
            _drop<int>('Target Video Tool', _d.tool, [for (var i = 0; i < nurseryVideoTools.length; i++) DropdownMenuItem(value: i, child: _t(nurseryVideoTools[i]))], (v) => _changed(_d.copyWith(tool: v))),
          ),
          _gap,
          _two(
            _drop<int>('Language', _d.lang, [for (final l in NurseryLang.values) DropdownMenuItem(value: l.index, child: _t(l.label))], (v) => _changed(_d.copyWith(lang: v))),
            _drop<int>('Tempo', _d.tempo, [for (var i = 0; i < nurseryTempos.length; i++) DropdownMenuItem(value: i, child: _t(nurseryTempos[i]))], (v) => _changed(_d.copyWith(tempo: v))),
          ),
          _gap,
          _two(
            _drop<int>('Scenes (4–12)', _d.scenes, [for (var n = 4; n <= 12; n++) DropdownMenuItem(value: n, child: Text('$n'))], (v) => _changed(_d.copyWith(scenes: v))),
            _drop<String>('Aspect ratio', _d.ratio, [DropdownMenuItem(value: '16:9', child: _t('16:9 YouTube')), DropdownMenuItem(value: '9:16', child: _t('9:16 Shorts'))], (v) => _changed(_d.copyWith(ratio: v))),
          ),
          if (lyr.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Lyrics ကနေ Scene ${lyr.length} ခု ခွဲပြီးသား (Verse / Chorus တစ်ခုချင်း = ပုံတစ်ပုံ) — Scenes အရေအတွက်ကို lyrics အတိုင်း သုံးမယ်', style: const TextStyle(fontSize: 12, color: DfColors.ok)),
          ],
          _gap,
          GradientButton(label: 'Generate Full Production Pack', icon: Icons.rocket_launch_outlined, onPressed: _generate),
          const SizedBox(height: 6),
          const Text('App ထဲက engine နဲ့ Scene ပုံစံ + prompt တွေ ချက်ချင်းထုတ်တယ် (API မလို၊ အခမဲ့)', style: TextStyle(fontSize: 11.5, color: DfColors.muted)),
        ]),
        _cardN(
          '3. AI Master Songwriter Prompt',
          Icons.psychology_alt_outlined,
          border: DfColors.cyan.withValues(alpha: 0.5),
          hint: 'API Key မလိုဘဲ Gemini / ChatGPT / Claude ဆီ ပို့ပြီး သီချင်းကောင်းကောင်း ရေးခိုင်းပါ။ အပေါ်က setting တွေပြောင်းရင် Prompt အလိုလို ပြောင်းတယ်။',
          children: [
            _drop<int>('Prompt Mode', _d.mode, [
              DropdownMenuItem(value: 0, child: _t('🎵 Songwriter Mode (Song + Suno Style & Lyrics)')),
              DropdownMenuItem(value: 1, child: _t('🎬 Full Episode JSON (Song + Scenes + SEO)')),
            ], (v) => _changed(_d.copyWith(mode: v))),
            _gap,
            TextField(controller: _twist, minLines: 1, maxLines: 2, onChanged: (_) => _changed(), decoration: const InputDecoration(labelText: 'Special Twist / Extra Note (Optional)', hintText: 'Add animal sounds / Funny sneeze part')),
            _gap,
            _label('📋 Generated Master Prompt'),
            _mono(_masterPrompt, maxHeight: 190),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _pill('Copy Prompt', Icons.copy, () => _copy(_masterPrompt, 'Master Prompt')),
              _pill('Copy & Open Gemini', Icons.auto_awesome, () => _gemini(_masterPrompt)),
              _pill('ChatGPT', Icons.chat_bubble_outline, () => _copyAndOpen(_masterPrompt, 'Master Prompt', 'https://chatgpt.com/', 'ChatGPT')),
              _pill('Claude', Icons.smart_toy_outlined, () => _copyAndOpen(_masterPrompt, 'Master Prompt', 'https://claude.ai/new', 'Claude')),
              if (_ai.ready) _pill(_writing ? 'ရေးနေတယ် …' : 'Gemini key နဲ့ တိုက်ရိုက်ရေး', Icons.bolt, _writing ? null : _writeWithKey, strong: true),
            ]),
            if (!songwriter) ...[
              const SizedBox(height: 8),
              const Text('JSON အဖြေကို အောက်က ၄ မှာ paste လုပ်ရင် Lyrics + Scene + Title/Tags အကုန် ဝင်သွားမယ်', style: TextStyle(fontSize: 11.5, color: DfColors.muted)),
            ],
          ],
        ),
        _cardN(
          '4. Paste AI Song / Result Back',
          Icons.move_to_inbox_outlined,
          border: DfColors.ok.withValues(alpha: 0.5),
          hint: 'AI ရေးပေးတဲ့ သီချင်း (သို့မဟုတ် JSON) ကို paste လုပ်ပြီး Apply နှိပ်ပါ — Style နဲ့ Lyrics ကို အလိုလို ခွဲပေးမယ်။',
          children: [
            TextField(controller: _paste, minLines: 4, maxLines: 8, decoration: const InputDecoration(hintText: 'Paste Gemini / ChatGPT response here (Suno Style + Lyrics OR Full JSON)…', alignLabelWithHint: true)),
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerLeft, child: _pill('Clipboard က paste', Icons.content_paste, _pasteClipboard)),
            _gap,
            GradientButton(label: 'Apply AI Song to Studio', icon: Icons.bolt, onPressed: _applyPaste),
          ],
        ),
      ],
    );
  }

  // ---- tab 2: song, beat simulator, storyboard ----
  Widget _scenesTab() {
    final scenes = _scenes;
    final lyr = _lyricScenes;
    return ListView(
      key: const PageStorageKey('nursery_scenes'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _cardN(
          'Suno Music & Live Beat Simulator',
          Icons.music_note_outlined,
          trailing: _pill('Copy & Open Suno', Icons.rocket_launch_outlined, () => _copyAndOpen('STYLE:\n$_musicPrompt\n\nLYRICS:\n${_lyrics.text}', 'Style + Lyrics', 'https://suno.com/create', 'Suno')),
          children: [
            _label('Song style (Suno / Udio ထဲ style အဖြစ် ထည့်)'),
            _mono(_musicPrompt, maxHeight: 90),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _pill('Copy style', Icons.copy, () => _copy(_musicPrompt, 'Song style')),
              if (_d.songStyle.trim().isNotEmpty) _pill('App ရဲ့ style သုံး', Icons.restart_alt, () => _changed(_d.copyWith(songStyle: ''))),
            ]),
            _gap,
            _beatStage(),
            _gap,
            TextField(
              controller: _lyrics,
              minLines: 5,
              maxLines: 14,
              onChanged: (_) => _changed(),
              decoration: const InputDecoration(labelText: '🎤 Lyrics (ပြင်လို့ရတယ် — Render tab မှာ karaoke အတွက် သုံးမယ်)', hintText: '[Verse 1]\n…', alignLabelWithHint: true),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              _pill('Style / Lyrics ခွဲ', Icons.call_split, _lyrics.text.trim().isEmpty ? null : () => _applyText(_lyrics.text)),
              if (_d.songStyle.trim().isNotEmpty) _badge('Song style ✓', color: DfColors.ok),
              if (lyr.isNotEmpty) _badge('${lyr.length} scene', color: DfColors.cyan),
            ]),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 2),
          child: Row(children: [
            const Icon(Icons.movie_filter_outlined, size: 20, color: DfColors.accent),
            const SizedBox(width: 8),
            Expanded(child: Text('Visual Storyboard Timeline · ${scenes.length}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
            if (scenes.isNotEmpty) _pill('Prompt အားလုံး', Icons.copy_all, () => _copy(_allPrompts(), 'Prompt အားလုံး')),
          ]),
        ),
        if (scenes.isEmpty)
          _card('Scene မရှိသေးဘူး', Icons.info_outline, [
            _empty('Setup tab မှာ Generate Full Production Pack နှိပ်ပါ (သို့) AI ရေးပေးတဲ့ သီချင်း / JSON ကို paste လုပ်ပြီး Apply နှိပ်ပါ။', action: 'Pack ထုတ်မယ်', onTap: _generate),
          ])
        else ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _pill('Lyrics ကနေ Scene ပြန်ခွဲ', Icons.refresh, () {
                final p = _buildPack();
                _changed(_d.copyWith(pack: p));
                _say('Scene ${p.length} ခု ပြန်ခွဲပြီး ✓ (Remix လုပ်ထားတာတွေ ပျောက်မယ်)');
              }),
            ),
          ),
          for (var i = 0; i < scenes.length; i++) _sceneCard(scenes[i], _timeText(i)),
        ],
        const SizedBox(height: 6),
        GradientButton(label: 'ဆက်သွားမယ် · Assets', icon: Icons.arrow_forward_rounded, onPressed: () => _goTab(2)),
      ],
    );
  }

  Widget _beatStage() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: DfColors.raise, borderRadius: BorderRadius.circular(14), border: Border.all(color: DfColors.cyan.withValues(alpha: 0.4))),
      child: Column(children: [
        Text(_now.isEmpty ? '🎤 Play Beat နှိပ်ပြီး BPM နဲ့ စာသား စမ်းကြည့်' : '🎤 $_now', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(_next.isEmpty ? '' : 'Next: $_next', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: DfColors.muted)),
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _pill('Play Beat', Icons.play_arrow_rounded, _beating ? null : _startBeat, strong: true),
          _pill('Stop', Icons.stop_rounded, _beating ? _stopBeat : null),
          _badge('${bpmOf(_tempo)} BPM', color: DfColors.cyan),
        ]),
        const SizedBox(height: 6),
        const Text('အသံက ဖုန်းရဲ့ click အသံ + တုန်ခါမှု — အသံပိတ်ထားရင် တုန်ခါမှုပဲ ရမယ်', style: TextStyle(fontSize: 11, color: DfColors.muted), textAlign: TextAlign.center),
      ]),
    );
  }

  bool _isVideoName(String n) {
    final l = n.toLowerCase();
    return ['.mp4', '.mov', '.mkv', '.webm', '.m4v'].any(l.endsWith);
  }

  /// The 16:9 picture box of a scene: the picked picture, a name tile for a library file, or a dashed "add" box.
  Widget _mediaBox(NurseryPackScene s, String? file) {
    final local = _localPics[s.number];
    Widget inner;
    if (local != null && File(local).existsSync()) {
      inner = Stack(fit: StackFit.expand, children: [
        Image.file(File(local), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: DfColors.raise)),
        Positioned(left: 8, bottom: 8, child: _badge('✓ ${file ?? ''}', color: DfColors.ok, filled: false)),
      ]);
    } else if (file != null) {
      final video = _isVideoName(file);
      inner = Container(
        color: DfColors.raise,
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(video ? Icons.movie_outlined : Icons.image_outlined, size: 32, color: DfColors.ok),
          const SizedBox(height: 6),
          Text(file, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: DfColors.ok)),
          const Text('Library ထဲက ဖိုင် (preview မပြဘူး)', style: TextStyle(fontSize: 11, color: DfColors.muted)),
        ]),
      );
    } else {
      inner = CustomPaint(
        painter: const _DashedBorderPainter(color: DfColors.muted),
        child: const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.add_photo_alternate_outlined, size: 30, color: DfColors.muted),
            SizedBox(height: 6),
            Text('ပုံ / clip ထည့်ရန်', style: TextStyle(fontSize: 12.5, color: DfColors.muted)),
          ]),
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Material(
        color: DfColors.raise.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: _busy ? null : () => _pickScene(s.number), child: inner),
      ),
    );
  }

  Widget _sceneCard(NurseryPackScene s, String time) {
    final file = _d.sceneFiles[s.number];
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: DfColors.surface.withValues(alpha: 0.78), borderRadius: BorderRadius.circular(16), border: Border.all(color: DfColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _badge('🎬 Scene ${_two2(s.number)}', filled: true),
          const SizedBox(width: 8),
          if (time.isNotEmpty) _badge(time, color: DfColors.cyan),
          const Spacer(),
          Icon(file == null ? Icons.radio_button_unchecked : Icons.check_circle, size: 20, color: file == null ? DfColors.warn : DfColors.ok),
        ]),
        const SizedBox(height: 12),
        _mediaBox(s, file),
        const SizedBox(height: 12),
        if (s.action.isNotEmpty) Text(s.action, style: const TextStyle(fontSize: 13)),
        if (s.line.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: DfColors.accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
            child: Text('🎤 "${s.line}"', style: const TextStyle(fontSize: 12.5)),
          ),
        ],
        const SizedBox(height: 8),
        Text(s.imagePrompt, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: DfColors.muted, fontFamily: 'monospace')),
        const SizedBox(height: 4),
        Text('🎥 ${s.videoPrompt}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: DfColors.cyan.withValues(alpha: 0.9), fontFamily: 'monospace')),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _pill('Img', Icons.image_outlined, () => _copy(s.imagePrompt, 'Scene ${s.number} ပုံ prompt')),
          _pill('Video', Icons.movie_outlined, () => _copy(s.videoPrompt, 'Scene ${s.number} video prompt')),
          _pill('Flow', Icons.rocket_launch_outlined, () => _copyAndOpen(s.videoPrompt, 'Scene ${s.number} video prompt', 'https://labs.google/fx/tools/flow', 'Google Flow')),
          _pill('Remix', Icons.refresh, () => _remix(s)),
          _pill('Phone', Icons.phone_android, _busy ? null : () => _pickScene(s.number)),
          _pill('Library', Icons.cloud_outlined, _busy ? null : () => _libScene(s.number)),
        ]),
      ]),
    );
  }

  // ---- tab 3: assets ----
  Widget _assetsTab() {
    final sheets = _castSheets;
    final seo = _seo;
    return ListView(
      key: const PageStorageKey('nursery_assets'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _cardN('Character Turnaround & Group Lineup Lock', Icons.face_retouching_natural_outlined, hint: 'ပုံထုတ် AI မှာ အရင်လုပ်၊ ရတဲ့ပုံကို scene တိုင်းမှာ reference အဖြစ် ထည့် (ဇာတ်ကောင် မပြောင်းအောင်)', children: [
          if (sheets.isEmpty) _empty('Setup မှာ Hero ရွေးပါ'),
          for (final c in sheets) ...[
            Text('${c.role}: ${c.name}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: DfColors.accent)),
            const SizedBox(height: 6),
            _mono(c.prompt, maxHeight: 90),
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: _pill('Copy Sheet Prompt', Icons.copy, () => _copy(c.prompt, '${c.role} sheet'))),
            const SizedBox(height: 14),
          ],
          Row(children: [
            const Expanded(child: Text('Negative prompt', style: TextStyle(fontSize: 13))),
            const SizedBox(width: 8),
            _pill('Copy', Icons.copy, () => _copy(nurseryNegativePrompt, 'Negative prompt')),
          ]),
        ]),
        _cardN('High-CTR YouTube Thumbnails (${seo.thumbs.length} Concepts)', Icons.image_outlined, hint: 'ပုံထဲမှာ စာ မပါဘူး — စာကို ပုံရပြီးမှ Editor မှာ ထည့်', children: [
          for (final t in seo.thumbs) ...[
            Text('${t.concept} — "${t.overlay}"', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: DfColors.warn)),
            const SizedBox(height: 6),
            _mono(t.prompt, maxHeight: 90),
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: _pill('Copy Thumbnail Prompt', Icons.copy, () => _copy('${t.prompt}\n\nAdd afterwards in an editor: "${t.overlay}"', 'Thumbnail prompt'))),
            const SizedBox(height: 14),
          ],
        ]),
        _cardN('YouTube & TikTok SEO Metadata', Icons.trending_up, hint: 'Title / Tags / Description — ကိုယ်ပိုင်ပြင်သုံးပါ (view / ဝင်ငွေ မကတိပြုဘူး)', children: [
          _label('Viral Titles'),
          _mono(seo.titles.join('\n'), maxHeight: 100),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: _pill('Copy Titles', Icons.copy, () => _copy(seo.titles.join('\n'), 'Titles'))),
          _gap,
          _label('Description'),
          _mono(seo.description, maxHeight: 120),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: _pill('Copy Description', Icons.copy, () => _copy(seo.description, 'Description'))),
          _gap,
          _label('Tags'),
          _mono(seo.tags, maxHeight: 80),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: _pill('Copy Tags', Icons.copy, () => _copy(seo.tags, 'Tags'))),
          const SizedBox(height: 18),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _pill('Export Bible (.TXT)', Icons.menu_book_outlined, _exportBible, strong: true),
            _pill('Export Draft (.SRT)', Icons.subtitles_outlined, _exportSrt),
          ]),
        ]),
        Container(
          decoration: BoxDecoration(color: DfColors.surface.withValues(alpha: 0.78), borderRadius: BorderRadius.circular(16), border: Border.all(color: DfColors.line)),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              leading: const Icon(Icons.checklist_rtl, color: DfColors.accent),
              title: const Text('Upload မတင်ခင် စစ်ရန်စာရင်း', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final c in nurseryChecklist) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('• $c', style: const TextStyle(fontSize: 12.5)))],
            ),
          ),
        ),
      ],
    );
  }

  // ---- tab 4: render ----
  Widget _statusRow(IconData icon, String label, String value, {required bool ok, Widget? badge, List<Widget> actions = const []}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(ok ? Icons.check_circle : icon, size: 20, color: ok ? DfColors.ok : DfColors.muted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 12, color: DfColors.muted)),
            const SizedBox(height: 2),
            Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: ok ? DfColors.ink : DfColors.warn)),
          ]),
        ),
        if (badge != null) badge,
      ]),
      if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10, left: 30), child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
    ]);
  }

  Widget _progressCard() => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: DfColors.surface.withValues(alpha: 0.78), borderRadius: BorderRadius.circular(16), border: Border.all(color: DfColors.accent)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_what, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: _pct > 0 ? _pct / 100 : null, minHeight: 6, borderRadius: BorderRadius.circular(6)),
          const SizedBox(height: 8),
          Text('$_stage${_pct > 0 ? ' · $_pct%' : ''}', style: const TextStyle(fontSize: 12.5)),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: _pill('ရပ်မယ်', Icons.stop_circle_outlined, _stop)),
        ]),
      );

  Widget _check(String label, String sub, bool value, void Function(bool) onChanged) => CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        dense: true,
        value: value,
        onChanged: (v) => onChanged(v ?? false),
        title: Text(label, style: const TextStyle(fontSize: 13.5)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 11.5, color: DfColors.muted)),
      );

  Widget _renderTab() {
    final scenes = _scenes;
    final have = [for (final s in scenes) if (_d.sceneFiles.containsKey(s.number)) s].length;
    return ListView(
      key: const PageStorageKey('nursery_render'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (_busy) _progressCard(),
        _cardN('Step 1: Whisper Auto-Karaoke Sync', Icons.mic_none, hint: 'သီချင်းတင်ပြီး စာသားကို အချိန်နဲ့ ချိတ် (karaoke စာတန်း)', children: [
          _statusRow(
            Icons.music_note_outlined,
            'Song (.mp3 / .wav, 24 MB အောက်)',
            _d.song.isEmpty ? 'မရွေးရသေးဘူး' : '${_d.song} · ${_dur(_d.songMs)}',
            ok: _d.song.isNotEmpty,
            actions: [_pill(_d.song.isEmpty ? 'သီချင်း ရွေး' : 'ပြောင်း', Icons.upload_file, _busy ? null : _pickSong)],
          ),
          _gap,
          _label('Sync Mode'),
          Wrap(spacing: 8, runSpacing: 6, children: [
            ChoiceChip(label: const Text('Proportional (Lyrics ကနေ)'), selected: _mode == 'lyrics', onSelected: (_) => setState(() => _mode = 'lyrics')),
            ChoiceChip(label: const Text('Whisper Auto Sync'), selected: _mode == 'whisper', onSelected: (_) => setState(() => _mode = 'whisper')),
          ]),
          const SizedBox(height: 6),
          Text(
            _mode == 'lyrics' ? 'စာကြောင်းအရှည်အလိုက် အကြမ်းချိန် (မြန်မာ / ဘာသာမရွေး သုံးလို့ရ)' : 'English / 中文 အတွက်ပဲ ကောင်း၊ မြန်မာစာ မမှန်နိုင်ဘူး',
            style: const TextStyle(fontSize: 12, color: DfColors.muted),
          ),
          if (_mode == 'whisper') ...[
            _gap,
            _drop<int>('Whisper Model', _d.whisper, [
              for (var i = 0; i < nurseryWhisperSizes.length; i++) DropdownMenuItem(value: i, child: _t(const ['tiny — အမြန်ဆုံး၊ အမှားများ', 'base — မြန်', 'small — ပုံမှန် (အကြံပြု)'][i])),
            ], (v) => _changed(_d.copyWith(whisper: v))),
          ],
          _gap,
          _statusRow(
            Icons.subtitles_outlined,
            'Karaoke စာတန်း',
            _d.karaoke.isEmpty ? 'မရှိသေးဘူး (မလုပ်လည်း ရတယ်၊ စာတန်းမပါဘဲ ထွက်မယ်)' : _d.karaoke,
            ok: _d.karaoke.isNotEmpty,
            actions: [_pill('Start Job', Icons.play_arrow_rounded, (_busy || _d.song.isEmpty) ? null : _karaoke, strong: true)],
          ),
        ]),
        _cardN('Step 2: 1-Click Final MP4 Renderer', Icons.movie_creation_outlined, hint: 'Scene ပုံ / clip တွေကို သီချင်းအပေါ် ခွဲပြီး karaoke စာတန်းနဲ့ MP4 တစ်ခု ထုတ်', children: [
          _statusRow(
            Icons.photo_library_outlined,
            'ပုံ / clip (Scene တစ်ခုကို တစ်ခု)',
            scenes.isEmpty
                ? 'Scene မရှိသေးဘူး (Setup မှာ Pack ထုတ်ပါ)'
                : have == scenes.length
                    ? 'Scene အားလုံး ပြည့်ပြီ'
                    : 'မရွေးရသေးတဲ့ scene ${scenes.length - have} ခု',
            ok: have == scenes.length && scenes.isNotEmpty,
            badge: _badge('$have / ${scenes.length}', color: have == scenes.length && scenes.isNotEmpty ? DfColors.ok : DfColors.warn),
            actions: [_pill('Scenes tab မှာ ထည့်', Icons.add_photo_alternate_outlined, () => _goTab(1))],
          ),
          _gap,
          _two(
            _drop<int>('Export Speed Mode', _d.speed, [
              for (var i = 0; i < nurserySpeeds.length; i++) DropdownMenuItem(value: i, child: _t(const ['Turbo (အမြန်)', 'Balanced', 'Quality (ကြာ)'][i])),
            ], (v) => _changed(_d.copyWith(speed: v))),
            _drop<int>('Video Resolution', _d.res, [for (var i = 0; i < nurseryResolutions.length; i++) DropdownMenuItem(value: i, child: Text(nurseryResolutions[i]))], (v) => _changed(_d.copyWith(res: v))),
          ),
          const SizedBox(height: 8),
          _check('Ken Burns zoom', 'ပုံတွေကို ဖြည်းဖြည်း zoom (ပိတ်ရင် ပုံငြိမ်)', _d.kenBurns, (v) => _changed(_d.copyWith(kenBurns: v))),
          _check('Loudnorm (-14 LUFS)', 'YouTube အသံအတိုးအကျယ် ညှိ', _d.loudnorm, (v) => _changed(_d.copyWith(loudnorm: v))),
          _check('Fade In / Out', 'အစမှာ ပေါ်လာ၊ အဆုံးမှာ မှေးသွား (ပုံ + အသံ)', _d.fades, (v) => _changed(_d.copyWith(fades: v))),
          const SizedBox(height: 8),
          _statusRow(Icons.subtitles_outlined, 'Linked karaoke subtitle', _d.karaoke.isEmpty ? 'မရှိ — စာတန်းမပါဘဲ ထွက်မယ်' : _d.karaoke, ok: _d.karaoke.isNotEmpty),
          _gap,
          if (!_busy) GradientButton(label: 'သီချင်း video ထုတ်မယ်', icon: Icons.movie_creation_outlined, onPressed: _make),
          if (_out != null && !_busy) ...[
            const SizedBox(height: 12),
            _statusRow(Icons.movie_outlined, 'ထွက်လာတဲ့ ဗီဒီယို (Colab Drive library ထဲမှာ)', _out!, ok: true),
            const SizedBox(height: 10),
            SizedBox(
              height: 52,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                onPressed: _saving ? null : _toPhone,
                icon: const Icon(Icons.phone_android, size: 20),
                label: Text(_saving ? 'ယူနေတယ် …' : 'ဖုန်းထဲ (Gallery) ယူမယ်'),
              ),
            ),
          ],
          if (_saving) const Padding(padding: EdgeInsets.only(top: 8), child: LinearProgressIndicator()),
        ]),
      ],
    );
  }

  // ---- tab 5: saved ----
  Widget _savedTab() {
    return ListView(
      key: const PageStorageKey('nursery_saved'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _cardN(
          'Saved Episodes',
          Icons.bookmark_border,
          hint: 'ဒီဖုန်းထဲမှာပဲ သိမ်းတယ် (Pack ထုတ်တိုင်း၊ AI အဖြေ ထည့်တိုင်း အလိုလို သိမ်းတယ်)',
          trailing: _pill('Save', Icons.save_outlined, () => _saveEpisode(), strong: true),
          children: [
            if (_saved.isEmpty) _empty('Episode မသိမ်းရသေးဘူး။'),
            for (final e in _saved)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                    child: Material(
                      color: DfColors.raise,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _busy ? null : () => _openSaved(e),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                              if (e.id == _d.episodeId) _badge('ဖွင့်ထား', color: DfColors.ok),
                            ]),
                            const SizedBox(height: 4),
                            Text('Updated: ${_stamp(e.updated)}', style: const TextStyle(fontSize: 11.5, color: DfColors.muted)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  IconButton(tooltip: 'ဖျက်', icon: const Icon(Icons.delete_outline), onPressed: () => _deleteSaved(e)),
                ]),
              ),
          ],
        ),
      ],
    );
  }
}

/// A dashed rounded outline for an empty picture box.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)));
    final paint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => oldDelegate.color != color;
}
