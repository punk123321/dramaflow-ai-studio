import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Android helpers for the Dhamma Studio Hub screen (see native/MainActivity.kt): keep the screen on while the page does
/// long Whisper / FFmpeg work, and save downloads into the phone's Downloads folder.
class DhammaChannel {
  static const _channel = MethodChannel('com.dramaflow.aistudio/media');

  /// Never throws: a missing native part must not break the screen.
  static Future<void> keepScreenOn(bool on) async {
    try {
      await _channel.invokeMethod<bool>('keepScreenOn', {'on': on});
    } catch (_) {}
  }

  /// Hands a web address to Android's download manager (a notification shows the progress; the file lands in Downloads).
  /// The address is used as it is, so a `?pin=` part stays.
  static Future<void> downloadUrl(String url, String name, String mime) =>
      _channel.invokeMethod<void>('downloadUrl', {'url': url, 'name': name, 'mime': mime});

  /// Saves [bytes] into Downloads. Throws a [PlatformException] with code `use_export` on Android 9 and older.
  static Future<String?> saveBytes(Uint8List bytes, String name, String mime) =>
      _channel.invokeMethod<String>('saveBytesToDownloads', {'bytes': bytes, 'name': name, 'mime': mime});

  /// [length] bytes of a picked file (a `content://` link) from [offset], for the upload to Colab. Shorter at the end of the file.
  static Future<Uint8List> readUriChunk(String uri, int offset, int length) async {
    final r = await _channel.invokeMethod<Uint8List>('readUriChunk', {'uri': uri, 'offset': offset, 'length': length});
    return r ?? Uint8List(0);
  }
}
