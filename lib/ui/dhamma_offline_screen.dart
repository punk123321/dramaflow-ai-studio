import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/dhamma_offline.dart';
import '../core/theme.dart';
import '../data/handoff_repo.dart';
import '../platform/audio_channel.dart';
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

  @override
  void initState() {
    super.initState();
    _sub = RenderChannel.events.listen(_onEvent);
    _loadDraft();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _saveDraft();
    if (_playing) AudioChannel.stop().catchError((_) {});
    if (_running) DhammaChannel.keepScreenOn(false);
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
    if (a == null || _running) return;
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
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _running) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ထုတ်နေတုန်း — အရင် "ရပ်မယ်" ကို နှိပ်ပါ')));
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Dhamma (Offline)')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            const Text('ဖုန်းပေါ်မှာပဲ ဗီဒီယိုထုတ် — Colab၊ အင်တာနက် မလိုပါ။ တရားအသံဖိုင်ကို ဖတ်ရုံသာ၊ မပြင်ပါ။', style: TextStyle(color: DfColors.muted, fontSize: 12.5)),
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
                  onPressed: _running ? null : _pickAudio,
                  icon: const Icon(Icons.audio_file_rounded),
                  label: Text(a == null ? 'အသံဖိုင် ရွေး' : '${a.name.isEmpty ? 'အသံ' : a.name} · ${dhammaDuration(a.durationMs)}', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              if (a != null) IconButton(tooltip: _playing ? 'ရပ်' : 'နားထောင်', onPressed: _running ? null : _togglePlay, icon: Icon(_playing ? Icons.stop_circle_outlined : Icons.play_circle_outline)),
            ]),
            _section('၂။ နောက်ခံ'),
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (var i = 0; i < dhammaBackdrops.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: _running ? null : () => setState(() {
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
                  onPressed: _running ? null : _pickPhoto,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: Text(_photo == null ? 'ဓာတ်ပုံ' : 'ပုံ ပြောင်း'),
                ),
              ]),
            ),
            if (_photo != null) ...[
              Row(children: [
                const Text('ပုံ မှောင်ချင်း', style: TextStyle(fontSize: 12.5, color: DfColors.muted)),
                Expanded(child: Slider(value: _dim, min: 0, max: 0.8, onChanged: _running ? null : (v) => setState(() => _dim = v))),
              ]),
            ],
            _section('၃။ စာသား'),
            _field(_title, 'ခေါင်းစဉ်', lines: 2),
            _field(_speaker, 'ဟောသူ (ဆရာတော် အမည်)'),
            _field(_footer, 'အောက်ခြေစာ (ချန်နယ်အမည် စသည်)'),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              for (final s in DhammaShape.values) ChoiceChip(label: Text(s.label), selected: _shape == s, onSelected: _running ? null : (_) => setState(() => _shape = s)),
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

  Widget _section(String t) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: DfColors.gold)));

  Widget _field(TextEditingController c, String label, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: c,
          enabled: !_running,
          minLines: 1,
          maxLines: lines,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
        ),
      );
}
