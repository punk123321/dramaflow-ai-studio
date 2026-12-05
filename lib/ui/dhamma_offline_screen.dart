import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/dhamma.dart';
import '../core/dhamma_offline.dart';
import '../core/dhamma_online.dart';
import '../core/dhamma_v14.dart';
import '../data/handoff_repo.dart';
import '../platform/audio_channel.dart';
import '../platform/dhamma_api_client.dart';
import '../platform/dhamma_channel.dart';
import '../platform/render_channel.dart';
import 'dhamma_card.dart';
import 'dhamma_hub_screen.dart';
import 'dhamma_v14_kit.dart';
import 'dhamma_v14_painter.dart';

const _stepLabels = {
  1: 'အဆင့် 1 / 4 · အသံဖိုင် ရွေး',
  2: 'အဆင့် 2 / 4 · နောက်ခံ & ဒီဇိုင်း',
  3: 'အဆင့် 3 / 4 · စာသား & Font',
  4: 'အဆင့် 4 / 4 · Video Export',
};


/// Dhamma Studio Hub Pro v14 as a native screen: the same dark / gold look, 4 steps, sticky live preview, 20 + 20 + 20
/// carousels and accordion cards (see tools/dhamma_hub/index.html). Works without internet (Offline: the video is made on the
/// phone) and with the person's own Colab server (Online). The sermon audio file is only read, never changed.
class DhammaOfflineScreen extends StatefulWidget {
  const DhammaOfflineScreen({super.key});

  @override
  State<DhammaOfflineScreen> createState() => _DhammaOfflineScreenState();
}

class _DhammaOfflineScreenState extends State<DhammaOfflineScreen> with SingleTickerProviderStateMixin {
  static const _pid = -1;
  static const _kind = 'dhamma_v14_draft';
  final _docs = HandoffRepo();
  final _st = V14State();
  final _pics = V14Pics();
  int _step = 1;

  final _title = TextEditingController();
  final _speaker = TextEditingController();
  final _footer = TextEditingController();
  final _ticker = TextEditingController();
  final _clipStart = TextEditingController();
  final _clipEnd = TextEditingController();
  final _tgToken = TextEditingController();
  final _tgChat = TextEditingController();
  final _bgC = ScrollController();
  final _themeC = ScrollController();
  final _tplC = ScrollController();
  final _sayC = ScrollController();

  // audio
  AudioFile? _audio;
  bool _playing = false;
  final _watch = Stopwatch();
  Timer? _posTimer;
  StreamSubscription<void>? _endSub;
  AudioFile? _bgm;
  double _bgmVol = 12;
  final _clips = <(String, String)>[];

  // preview
  V14Drag? _drag;
  bool _snap = false;
  bool _dragging = false;
  final _time = ValueNotifier<double>(0);
  Ticker? _tick;
  String _openAdj = '';

  // offline render
  bool _running = false;
  String? _cardTmp;
  RenderDone? _done;
  StreamSubscription<RenderEvent>? _sub;

  // shared progress
  int _pct = 0;
  String _stage = '';
  String _detail = '';
  String? _error;
  String? _savedNote;
  bool _showProgress = false;

  // online (the person's Colab server)
  String? _serverUrl;
  String _pin = '';
  DhammaHealth? _health;
  bool _checking = false;
  DriveEntry? _driveSel;
  String? _srvAudioPath;
  List<({String name, double mb, int created})> _exports = const [];
  double? _diskGb;
  bool _keptBusy = false;
  String? _srvAudioFor;
  String? _srvBgmPath;
  String? _srvBgmFor;
  String? _srtPath;
  int _srtCount = 0;
  String _lang = 'my';
  String _wModel = 'small';
  String _whisperNote = 'အသံဖိုင်မှ စာတန်းထိုး (.srt) ကို အလိုအလျောက် ထုတ်ပြီး ဗီဒီယိုထဲ တွဲပေးပါမည်။';
  String _mode = 'static';
  bool _fNormalize = false;
  bool _fDenoise = false;
  bool _fTrim = false;
  bool _fFade = false;
  bool _fBell = false;
  bool _bundle = true;
  bool _saveDrive = true;
  bool _tgOn = false;
  bool _tgMedia = true;
  String _tgNote = 'BotFather မှ Token နှင့် @userinfobot မှ Chat ID ထည့်ထားရုံဖြင့် Export ပြီးတိုင်း ဖုန်းထဲ ရောက်ပါမည်။';
  bool _onRunning = false;
  bool _onCancel = false;
  DhammaApi? _api;
  String _uploadNote = '';
  List<({String name, String path})> _sayadaws = const [];
  bool _sayLoading = false;
  final _sayBytes = <String, Future<Uint8List?>>{};

  // background pictures that live on the server (cached on the phone)
  String _bgDir = '';
  final _bgCached = <String>{};
  bool _prefetching = false;

  bool get _busy => _running || _onRunning;
  bool get _online => _health != null;
  DhammaShape get _shape => switch (_st.aspect) {
        V14Aspect.wide => DhammaShape.wide,
        V14Aspect.tall => DhammaShape.tall,
        V14Aspect.square => DhammaShape.square,
      };

  @override
  void initState() {
    super.initState();
    _sub = RenderChannel.events.listen(_onEvent);
    _endSub = AudioChannel.playbackEnded.listen((_) => _stopClock());
    _tick = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    _init();
  }

  Future<void> _init() async {
    try {
      final base = await getApplicationSupportDirectory();
      _bgDir = '${base.path}/dhamma_bg';
      _refreshBgCache();
    } catch (_) {}
    await _loadDraft();
    await _loadServer();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _endSub?.cancel();
    _tick?.dispose();
    _posTimer?.cancel();
    _saveDraft();
    if (_playing) AudioChannel.stop().catchError((_) {});
    if (_busy) DhammaChannel.keepScreenOn(false);
    _onCancel = true;
    _api?.close();
    for (final c in [_title, _speaker, _footer, _ticker, _clipStart, _clipEnd, _tgToken, _tgChat]) {
      c.dispose();
    }
    for (final c in [_bgC, _themeC, _tplC, _sayC]) {
      c.dispose();
    }
    _time.dispose();
    super.dispose();
  }

  // ---- draft ----

  void _syncControllers() {
    _title.text = _st.title.val;
    _speaker.text = _st.speaker.val;
    _footer.text = _st.footer.val;
  }

  Future<void> _loadDraft() async {
    _syncControllers();
    try {
      final raw = await _docs.getDoc(_pid, _kind);
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) {
          _st.load(m['st']);
          _ticker.text = (m['ticker'] as String?) ?? '';
          _tgToken.text = (m['tgToken'] as String?) ?? '';
          _tgChat.text = (m['tgChat'] as String?) ?? '';
          _tgOn = m['tgOn'] == true;
          _tgMedia = m['tgMedia'] != false;
          _saveDrive = m['saveDrive'] != false;
          _bundle = m['bundle'] != false;
          _mode = (m['mode'] as String?) ?? 'static';
          _fNormalize = m['fNorm'] == true;
          _fDenoise = m['fDen'] == true;
          _fTrim = m['fTrim'] == true;
          _fFade = m['fFade'] == true;
          _fBell = m['fBell'] == true;
          _bgmVol = ((m['bgmVol'] as num?) ?? 12).toDouble().clamp(3, 35).toDouble();
          final clips = m['clips'];
          if (clips is List) {
            for (final c in clips) {
              if (c is List && c.length == 2) _clips.add((c[0].toString(), c[1].toString()));
            }
          }
          final src = m['audio'] as String?;
          if (src != null && src.isNotEmpty) {
            _audio = AudioFile(source: src, durationMs: (m['audioMs'] as num?)?.toInt() ?? 0, sizeBytes: 0, name: (m['audioName'] as String?) ?? '');
          }
        }
      }
    } catch (_) {
      // A damaged draft is ignored: the defaults stay.
    }
    _syncControllers();
    await _loadPics();
    _syncTicker();
  }

  Future<void> _saveDraft() async {
    try {
      await _docs.setDoc(
        _pid,
        _kind,
        jsonEncode({
          'st': _st.toJson(),
          'ticker': _ticker.text,
          'tgToken': _tgToken.text,
          'tgChat': _tgChat.text,
          'tgOn': _tgOn,
          'tgMedia': _tgMedia,
          'saveDrive': _saveDrive,
          'bundle': _bundle,
          'mode': _mode,
          'fNorm': _fNormalize,
          'fDen': _fDenoise,
          'fTrim': _fTrim,
          'fFade': _fFade,
          'fBell': _fBell,
          'bgmVol': _bgmVol,
          'clips': [for (final c in _clips) [c.$1, c.$2]],
          'audio': _audio?.source,
          'audioMs': _audio?.durationMs,
          'audioName': _audio?.name,
        }),
      );
    } catch (_) {}
  }

  // ---- pictures ----

  Future<ui.Image?> _img(String? path) async => path == null || !File(path).existsSync() ? null : loadDhammaPhoto(path);

  void _refreshBgCache() {
    _bgCached.clear();
    try {
      final d = Directory(_bgDir);
      if (!d.existsSync()) return;
      for (final b in v14Backgrounds) {
        if (File('$_bgDir/bg_${b.key}.jpg').existsSync()) _bgCached.add(b.key);
      }
    } catch (_) {}
  }

  /// A background picture. They live on the Colab server, so they are copied to the phone the first time it is Online.
  Future<File?> _presetFile(String key, {bool fetch = true}) async {
    if (_bgDir.isEmpty) return null;
    final f = File('$_bgDir/bg_$key.jpg');
    if (f.existsSync()) return f;
    final api = _online ? _makeApi() : null;
    if (!fetch || api == null) return null;
    final bytes = await api.fetchAsset('bg_$key.jpg');
    if (bytes == null || bytes.isEmpty) return null;
    try {
      await Directory(_bgDir).create(recursive: true);
      await f.writeAsBytes(bytes, flush: true);
      _bgCached.add(key);
      return f;
    } catch (_) {
      return null;
    }
  }

  Future<ui.Image?> _presetImage(String key) async {
    final f = await _presetFile(key);
    return f == null ? null : loadDhammaPhoto(f.path);
  }

  Future<ui.Image?> _bgImage() async => await _img(_st.bgImagePath) ?? await _presetImage(_st.bgPreset);

  Future<void> _loadPics() async {
    _pics.bg = await _bgImage();
    _pics.blend = _st.blendBuddha ? await _presetImage('buddha') : await _img(_st.blendPath);
    _pics.monk = await _img(_st.monkPath);
    _pics.logo = await _img(_st.logoPath);
    if (mounted) setState(() {});
  }

  Future<void> _prefetchBackgrounds() async {
    if (_prefetching || !_online) return;
    _prefetching = true;
    try {
      for (final b in v14Backgrounds) {
        if (!mounted || !_online) break;
        if (_bgCached.contains(b.key)) continue;
        await _presetFile(b.key);
        if (mounted) setState(() {});
      }
      if (mounted && _pics.bg == null) {
        _pics.bg = await _bgImage();
        if (mounted) setState(() {});
      }
    } finally {
      _prefetching = false;
    }
  }

  Future<String?> _pickPic() async {
    try {
      return await AudioChannel.pickImage();
    } on PlatformException catch (e) {
      _toast('ပုံ ဖတ်မရပါ: ${e.message}', 'err');
      return null;
    }
  }

  /// The parts that are not in this screen yet (Video Cover, Multi-Image Slideshow, custom font, Intro / Outro) are in the full
  /// Dhamma Studio Hub page of the person's own server: open it here (it uses the same saved server address).
  void _openWebHub() {
    if (_serverUrl == null) {
      _toast('ဒီအပိုင်းက Colab server ချိတ်ထားမှ ရတယ် — အပေါ်က server badge ကို နှိပ်ပြီး address ထည့်ပါ', 'warn');
      return;
    }
    _toast('ဒီအပိုင်းကို Web Hub မှာ ဖွင့်မယ် (ဒီ screen ရဲ့ ရွေးထားတာတွေ မပါဘူး)');
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DhammaHubScreen()));
  }

  void _toast(String m, [String type = 'info']) {
    if (mounted) v14Toast(context, m, type: type);
  }

  // ---- the clock of the preview (effects and the waveform move) ----

  bool get _animates => (_st.effectsOn && _st.effectType != 'rays') || (_st.stickersOn && _st.waveform) || _st.coverZoom;

  void _syncTicker() {
    final t = _tick;
    if (t == null) return;
    if (_animates && !t.isActive) {
      t.start();
    } else if (!_animates && t.isActive) {
      t.stop();
    }
  }

  void _change(void Function() f) {
    setState(f);
    _syncTicker();
  }

  // ---- server (Online mode) ----

  Future<void> _loadServer() async {
    try {
      final u = await _docs.getDoc(_pid, 'dhamma_url');
      final pin = await _docs.getDoc(_pid, 'dhamma_pin');
      _pin = (pin ?? '').trim();
      final n = u == null ? null : normalizeServerUrl(u);
      if (n == null) return;
      _serverUrl = n;
      await _check();
    } catch (_) {}
  }

  DhammaApi? _makeApi() {
    final u = _serverUrl;
    if (u == null) return null;
    final a = _api;
    if (a != null && a.base == u && a.pin == _pin) return a;
    a?.close();
    return _api = DhammaApi(u, pin: _pin);
  }

  /// Asks the server if it is there. Never an error: no answer simply means Offline.
  Future<void> _check() async {
    final api = _makeApi();
    if (api == null) {
      if (mounted) setState(() => _health = null);
      return;
    }
    if (mounted) setState(() => _checking = true);
    final h = await api.health();
    if (!mounted) return;
    setState(() {
      _health = h;
      _checking = false;
    });
    if (h != null) {
      unawaited(_afterOnline());
    }
  }

  /// The finished videos kept on the server and its free disk (shown in "Export ထုတ်ပြီးသား").
  Future<void> _loadExports() async {
    final api = _api;
    if (api == null || !_online) return;
    try {
      final r = await api.exports();
      if (mounted) {
        setState(() {
          _exports = r.items;
          _diskGb = r.diskFreeGb;
        });
      }
    } catch (_) {
      // The list is a convenience; a failure leaves the old one.
    }
  }

  /// Empties the server's upload folders. The sermon has to be uploaded again afterwards.
  Future<void> _cleanup() async {
    final api = _api;
    if (api == null || !_online || _keptBusy) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: V14c.surface,
        title: Text('🧹 Colab ပေါ်က upload ဖိုင်တွေ ရှင်းမလား', style: v14Text(15, w: FontWeight.w700)),
        content: Text('တင်ထားတဲ့ တရားတော်ဖိုင်တွေ ပျက်သွားမယ် (နောက်ထုတ်ရင် ပြန်တင်ရမယ်)။ ထုတ်ပြီးသား video တွေ မထိပါ။', style: v14Muted(12.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('မလုပ်တော့ဘူး')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('ရှင်းမယ်')),
        ],
      ),
    );
    if (yes != true) return;
    setState(() => _keptBusy = true);
    try {
      final r = await api.cleanup();
      _srvAudioPath = null;
      _srvAudioFor = null;
      if (mounted) setState(() => _diskGb = r.diskFreeGb);
      _toast('ရှင်းပြီး ${r.freedMb.toStringAsFixed(1)} MB', 'ok');
    } on DhammaApiException catch (e) {
      _toast(e.message, 'err');
    } finally {
      if (mounted) setState(() => _keptBusy = false);
    }
  }

  /// Saves a finished video kept on the server to this phone (Gallery, or the share sheet when Gallery refuses).
  Future<void> _downloadKept(String name) async {
    final api = _api;
    if (api == null || _keptBusy) return;
    setState(() => _keptBusy = true);
    _toast('ဖုန်းထဲ ဒေါင်းနေတယ်…');
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
      await api.downloadFile(name, file);
      final isMp4 = name.toLowerCase().endsWith('.mp4');
      final base = file.path.split('/').last.replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '');
      if (isMp4) {
        try {
          await RenderChannel.saveToGallery(file.path, base);
        } on PlatformException catch (e) {
          if (e.code != 'use_export') rethrow;
          await AudioChannel.export(file.path, '$base.mp4', 'video/mp4');
        }
      } else {
        await AudioChannel.export(file.path, name, 'application/zip');
      }
      _toast('သိမ်းပြီး ($name)', 'ok');
    } on DhammaApiException catch (e) {
      _toast(e.message, 'err');
    } on PlatformException catch (e) {
      _toast('သိမ်းမရပါ: ${e.message}', 'err');
    } finally {
      if (mounted) setState(() => _keptBusy = false);
    }
  }

  Future<void> _deleteKept(String name) async {
    final api = _api;
    if (api == null || _keptBusy) return;
    setState(() => _keptBusy = true);
    try {
      final gb = await api.deleteExport(name);
      if (mounted) {
        setState(() {
          _exports = [for (final e in _exports) if (e.name != name) e];
          _diskGb = gb;
        });
      }
    } on DhammaApiException catch (e) {
      _toast(e.message, 'err');
    } finally {
      if (mounted) setState(() => _keptBusy = false);
    }
  }

  /// Keeps the chosen preacher photo in the server's Drive library under the speaker's name.
  Future<void> _saveMonkToLibrary() async {
    final api = _api;
    final path = _st.monkPath;
    if (api == null || !_online) {
      _toast('Online ဖြစ်မှ (Colab ချိတ်ပြီးမှ) သိမ်းလို့ရမယ်', 'err');
      return;
    }
    if (path == null || !File(path).existsSync()) {
      _toast('ဆရာတော်ပုံကို အရင်ရွေးပါ', 'err');
      return;
    }
    final name = _st.speaker.val.trim().isEmpty ? 'Sayadaw' : _st.speaker.val.trim();
    try {
      await api.saveSayadaw(name, File(path));
      _toast('Drive Library ထဲ သိမ်းပြီး ($name)', 'ok');
      final list = await api.sayadaws();
      if (mounted) setState(() => _sayadaws = list);
    } on DhammaApiException catch (e) {
      _toast(e.message, 'err');
    }
  }

  Future<void> _afterOnline() async {
    unawaited(_loadExports());
    await _prefetchBackgrounds();
    if (_st.blendOn && _st.blendBuddha && _pics.blend == null) {
      _pics.blend = await _presetImage('buddha');
      if (mounted) setState(() {});
    }
    await _loadSayadaws();
  }

  Future<void> _loadSayadaws() async {
    final api = _makeApi();
    if (api == null || !_online || _sayLoading) return;
    setState(() => _sayLoading = true);
    try {
      final items = await api.sayadaws();
      if (mounted) setState(() => _sayadaws = items);
    } on DhammaApiException {
      // The library is only a help; the rest works without it.
    } finally {
      if (mounted) setState(() => _sayLoading = false);
    }
  }

  Future<void> _serverSheet() async {
    final url = TextEditingController(text: _serverUrl ?? '');
    final pin = TextEditingController(text: _pin);
    String? msg;
    var testing = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: V14c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18)), side: BorderSide(color: V14c.gold)),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Colab server (Online mode)', style: v14Text(15, w: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Notebook ရဲ့ Dhamma လိပ်စာ (…trycloudflare.com) ကို paste လုပ်ပါ။ Colab ပြန်စတိုင်း လိပ်စာ ပြောင်းတယ်။ မထည့်ရင်လည်း Offline က အလုပ်လုပ်တယ်။', style: v14Muted(12)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: V14Input(controller: url, hint: 'https://….trycloudflare.com', compact: true)),
              const SizedBox(width: 6),
              V14Btn(
                small: true,
                onTap: () async {
                  final d = await Clipboard.getData(Clipboard.kTextPlain);
                  final t = d?.text?.trim() ?? '';
                  if (t.isNotEmpty) setM(() => url.text = normalizeServerUrl(t) ?? t);
                },
                child: const Text('📋 Paste'),
              ),
            ]),
            const SizedBox(height: 8),
            V14Input(controller: pin, hint: 'Access PIN (ရှိရင်)', obscure: true, compact: true),
            if (msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg!, style: TextStyle(color: msg!.startsWith('✅') ? V14c.green : const Color(0xFFFCA5A5), fontSize: 12.5))),
            const SizedBox(height: 10),
            V14Btn(
              kind: V14Kind.gold,
              fill: true,
              onTap: testing
                  ? null
                  : () async {
                      final n = normalizeServerUrl(url.text);
                      if (n == null) {
                        setM(() => msg = 'https လိပ်စာ မမှန်ပါ (https://….trycloudflare.com)');
                        return;
                      }
                      setM(() {
                        testing = true;
                        msg = null;
                      });
                      final api = DhammaApi(n, pin: pin.text.trim());
                      String? result;
                      try {
                        final h = await api.health();
                        if (h == null) {
                          result = 'Server ကို မရောက်ပါ — Colab ပြေးနေလား၊ လိပ်စာ အသစ်လား စစ်ပါ';
                        } else if (await api.pinRequired() && !await api.verifyPin()) {
                          result = 'PIN မမှန်ပါ';
                        } else {
                          result = '✅ ချိတ်မိပြီ (${h.label})';
                          _serverUrl = n;
                          _pin = pin.text.trim();
                          await _docs.setDoc(_pid, 'dhamma_url', n);
                          await _docs.setDoc(_pid, 'dhamma_pin', _pin);
                        }
                      } on DhammaApiException catch (e) {
                        result = e.message;
                      } finally {
                        api.close();
                      }
                      setM(() {
                        testing = false;
                        msg = result;
                      });
                      if (result.startsWith('✅')) await _check();
                    },
              child: Text(testing ? 'စမ်းနေတယ်…' : '🔓 စမ်းပြီး သိမ်းမယ်'),
            ),
          ]),
        ),
      ),
    );
    url.dispose();
    pin.dispose();
  }

  /// Puts a file of the phone on the server (once) and returns its path there.
  Future<String> _serverAudio(DhammaApi api) async {
    final d = _driveSel;
    if (d != null) return d.path;
    final a = _audio;
    if (a == null) throw DhammaApiException('အသံဖိုင် မရွေးရသေးပါ');
    if (_srvAudioPath != null && _srvAudioFor == a.source) return _srvAudioPath!;
    _setStage('Colab ကို တင်နေတယ်…', '5MB အပိုင်းလိုက် တင်နေတယ်');
    final name = a.name.isEmpty ? 'sermon.mp3' : a.name;
    final path = await api.uploadUri(a.source, a.sizeBytes, name, onProgress: (p) {
      if (mounted) setState(() => _pct = p ~/ 2);
    }, cancelled: () => _onCancel);
    _srvAudioPath = path;
    _srvAudioFor = a.source;
    return path;
  }

  Future<String?> _serverBgm(DhammaApi api) async {
    final b = _bgm;
    if (b == null) return null;
    if (_srvBgmPath != null && _srvBgmFor == b.source) return _srvBgmPath;
    _setStage('BGM တင်နေတယ်…', '');
    final path = await api.uploadUri(b.source, b.sizeBytes, b.name.isEmpty ? 'bgm.mp3' : b.name, cancelled: () => _onCancel);
    _srvBgmPath = path;
    _srvBgmFor = b.source;
    return path;
  }

  void _setStage(String stage, String detail) {
    if (mounted) {
      setState(() {
        _stage = stage;
        _detail = detail;
      });
    }
  }

  Future<void> _pickDrive() async {
    final api = _makeApi();
    if (api == null || !_online) {
      _toast('Google Drive က Colab ချိတ်ထားမှ သုံးလို့ရမယ် (အပေါ်ညာက badge ကို နှိပ်ပါ)', 'err');
      return;
    }
    if (!_health!.driveMounted) {
      _toast('Colab မှာ Drive မချိတ်ရသေးပါ', 'err');
      return;
    }
    var path = '/content/drive/MyDrive';
    List<DriveEntry> items = const [];
    String? err;
    var loading = true;
    var started = false;
    final picked = await showV14Modal<DriveEntry>(
      context,
      title: '📁 Google Drive ဖိုင်ရွေးရန်',
      body: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          Future<void> load(String p) async {
            if (!ctx.mounted) return;
            setD(() {
              loading = true;
              err = null;
            });
            try {
              final r = await api.driveBrowse(p);
              if (!ctx.mounted) return;
              setD(() {
                path = r.path;
                items = r.items;
                loading = false;
              });
            } on DhammaApiException catch (e) {
              if (!ctx.mounted) return;
              setD(() {
                err = e.message;
                loading = false;
              });
            }
          }

          if (!started) {
            started = true;
            Future<void>.microtask(() => load(path));
          }
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFF120D08),
              child: Row(children: [
                Expanded(child: Text(path, maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Muted(11.5))),
                const SizedBox(width: 8),
                V14Btn(small: true, onTap: () => load(driveParent(path)), child: const Text('⬆ အပေါ်သို့')),
              ]),
            ),
            if (err != null) Padding(padding: const EdgeInsets.all(10), child: Text(err!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13))),
            Flexible(
              child: loading
                  ? const Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator(color: V14c.goldHi))
                  : items.isEmpty
                      ? Padding(padding: const EdgeInsets.all(20), child: Text('ဘာမှ မရှိပါ (audio ဖိုင်၊ folder)', style: v14Muted()))
                      : ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          children: [
                            for (final e in items)
                              GestureDetector(
                                onTap: () => e.isDir ? load(e.path) : Navigator.of(ctx).pop(e),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 7),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(color: V14c.surface2, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(10)),
                                  child: Row(children: [
                                    Text(e.isDir ? '📁' : '🎵'),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: v14Text(13))),
                                    if (e.sizeText.isNotEmpty) Text(e.sizeText, style: v14Muted(11)),
                                  ]),
                                ),
                              ),
                          ],
                        ),
            ),
          ]);
        },
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _driveSel = picked;
      _srtPath = null;
      _done = null;
      _error = null;
    });
  }

  Future<void> _whisper() async {
    final api = _makeApi();
    if (api == null || !_online) {
      _toast('Auto-SRT က Colab ချိတ်ထားမှ သုံးလို့ရမယ်', 'err');
      return;
    }
    if (_busy) return;
    if (_driveSel == null && _audio == null) {
      _toast('အသံဖိုင် အရင်ရွေးပါ (အဆင့် 1)', 'err');
      return;
    }
    setState(() {
      _onRunning = true;
      _onCancel = false;
      _pct = 0;
      _stage = 'Auto-SRT: စတင်နေတယ်…';
      _detail = '';
      _showProgress = true;
      _error = null;
      _savedNote = null;
    });
    await DhammaChannel.keepScreenOn(true);
    try {
      final path = await _serverAudio(api);
      final id = await api.startWhisper(buildWhisperBody(path, language: _lang, model: _wModel));
      while (mounted && !_onCancel) {
        await Future<void>.delayed(const Duration(seconds: 2));
        final j = await api.whisperStatus(id);
        if (mounted) {
          setState(() {
            _pct = j.percent;
            _stage = j.stage;
            _whisperNote = '${j.stage} ${j.percent}%';
          });
        }
        if (j.finished) {
          if (!j.ok) throw DhammaApiException(j.error ?? 'Whisper မအောင်ပါ');
          if (mounted) {
            setState(() {
              _srtPath = j.srtPath;
              _srtCount = j.count;
              _whisperNote = '✅ စာတန်း ${j.count} ကြောင်း ရပြီ — ဗီဒီယိုထဲ တွဲပေးမယ်';
            });
          }
          break;
        }
      }
    } on DhammaApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _whisperNote = e.message;
        });
      }
    } finally {
      await DhammaChannel.keepScreenOn(false);
      if (mounted) setState(() => _onRunning = false);
    }
  }

  // ---- export ----

  DhammaAudioOptions get _audioOpts => DhammaAudioOptions(normalize: _fNormalize, denoise: _fDenoise, trimSilence: _fTrim, fade: _fFade, bell: _fBell);

  /// One export on Colab. Returns true when the video came back and was saved. [preview] makes an 8 second try.
  Future<bool> _runOnline({String? clipStart, String? clipEnd, bool preview = false, bool keepBusy = false}) async {
    final api = _makeApi();
    if (api == null || !_online) {
      _toast('Colab မချိတ်ရသေးပါ — အပေါ်ညာက badge ကို နှိပ်ပါ', 'err');
      return false;
    }
    if (_driveSel == null && _audio == null) {
      _toast('အသံဖိုင် အရင်ရွေးပါ (အဆင့် 1)', 'err');
      return false;
    }
    if (!keepBusy) {
      if (_busy) return false;
      setState(() {
        _onRunning = true;
        _onCancel = false;
      });
    }
    setState(() {
      _pct = 0;
      _stage = 'စတင်နေတယ်…';
      _detail = 'FFmpeg Server ချိတ်ဆက်နေသည်...';
      _showProgress = true;
      _error = null;
      _done = null;
      _savedNote = null;
    });
    await _saveDraft();
    await DhammaChannel.keepScreenOn(true);
    var ok = false;
    try {
      final path = await _serverAudio(api);
      final bgm = await _serverBgm(api);
      if (_onCancel) throw DhammaApiException('ရပ်လိုက်ပါပြီ');
      final tier = _st.aspect.tiers[_st.resTier];
      _setStage('ပုံ ဆွဲနေတယ်…', '');
      final png = await renderV14Png(_st, _pics, tier.$1, tier.$2);
      final body = buildDhammaExportBody(
        serverAudioPath: path,
        pngBase64: base64Encode(png),
        shape: _shape,
        hd: false,
        size: (tier.$1, tier.$2),
        title: _st.title.val,
        speaker: _st.speaker.val,
        audio: _audioOpts,
        srtPath: _srtPath,
        saveToDrive: _saveDrive,
        previewSeconds: preview ? 8 : null,
        clipStart: clipStart,
        clipEnd: clipEnd,
        ticker: _ticker.text,
        bgmPath: bgm,
        bgmVolume: _bgmVol / 100,
        telegramToken: _tgOn ? _tgToken.text : null,
        telegramChatId: _tgOn ? _tgChat.text : null,
        telegramMedia: _tgMedia,
      );
      final id = await api.startExport(body);
      DhammaJob? last;
      while (mounted) {
        if (_onCancel) {
          await api.cancelExport(id).catchError((_) {});
          throw DhammaApiException('ရပ်လိုက်ပါပြီ');
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        final j = await api.exportStatus(id);
        last = j;
        if (mounted) {
          setState(() {
            _pct = j.percent;
            _stage = j.stage;
            _detail = j.detail;
          });
        }
        if (j.finished) break;
      }
      if (last == null || !last.ok) throw DhammaApiException(last?.error ?? last?.stage ?? 'Colab မှာ ထုတ်မရပါ');
      final name = last.filename ?? '${dhammaFileName(_st.title.val, DateTime.now())}.mp4';
      _setStage('ဖုန်းထဲ ဒေါင်းနေတယ်…', name);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
      await api.download(id, file, onProgress: (p) {
        if (mounted) setState(() => _pct = p);
      });
      final base = file.path.split('/').last.replaceAll(RegExp(r'\.mp4$'), '');
      try {
        await RenderChannel.saveToGallery(file.path, base);
        if (mounted) setState(() => _savedNote = 'Colab မှာ ထုတ်ပြီး Gallery ထဲ သိမ်းပြီး ($name)');
      } on PlatformException catch (e) {
        if (e.code == 'use_export') {
          await AudioChannel.export(file.path, '$base.mp4', 'video/mp4');
          if (mounted) setState(() => _savedNote = 'သိမ်းပြီး ($name)');
        } else {
          rethrow;
        }
      }
      if (mounted) {
        setState(() {
          _pct = 100;
          _stage = '✅ ပြီးပါပြီ';
        });
      }
      ok = true;
      unawaited(_loadExports());
    } on DhammaApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = 'သိမ်းမရပါ: ${e.message}');
    } finally {
      await DhammaChannel.keepScreenOn(false);
      if (!keepBusy && mounted) setState(() => _onRunning = false);
    }
    return ok;
  }

  /// Every clip in the queue, one after the other on Colab.
  Future<void> _runClips() async {
    if (_clips.isEmpty || _busy) return;
    if (!_online) {
      _toast('Shorts ဖြတ်ထုတ်တာ Colab ချိတ်ထားမှ ရမယ် (အသံကို ဖြတ်ဖို့ FFmpeg server လိုတယ်)', 'err');
      return;
    }
    setState(() {
      _onRunning = true;
      _onCancel = false;
    });
    var done = 0;
    try {
      for (final c in List.of(_clips)) {
        if (_onCancel) break;
        final ok = await _runOnline(clipStart: c.$1, clipEnd: c.$2, keepBusy: true);
        if (!ok) break;
        done++;
      }
    } finally {
      if (mounted) setState(() => _onRunning = false);
    }
    _toast('Shorts $done / ${_clips.length} ပုဒ် ပြီးပြီ', done == _clips.length ? 'ok' : 'err');
  }

  /// The video made on the phone itself: no Colab, no internet.
  Future<void> _exportLocal() async {
    final a = _audio;
    if (a == null) {
      _toast('အသံဖိုင် အရင်ရွေးပါ (အဆင့် 1)', 'err');
      return;
    }
    if (_busy) return;
    if (a.durationMs < 1000) {
      _toast('အသံ ၁ စက္ကန့်ထက် တိုနေတယ် — ဖိုင်ကို ပြန်ရွေးပါ', 'err');
      return;
    }
    if (_playing) await _stopPlay();
    setState(() {
      _running = true;
      _pct = 0;
      _stage = 'ဖုန်းပေါ်မှာ ထုတ်နေတယ်…';
      _detail = 'app ကို မပိတ်ပါနဲ့';
      _showProgress = true;
      _error = null;
      _done = null;
      _savedNote = null;
    });
    await _saveDraft();
    try {
      final shape = _shape;
      final png = await renderV14Png(_st, _pics, shape.width, shape.height);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/dhamma_card_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(png, flush: true);
      _cardTmp = f.path;
      final name = dhammaFileName(_st.title.val, DateTime.now());
      final job = buildDhammaJob(name: name, imagePath: f.path, audioUri: a.source, audioMs: a.durationMs, shape: shape);
      await DhammaChannel.keepScreenOn(true);
      await RenderChannel.start(job);
    } on PlatformException catch (e) {
      _finishRun();
      setState(() => _error = e.code == 'low_storage' ? 'နေရာ မလောက်ပါ — ${e.message}' : e.code == 'busy' ? 'တခြား render တစ်ခု လုပ်နေတုန်းပါ' : 'စမထုတ်နိုင်ပါ: ${e.message}');
    } catch (e) {
      _finishRun();
      setState(() => _error = 'စမထုတ်နိုင်ပါ: $e');
    }
  }

  void _onEvent(RenderEvent e) {
    if (!_running || !mounted) return;
    switch (e) {
      case RenderProgress(:final percent):
        setState(() => _pct = percent);
      case RenderDone():
        _finishRun();
        setState(() {
          _done = e;
          _pct = 100;
          _stage = '✅ ပြီးပါပြီ';
        });
      case RenderFailed(:final message):
        _finishRun();
        setState(() => _error = 'ထုတ်မရပါ: $message');
      case RenderCanceled():
        _finishRun();
        setState(() => _error = 'ရပ်လိုက်ပါပြီ');
    }
  }

  void _finishRun() {
    _running = false;
    DhammaChannel.keepScreenOn(false);
    final tmp = _cardTmp;
    _cardTmp = null;
    if (tmp != null) File(tmp).delete().catchError((_) => File(tmp));
  }

  Future<void> _cancel() async {
    if (_onRunning) {
      setState(() => _onCancel = true);
      return;
    }
    try {
      await RenderChannel.cancel();
    } catch (_) {}
  }

  Future<void> _thumb() async {
    try {
      final tier = _st.aspect.tiers[_st.resTier];
      final png = await renderV14Png(_st, _pics, tier.$1, tier.$2);
      final name = 'Dhamma_Thumb_${tier.$1}x${tier.$2}.png';
      await DhammaChannel.saveBytes(Uint8List.fromList(png), name, 'image/png');
      _toast('Downloads ထဲ သိမ်းပြီး: $name', 'ok');
    } on PlatformException catch (e) {
      _toast(e.code == 'use_export' ? 'Android 9 နဲ့ အောက်မှာ PNG သိမ်းတာ မရသေးပါ' : 'သိမ်းမရပါ: ${e.message}', 'err');
    } catch (e) {
      _toast('သိမ်းမရပါ: $e', 'err');
    }
  }

  Future<void> _saveVideo() async {
    final d = _done;
    if (d == null) return;
    final base = d.path.split('/').last.replaceAll(RegExp(r'\.mp4$'), '');
    try {
      await RenderChannel.saveToGallery(d.path, base);
      setState(() => _savedNote = 'Gallery (Movies) ထဲ သိမ်းပြီး');
    } on PlatformException catch (e) {
      if (e.code == 'use_export') {
        final ok = await AudioChannel.export(d.path, '$base.mp4', 'video/mp4');
        if (ok == true) setState(() => _savedNote = 'သိမ်းပြီး');
      } else {
        setState(() => _error = 'သိမ်းမရပါ: ${e.message}');
      }
    }
  }

  // ---- audio ----

  Future<void> _pickAudio() async {
    if (_busy) return;
    try {
      final a = await AudioChannel.pickAudio();
      if (a == null) return;
      if (_playing) await _stopPlay();
      setState(() {
        _audio = a;
        _driveSel = null;
        _done = null;
        _error = null;
        _uploadNote = '';
        if (_st.title.val.trim().isEmpty || _st.title.val == 'သတိပဋ္ဌာန် တရားတော်') {
          _st.title.val = dhammaTitleFromFile(a.name);
          _title.text = _st.title.val;
        }
      });
    } on PlatformException catch (e) {
      _toast('အသံဖိုင် ဖတ်မရပါ: ${e.message}', 'err');
    }
  }

  Future<void> _pickBgm() async {
    try {
      final a = await AudioChannel.pickAudio();
      if (a != null) setState(() => _bgm = a);
    } on PlatformException catch (e) {
      _toast('BGM ဖတ်မရပါ: ${e.message}', 'err');
    }
  }

  void _stopClock() {
    _posTimer?.cancel();
    _watch
      ..stop()
      ..reset();
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _stopPlay() async {
    try {
      await AudioChannel.stop();
    } catch (_) {}
    _stopClock();
  }

  Future<void> _togglePlay() async {
    final a = _audio;
    if (a == null) {
      _toast('အသံဖိုင် အရင်ရွေးပါ (အဆင့် 1)', 'err');
      return;
    }
    try {
      if (_playing) {
        await _stopPlay();
      } else {
        await AudioChannel.play(a.source);
        _watch
          ..reset()
          ..start();
        _posTimer?.cancel();
        _posTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
          if (mounted) setState(() {});
        });
        setState(() => _playing = true);
      }
    } on PlatformException catch (e) {
      _toast('ဖွင့်မရပါ: ${e.message}', 'err');
    }
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _busy) _toast('လုပ်နေတုန်း — အရင် "ရပ်တန့်မယ်" ကို နှိပ်ပါ');
      },
      child: Scaffold(
        backgroundColor: V14c.bg,
        body: Container(
          decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment.topCenter, radius: 1.3, colors: [V14c.bgTop, V14c.bg], stops: [0.0, 0.55])),
          child: SafeArea(
            child: LayoutBuilder(builder: (context, cons) {
              final shellW = math.min(cons.maxWidth, 560.0);
              final inner = shellW - 24 - 28;
              final maxStageH = math.max(150.0, cons.maxHeight * 0.34);
              final ratio = _st.aspect.ratio;
              final stageH = math.min(inner / ratio, maxStageH);
              final head = inner >= 470 ? 34.0 : 68.0;
              final extent = 130 + head + stageH;
              return CustomScrollView(
                physics: _dragging ? const NeverScrollableScrollPhysics() : const ClampingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _shell(Column(children: [_brandBar(), _stepNav()]))),
                  SliverPersistentHeader(pinned: true, delegate: _Pinned(extent, _shell(_previewCard(stageH * ratio, stageH, inner)))),
                  SliverToBoxAdapter(child: _shell(Column(children: [_panel(), const SizedBox(height: 48)]))),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _shell(Widget c) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: c)));

  Widget _brandBar() {
    final on = _online;
    final fg = on ? V14c.green : V14c.goldHi;
    final dot = on ? const Color(0xFF22C55E) : V14c.goldHi;
    final label = _checking ? 'စစ်နေတယ်…' : (on ? 'Online (${_health!.label})' : 'Offline (Local Mode)');
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 12, 2, 12),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text('Dhamma Studio Hub', style: v14Serif(23))),
        const SizedBox(width: 8),
        GestureDetector(
          key: const ValueKey('dhamma-badge'),
          onTap: _busy ? null : _serverSheet,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: on ? const Color.fromRGBO(34, 197, 94, 0.12) : const Color.fromRGBO(240, 179, 80, 0.12),
              border: Border.all(color: on ? const Color.fromRGBO(34, 197, 94, 0.36) : const Color.fromRGBO(240, 179, 80, 0.36)),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle, boxShadow: [BoxShadow(color: dot, blurRadius: 8)])),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _stepNav() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: V14c.surface, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.35), blurRadius: 20, offset: Offset(0, 6))]),
        child: Row(children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: V14Btn(small: true, onTap: _step > 1 ? () => setState(() => _step--) : null, child: const Text('← Back · နောက်သို့')))),
          const SizedBox(width: 8),
          Text(_stepLabels[_step]!, style: v14Text(12.5, w: FontWeight.w600, c: V14c.text2)),
          const SizedBox(width: 8),
          Expanded(child: Align(alignment: Alignment.centerRight, child: V14Btn(small: true, kind: V14Kind.gold, onTap: _step < 4 ? () => setState(() => _step++) : null, child: const Text('Next · ရှေ့သို့ →')))),
        ]),
      );

  // ---- preview (sticky) ----

  Widget _previewCard(double w, double h, double inner) {
    final a = _st.aspect;
    String two(int n) => n < 10 ? '0$n' : '$n';
    String clock(int ms) {
      final s = ms ~/ 1000;
      return s >= 3600 ? '${s ~/ 3600}:${two((s % 3600) ~/ 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
    }

    final dur = _audio?.durationMs ?? 0;
    final cur = math.min(_watch.elapsedMilliseconds, dur);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
        child: Container(
          margin: const EdgeInsets.only(top: 8, bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color.fromRGBO(22, 16, 10, 0.93),
            border: Border.all(color: V14c.border),
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.34), blurRadius: 24, offset: Offset(0, 8))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const V14CardTitle('👀 Live Preview'),
                Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  for (final r in V14Aspect.values)
                    V14Btn(
                      small: true,
                      kind: a == r ? V14Kind.gold : V14Kind.dark,
                      pad: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      onTap: () => _setAspect(r),
                      child: Text(r.label, style: const TextStyle(fontSize: 11)),
                    ),
                  V14Btn(small: true, pad: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), borderColor: V14c.gold, textColor: V14c.goldHi, onTap: _profiles, child: const Text('🗂️ Profiles', style: TextStyle(fontSize: 11))),
                  V14Btn(small: true, pad: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), onTap: () => _change(() => _st.showSafeZone = !_st.showSafeZone), child: const Text('📐', style: TextStyle(fontSize: 11))),
                ]),
              ]),
            ),
            SizedBox(width: w, height: h, child: _canvas(w, h)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(children: [
                Text(clock(cur), style: v14Muted(12)),
                const SizedBox(width: 10),
                Expanded(child: V14Slider(value: dur <= 0 ? 0 : cur.toDouble(), min: 0, max: dur <= 0 ? 1 : dur.toDouble(), onChanged: null)),
                const SizedBox(width: 10),
                Text(clock(dur), style: v14Muted(12)),
              ]),
            ),
            V14Two([
              V14Btn(kind: V14Kind.gold, fill: true, onTap: _togglePlay, child: Text(_playing ? '■ Stop' : '▶ Play Preview')),
              V14Btn(fill: true, onTap: _thumb, child: const Text('📸 Thumbnail')),
            ]),
          ]),
        ),
      ),
    );
  }

  void _setAspect(V14Aspect r) {
    _change(() {
      _st.aspect = r;
      _st.resTier = 1;
    });
  }

  /// The canvas: the picture, the drag of the texts and the small labels.
  Widget _canvas(double w, double h) {
    Offset grid(Offset p) => Offset(p.dx / w * 1280, p.dy / h * 720);
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: Container(
        decoration: BoxDecoration(color: const Color(0xFF070503), border: Border.all(color: const Color.fromRGBO(255, 255, 255, 0.1)), borderRadius: BorderRadius.circular(13)),
        child: Listener(
          onPointerDown: (e) {
            final p = grid(e.localPosition);
            final d = v14BeginDrag(_st, p.dx, p.dy);
            if (d != null) {
              setState(() {
                _drag = d;
                _dragging = true;
              });
            }
          },
          onPointerMove: (e) {
            final d = _drag;
            if (d == null) return;
            final p = grid(e.localPosition);
            setState(() => _snap = v14MoveDrag(_st, d, p.dx, p.dy));
          },
          onPointerUp: (_) => _endDrag(),
          onPointerCancel: (_) => _endDrag(),
          child: Stack(children: [
            Positioned.fill(
              child: ValueListenableBuilder<double>(
                valueListenable: _time,
                builder: (_, t, __) => CustomPaint(key: const ValueKey('dhamma-preview'), painter: V14Painter(_st, _pics, t: t, guides: true, snap: _snap)),
              ),
            ),
            Positioned(
              top: 9,
              right: 9,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: const Color.fromRGBO(12, 9, 6, 0.72), border: Border.all(color: const Color.fromRGBO(255, 255, 255, 0.16)), borderRadius: BorderRadius.circular(999)),
                child: Text(_st.aspect.tag, style: v14Text(11, w: FontWeight.w700, c: Colors.white)),
              ),
            ),
            if (_drag != null)
              Positioned(
                top: 9,
                left: 9,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: const Color.fromRGBO(240, 179, 80, 0.92), borderRadius: BorderRadius.circular(999)),
                  child: Text('✋ ရွှေ့နေသည်...', style: v14Text(10.5, w: FontWeight.w800, c: const Color(0xFF160E05))),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  void _endDrag() {
    if (_drag == null) return;
    setState(() {
      _drag = null;
      _snap = false;
      _dragging = false;
    });
  }

  // ---- panels ----

  Widget _panel() => switch (_step) {
        1 => _panel1(),
        2 => _panel2(),
        3 => _panel3(),
        _ => _panel4(),
      };

  Widget _panel1() {
    final a = _audio;
    final d = _driveSel;
    return V14Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const V14CardTitle('အသံဖိုင် ရွေးပါ', badge: '1'),
        const SizedBox(height: 10),
        Text('တရားတော် အသံဖိုင် — ၁ နာရီ၊ ၂ နာရီ ရှည်လည်း 5MB Chunk Upload (သို့) Google Drive Direct ဖြင့် စက္ကန့်ပိုင်းအတွင်း Export ထုတ်နိုင်ပါသည်။', style: v14Muted()),
        const SizedBox(height: 12),
        V14Dropzone(
          onTap: _busy ? null : _pickAudio,
          child: Column(children: [
            const Text('🎧', style: TextStyle(fontSize: 32)),
            const SizedBox(height: 8),
            Text(d != null ? d.name : (a == null ? 'ဒီမှာ နှိပ်ပြီး အသံဖိုင် ရွေးပါ' : (a.name.isEmpty ? 'အသံဖိုင်' : a.name)), textAlign: TextAlign.center, style: v14Text(15, w: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(a != null && d == null ? '${dhammaDuration(a.durationMs)} · ${(a.sizeBytes / 1048576).toStringAsFixed(1)} MB' : 'MP3, M4A, WAV, OGG · 5MB Chunked Upload', style: v14Muted(12.5)),
          ]),
        ),
        const SizedBox(height: 11),
        V14Btn(fill: true, onTap: _busy ? null : _pickDrive, child: const Text('📁 Google Drive ထဲက အသံဖိုင် တိုက်ရိုက်ရွေးမယ် (Upload မစောင့်ရ)')),
        if (_uploadNote.isNotEmpty) ...[const SizedBox(height: 10), V14Notice(_uploadNote)],
        // Multi-Shorts / Reels Batch Clip Cutter
        V14Strip(
          top: 12,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('✂️ Multi-Shorts Batch Cutter (တရားတို ဖြတ်ထုတ်ရန်)', style: v14Text(12.5, w: FontWeight.w700, c: V14c.goldHi))),
              const SizedBox(width: 6),
              V14Btn(small: true, borderColor: V14c.gold, textColor: V14c.goldHi, pad: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), onTap: _addClip, child: const Text('➕ Clip ထည့်မယ်', style: TextStyle(fontSize: 11))),
            ]),
            const SizedBox(height: 7),
            V14Two([
              V14Adj(label: 'စတင်ချိန် (ဥပမာ 05:20)', child: V14Input(controller: _clipStart, hint: '00:00 (အစမှ)', compact: true)),
              V14Adj(label: 'ပြီးဆုံးချိန် (ဥပမာ 06:50)', child: V14Input(controller: _clipEnd, hint: 'အဆုံးထိ', compact: true)),
            ], gap: 9),
            if (_clips.isNotEmpty) ...[
              const SizedBox(height: 9),
              for (var i = 0; i < _clips.length; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: V14c.surface2, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(9)),
                  child: Row(children: [
                    Expanded(child: Text('✂️ ${i + 1}. ${_clips[i].$1.isEmpty ? 'အစ' : _clips[i].$1} → ${_clips[i].$2.isEmpty ? 'အဆုံး' : _clips[i].$2}', style: v14Text(12))),
                    GestureDetector(onTap: _busy ? null : () => setState(() => _clips.removeAt(i)), child: const Padding(padding: EdgeInsets.all(4), child: Text('✕', style: TextStyle(color: V14c.muted)))),
                  ]),
                ),
              V14Btn(small: true, kind: V14Kind.gold, fill: true, onTap: _busy ? null : _runClips, child: Text('🎬 Shorts ${_clips.length} ပုဒ်လုံး တစ်ပြိုင်နက် Export ထုတ်မယ်')),
            ],
          ]),
        ),
        // Ambient BGM
        V14Strip(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('🎵 နောက်ခံ BGM / မိုးသံ / တောသံ (Optional)', style: v14Text(12.5, w: FontWeight.w700, c: V14c.text2))),
              const SizedBox(width: 6),
              Text(_bgm == null ? 'မထည့်ရသေးပါ' : '✓ ${_bgm!.name.isEmpty ? 'BGM' : _bgm!.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Muted(11)),
            ]),
            const SizedBox(height: 7),
            Row(children: [
              V14Btn(small: true, onTap: _pickBgm, child: const Text('🎶 BGM တင်မယ်')),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('BGM အသံအတိုးအကျယ်: ${_bgmVol.round()}%', style: v14Muted(10.5)),
                  V14Slider(value: _bgmVol, min: 3, max: 35, onChanged: (v) => setState(() => _bgmVol = v)),
                ]),
              ),
            ]),
            if (_bgm != null) Align(alignment: Alignment.centerRight, child: GestureDetector(onTap: () => setState(() => _bgm = null), child: Text('✕ BGM ဖယ်မယ်', style: v14Muted(11)))),
          ]),
        ),
      ]),
    );
  }

  void _addClip() {
    final s = _clipStart.text.trim(), e = _clipEnd.text.trim();
    if (s.isEmpty && e.isEmpty) {
      _toast('စတင်ချိန် (သို့) ပြီးဆုံးချိန် တစ်ခုခု ထည့်ပါ', 'err');
      return;
    }
    bool ok(String t) => t.isEmpty || RegExp(r'^\d{1,2}(:\d{2}){1,2}$').hasMatch(t);
    if (!ok(s) || !ok(e)) {
      _toast('အချိန်ပုံစံ မမှန်ပါ — 05:20 (သို့) 1:05:20 လို ရေးပါ', 'err');
      return;
    }
    setState(() {
      _clips.add((s, e));
      _clipStart.clear();
      _clipEnd.clear();
    });
  }

  Widget _panel2() {
    final own = _st.bgImagePath != null && _pics.bg != null;
    return V14Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const V14CardTitle('Background Cover & ဒီဇိုင်း', badge: '2'),
        V14CarouselHead(title: 'Background Cover ရွေးပါ (၂၀ မျိုး)', controller: _bgC, step: 220),
        V14HScroll(controller: _bgC, height: 82 + 30, children: [for (final b in v14Backgrounds) _bgCard(b)]),
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: V14Two([
            V14Btn(fill: true, onTap: _pickOwnBg, child: const Text('🖼️ ကိုယ်ပိုင် ပုံ တင်မယ်')),
            V14Btn(fill: true, kind: V14Kind.gold, onTap: () => _openWebHub(), child: const Text('🎞️ Video Cover တင်မယ်')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: V14Btn(small: true, fill: true, borderColor: V14c.gold, textColor: V14c.goldHi, onTap: () => _openWebHub(), child: const Text('🖼️🖼️ Multi-Image Slideshow (ပုံ ၅–၁၀ ပုံ တင်ပြီး အလှည့်ကျပြမယ်)')),
        ),
        V14Strip(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(own ? '🖼️ ကိုယ်ပိုင်ပုံ သုံးထားတယ်' : '🖼️ ပုံ Cover သုံးထားတယ်', style: v14Text(13.5, w: FontWeight.w700)),
            const SizedBox(height: 7),
            Wrap(spacing: 8, runSpacing: 6, children: [V14Pill(own ? 'ကိုယ်ပိုင်ပုံ' : 'Preset HD'), const V14Pill('🖼️ ပုံကို အသံကုန်တဲ့အထိ ပြမယ်')]),
            const SizedBox(height: 10),
            V14Switch(value: _st.coverZoom, onChanged: (v) => _change(() => _st.coverZoom = v), label: _st.coverZoom ? '🔍 Cover Zoom ဖွင့်' : '🔍 Cover Zoom ပိတ်'),
            const SizedBox(height: 9),
            Text('🎞️ Video Cover ဆိုရင် — Video ရဲ့ ကိုယ်ပိုင် အသံကို လုံးဝ မသုံးဘူး (mute)။ တရား အသံကပဲ ထွက်မယ်။ Video က တိုရင် အသံ မကုန်မချင်း အစကနေ ပြန် Loop ပတ်မယ်။', style: v14Muted(11.5)),
          ]),
        ),
        V14CarouselHead(title: 'Theme ရွေးပါ (၂၀ မျိုး)', controller: _themeC, step: 200),
        V14HScroll(controller: _themeC, height: 54 + 16 + 4 + 17 + 4, children: [for (final t in v14Themes) _themeCard(t)]),
        V14CarouselHead(title: 'Template ပုံစံ (၂၀ မျိုး)', controller: _tplC, step: 200),
        V14HScroll(controller: _tplC, height: 52 + 6 + 15 + 16 + 4, children: [for (final t in v14Templates) _tplCard(t)]),
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('📐 Template Size — Template တစ်ခုလုံး အရွယ်အစား', style: v14Text(13.5, w: FontWeight.w700, c: const Color(0xFFF0E6D8)))),
              Text('${(_st.tplSize * 100).round()}%', style: v14Text(13.5, w: FontWeight.w800, c: V14c.goldHi)),
            ]),
            const SizedBox(height: 7),
            V14Slider(value: _st.tplSize * 100, min: 70, max: 135, onChanged: (v) => _change(() => _st.tplSize = v.roundToDouble() / 100)),
          ]),
        ),
        _accBlend(),
        _accMonk(),
        _accLogo(),
        _accEffects(),
        _accStickers(),
      ]),
    );
  }

  Widget _bgCard(V14Background b) {
    final active = _st.bgImagePath == null && _st.bgPreset == b.key;
    final cached = _bgCached.contains(b.key);
    return V14CardFrame(
      width: 144,
      active: active,
      onTap: _busy ? null : () => _setPreset(b.key),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 82,
          width: double.infinity,
          child: cached
              ? Image.file(File('$_bgDir/bg_${b.key}.jpg'), fit: BoxFit.cover, cacheWidth: 300, errorBuilder: (_, __, ___) => _bgHolder(b))
              : _bgHolder(b),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7), child: Text(b.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Text(11.5, w: FontWeight.w600))),
      ]),
    );
  }

  Widget _bgHolder(V14Background b) => Container(
        alignment: Alignment.center,
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2D1709), Color(0xFF1A0E05)])),
        child: Text(b.label.split(' ').first, style: const TextStyle(fontSize: 26)),
      );

  Future<void> _setPreset(String key) async {
    setState(() {
      _st.bgPreset = key;
      _st.bgImagePath = null;
    });
    final img = await _presetImage(key);
    if (!mounted) return;
    setState(() => _pics.bg = img);
    if (img == null) _toast('ဒီ background ပုံက Colab မှာ ရှိတာ — Colab ချိတ်ရင် ဖုန်းထဲ ကူးထားမယ် (အခု အညိုရောင်နဲ့ ပြထားတယ်)');
  }

  Future<void> _pickOwnBg() async {
    final p = await _pickPic();
    if (p == null) return;
    final img = await _img(p);
    if (img == null) {
      _toast('ဒီပုံကို ဖတ်မရပါ', 'err');
      return;
    }
    setState(() {
      _st.bgImagePath = p;
      _pics.bg = img;
    });
  }

  Widget _themeCard(V14Theme t) => V14CardFrame(
        width: 124,
        active: _st.theme == t.key,
        tint: true,
        pad: const EdgeInsets.all(8),
        onTap: () => setState(() => _st.theme = t.key),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: const Color.fromRGBO(255, 255, 255, 0.12)),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(t.swatchA), Color(t.swatchB)]),
            ),
          ),
          const SizedBox(height: 7),
          Text(t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Text(11.5, w: FontWeight.w600)),
        ]),
      );

  Widget _tplCard(V14Template t) => V14CardFrame(
        width: 106,
        active: _st.template == t.key,
        tint: true,
        pad: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
        onTap: () => setState(() => _st.template = t.key),
        child: Column(children: [
          Container(
            height: 52,
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF5C2E0A), Color(0xFFCF8A27)])),
            clipBehavior: Clip.antiAlias,
            child: CustomPaint(painter: V14ThumbPainter(t.svg)),
          ),
          Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Text(11, w: FontWeight.w600)),
        ]),
      );

  // ---- accordion cards ----

  Widget _accBlend() => V14Acc(
        title: '🙏 နောက်ခံ အမှိန်ပုံ ပေါင်းစပ်ရန် (Soft Blend)',
        sub: 'ရှုခင်း/စေတီပေါ်တွင် ဘုရားပုံတော် (သို့) ဆရာတော်ပုံကို အမှိန်လေး ပေါင်းထည့်မည်',
        on: _st.blendOn,
        pillOn: 'Switch ဖွင့်ထားသည်',
        pillOff: 'Switch ပိတ်ထားပါပြီ',
        onSwitch: (v) async {
          _change(() => _st.blendOn = v);
          if (v && _pics.blend == null && _st.blendPath == null) {
            _st.blendBuddha = true;
            final img = await _presetImage('buddha');
            if (mounted) setState(() => _pics.blend = img);
          }
        },
        body: Column(children: [
          V14Two([
            V14Btn(small: true, kind: V14Kind.gold, fill: true, onTap: _pickBlend, child: const Text('🖼️ ဘုရား/ဆရာတော်ပုံ တင်မယ်')),
            V14Btn(small: true, fill: true, borderColor: V14c.gold, textColor: V14c.goldHi, onTap: _blendBuddha, child: const Text('🙏 ဘုရားပုံတော် (Built-in)')),
          ]),
          const SizedBox(height: 10),
          V14Two([
            V14Adj(label: 'အမှိန်အလင်း (Opacity): ${(_st.blendOpacity * 100).round()}%', child: V14Slider(value: _st.blendOpacity * 100, min: 10, max: 85, onChanged: (v) => setState(() => _st.blendOpacity = v.roundToDouble() / 100))),
            V14Adj(label: 'အရွယ်အစား (Size): ${(_st.blendScale * 100).round()}%', child: V14Slider(value: _st.blendScale * 100, min: 55, max: 150, onChanged: (v) => setState(() => _st.blendScale = v.roundToDouble() / 100))),
            V14Adj(
              label: 'နေရာ (Position)',
              child: V14Select<String>(value: _st.blendPos, items: const [('center', 'အလယ် (Center)'), ('right', 'ညာဘက် (Right)'), ('left', 'ဘယ်ဘက် (Left)'), ('full', 'အပြည့် (Full)')], onChanged: (v) => setState(() => _st.blendPos = v)),
            ),
            V14Adj(
              label: 'ပေါင်းစပ်ပုံ (Blend Mode)',
              child: V14Select<String>(value: _st.blendMode, items: const [('screen', '✨ အလင်းဖောက် (Screen)'), ('soft-light', '🌅 နူးညံ့စွာ (Soft Light)'), ('source-over', '🌫️ ရိုးရိုးအမှိန် (Normal)')], onChanged: (v) => setState(() => _st.blendMode = v)),
            ),
          ], gap: 10),
        ]),
      );

  Future<void> _pickBlend() async {
    final p = await _pickPic();
    if (p == null) return;
    final img = await _img(p);
    if (img == null) {
      _toast('ဒီပုံကို ဖတ်မရပါ', 'err');
      return;
    }
    _change(() {
      _st.blendPath = p;
      _st.blendBuddha = false;
      _st.blendOn = true;
      _pics.blend = img;
    });
    _toast('✅ နောက်ခံအမှိန်ပုံ ထည့်သွင်းပြီးပါပြီ!', 'ok');
  }

  Future<void> _blendBuddha() async {
    final img = await _presetImage('buddha');
    if (img == null) {
      _toast('ဘုရားပုံတော်က Colab မှာ ရှိတာ — Colab ချိတ်ပြီးမှ ရမယ် (သို့) ကိုယ့်ပုံ တင်ပါ', 'err');
      return;
    }
    _change(() {
      _st.blendBuddha = true;
      _st.blendPath = null;
      _st.blendOn = true;
      _pics.blend = img;
    });
    _toast('🙏 ဘုရားပုံတော် အမှိန်နောက်ခံ ဖွင့်ပြီးပါပြီ!', 'ok');
  }

  Widget _accMonk() => V14Acc(
        title: '🧘 ဆရာတော်ပုံ Overlay',
        sub: 'မထည့်ချင်ရင် Switch ပိတ်ထားပါ',
        on: _st.monkOn,
        pillOn: 'Switch ဖွင့်ထားသည်',
        pillOff: 'Switch ပိတ်ထားသည်',
        onSwitch: (v) => _change(() => _st.monkOn = v),
        body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text('🙏 ဆရာတော်ပုံ Library (တစ်ချက်နှိပ်ရွေးရန်)', style: v14Text(11.5, w: FontWeight.w700, c: V14c.goldHi))),
            V14Btn(small: true, pad: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), onTap: _online ? _loadSayadaws : () => _toast('Library က Colab ချိတ်ထားမှ ပေါ်မယ်', 'err'), child: const Text('🔄 Refresh', style: TextStyle(fontSize: 11))),
          ]),
          const SizedBox(height: 6),
          if (_sayadaws.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(_sayLoading ? '⏳ ဆရာတော်ပုံ Library ဖတ်နေသည်...' : (_online ? '📁 Google Drive ထဲက MyDrive/DhammaStudioHub/Sayadaws/ ဖိုဒါထဲ ဆရာတော်ပုံတွေ ထည့်ထားရင် ဒီမှာ ပေါ်မယ်။' : 'Colab ချိတ်ထားရင် Drive ထဲက ဆရာတော်ပုံ Library ပေါ်မယ် (အခု Offline)'), style: v14Muted(11.5)),
            )
          else
            Padding(padding: const EdgeInsets.only(bottom: 10), child: V14HScroll(controller: _sayC, height: 82 + 26, gap: 10, children: [for (final s in _sayadaws) _sayCard(s)])),
          Text('✨ နာမည်ကြီး ဆရာတော် ဘွဲ့တော် အမြန်ရွေးရန် (စာသားအလိုအလျောက်ဖြည့်ပေးမည်)', style: v14Muted(11)),
          const SizedBox(height: 5),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: v14FamousSayadaws.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => V14Btn(
                small: true,
                pad: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                onTap: () => setState(() {
                  _st.speaker.val = v14FamousSayadaws[i];
                  _speaker.text = v14FamousSayadaws[i];
                }),
                child: Text('🙏 ${v14FamousSayadaws[i]}', softWrap: false, style: const TextStyle(fontSize: 11)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          V14Two([
            V14Btn(small: true, kind: V14Kind.gold, fill: true, onTap: _pickMonk, child: const Text('📷 ပုံရွေးမယ် (တစ်ခါသုံး)')),
            V14Select<String>(value: _st.monkStyle, items: const [('circle', 'အဝိုင်း ရွှေဘောင်'), ('portrait', 'လေးထောင့်အဝိုင်း ရွှေဘောင်'), ('cutout', 'PNG Cutout')], onChanged: (v) => setState(() => _st.monkStyle = v)),
          ]),
          V14Strip(
            top: 10,
            pad: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('💾 ဆရာတော်ပုံကို Drive Library ထဲ အမြဲသိမ်းထားမယ်', style: v14Text(11.5, w: FontWeight.w700, c: V14c.text2)),
              const SizedBox(height: 6),
              V14Btn(small: true, fill: true, borderColor: V14c.gold, textColor: V14c.goldHi, onTap: _saveMonkToLibrary, child: const Text('⬆ ပုံသိမ်းမယ်')),
            ]),
          ),
          const SizedBox(height: 10),
          V14Two([
            V14Adj(label: 'အရွယ်အစား: ${(_st.monkSize * 100).round()}%', child: V14Slider(value: _st.monkSize * 100, min: 55, max: 165, onChanged: (v) => setState(() => _st.monkSize = v.roundToDouble() / 100))),
            V14Adj(label: 'နေရာ (ဘယ် ↔ ညာ)', child: V14Slider(value: _st.monkX, min: 12, max: 88, onChanged: (v) => setState(() => _st.monkX = v.roundToDouble()))),
          ], gap: 10),
        ]),
      );

  Widget _sayCard(({String name, String path}) s) {
    final api = _makeApi();
    final fut = _sayBytes.putIfAbsent(s.path, () => api == null ? Future.value(null) : api.fetchStream(s.path));
    return V14CardFrame(
      width: 108,
      active: _st.monkPath != null && _st.monkPath!.endsWith('/${_sayFile(s.path)}'),
      onTap: () => _useSayadaw(s),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 82,
          width: double.infinity,
          child: FutureBuilder<Uint8List?>(
            future: fut,
            builder: (_, snap) => snap.data == null ? Container(color: V14c.surface3) : Image.memory(snap.data!, fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: 240),
          ),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7), child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Text(10.5, w: FontWeight.w600))),
      ]),
    );
  }

  String _sayFile(String serverPath) => 'monk_${serverPath.hashCode.abs()}.img';

  Future<void> _useSayadaw(({String name, String path}) s) async {
    final bytes = await _sayBytes[s.path];
    if (bytes == null) {
      _toast('ပုံ ဖတ်မရသေးပါ — Colab ချိတ်ထားလား စစ်ပါ', 'err');
      return;
    }
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/dhamma_monk');
      await dir.create(recursive: true);
      final f = File('${dir.path}/${_sayFile(s.path)}');
      await f.writeAsBytes(bytes, flush: true);
      final img = await _img(f.path);
      if (img == null) throw const FormatException('image');
      _change(() {
        _st.monkPath = f.path;
        _pics.monk = img;
        _st.monkOn = true;
        _st.speaker.val = s.name;
        _speaker.text = s.name;
      });
    } catch (_) {
      _toast('ပုံ သိမ်းမရပါ', 'err');
    }
  }

  Future<void> _pickMonk() async {
    final p = await _pickPic();
    if (p == null) return;
    final img = await _img(p);
    if (img == null) {
      _toast('ဒီပုံကို ဖတ်မရပါ', 'err');
      return;
    }
    _change(() {
      _st.monkPath = p;
      _pics.monk = img;
      _st.monkOn = true;
    });
  }

  Widget _accLogo() => V14Acc(
        title: '🏷️ Logo Upload',
        sub: 'မထည့်ချင်ရင် Switch ပိတ်ထားပါ',
        on: _st.logoOn,
        pillOn: 'Switch ဖွင့်ထားသည်',
        pillOff: 'Switch ပိတ်ထားသည်',
        onSwitch: (v) => _change(() => _st.logoOn = v),
        body: Column(children: [
          V14Two([
            V14Btn(small: true, kind: V14Kind.gold, fill: true, onTap: _pickLogo, child: const Text('⬆ Logo ပုံ ရွေးမယ်')),
            V14Select<String>(value: _st.logoPos, items: const [('tl', 'ဘယ်အပေါ်ထောင့်'), ('tr', 'ညာအပေါ်ထောင့်'), ('bl', 'ဘယ်အောက်ထောင့်'), ('br', 'ညာအောက်ထောင့်')], onChanged: (v) => setState(() => _st.logoPos = v)),
          ]),
          const SizedBox(height: 10),
          V14Two([
            V14Adj(label: 'Logo အရွယ်: ${(_st.logoSize * 100).round()}%', child: V14Slider(value: _st.logoSize * 100, min: 50, max: 170, onChanged: (v) => setState(() => _st.logoSize = v.roundToDouble() / 100))),
            V14Adj(label: 'အကြည်နှုန်း', child: V14Slider(value: _st.logoOpacity * 100, min: 25, max: 100, onChanged: (v) => setState(() => _st.logoOpacity = v.roundToDouble() / 100))),
          ], gap: 10),
        ]),
      );

  Future<void> _pickLogo() async {
    final p = await _pickPic();
    if (p == null) return;
    final img = await _img(p);
    if (img == null) {
      _toast('ဒီပုံကို ဖတ်မရပါ', 'err');
      return;
    }
    _change(() {
      _st.logoPath = p;
      _pics.logo = img;
      _st.logoOn = true;
    });
  }

  Widget _accEffects() => V14Acc(
        title: '✨ Effects Setting',
        sub: 'ရွှေမှုန် / အလင်းစက် — မထည့်ချင်ရင် Switch ပိတ်ထားပါ',
        on: _st.effectsOn,
        pillOn: 'Switch ဖွင့်ထားသည်',
        pillOff: 'Switch ပိတ်ထားသည်',
        onSwitch: (v) => _change(() => _st.effectsOn = v),
        body: V14Two([
          V14Adj(label: 'Effect အမျိုးအစား', child: V14Select<String>(value: _st.effectType, items: const [('gold', '✨ ရွှေမှုန် လွင့်ပျံ'), ('bokeh', '🌟 အလင်းဝိုင်း'), ('rays', '☀️ ဆည်းဆာ အလင်းတန်း')], onChanged: (v) => _change(() => _st.effectType = v))),
          V14Adj(label: 'အများအနည်း: ${_st.effectDensity}', child: V14Slider(value: _st.effectDensity.toDouble(), min: 12, max: 65, onChanged: (v) => setState(() => _st.effectDensity = v.round()))),
        ], gap: 10),
      );

  Widget _accStickers() => V14Acc(
        title: '🎵 Stickers',
        sub: 'Like & Follow, Subscribe, Waveform စတာတွေ',
        on: _st.stickersOn,
        pillOn: 'Switch ဖွင့်ထားသည်',
        pillOff: 'Switch ပိတ်ထားသည်',
        onSwitch: (v) => _change(() => _st.stickersOn = v),
        body: Wrap(spacing: 12, runSpacing: 4, children: [
          SizedBox(width: 170, child: V14Check(value: _st.waveform, onChanged: (v) => _change(() => _st.waveform = v), label: '🎵 Audio Waveform', size: 12.5)),
          SizedBox(width: 190, child: V14Check(value: _st.subscribe, onChanged: (v) => _change(() => _st.subscribe = v), label: '🔔 Like & Subscribe', size: 12.5)),
          SizedBox(width: 170, child: V14Check(value: _st.wheel, onChanged: (v) => _change(() => _st.wheel = v), label: '☸️ ဓမ္မစကြာ Icon', size: 12.5)),
        ]),
      );

  // ---- step 3 ----

  Widget _panel3() => V14Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          V14Strip(
            top: 0,
            child: Row(children: [
              Expanded(child: Text('✋ Preview ပေါ်က စာသားတစ်ခုချင်းစီကို လက်နဲ့ ဆွဲရွှေ့ပြီး နေရာ ချိန်လို့ရတယ် — Template ပြောင်းလည်း ဆွဲထားတဲ့ နေရာ ကျန်မယ်။', style: v14Muted(12))),
              const SizedBox(width: 10),
              V14Btn(small: true, onTap: () => setState(_st.resetTextPos), child: const Text('↺ စာသား နေရာ ပြန်ထား')),
            ]),
          ),
          const SizedBox(height: 14),
          _textField('title', 'တရား ခေါင်းစဉ် *', _title, 26, 96, 30, 6, gold: true),
          _textField('speaker', 'ဟောကြားသော ဆရာတော် *', _speaker, 18, 64, 30, 5),
          _textField('footer', 'အောက်ခြေ စာသား', _footer, 14, 50, 24, 4),
          V14Strip(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('📜 အောက်ခြေပြေးစာတန်း (Scrolling Ticker — Optional)', style: v14Text(12.5, w: FontWeight.w700, c: V14c.goldHi)),
              const SizedBox(height: 6),
              V14Input(controller: _ticker, hint: 'ဥပမာ - ဓမ္မဒါန အလှူရှင် မိသားစုမှ ကုသိုလ်ပြုလှူဒါန်းပါသည်...', compact: true),
              const SizedBox(height: 10),
              Row(children: [
                V14Btn(small: true, borderColor: V14c.gold, textColor: V14c.goldHi, onTap: () => _toast('SRT ဖိုင်ရွေးတာ app ထဲ မထည့်ရသေးဘူး — Auto-SRT (အောက်က) ကို သုံးပါ'), child: const Text('💬 .SRT ဖိုင်တင်မယ်')),
                const SizedBox(width: 8),
                Expanded(child: Text(_srtPath == null ? 'SRT မထည့်ရသေးပါ' : '✓ စာတန်း $_srtCount ကြောင်း', textAlign: TextAlign.right, style: v14Muted(11.5))),
              ]),
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.only(top: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color.fromRGBO(255, 255, 255, 0.07)))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('🎙️ Auto-Subtitle (Free Whisper on Colab GPU)', style: v14Text(12, w: FontWeight.w700, c: V14c.goldHi)),
                  const SizedBox(height: 7),
                  Row(children: [
                    Expanded(child: V14Select<String>(value: _lang, items: const [('my', '🇲🇲 မြန်မာ (Burmese)'), ('auto', '🌐 Auto Detect'), ('en', '🇬🇧 English')], onChanged: (v) => setState(() => _lang = v))),
                    const SizedBox(width: 6),
                    Expanded(child: V14Select<String>(value: _wModel, items: const [('small', '⚡ Small (မြန်)'), ('medium', '🎯 Medium (တိကျ)'), ('large-v3-turbo', '🔥 Large-v3 Turbo')], onChanged: (v) => setState(() => _wModel = v))),
                  ]),
                  const SizedBox(height: 6),
                  V14Btn(small: true, kind: V14Kind.gold, fill: true, onTap: _busy ? null : _whisper, child: const Text('✨ Auto-SRT ထုတ်မယ်')),
                  const SizedBox(height: 6),
                  Text(_whisperNote, style: v14Muted(11)),
                ]),
              ),
            ]),
          ),
          Container(
            margin: const EdgeInsets.only(top: 18),
            padding: const EdgeInsets.only(top: 14),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: V14c.border))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const V14CardTitle('ကိုယ်ပိုင် Font ထည့်ပါ', badge: '3'),
              const SizedBox(height: 10),
              for (final f in const [('Noto Sans Myanmar', 'Noto Sans'), ('Noto Serif Myanmar', 'Noto Serif'), ('Padauk', 'Padauk')]) _fontItem(f.$1, f.$2),
              const SizedBox(height: 6),
              V14Btn(kind: V14Kind.gold, fill: true, pad: const EdgeInsets.all(14), onTap: () => _openWebHub(), child: const Text('⬆ Font တင်မယ် (.ttf / .otf / .woff2)')),
              const SizedBox(height: 6),
              Text('ဖုန်းမှာ ပါပြီးသား Myanmar font နဲ့ ပြတာပါ — ရွေးထားတဲ့ font ဖုန်းထဲမှာ မရှိရင် ဖုန်းရဲ့ ပုံမှန် font နဲ့ ပြမယ်။', style: v14Muted(11)),
            ]),
          ),
        ]),
      );

  Widget _fontItem(String family, String meta) {
    final active = _st.font == family;
    return GestureDetector(
      onTap: () => setState(() => _st.font = family),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(color: active ? const Color.fromRGBO(207, 138, 39, 0.12) : V14c.field, border: Border.all(color: active ? V14c.goldHi : V14c.border, width: 1.5), borderRadius: BorderRadius.circular(13)),
        child: Row(children: [
          Text('တရား', style: TextStyle(fontFamily: family, fontSize: 19, fontWeight: FontWeight.w700, color: V14c.text)),
          const SizedBox(width: 10),
          Text(meta, style: v14Text(12.5, c: V14c.text2)),
          const SizedBox(width: 5),
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(border: Border.all(color: const Color.fromRGBO(240, 179, 80, 0.45)), borderRadius: BorderRadius.circular(999)), child: Text('Built-in', style: v14Text(10.5, c: V14c.goldHi))),
          const Spacer(),
          Opacity(opacity: 0.35, child: Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6), decoration: BoxDecoration(color: V14c.surface2, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(9)), child: Text('🗑️ ဖျက်', style: v14Text(11.5, c: V14c.text2)))),
        ]),
      ),
    );
  }

  Widget _textField(String key, String label, TextEditingController ctl, int minSize, int maxSize, int maxGlow, int maxStroke, {bool gold = false}) {
    final cfg = _st.texts[key]!;
    final open = _openAdj == key;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: v14Text(14, w: FontWeight.w700)),
          GestureDetector(
            onTap: () => setState(() => _openAdj = open ? '' : key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: const Color.fromRGBO(207, 138, 39, 0.1), border: Border.all(color: V14c.gold), borderRadius: BorderRadius.circular(999)),
              child: Text('⚙️ Adjust', style: v14Text(12, w: FontWeight.w700, c: V14c.goldHi)),
            ),
          ),
        ]),
        const SizedBox(height: 7),
        V14Input(controller: ctl, lines: key == 'title' ? 3 : 2, onChanged: (v) => setState(() => cfg.val = v)),
        if (open)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF120D07), border: Border.all(color: const Color.fromRGBO(240, 179, 80, 0.35)), borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              V14Two([
                V14Adj(label: 'စာလုံးအရွယ်: ${cfg.size}px', child: V14Slider(value: cfg.size.toDouble(), min: minSize.toDouble(), max: maxSize.toDouble(), onChanged: (v) => setState(() => cfg.size = v.round()))),
                V14Adj(
                  label: 'စာသားအရောင်',
                  child: GestureDetector(
                    onTap: () async {
                      final c = await _pickColor(cfg.color);
                      if (c != null) setState(() => cfg.color = c);
                    },
                    child: Container(height: 32, decoration: BoxDecoration(color: Color(cfg.color), border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(8))),
                  ),
                ),
                V14Adj(label: 'အရိပ် / Glow', child: V14Slider(value: cfg.glow.toDouble(), min: 0, max: maxGlow.toDouble(), onChanged: (v) => setState(() => cfg.glow = v.round()))),
                V14Adj(label: 'အနားကွပ်', child: V14Slider(value: cfg.stroke.toDouble(), min: 0, max: maxStroke.toDouble(), onChanged: (v) => setState(() => cfg.stroke = v.round()))),
              ], gap: 10),
              if (gold) ...[
                const SizedBox(height: 9),
                V14Check(value: _st.goldTitle, onChanged: (v) => setState(() => _st.goldTitle = v), label: '✨ ရွှေရောင် Metallic Gradient စာလုံး သုံးမယ်', color: V14c.goldHi),
              ],
            ]),
          ),
      ]),
    );
  }

  Future<int?> _pickColor(int current) {
    const swatches = [0xFFFFFFFF, 0xFFF5EFE6, 0xFFFFD68A, 0xFFF0B350, 0xFFCF8A27, 0xFFFFC857, 0xFFFFA2CF, 0xFFFFB099, 0xFFC2F284, 0xFFA7F3D0, 0xFFC4DCFA, 0xFFE9D5FF, 0xFF000000, 0xFFA63D1A, 0xFF1E3A8A, 0xFF166534];
    final hex = TextEditingController(text: current.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase());
    return showV14Modal<int>(
      context,
      title: 'စာသားအရောင် ရွေးပါ',
      maxWidth: 360,
      body: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in swatches)
              GestureDetector(
                onTap: () => Navigator.of(ctx).pop(c),
                child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Color(c), borderRadius: BorderRadius.circular(10), border: Border.all(color: V14c.border))),
              ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: V14Input(controller: hex, hint: 'RRGGBB', compact: true)),
            const SizedBox(width: 8),
            V14Btn(
              small: true,
              kind: V14Kind.gold,
              onTap: () {
                final v = int.tryParse(hex.text.trim().replaceAll('#', ''), radix: 16);
                if (v != null && hex.text.trim().replaceAll('#', '').length == 6) Navigator.of(ctx).pop(0xFF000000 | v);
              },
              child: const Text('ရွေးမယ်'),
            ),
          ]),
        ]),
      ),
    );
  }

  // ---- step 4 ----

  Widget _panel4() {
    final tier = _st.aspect.tiers[_st.resTier];
    final hrs = (_audio != null && _audio!.durationMs > 0) ? _audio!.durationMs / 3600000 : 1.0;
    final est = v14Estimate(mbPerHour: tier.$3, hours: hrs, mode: _mode, videoCover: false);
    final canColab = _online;
    Widget chk(bool v, ValueChanged<bool> f, String label, {Color? color}) => V14Check(value: v, onChanged: f, label: label, color: color);
    return V14Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        V14Btn(
          kind: V14Kind.export,
          fill: true,
          onTap: _busy ? null : (canColab ? () => _runOnline() : _exportLocal),
          child: Text(canColab ? '🎬 Video Export လုပ်မယ် (Colab)' : '🎬 Video Export လုပ်မယ် (ဖုန်းပေါ်မှာ)'),
        ),
        const SizedBox(height: 9),
        V14Two([
          V14Btn(fill: true, pad: const EdgeInsets.all(11), borderColor: V14c.gold, textColor: V14c.goldHi, onTap: _busy ? null : () => canColab ? _runOnline(preview: true) : _toast('၈ စက္ကန့် အစမ်းထုတ်တာ Colab ချိတ်ထားမှ ရမယ်', 'err'), child: const Text('🧪 ၈ စက္ကန့် အစမ်းထုတ်', style: TextStyle(fontSize: 12.5))),
          V14Btn(fill: true, pad: const EdgeInsets.all(11), borderColor: const Color(0xFF22C55E), textColor: V14c.green, onTap: () => _toast('Batch Export (အသံဖိုင် အများကြီး တစ်ပြိုင်နက်) ကို app ထဲ မထည့်ရသေးပါ'), child: const Text('📦 Batch Export (0)', style: TextStyle(fontSize: 12.5))),
        ]),
        if (canColab)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: V14Btn(fill: true, onTap: _busy ? null : _exportLocal, child: const Text('📱 ဖုန်းပေါ်မှာပဲ ထုတ်မယ် (Colab မသုံးဘူး · 720p)', style: TextStyle(fontSize: 12.5))),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 9, bottom: 14),
          child: Text(canColab ? '⚡ Google Colab FFmpeg Backend ပေါ်မှာ တိုက်ရိုက် Render လုပ်ပေးမှာမို့ ဖုန်းမပူဘဲ ၁–၂ နာရီ တရားတော်တွေကို စက္ကန့်ပိုင်းအတွင်း MP4 ထုတ်ပေးပါမယ်။' : '📱 Offline — ဖုန်းထဲမှာပဲ MP4 ထုတ်မယ် (720p၊ ပုံတစ်ပုံကို အသံကုန်တဲ့အထိ ပြမယ်)။ ဖုန်း အပူလောက်တတ်လို့ နာရီရှည်ရင် အချိန်ကြာမယ်။ Colab ချိတ်ရင် 1080p၊ အသံ filter၊ Auto-SRT ရမယ်။', style: v14Muted(12)),
        ),
        if (_showProgress) _progressPanel(),
        const SizedBox(height: 16),
        const V14CardTitle('Export Setting', badge: '4'),
        const SizedBox(height: 10),
        Text('Resolution — အားလုံး ${_st.aspect.tag} ပဲ', style: v14Muted()),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(5),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(color: const Color(0xFF120D08), border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(13)),
          child: Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _st.resTier = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                    decoration: BoxDecoration(color: _st.resTier == i ? V14c.surface3 : Colors.transparent, border: Border.all(color: _st.resTier == i ? V14c.gold : Colors.transparent), borderRadius: BorderRadius.circular(9)),
                    child: Text('${_st.aspect.tiers[i].$4}\n${_st.aspect.tiers[i].$1}×${_st.aspect.tiers[i].$2}', textAlign: TextAlign.center, style: v14Text(11.5, w: FontWeight.w700, c: _st.resTier == i ? Colors.white : V14c.muted)),
                  ),
                ),
              ),
            ],
          ]),
        ),
        V14Strip(
          top: 0,
          pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('⚡ Export Mode ရွေးပါ', style: v14Text(13, w: FontWeight.w700)),
            const SizedBox(height: 8),
            V14Select<String>(
              compact: false,
              value: _mode,
              items: const [
                ('static', '⚡ Turbo Static (1 FPS — ၁–၂ နာရီစာ ~၁၅–၄၀ စက္ကန့်)'),
                ('animated', '🎬 Smooth Animated Loop (24 FPS — Zoom / ရွှေမှုန် / Waveform)'),
                ('real_waveform', '🎵 Real Audio-Reactive Waveform (အသံအတက်အကျအစစ်)'),
                ('slideshow', '🖼️🖼️ Multi-Image Slideshow (ပုံများ အလှည့်ကျပြ)'),
              ],
              onChanged: (v) => setState(() => _mode = v),
            ),
            if (_mode != 'static') Padding(padding: const EdgeInsets.only(top: 8), child: V14Notice('ဒီ mode ကို app ကနေ မထုတ်သေးပါ — အခု Turbo Static (ပုံတစ်ပုံ) နဲ့ပဲ ထုတ်ပေးမယ်။')),
            const SizedBox(height: 10),
            chk(_fNormalize, (v) => setState(() => _fNormalize = v), '🔊 Auto Loudness Boost (အသံတိုးတဲ့ဖိုင်များ ညှိမယ်)'),
            chk(_fDenoise, (v) => setState(() => _fDenoise = v), '🎙️ Audio Noise Reduction (လေသံ/မိုက်ဟစ်သံ ရှင်းမယ်)'),
            chk(_fTrim, (v) => setState(() => _fTrim = v), '✂️ Auto Silence Trim (အစပိုင်း အသံတိတ်နေတာ ဖြတ်မယ်)'),
            chk(_fFade, (v) => setState(() => _fFade = v), '🌅 3s Intro/Outro Fade (အစ/အဆုံး ညင်သာစွာ ဖွင့်/ပိတ်)'),
            chk(_fBell, (v) => setState(() => _fBell = v), '🔔 ကြေးစည်သံ (Temple Bell Chime — အစပိုင်း ထည့်မယ်)'),
            chk(_bundle, (v) => setState(() => _bundle = v), '📦 Publishing Pack (MP4 + HD Thumbnail + YT/FB စာသား .zip)', color: V14c.goldHi),
            if (!canColab) Padding(padding: const EdgeInsets.only(top: 6, bottom: 4), child: Text('အပေါ်က အသံ option တွေ Colab နဲ့ ထုတ်မှပဲ သက်ရောက်တယ် (Offline မှာ အသံကို မပြင်ဘူး)။ Publishing Pack ကို app ထဲ မထည့်ရသေးပါ။', style: v14Muted(11))),
            const SizedBox(height: 10),
            V14Two([
              V14Btn(small: true, fill: true, onTap: () => _openWebHub(), child: const Text('🎬 Intro Video', style: TextStyle(fontSize: 11.5))),
              V14Btn(small: true, fill: true, onTap: () => _openWebHub(), child: const Text('🎬 Outro Video', style: TextStyle(fontSize: 11.5))),
            ]),
            const SizedBox(height: 10),
            V14Check(value: _saveDrive, onChanged: (v) => setState(() => _saveDrive = v), label: '📁 Google Drive (MyDrive/DhammaStudioHub) ထဲ အလိုအလျောက်သိမ်းမယ်', size: 12.5),
          ]),
        ),
        const SizedBox(height: 12),
        V14Two([
          _stat(est.mb >= 1024 ? '~ ${(est.mb / 1024).toStringAsFixed(1)} GB' : '~ ${est.mb} MB', _audio != null && _audio!.durationMs > 0 ? 'ခန့်မှန်း ဖိုင်ဆိုဒ် (${dhammaDuration(_audio!.durationMs)} စာ)' : 'ခန့်မှန်း ဖိုင်ဆိုဒ် (၁ နာရီစာ)'),
          _stat(est.time, 'ခန့်မှန်း export အချိန် (Colab)'),
        ]),
        // Telegram
        V14Strip(
          top: 12,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            V14Check(value: _tgOn, onChanged: (v) => setState(() => _tgOn = v), label: '✈️ Telegram Notification (Export ပြီးရင် ဖုန်းဆီ အကြောင်းကြားမယ်)', color: V14c.goldHi, size: 12.5),
            if (_tgOn) ...[
              const SizedBox(height: 8),
              V14Input(controller: _tgToken, hint: 'Telegram Bot Token (ဥပမာ 123456:ABC-DEF...)', compact: true),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: V14Input(controller: _tgChat, hint: 'Chat ID (ဥပမာ 987654321)', compact: true)),
                const SizedBox(width: 7),
                V14Btn(small: true, borderColor: V14c.gold, textColor: V14c.goldHi, onTap: _tgTest, child: const Text('🧪 Test ပို့စမ်း')),
              ]),
              const SizedBox(height: 8),
              V14Check(value: _tgMedia, onChanged: (v) => setState(() => _tgMedia = v), label: '📲 HD Thumbnail ပုံ နှင့် ဗီဒီယို (<48MB Shorts) ကိုပါ Telegram ဆီ တိုက်ရိုက်ပို့မယ်', size: 11.5, color: V14c.text2),
              const SizedBox(height: 4),
              Text(_tgNote, style: v14Muted(11)),
            ],
          ]),
        ),
        // History and disk
        V14Strip(
          top: 14,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('📂 Export ထုတ်ပြီးသား ဗီဒီယိုများ', style: v14Text(13, w: FontWeight.w700))),
              const SizedBox(width: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_online ? 'Disk: ${(_diskGb ?? _health!.diskFreeGb).toStringAsFixed(0)} GB free' : 'Disk: -- GB free', style: v14Muted(11)),
                const SizedBox(width: 6),
                V14Btn(small: true, pad: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), onTap: _online ? _cleanup : () => _toast('Online ဖြစ်မှ သုံးလို့ရမယ်', 'err'), child: const Text('🧹 ရှင်းမယ်', style: TextStyle(fontSize: 10.5))),
              ]),
            ]),
            const SizedBox(height: 8),
            Text(_done != null ? '🎬 ${_done!.path.split('/').last} · ${dhammaDuration(_done!.durationMs)} · ${(_done!.sizeBytes / 1048576).toStringAsFixed(1)} MB' : 'Export ထုတ်ထားသော ဖိုင် မရှိသေးပါ။', style: v14Muted(12)),
            if (_online && _exports.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final e in _exports.take(8))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Text(12, w: FontWeight.w600)),
                        Text('${e.mb.toStringAsFixed(1)} MB', style: v14Muted(10.5)),
                      ]),
                    ),
                    const SizedBox(width: 6),
                    V14Btn(small: true, pad: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), onTap: _keptBusy ? null : () => _downloadKept(e.name), child: const Text('⬇', style: TextStyle(fontSize: 12))),
                    const SizedBox(width: 6),
                    V14Btn(small: true, pad: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), onTap: _keptBusy ? null : () => _deleteKept(e.name), child: const Text('🗑', style: TextStyle(fontSize: 12))),
                  ]),
                ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _stat(String num, String desc) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: V14c.field, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(num, style: v14Text(20, w: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(desc, style: v14Muted()),
        ]),
      );

  Widget _progressPanel() {
    final done = _done != null || (_pct >= 100 && _error == null && !_busy);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: V14c.field, border: Border.all(color: const Color.fromRGBO(240, 179, 80, 0.4)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: Text(_error != null ? '⚠️ မအောင်ပါ' : (_stage.isEmpty ? 'ပြင်ဆင်နေပါသည်...' : _stage), style: v14Text(13.5, w: FontWeight.w700))),
          Text('$_pct%', style: v14Text(15, w: FontWeight.w800, c: V14c.goldHi)),
        ]),
        V14Bar(_pct <= 0 && _busy ? null : _pct / 100),
        if (_error != null) Text(_error!, style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12)) else if (_detail.isNotEmpty) Text(_detail, style: v14Muted(11.5)),
        if (_savedNote != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_savedNote!, style: const TextStyle(color: V14c.green, fontSize: 12))),
        if (_busy) Padding(padding: const EdgeInsets.only(top: 9), child: V14Btn(small: true, fill: true, borderColor: const Color(0xFFB8461F), textColor: const Color(0xFFFCA5A5), onTap: _cancel, child: const Text('🛑 Export ရပ်တန့်မယ် (Cancel)'))),
        if (_done != null && !_busy) Padding(padding: const EdgeInsets.only(top: 11), child: V14Btn(kind: V14Kind.gold, fill: true, onTap: _saveVideo, child: const Text('⬇ MP4 ဗီဒီယို Gallery ထဲ သိမ်းမယ်'))),
        if (done && _done == null && _error == null && !_busy) const SizedBox.shrink(),
      ]),
    );
  }

  Future<void> _tgTest() async {
    final api = _makeApi();
    if (api == null || !_online) {
      setState(() => _tgNote = 'Test က Colab ချိတ်ထားမှ ရမယ်');
      return;
    }
    setState(() => _tgNote = 'ပို့နေတယ်…');
    try {
      await api.telegramTest(_tgToken.text, _tgChat.text);
      if (mounted) setState(() => _tgNote = '✅ Telegram ဆီ ပို့ပြီးပါပြီ');
    } on DhammaApiException catch (e) {
      if (mounted) setState(() => _tgNote = e.message);
    }
  }

  // ---- channel profiles (saved on the phone) ----

  Future<Map<String, Object?>> _readProfiles() async {
    try {
      final raw = await _docs.getDoc(_pid, 'dhamma_v14_profiles');
      final m = raw == null || raw.isEmpty ? null : jsonDecode(raw);
      return m is Map ? m.cast<String, Object?>() : <String, Object?>{};
    } catch (_) {
      return <String, Object?>{};
    }
  }

  Future<void> _profiles() async {
    final name = TextEditingController();
    var map = await _readProfiles();
    if (!mounted) return;
    await showV14Modal<void>(
      context,
      title: '🗂️ Multi-Channel Profiles (YT · TikTok · FB)',
      body: (ctx) => StatefulBuilder(
        builder: (ctx, setP) => Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(color: Color(0xFF120D08), border: Border(bottom: BorderSide(color: V14c.border))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('လက်ရှိ Theme, Template, Font, Aspect Ratio နှင့် Setting များကို Channel Profile အဖြစ် ဖုန်းထဲ သိမ်းထားပါ', style: v14Muted(11.5)),
              const SizedBox(height: 7),
              Row(children: [
                Expanded(child: V14Input(controller: name, hint: 'ဥပမာ - YouTube Main / TikTok Shorts', compact: true)),
                const SizedBox(width: 7),
                V14Btn(
                  small: true,
                  kind: V14Kind.gold,
                  onTap: () async {
                    final n = name.text.trim();
                    if (n.isEmpty) return;
                    map = {...map, n: _st.toJson()};
                    await _docs.setDoc(_pid, 'dhamma_v14_profiles', jsonEncode(map));
                    name.clear();
                    setP(() {});
                  },
                  child: const Text('💾 သိမ်းမယ်'),
                ),
              ]),
            ]),
          ),
          Flexible(
            child: map.isEmpty
                ? Padding(padding: const EdgeInsets.all(20), child: Text('Profile မရှိသေးပါ', style: v14Muted()))
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    children: [
                      for (final k in map.keys)
                        Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: V14c.surface2, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(10)),
                          child: Row(children: [
                            Expanded(child: Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: v14Text(13, w: FontWeight.w600))),
                            V14Btn(
                              small: true,
                              kind: V14Kind.gold,
                              onTap: () async {
                                Navigator.of(ctx).pop();
                                setState(() => _st.load(map[k]));
                                _syncControllers();
                                await _loadPics();
                                _syncTicker();
                              },
                              child: const Text('ဖွင့်'),
                            ),
                            const SizedBox(width: 6),
                            V14Btn(
                              small: true,
                              onTap: () async {
                                map = Map.of(map)..remove(k);
                                await _docs.setDoc(_pid, 'dhamma_v14_profiles', jsonEncode(map));
                                setP(() {});
                              },
                              child: const Text('🗑️'),
                            ),
                          ]),
                        ),
                    ],
                  ),
          ),
        ]),
      ),
    );
    name.dispose();
  }
}

/// A header that stays at the top while the page scrolls under it (v14 `.sticky-preview`).
class _Pinned extends SliverPersistentHeaderDelegate {
  _Pinned(this.extent, this.child);
  final double extent;
  final Widget child;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => ClipRect(child: OverflowBox(alignment: Alignment.topCenter, minHeight: 0, maxHeight: double.infinity, child: child));

  @override
  bool shouldRebuild(_Pinned old) => true;
}
