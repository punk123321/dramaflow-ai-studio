// Offline narration routing: Nara Mini v1 first; the phone's own text-to-speech only when the Nara voice is not downloaded
// (or Nara fails on this phone). When neither can speak, the error says what to do instead of a dead end.
import 'package:flutter/services.dart';

import '../core/nara/nara_voice.dart';
import 'audio_channel.dart';
import 'nara_mini_model_manager.dart';
import 'nara_mini_tts.dart';

enum SpeechEngineUsed { nara, system }

/// Nara is not downloaded and the phone has no Burmese voice either: the screen shows the download button.
class NaraDownloadNeededException implements Exception {
  NaraDownloadNeededException(this.voice, {this.systemError});
  final NaraVoice voice;
  final String? systemError;

  String get message =>
      'Offline မြန်မာအသံ မရှိသေးပါ — "Download Offline Burmese Voice (Nara Mini v1)" ကို နှိပ်ပြီး တစ်ခါဆွဲထားပါ (ပြီးရင် အင်တာနက်မလိုတော့ပါ)';
  @override
  String toString() => message;
}

typedef SystemSpeak = Future<AudioFile> Function(String text, String name, double rate, double pitch);

class OfflineSpeech {
  OfflineSpeech({NaraMiniTts? nara, SystemSpeak? system, this.onEngine})
      : _nara = nara ?? NaraMiniTts(),
        _system = system ?? _defaultSystem;

  /// One shared router for the app.
  static final OfflineSpeech instance = OfflineSpeech();

  final NaraMiniTts _nara;
  final SystemSpeak _system;

  /// Tells which engine made the last clip (for a status line).
  final void Function(SpeechEngineUsed used)? onEngine;

  static Future<AudioFile> _defaultSystem(String text, String name, double rate, double pitch) =>
      AudioChannel.synthesize(text, name, rate: rate, pitch: pitch);

  /// Frees the ONNX memory after a render.
  Future<void> release() => _nara.release();

  Future<AudioFile> speak(String text, String name, {required NaraVoice voice, double rate = 1.0, double pitch = 1.0}) async {
    String? naraError;
    if (await _nara.isReady(voice)) {
      try {
        final f = await _nara.speak(text, name, voice: voice, rate: rate);
        onEngine?.call(SpeechEngineUsed.nara);
        return f;
      } on NaraNoSpeechException {
        rethrow; // the system voice could not read English any better: say so
      } on PlatformException catch (e) {
        naraError = 'Nara: ${e.message ?? e.code}';
      } on NaraNotInstalledException {
        naraError = null; // removed between the check and now
      } catch (e) {
        naraError = 'Nara: $e';
      }
    }
    try {
      final f = await _system(text, name, rate, pitch);
      onEngine?.call(SpeechEngineUsed.system);
      return f;
    } on PlatformException catch (e) {
      if (naraError != null) {
        // Nara is installed but failed, and the system voice cannot help: the real reason first.
        throw Exception('$naraError — ဖုန်း Text-to-speech လည်း မရပါ (${e.message ?? e.code})');
      }
      throw NaraDownloadNeededException(voice, systemError: e.message ?? e.code);
    }
  }
}
