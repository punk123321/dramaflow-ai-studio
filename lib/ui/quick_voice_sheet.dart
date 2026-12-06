import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/segments.dart' show formatTime;
import '../core/theme.dart';
import '../platform/audio_channel.dart';

/// Where a quick voice came from.
enum QuickVoiceKind { tts, mic, imported }

/// The one clip the person chose to use.
class QuickVoiceResult {
  const QuickVoiceResult({
    required this.source,
    required this.label,
    required this.durationMs,
    required this.sizeBytes,
    required this.kind,
  });

  /// File path (made by the app) or content link (imported by the person).
  final String source;
  final String label;
  final int durationMs;
  final int sizeBytes;
  final QuickVoiceKind kind;
}

/// A small sheet that can be opened from any screen: type text and speak it (phone TTS), record with the microphone, or
/// pick an audio file. Returns the chosen clip, or null when closed without using one. Clips made here and not used are deleted.
/// No Gemini / Edge TTS / script splitting here — that stays in the Audio step.
Future<QuickVoiceResult?> showQuickVoiceSheet(
  BuildContext context, {
  String initialText = '',
  String title = 'TTS / အသံ',
}) {
  return showModalBottomSheet<QuickVoiceResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: DfColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => QuickVoiceSheet(initialText: initialText, title: title),
  );
}

class QuickVoiceSheet extends StatefulWidget {
  const QuickVoiceSheet({super.key, this.initialText = '', this.title = 'TTS / အသံ'});

  final String initialText;
  final String title;

  @override
  State<QuickVoiceSheet> createState() => _QuickVoiceSheetState();
}

class _QuickVoiceSheetState extends State<QuickVoiceSheet> {
  late final TextEditingController _text = TextEditingController(text: widget.initialText);
  StreamSubscription<void>? _ended;

  double _rate = 1.0;
  bool _busy = false; // making speech
  bool _recording = false;
  bool _playing = false;
  bool _used = false;

  AudioFile? _clip;
  QuickVoiceKind? _kind;
  String? _msg;
  bool _msgError = false;

  @override
  void initState() {
    super.initState();
    _ended = AudioChannel.playbackEnded.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _ended?.cancel();
    _text.dispose();
    // The sheet can be closed at any moment: stop the sound, stop a running recording, and remove a clip nobody used.
    if (_playing) AudioChannel.stop().catchError((_) {});
    if (_recording) {
      AudioChannel.recordStop().then((f) => AudioChannel.deleteFile(f.source)).catchError((_) {});
    } else {
      _discardClip();
    }
    super.dispose();
  }

  void _say(String m, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _msg = m;
      _msgError = error;
    });
  }

  String _explain(Object e) {
    if (e is PlatformException) {
      switch (e.code) {
        case 'no_burmese':
          return 'ဒီဖုန်းမှာ မြန်မာအသံ မထည့်ထားပါ။ Settings → Text-to-speech မှာ မြန်မာအသံ ထည့်ပါ၊ ဒါမှမဟုတ် Mic/ဖိုင်ကို သုံးပါ။';
        case 'no_engine':
          return 'ဖုန်းမှာ Text-to-speech engine မရှိ/မဖွင့်ထားပါ။';
        case 'no_permission':
          return 'မိုက်ခရိုဖုန်း ခွင့်ပြုချက် မပေးထားပါ။ Settings → Apps မှာ ပေးပါ။';
        case 'too_short':
          return 'အသံသွင်းချိန် တိုလွန်းတယ်။ ပြန်စမ်းပါ။';
        case 'busy':
          return 'လုပ်နေဆဲပါ။ ခဏစောင့်ပါ။';
        case 'too_long':
          return 'စာသားရှည်လွန်းတယ်။ အပိုင်းခွဲပြီး အဆင့် ၃ ကနေ ထုတ်ပါ။';
      }
      return e.message ?? e.code;
    }
    return '$e';
  }

  /// Removes the current clip's file when the app made it (a picked file belongs to the person and is never touched).
  void _discardClip() {
    final c = _clip;
    if (c != null && !_used && _kind != QuickVoiceKind.imported) {
      AudioChannel.deleteFile(c.source).catchError((_) {});
    }
    _clip = null;
    _kind = null;
  }

  Future<void> _stopSound() async {
    if (!_playing) return;
    _playing = false;
    try {
      await AudioChannel.stop();
    } catch (_) {}
  }

  void _setClip(AudioFile f, QuickVoiceKind k) {
    _discardClip();
    setState(() {
      _clip = f;
      _kind = k;
      _playing = false;
    });
  }

  Future<void> _speak() async {
    if (_busy || _recording) return;
    final text = _text.text.trim();
    if (text.isEmpty) {
      _say('စာသား အရင်ရိုက်ထည့်ပါ။', error: true);
      return;
    }
    await _stopSound();
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final f = await AudioChannel.synthesize(text, 'quick_${DateTime.now().millisecondsSinceEpoch}', rate: _rate);
      if (!mounted) {
        AudioChannel.deleteFile(f.source).catchError((_) {});
        return;
      }
      _setClip(f, QuickVoiceKind.tts);
      _say('အသံထုတ်ပြီး (${formatTime(f.durationMs)})');
    } catch (e) {
      _say(_explain(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleMic() async {
    if (_busy) return;
    if (_recording) {
      try {
        final f = await AudioChannel.recordStop();
        if (!mounted) {
          AudioChannel.deleteFile(f.source).catchError((_) {});
          return;
        }
        setState(() => _recording = false);
        _setClip(f, QuickVoiceKind.mic);
        // "■ ရပ်ပြီး သုံးမယ်": stopping the recording uses it at once.
        await _use();
      } catch (e) {
        if (mounted) setState(() => _recording = false);
        _say(_explain(e), error: true);
      }
      return;
    }
    await _stopSound();
    try {
      await AudioChannel.recordStart('quick_${DateTime.now().millisecondsSinceEpoch}');
      if (!mounted) {
        AudioChannel.recordStop().then((f) => AudioChannel.deleteFile(f.source)).catchError((_) {});
        return;
      }
      setState(() {
        _recording = true;
        _msg = null;
      });
      _say('အသံသွင်းနေတယ်။ ပြီးရင် "ရပ်ပြီး သုံးမယ်" ကို နှိပ်ပါ။');
    } catch (e) {
      _say(_explain(e), error: true);
    }
  }

  Future<void> _pickFile() async {
    if (_busy || _recording) return;
    await _stopSound();
    try {
      final f = await AudioChannel.pickAudio();
      if (f == null || !mounted) return;
      _setClip(f, QuickVoiceKind.imported);
      _say('ဖိုင်ယူပြီး (${formatTime(f.durationMs)})');
    } catch (e) {
      _say(_explain(e), error: true);
    }
  }

  Future<void> _togglePlay() async {
    final c = _clip;
    if (c == null) return;
    try {
      if (_playing) {
        await AudioChannel.stop();
        if (mounted) setState(() => _playing = false);
      } else {
        await AudioChannel.play(c.source);
        if (mounted) setState(() => _playing = true);
      }
    } catch (e) {
      _say('ဖွင့်လို့မရပါ။ ဖိုင်ရွှေ့/ဖျက်ထားလား စစ်ပါ။ (${_explain(e)})', error: true);
      if (mounted) setState(() => _playing = false);
    }
  }

  Future<void> _use() async {
    final c = _clip;
    final k = _kind;
    if (c == null || k == null) return;
    await _stopSound();
    if (!mounted) return;
    _used = true;
    final label = switch (k) {
      QuickVoiceKind.tts => 'TTS',
      QuickVoiceKind.mic => 'Mic',
      QuickVoiceKind.imported => c.name.isEmpty ? 'ဖိုင်' : c.name,
    };
    Navigator.of(context).pop(QuickVoiceResult(source: c.source, label: label, durationMs: c.durationMs, sizeBytes: c.sizeBytes, kind: k));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final clip = _clip;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text(widget.title, style: const TextStyle(color: DfColors.ink, fontSize: 17, fontWeight: FontWeight.w800))),
                IconButton(
                  tooltip: 'ပိတ်',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded, color: DfColors.muted),
                ),
              ]),
              const SizedBox(height: 6),
              TextField(
                key: const Key('quickVoiceText'),
                controller: _text,
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(color: DfColors.ink),
                decoration: InputDecoration(
                  hintText: 'ပြောစေချင်တဲ့ စာသား…',
                  hintStyle: const TextStyle(color: DfColors.muted),
                  filled: true,
                  fillColor: DfColors.raise,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: DfColors.line)),
                ),
              ),
              Row(children: [
                const Text('အမြန်နှုန်း', style: TextStyle(color: DfColors.muted, fontSize: 12)),
                Expanded(
                  child: Slider(
                    key: const Key('quickVoiceRate'),
                    value: _rate,
                    min: 0.7,
                    max: 1.3,
                    divisions: 12,
                    label: '${_rate.toStringAsFixed(2)}x',
                    activeColor: DfColors.accent,
                    onChanged: (_busy || _recording) ? null : (v) => setState(() => _rate = v),
                  ),
                ),
                SizedBox(width: 40, child: Text('${_rate.toStringAsFixed(1)}x', style: const TextStyle(color: DfColors.ink, fontSize: 12))),
              ]),
              FilledButton.icon(
                key: const Key('quickVoiceSpeak'),
                onPressed: (_busy || _recording) ? null : _speak,
                style: FilledButton.styleFrom(backgroundColor: DfColors.accent, foregroundColor: DfColors.onAccent),
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: DfColors.onAccent))
                    : const Icon(Icons.record_voice_over_rounded),
                label: Text(_busy ? 'ထုတ်နေတယ်…' : 'အသံထုတ်မယ်'),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('quickVoiceMic'),
                    onPressed: _busy ? null : _toggleMic,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _recording ? DfColors.danger : DfColors.ink,
                      side: BorderSide(color: _recording ? DfColors.danger : DfColors.line),
                    ),
                    child: Text(_recording ? '■ ရပ်ပြီး သုံးမယ်' : '● အသံသွင်းမယ်'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('quickVoiceFile'),
                    onPressed: (_busy || _recording) ? null : _pickFile,
                    style: OutlinedButton.styleFrom(foregroundColor: DfColors.ink, side: const BorderSide(color: DfColors.line)),
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: const Text('ဖိုင်ရွေး'),
                  ),
                ),
              ]),
              if (_msg != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_msg!, key: const Key('quickVoiceMsg'), style: TextStyle(color: _msgError ? DfColors.danger : DfColors.ok, fontSize: 12.5)),
                ),
              if (clip != null && !_recording) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  decoration: BoxDecoration(color: DfColors.raise, borderRadius: BorderRadius.circular(12), border: Border.all(color: DfColors.line)),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        '${switch (_kind) { QuickVoiceKind.tts => 'TTS', QuickVoiceKind.mic => 'Mic', _ => clip.name.isEmpty ? 'ဖိုင်' : clip.name }} · ${formatTime(clip.durationMs)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: DfColors.ink, fontSize: 13),
                      ),
                    ),
                    TextButton(key: const Key('quickVoicePlay'), onPressed: _togglePlay, child: Text(_playing ? '■ ရပ်' : '▶ နားထောင်')),
                  ]),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  key: const Key('quickVoiceUse'),
                  onPressed: _use,
                  style: FilledButton.styleFrom(backgroundColor: DfColors.ok, foregroundColor: Colors.black),
                  child: const Text('ဒီအသံကို သုံးမယ်'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
