// Text -> 24 kHz mono WAV with Nara Mini v1 on the phone: the Dart frontend makes phoneme tokens, the native engine
// (native/NaraMiniTtsEngine.kt, onnxruntime-android) runs encoder + decoder. The WAV goes to <app files>/audio/ like the system-TTS
// files, so the Media3 render engine and AudioChannel.deleteFile treat it the same.
//
// Nara Mini v1 © Nara contributors, https://naraaudio.app — Apache License 2.0.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/nara/nara_frontend.dart';
import '../core/nara/nara_voice.dart';
import 'audio_channel.dart';
import 'nara_mini_model_manager.dart';
import 'nara_tts_channel.dart';

/// The text has nothing Nara can say offline (for example only English words).
class NaraNoSpeechException implements Exception {
  const NaraNoSpeechException();
  @override
  String toString() => 'မြန်မာစာ မပါလို့ Offline အသံ မထုတ်နိုင်ပါ (English စာလုံးတွေကို Offline မှာ မဖတ်နိုင်သေးပါ)';
}

class NaraMiniTts {
  NaraMiniTts({
    NaraMiniModelManager? manager,
    NaraEngine? engine,
    NaraFrontend? frontend,
    Future<String> Function(String name)? outputPathFor,
  })  : manager = manager ?? NaraMiniModelManager.instance,
        engine = engine ?? const NaraTtsChannel(),
        _frontend = frontend ?? NaraFrontend.instance,
        _outputPathFor = outputPathFor ?? _defaultOutput;

  final NaraMiniModelManager manager;
  final NaraEngine engine;
  final NaraFrontend _frontend;
  final Future<String> Function(String name) _outputPathFor;

  static Future<String> _defaultOutput(String name) async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'audio'));
    await dir.create(recursive: true);
    return p.join(dir.path, '${safeName(name)}.wav');
  }

  static String safeName(String name) => name.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');

  Future<bool> isReady(NaraVoice voice) => manager.isInstalled(voice);

  /// Gives the memory of the loaded voices back (after a render). Never throws.
  Future<void> release() async {
    try {
      await engine.release();
    } catch (_) {}
  }

  /// [rate] is the speaking speed (1.0 normal). Throws [NaraNotInstalledException] when the voice is not downloaded
  /// and [NaraNoSpeechException] when the text has no Burmese to say.
  Future<AudioFile> speak(String text, String name, {required NaraVoice voice, double rate = 1.0}) async {
    final meta = await manager.loadMeta(voice);
    final pieces = _frontend.plan(text, meta.vocab, meta.centers);
    if (pieces.isEmpty) throw const NaraNoSpeechException();
    final dir = await manager.voiceDir(voice);
    final out = await _outputPathFor(name);
    final speed = rate.clamp(0.5, 2.0).toDouble();
    final wav = await engine.synthesizeToWav(
      NaraRequest(voice: voice.id, modelDir: dir.path, text: text, pieces: pieces, speed: speed, outputPath: out),
    );
    return AudioFile(source: wav.path, durationMs: wav.durationMs, sizeBytes: wav.sizeBytes, name: name);
  }
}
