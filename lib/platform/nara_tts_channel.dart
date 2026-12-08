import 'package:flutter/services.dart';

import '../core/nara/nara_frontend.dart';

class NaraWav {
  const NaraWav({required this.path, required this.durationMs, required this.sizeBytes});
  final String path;
  final int durationMs;
  final int sizeBytes;
}

/// What the native engine is asked for: phoneme token ids (the Dart frontend did the text -> phonemes work), the voice folder and where to write.
class NaraRequest {
  const NaraRequest({
    required this.voice,
    required this.modelDir,
    required this.text,
    required this.pieces,
    required this.speed,
    required this.outputPath,
  });
  final String voice;
  final String modelDir;
  final String text;
  final List<NaraPiece> pieces;
  final double speed;
  final String outputPath;
}

/// The ONNX side. Replaceable in tests.
abstract class NaraEngine {
  Future<NaraWav> synthesizeToWav(NaraRequest request);

  /// Frees what the engine keeps in memory (the loaded ONNX sessions).
  Future<void> release() async {}
}

/// MethodChannel `com.dramaflow.ai/nara_tts` -> native/NaraMiniTtsEngine.kt (onnxruntime-android).
class NaraTtsChannel implements NaraEngine {
  const NaraTtsChannel();
  static const _channel = MethodChannel('com.dramaflow.ai/nara_tts');

  @override
  Future<NaraWav> synthesizeToWav(NaraRequest r) async {
    final m = await _channel.invokeMapMethod<String, Object?>('synthesizeToWav', {
      'text': r.text,
      'speaker': r.voice,
      'speed': r.speed,
      'outputPath': r.outputPath,
      'modelDir': r.modelDir,
      'tokens': [for (final p in r.pieces) p.tokens],
      'styleIndexes': [for (final p in r.pieces) p.styleIndex],
    });
    return NaraWav(
      path: (m?['path'] as String?) ?? r.outputPath,
      durationMs: (m?['durationMs'] as num).toInt(),
      sizeBytes: (m?['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }

  /// SHA-256 (hex) of a file, streamed natively (Dart has no SHA-256 in the SDK).
  static Future<String> sha256(String path) async => (await _channel.invokeMethod<String>('sha256', {'path': path}))!;

  /// Frees the loaded ONNX sessions (memory) — after a render.
  @override
  Future<void> release() => _channel.invokeMethod('release');
}
