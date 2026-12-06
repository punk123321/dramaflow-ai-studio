import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../core/recap_to_recap.dart';

/// A YouTube video saved on the phone, with what is needed to write the recap about it.
class OfflineDownload {
  const OfflineDownload({
    required this.videoPath,
    required this.resolutionLabel,
    required this.title,
    required this.durationSec,
    required this.transcript,
    required this.hasSound,
  });

  final String videoPath;
  final String resolutionLabel;
  final String title;
  final double durationSec;

  /// `[12.0s - 15.5s] text` lines (empty when the video has no captions).
  final String transcript;

  /// True when the file has its own sound (a muxed stream); the video-only picture has none.
  final bool hasSound;
}

/// Offline mode: no server. Downloads from YouTube on the phone (youtube_explode_dart).
/// Only the person's own use; the original file of the other creator is not touched.
class OfflineYouTubeDownloader {
  /// [keepOriginalSound]: take a stream that has its own sound (YouTube gives these up to about 720p);
  /// otherwise the best picture-only MP4 up to [maxHeight] (the narration is the only sound).
  Future<OfflineDownload> download({
    required String youtubeUrl,
    bool keepOriginalSound = false,
    int maxHeight = 1080,
    void Function(double progress, String status)? onProgress,
  }) async {
    final yt = YoutubeExplode();
    try {
      onProgress?.call(0.03, 'Video အချက်အလက် ယူနေတယ်…');
      final video = await yt.videos.get(youtubeUrl);
      final manifest = await yt.videos.streamsClient.getManifest(video.id);

      StreamInfo? chosen;
      var label = '';
      var sound = false;

      final muxed = manifest.muxed.where((s) => s.container.name.toLowerCase() == 'mp4' && s.videoResolution.height <= maxHeight).toList()
        ..sort((a, b) => b.videoResolution.height.compareTo(a.videoResolution.height));
      final videoOnly = manifest.videoOnly.where((s) => s.container.name.toLowerCase() == 'mp4' && s.videoResolution.height <= maxHeight).toList()
        ..sort((a, b) {
          final h = b.videoResolution.height.compareTo(a.videoResolution.height);
          return h != 0 ? h : b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond);
        });

      if (keepOriginalSound && muxed.isNotEmpty) {
        chosen = muxed.first;
        label = '${muxed.first.videoResolution.height}p (အသံပါ)';
        sound = true;
      } else if (videoOnly.isNotEmpty) {
        chosen = videoOnly.first;
        label = '${videoOnly.first.videoResolution.height}p (ပုံသက်သက်)';
      } else if (muxed.isNotEmpty) {
        chosen = muxed.first;
        label = '${muxed.first.videoResolution.height}p (အသံပါ)';
        sound = true;
      } else if (manifest.muxed.isNotEmpty) {
        final m = manifest.muxed.withHighestBitrate();
        chosen = m;
        label = '${m.videoResolution.height}p (အသံပါ)';
        sound = true;
      }
      if (chosen == null) throw Exception('ဒီ video အတွက် MP4 stream မတွေ့ပါ');

      final dir = await getApplicationDocumentsDirectory();
      final saveDir = Directory('${dir.path}/dramaflow_offline_downloads');
      if (!await saveDir.exists()) await saveDir.create(recursive: true);
      final file = File('${saveDir.path}/yt_${video.id.value}_${sound ? 'av' : 'v'}.mp4');

      await _save(yt, chosen, file, 0.06, 0.92, 'Video ($label)', onProgress);

      onProgress?.call(0.94, 'စာတန်း (captions) ယူနေတယ်…');
      final transcript = await _captions(yt, video.id);

      onProgress?.call(1.0, 'ဒေါင်းလုဒ် ပြီးပါပြီ ($label)');
      return OfflineDownload(
        videoPath: file.path,
        resolutionLabel: label,
        title: video.title,
        durationSec: (video.duration?.inSeconds ?? 0).toDouble(),
        transcript: transcript,
        hasSound: sound,
      );
    } on YoutubeExplodeException catch (e) {
      throw Exception('YouTube က ဒေါင်းခွင့် မပေးပါ: ${e.message}');
    } on SocketException catch (e) {
      throw Exception('Internet မရပါ: ${e.message}');
    } finally {
      yt.close();
    }
  }

  Future<String> _captions(YoutubeExplode yt, VideoId id) async {
    try {
      final tracks = (await yt.videos.closedCaptions.getManifest(id)).tracks;
      if (tracks.isEmpty) return '';
      final track = tracks.firstWhere((t) => t.language.code.startsWith('en') || t.language.code.startsWith('my'), orElse: () => tracks.first);
      final captions = await yt.videos.closedCaptions.get(track);
      final b = StringBuffer();
      for (final c in captions.captions) {
        final text = c.text.replaceAll('\n', ' ').trim();
        if (text.isEmpty) continue;
        b.writeln('[${(c.offset.inMilliseconds / 1000).toStringAsFixed(1)}s - ${((c.offset + c.duration).inMilliseconds / 1000).toStringAsFixed(1)}s] $text');
      }
      return b.toString().trim();
    } catch (_) {
      // Captions are optional: the person can paste notes instead.
      return '';
    }
  }

  Future<void> _save(
    YoutubeExplode yt,
    StreamInfo info,
    File out,
    double from,
    double to,
    String label,
    void Function(double progress, String status)? onProgress,
  ) async {
    final total = info.size.totalBytes;
    var got = 0;
    final sink = out.openWrite();
    try {
      await for (final chunk in yt.videos.streamsClient.get(info)) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          final mb = (got / 1048576).toStringAsFixed(1);
          final tb = (total / 1048576).toStringAsFixed(1);
          onProgress?.call((from + got / total * (to - from)).clamp(from, to).toDouble(), '$label: $mb / $tb MB');
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }
}

/// The text to copy into Gemini for a downloaded video (captions or the notes).
String offlineSourceNotes(OfflineDownload d) {
  final head = 'Title: ${d.title}\nLength: ${formatRecapTime(d.durationSec)}';
  return d.transcript.isEmpty ? head : '$head\n\n${d.transcript}';
}
