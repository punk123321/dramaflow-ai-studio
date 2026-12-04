import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/dhamma.dart';
import '../core/dhamma_offline.dart';
import '../core/dhamma_online.dart';
import '../core/theme.dart';
import '../data/handoff_repo.dart';
import '../platform/audio_channel.dart';
import '../platform/dhamma_api_client.dart';
import '../platform/dhamma_channel.dart';
import '../platform/render_channel.dart';
import 'dhamma_card.dart';

/// Dhamma video made on the phone: no Colab and no internet. One picture (colour or photo) with the title and the
/// preacher's name is held for as long as the sermon audio lasts. The sermon file is only read, never changed.
class DhammaOfflineScreen extends StatefulWidget {
  const DhammaOfflineScreen({super.key});

  @override
  State<DhammaOfflineScreen> createState() => _DhammaOfflineScreenState();
}

class _DhammaOfflineScreenState extends State<DhammaOfflineScreen> {
  static const _pid = -1;
  static const _kind = 'dhamma_offline_draft';
  final _docs = HandoffRepo();
  final _title = TextEditingController();
  final _speaker = TextEditingController();
  final _footer = TextEditingController();

  AudioFile? _audio;
  String? _photoPath;
  ui.Image? _photo;
  DhammaShape _shape = DhammaShape.wide;
  int _backdrop = 0;
  double _dim = 0.45;
  bool _safe = false;
  bool _playing = false;

  bool _running = false;
  int _percent = 0;
  String? _error;
  RenderDone? _done;
  String? _savedNote;
  String? _cardTmp;
  StreamSubscription<RenderEvent>? _sub;

  // Online mode (the person's own Colab server). Offline everything above still works without it.
  String? _serverUrl;
  String _pin = '';
  DhammaHealth? _health;
  bool _checking = false;
  DriveEntry? _driveSel; // an audio file chosen in Google Drive (already on the server)
  String? _srvAudioPath; // the sermon on the server (uploaded or from Drive)
  String? _srvAudioFor; // which sermon that path belongs to
  String? _srtPath;
  int _srtCount = 0;
  String _lang = 'my';
  bool _hd = false;
  bool _fNormalize = true;
  bool _fDenoise = false;
  bool _fTrim = false;
  bool _fFade = false;
  bool _fBell = false;
  bool _onRunning = false;
  bool _onCancel = false;
  int _onPct = 0;
  String _onStage = '';
  DhammaApi? _api;

  bool get _busy => _running || _onRunning;

  @override
  void initState() {
    super.initState();
    _sub = RenderChannel.events.listen(_onEvent);
    _loadDraft();
    _loadServer();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _saveDraft();
    if (_playing) AudioChannel.stop().catchError((_) {});
    if (_running || _onRunning) DhammaChannel.keepScreenOn(false);
    _onCancel = true;
    _api?.close();
    _title.dispose();
    _speaker.dispose();
    _footer.dispose();
    super.dispose();
  }

  DhammaCardSpec get _spec => DhammaCardSpec(title: _title.text, speaker: _speaker.text, footer: _footer.text, shape: _shape, backdrop: _backdrop, dim: _dim);

  Future<void> _loadDraft() async {
    try {
      final raw = await _docs.getDoc(_pid, _kind);
      if (raw == null || raw.isEmpty) return;
      final m = jsonDecode(raw) as Map<String, Object?>;
      _title.text = (m['title'] as String?) ?? '';
      _speaker.text = (m['speaker'] as String?) ?? '';
      _footer.text = (m['footer'] as String?) ?? '';
      final shape = (m['shape'] as num?)?.toInt() ?? 0;
      _shape = DhammaShape.values[shape.clamp(0, DhammaShape.values.length - 1)];
      _backdrop = ((m['backdrop'] as num?)?.toInt() ?? 0).clamp(0, dhammaBackdrops.length - 1);
      _dim = ((m['dim'] as num?)?.toDouble() ?? 0.45).clamp(0.0, 0.8);
      final photo = m['photo'] as String?;
      if (photo != null && photo.isNotEmpty && File(photo).existsSync()) {
        _photoPath = photo;
        _photo = await loadDhammaPhoto(photo);
      }
      final src = m['audio'] as String?;
      if (src != null && src.isNotEmpty) {
        _audio = AudioFile(source: src, durationMs: (m['audioMs'] as num?)?.toInt() ?? 0, sizeBytes: 0, name: (m['audioName'] as String?) ?? '');
      }
      if (mounted) setState(() {});
    } catch (_) {
      // A damaged draft is ignored.
    }
  }

  Future<void> _saveDraft() async {
    try {
      await _docs.setDoc(
        _pid,
        _kind,
        jsonEncode({
          'title': _title.text,
          'speaker': _speaker.text,
          'footer': _footer.text,
          'shape': _shape.index,
          'backdrop': _backdrop,
          'dim': _dim,
          'photo': _photoPath,
          'audio': _audio?.source,
          'audioMs': _audio?.durationMs,
          'audioName': _audio?.name,
        }),
      );
    } catch (_) {}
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
  }

  Future<void> _serverSheet() async {
    final url = TextEditingController(text: _serverUrl ?? '');
    final pin = TextEditingController(text: _pin);
    String? msg;
    var testing = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Colab server (Online mode)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Notebook ရဲ့ Dhamma လိပ်စာ (…trycloudflare.com) ကို paste လုပ်ပါ။ Colab ပြန်စတိုင်း လိပ်စာ ပြောင်းတယ်။ မထည့်ရင်လည်း Offline က အလုပ်လုပ်တယ်။', style: TextStyle(color: DfColors.muted, fontSize: 12.5)),
            const SizedBox(height: 10),
            TextField(
              controller: url,
              decoration: InputDecoration(
                labelText: 'Server လိပ်စာ',
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: 'Clipboard က paste',
                  icon: const Icon(Icons.content_paste_go_rounded),
                  onPressed: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    final t = d?.text?.trim() ?? '';
                    if (t.isNotEmpty) setM(() => url.text = normalizeServerUrl(t) ?? t);
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(controller: pin, obscureText: true, decoration: const InputDecoration(labelText: 'Access PIN (ရှိရင်)', isDense: true, border: OutlineInputBorder())),
            if (msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg!, style: TextStyle(color: msg!.startsWith('✅') ? DfColors.ok : DfColors.danger, fontSize: 13))),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: testing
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
                          if ((result ?? '').startsWith('✅')) await _check();
                        },
                  child: Text(testing ? 'စမ်းနေတယ်…' : 'စမ်းပြီး သိမ်းမယ်'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
    url.dispose();
    pin.dispose();
  }

  /// Puts the sermon on the server (once) and returns its path there.
  Future<String> _serverAudio(DhammaApi api) async {
    final d = _driveSel;
    if (d != null) return d.path;
    final a = _audio;
    if (a == null) throw DhammaApiException('အသံဖိုင် မရွေးရသေးပါ');
    if (_srvAudioPath != null && _srvAudioFor == a.source) return _srvAudioPath!;
    if (mounted) setState(() => _onStage = 'Colab ကို တင်နေတယ်…');
    final name = a.name.isEmpty ? 'sermon.mp3' : a.name;
    final path = await api.uploadUri(a.source, a.sizeBytes, name, onProgress: (p) {
      if (mounted) setState(() => _onPct = p ~/ 2);
    }, cancelled: () => _onCancel);
    _srvAudioPath = path;
    _srvAudioFor = a.source;
    return path;
  }

  Future<void> _pickDrive() async {
    final api = _makeApi();
    if (api == null || _health == null) return;
    var path = '/content/drive/MyDrive';
    List<DriveEntry> items = const [];
    String? err;
    var loading = true;
    var started = false;
    final picked = await showDialog<DriveEntry>(
      context: context,
      builder: (ctx) => StatefulBuilder(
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
          return AlertDialog(
            title: const Text('Google Drive', style: TextStyle(fontSize: 16)),
            content: SizedBox(
              width: double.maxFinite,
              height: 360,
              child: Column(children: [
                Row(children: [
                  IconButton(tooltip: 'အပေါ်တစ်ဆင့်', icon: const Icon(Icons.arrow_upward_rounded), onPressed: () => load(driveParent(path))),
                  Expanded(child: Text(path, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: DfColors.muted))),
                ]),
                if (err != null) Padding(padding: const EdgeInsets.all(8), child: Text(err!, style: const TextStyle(color: DfColors.danger, fontSize: 13))),
                Expanded(
                  child: loading
                      ? const Center(child: CircularProgressIndicator())
                      : items.isEmpty
                          ? const Center(child: Text('ဘာမှ မရှိပါ (audio ဖိုင်၊ folder)', style: TextStyle(color: DfColors.muted)))
                          : ListView(children: [
                              for (final e in items)
                                ListTile(
                                  dense: true,
                                  leading: Icon(e.isDir ? Icons.folder_rounded : Icons.audio_file_rounded, color: e.isDir ? DfColors.gold : null),
                                  title: Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                                  subtitle: e.sizeText.isEmpty ? null : Text(e.sizeText),
                                  onTap: () => e.isDir ? load(e.path) : Navigator.of(ctx).pop(e),
                                ),
                            ]),
                ),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('ပိတ်'))],
          );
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
    if (api == null || _health == null || _busy) return;
    setState(() {
      _onRunning = true;
      _onCancel = false;
      _onPct = 0;
      _onStage = 'Auto-SRT: စတင်နေတယ်…';
      _error = null;
      _savedNote = null;
    });
    await DhammaChannel.keepScreenOn(true);
    try {
      final path = await _serverAudio(api);
      final id = await api.startWhisper(buildWhisperBody(path, language: _lang));
      while (mounted && !_onCancel) {
        await Future<void>.delayed(const Duration(seconds: 2));
        final j = await api.whisperStatus(id);
        if (mounted) {
          setState(() {
            _onPct = j.percent;
            _onStage = j.stage;
          });
        }
        if (j.finished) {
          if (!j.ok) throw DhammaApiException(j.error ?? 'Whisper မအောင်ပါ');
          if (mounted) {
            setState(() {
              _srtPath = j.srtPath;
              _srtCount = j.count;
              _savedNote = 'စာတန်း ${j.count} ကြောင်း ရပြီ — Colab နဲ့ ထုတ်ရင် ဗီဒီယိုထဲ ပါမယ်';
            });
          }
          break;
        }
      }
    } on DhammaApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      await DhammaChannel.keepScreenOn(false);
      if (mounted) setState(() => _onRunning = false);
    }
  }

  Future<void> _exportOnline() async {
    final api = _makeApi();
    if (api == null || _health == null || _busy) return;
    if (_driveSel == null && _audio == null) return;
    setState(() {
      _onRunning = true;
      _onCancel = false;
      _onPct = 0;
      _onStage = 'စတင်နေတယ်…';
      _error = null;
      _done = null;
      _savedNote = null;
    });
    await _saveDraft();
    await DhammaChannel.keepScreenOn(true);
    try {
      final path = await _serverAudio(api);
      if (_onCancel) throw DhammaApiException('ရပ်လိုက်ပါပြီ');
      final png = await renderDhammaCardPng(_spec, _photo, scale: _hd ? 1.5 : 1);
      final body = buildDhammaExportBody(
        serverAudioPath: path,
        pngBase64: base64Encode(png),
        shape: _shape,
        hd: _hd,
        title: _title.text,
        speaker: _speaker.text,
        audio: DhammaAudioOptions(normalize: _fNormalize, denoise: _fDenoise, trimSilence: _fTrim, fade: _fFade, bell: _fBell),
        srtPath: _srtPath,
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
            _onPct = j.percent;
            _onStage = j.stage;
          });
        }
        if (j.finished) break;
      }
      if (last == null || !last.ok) throw DhammaApiException(last?.error ?? last?.stage ?? 'Colab မှာ ထုတ်မရပါ');
      final name = (last.filename ?? '${dhammaFileName(_title.text, DateTime.now())}.mp4');
      if (mounted) setState(() => _onStage = 'ဖုန်းထဲ ဒေါင်းနေတယ်…');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
      await api.download(id, file, onProgress: (p) {
        if (mounted) setState(() => _onPct = p);
      });
      final base = file.path.split('/').last.replaceAll(RegExp(r'\.mp4$'), '');
      try {
        await RenderChannel.saveToGallery(file.path, base);
        if (mounted) setState(() => _savedNote = 'Colab မှာ ထုတ်ပြီး Gallery ထဲ သိမ်းပြီး ($name)');
      } on PlatformException catch (e) {
        if (e.code == 'use_export') {
          await AudioChannel.export(file.path, '$base.mp4', 'video/mp4');
          if (mounted) setState(() => _savedNote = 'သိမ်းပြီး');
        } else {
          rethrow;
        }
      }
    } on DhammaApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = 'သိမ်းမရပါ: ${e.message}');
    } finally {
      await DhammaChannel.keepScreenOn(false);
      if (mounted) setState(() => _onRunning = false);
    }
  }

  Future<void> _pickAudio() async {
    try {
      final a = await AudioChannel.pickAudio();
      if (a == null) return;
      if (_playing) {
        await AudioChannel.stop();
        _playing = false;
      }
      setState(() {
        _audio = a;
        _done = null;
        _error = null;
        if (_title.text.trim().isEmpty) _title.text = dhammaTitleFromFile(a.name);
      });
    } on PlatformException catch (e) {
      setState(() => _error = 'အသံဖိုင် ဖတ်မရပါ: ${e.message}');
    }
  }

  Future<void> _togglePlay() async {
    final a = _audio;
    if (a == null) return;
    try {
      if (_playing) {
        await AudioChannel.stop();
      } else {
        await AudioChannel.play(a.source);
      }
      setState(() => _playing = !_playing);
    } on PlatformException catch (e) {
      setState(() => _error = 'ဖွင့်မရပါ: ${e.message}');
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final path = await AudioChannel.pickImage();
      if (path == null) return;
      final img = await loadDhammaPhoto(path);
      if (img == null) {
        setState(() => _error = 'ဒီပုံကို ဖတ်မရပါ');
        return;
      }
      setState(() {
        _photoPath = path;
        _photo = img;
        _error = null;
      });
    } on PlatformException catch (e) {
      setState(() => _error = 'ပုံ ဖတ်မရပါ: ${e.message}');
    }
  }

  void _onEvent(RenderEvent e) {
    if (!_running || !mounted) return;
    switch (e) {
      case RenderProgress(:final percent):
        setState(() => _percent = percent);
      case RenderDone():
        _finishRun();
        setState(() {
          _done = e;
          _percent = 100;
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

  Future<void> _export() async {
    final a = _audio;
    if (a == null || _busy) return;
    if (a.durationMs < 1000) {
      setState(() => _error = 'အသံ ၁ စက္ကန့်ထက် တိုနေတယ် — ဖိုင်ကို ပြန်ရွေးပါ');
      return;
    }
    if (_playing) {
      await AudioChannel.stop().catchError((_) {});
      _playing = false;
    }
    setState(() {
      _running = true;
      _percent = 0;
      _error = null;
      _done = null;
      _savedNote = null;
    });
    await _saveDraft();
    try {
      final png = await renderDhammaCardPng(_spec, _photo);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/dhamma_card_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(png, flush: true);
      _cardTmp = f.path;
      final name = dhammaFileName(_title.text, DateTime.now());
      final job = buildDhammaJob(name: name, imagePath: f.path, audioUri: a.source, audioMs: a.durationMs, shape: _shape);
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

  Future<void> _cancel() async {
    try {
      await RenderChannel.cancel();
    } catch (_) {}
  }

  Future<void> _savePng() async {
    try {
      final png = await renderDhammaCardPng(_spec, _photo);
      final name = '${dhammaFileName(_title.text, DateTime.now())}.png';
      await DhammaChannel.saveBytes(Uint8List.fromList(png), name, 'image/png');
      setState(() {
        _savedNote = 'Downloads ထဲ သိမ်းပြီး: $name';
        _error = null;
      });
    } on PlatformException catch (e) {
      setState(() => _error = e.code == 'use_export' ? 'Android 9 နဲ့ အောက်မှာ PNG သိမ်းတာ မရသေးပါ' : 'သိမ်းမရပါ: ${e.message}');
    } catch (e) {
      setState(() => _error = 'သိမ်းမရပါ: $e');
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

  @override
  Widget build(BuildContext context) {
    final a = _audio;
    final aspect = _shape.aspect;
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _busy) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('လုပ်နေတုန်း — အရင် "ရပ်မယ်" ကို နှိပ်ပါ')));
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Dhamma Studio'),
          actions: [
            TextButton(
              key: const ValueKey('dhamma-badge'),
              onPressed: _busy ? null : _serverSheet,
              child: Text(dhammaBadge(_health, checking: _checking), style: const TextStyle(fontSize: 12.5)),
            ),
            IconButton(tooltip: 'ပြန်စစ်', icon: const Icon(Icons.refresh_rounded), onPressed: _busy || _checking ? null : _check),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            const Text('ဖုန်းပေါ်မှာပဲ ဗီဒီယိုထုတ်လို့ရတယ် (Colab၊ အင်တာနက် မလို)။ Colab ချိတ်ထားရင် Drive၊ Auto-SRT၊ 1080p ပါ ရတယ်။ တရားအသံဖိုင်ကို ဖတ်ရုံသာ၊ မပြင်ပါ။', style: TextStyle(color: DfColors.muted, fontSize: 12.5)),
            const SizedBox(height: 10),
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: 300, maxWidth: aspect >= 1 ? double.infinity : 300 * aspect),
                child: AspectRatio(
                  aspectRatio: aspect,
                  child: DecoratedBox(
                    decoration: BoxDecoration(border: Border.all(color: DfColors.line), borderRadius: BorderRadius.circular(6)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: CustomPaint(key: const ValueKey('dhamma-preview'), painter: DhammaCardPainter(_spec, _photo, safeZone: _safe)),
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => setState(() => _safe = !_safe),
                icon: Icon(_safe ? Icons.crop_free : Icons.crop_square, size: 18),
                label: Text(_safe ? 'Safe zone ဖျောက်' : 'Safe zone ပြ'),
              ),
            ),
            _section('၁။ တရားအသံ'),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _pickAudio,
                  icon: const Icon(Icons.audio_file_rounded),
                  label: Text(a == null ? 'အသံဖိုင် ရွေး' : '${a.name.isEmpty ? 'အသံ' : a.name} · ${dhammaDuration(a.durationMs)}', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              if (a != null) IconButton(tooltip: _playing ? 'ရပ်' : 'နားထောင်', onPressed: _busy ? null : _togglePlay, icon: Icon(_playing ? Icons.stop_circle_outlined : Icons.play_circle_outline)),
            ]),
            _section('၂။ နောက်ခံ'),
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (var i = 0; i < dhammaBackdrops.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: _busy ? null : () => setState(() {
                        _backdrop = i;
                        _photo = null;
                        _photoPath = null;
                      }),
                      child: Container(
                        width: 44,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(dhammaBackdrops[i].top), Color(dhammaBackdrops[i].bottom)]),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _photo == null && _backdrop == i ? DfColors.gold : DfColors.line, width: _photo == null && _backdrop == i ? 2 : 1),
                        ),
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickPhoto,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: Text(_photo == null ? 'ဓာတ်ပုံ' : 'ပုံ ပြောင်း'),
                ),
              ]),
            ),
            if (_photo != null) ...[
              Row(children: [
                const Text('ပုံ မှောင်ချင်း', style: TextStyle(fontSize: 12.5, color: DfColors.muted)),
                Expanded(child: Slider(value: _dim, min: 0, max: 0.8, onChanged: _busy ? null : (v) => setState(() => _dim = v))),
              ]),
            ],
            _section('၃။ စာသား'),
            _field(_title, 'ခေါင်းစဉ်', lines: 2),
            _field(_speaker, 'ဟောသူ (ဆရာတော် အမည်)'),
            _field(_footer, 'အောက်ခြေစာ (ချန်နယ်အမည် စသည်)'),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              for (final s in DhammaShape.values) ChoiceChip(label: Text(s.label), selected: _shape == s, onSelected: _busy ? null : (_) => setState(() => _shape = s)),
            ]),
            _section('၄။ ထုတ်'),
            if (a != null) Text('အကြမ်းအားဖြင့် ${(dhammaEstimateBytes(a.durationMs) / 1048576).toStringAsFixed(0)} MB · 720p', style: const TextStyle(color: DfColors.muted, fontSize: 12.5)),
            const SizedBox(height: 8),
            if (_running) ...[
              LinearProgressIndicator(value: _percent <= 0 ? null : _percent / 100),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text('ထုတ်နေတယ် $_percent% — app ကို မပိတ်ပါနဲ့', style: const TextStyle(fontSize: 13))),
                TextButton(onPressed: _cancel, child: const Text('ရပ်မယ်')),
              ]),
            ] else
              Row(children: [
                Expanded(child: FilledButton.icon(onPressed: a == null ? null : _export, icon: const Icon(Icons.movie_creation_outlined), label: const Text('ဗီဒီယို ထုတ်မယ်'))),
                const SizedBox(width: 8),
                OutlinedButton.icon(onPressed: _savePng, icon: const Icon(Icons.image_outlined), label: const Text('PNG')),
              ]),
            ..._onlineCard(a),
            if (_done != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: DfColors.raise, borderRadius: BorderRadius.circular(12), border: Border.all(color: DfColors.ok.withAlpha(120))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ပြီးပါပြီ · ${dhammaDuration(_done!.durationMs)} · ${(_done!.sizeBytes / 1048576).toStringAsFixed(1)} MB', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(onPressed: _saveVideo, icon: const Icon(Icons.download_rounded), label: const Text('Gallery ထဲ သိမ်းမယ်')),
                ]),
              ),
            ],
            if (_savedNote != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_savedNote!, style: const TextStyle(color: DfColors.ok, fontSize: 13))),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: DfColors.danger, fontSize: 13))),
          ],
        ),
      ),
    );
  }


  List<Widget> _onlineCard(AudioFile? a) {
    final have = _driveSel != null || a != null;
    final head = _section('၅။ Colab (Online)');
    if (_health == null) {
      return [
        head,
        const Text('Offline — Colab မချိတ်ရသေးပါ။ အပေါ်ညာက badge ကို နှိပ်ပြီး Colab လိပ်စာ ထည့်ရင် Drive၊ Auto-SRT၊ 1080p၊ အသံ filter တွေ သုံးလို့ရမယ်။', style: TextStyle(color: DfColors.muted, fontSize: 12.5)),
      ];
    }
    final h = _health!;
    return [
      head,
      Text('${h.label} · disk ${h.diskFreeGb.toStringAsFixed(0)} GB လွတ် · တန်းစီ ${h.queue}', style: const TextStyle(color: DfColors.muted, fontSize: 12.5)),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy || !h.driveMounted ? null : _pickDrive,
            icon: const Icon(Icons.cloud_outlined),
            label: Text(_driveSel != null ? 'Drive: ${_driveSel!.name}' : (h.driveMounted ? 'Drive ထဲက အသံ ရွေး' : 'Drive မချိတ်ရသေး'), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        if (_driveSel != null) IconButton(tooltip: 'Drive ရွေးထားတာ ဖြုတ်', onPressed: _busy ? null : () => setState(() => _driveSel = null), icon: const Icon(Icons.close_rounded)),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final l in const [('my', 'မြန်မာ'), ('auto', 'Auto'), ('en', 'English')])
          ChoiceChip(label: Text(l.$2), selected: _lang == l.$1, onSelected: _busy ? null : (_) => setState(() => _lang = l.$1)),
        FilledButton.tonalIcon(onPressed: _busy || !have ? null : _whisper, icon: const Icon(Icons.subtitles_outlined, size: 18), label: const Text('Auto-SRT')),
      ]),
      if (_srtPath != null)
        Row(children: [
          Expanded(child: Text('စာတန်း $_srtCount ကြောင်း အသင့် (ထုတ်ရင် ပါမယ်)', style: const TextStyle(color: DfColors.ok, fontSize: 12.5))),
          TextButton(onPressed: _busy ? null : () => setState(() => _srtPath = null), child: const Text('မထည့်တော့ဘူး')),
        ]),
      const SizedBox(height: 4),
      SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('1080p (မဟုတ်ရင် 720p)'), value: _hd, onChanged: _busy ? null : (v) => setState(() => _hd = v)),
      Wrap(spacing: 8, children: [
        FilterChip(label: const Text('အသံ ညှိ (loudnorm)'), selected: _fNormalize, onSelected: _busy ? null : (v) => setState(() => _fNormalize = v)),
        FilterChip(label: const Text('ဆူညံသံ လျှော့'), selected: _fDenoise, onSelected: _busy ? null : (v) => setState(() => _fDenoise = v)),
        FilterChip(label: const Text('အသံတိတ် ဖြတ်'), selected: _fTrim, onSelected: _busy ? null : (v) => setState(() => _fTrim = v)),
        FilterChip(label: const Text('Fade in/out'), selected: _fFade, onSelected: _busy ? null : (v) => setState(() => _fFade = v)),
        FilterChip(label: const Text('ဘုရားကျောင်းခေါင်းလောင်း'), selected: _fBell, onSelected: _busy ? null : (v) => setState(() => _fBell = v)),
      ]),
      const SizedBox(height: 8),
      if (_onRunning) ...[
        LinearProgressIndicator(value: _onPct <= 0 ? null : _onPct / 100),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: Text('$_onStage $_onPct%', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
          TextButton(onPressed: () => setState(() => _onCancel = true), child: const Text('ရပ်မယ်')),
        ]),
      ] else
        FilledButton.icon(onPressed: _busy || !have ? null : _exportOnline, icon: const Icon(Icons.cloud_upload_outlined), label: const Text('Colab နဲ့ ထုတ်မယ်')),
    ];
  }

  Widget _section(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: DfColors.gold)));

  Widget _field(TextEditingController c, String label, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c,
          enabled: !_busy,
          minLines: 1,
          maxLines: lines,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
        ),
      );
}
