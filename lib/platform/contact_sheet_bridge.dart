import 'package:flutter/services.dart';

/// Makes a timestamped contact sheet (a grid of frames) of a video on the phone: ContactSheetHelper.kt.
/// The picture helps Gemini see faces and action when it writes the story (the person attaches it in the chat).
class ContactSheetBridge {
  ContactSheetBridge({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('com.dramaflow.ai/offline_tools');

  final MethodChannel _channel;

  /// [video] is a `content://`, `file://` link or a file path. Returns the JPEG path (in the app's cache).
  /// Throws [PlatformException] when the video cannot be read.
  Future<String> generate({required String video, int cols = 4, int rows = 4}) async {
    final path = await _channel.invokeMethod<String>('generateContactSheet', {'videoPath': video, 'cols': cols, 'rows': rows});
    if (path == null || path.isEmpty) throw PlatformException(code: 'contact_sheet_failed', message: 'ပုံ မထွက်ပါ');
    return path;
  }
}
