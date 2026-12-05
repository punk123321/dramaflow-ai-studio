import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/shorts.dart';
import '../core/shorts.dart' as core;
import 'render_channel.dart';

export '../core/shorts.dart' show VideoMetaInfo, ViralSeoPack;

/// Quick Local mode: the preview card, the viral title and the 9:16 cut, all on the phone.
/// The 9:16 cut is made by the app's own Media3 renderer (no ffmpeg package). The original video is only read.
class LocalShortsService {
  /// Title, channel and picture of a YouTube link (YouTube's public oEmbed page, no key). Null when it cannot be read.
  Future<VideoMetaInfo?> fetchVideoInfo(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final api = Uri.https('www.youtube.com', '/oembed', {'url': url.trim(), 'format': 'json'});
      final req = await client.getUrl(api);
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final m = jsonDecode(await res.transform(utf8.decoder).join());
      if (m is! Map || m['title'] is! String) return null;
      return VideoMetaInfo(
        title: m['title'] as String,
        author: (m['author_name'] as String?) ?? '',
        thumbnailUrl: (m['thumbnail_url'] as String?) ?? '',
        durationSeconds: 0,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  ViralSeoPack generateViralSeo(VideoMetaInfo? meta, String langMode, String platform) => core.generateViralSeo(meta, langMode, platform);

  /// Cuts [duration] seconds from [startTime] of the video at [videoUri] into a 1080x1920 MP4 and returns its path.
  Future<String> processLocalShort({
    required String videoUri,
    required double aspect,
    required int sourceMs,
    required int startTime,
    required int duration,
    required String framing, // "center_crop" or "blur_bg"
    required void Function(String stage, double progress) onStatus,
  }) async {
    final name = 'shorts_${DateTime.now().millisecondsSinceEpoch}';
    final job = buildLocalShortJob(
      name: name,
      videoUri: videoUri,
      aspect: aspect,
      sourceMs: sourceMs,
      startSeconds: startTime,
      durationSeconds: duration,
      blurBackground: framing == 'blur_bg',
    );
    final done = Completer<String>();
    final sub = RenderChannel.events.listen((e) {
      if (done.isCompleted) return;
      switch (e) {
        case RenderProgress(:final percent):
          onStatus('Rendering 9:16 on device...', 0.2 + percent.clamp(0, 100) / 100 * 0.8);
        case RenderDone(:final path):
          done.complete(path);
        case RenderFailed(:final message):
          done.completeError(Exception('Render မအောင်မြင်ပါ: $message'));
        case RenderCanceled():
          done.completeError(Exception('ရပ်လိုက်ပါပြီ'));
      }
    });
    try {
      onStatus('Starting on-device render...', 0.1);
      await RenderChannel.start(job);
      final path = await done.future;
      onStatus('Completed!', 1.0);
      return path;
    } finally {
      await sub.cancel();
    }
  }

  void dispose() {}
}
