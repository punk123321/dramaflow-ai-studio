/// Shorts Studio: plain data and helpers (no phone, no server needed, so they are tested).
library;

import 'render_plan.dart';
import 'timeline.dart';

/// One highlight the Colab server found (`POST /find-highlights`).
class HighlightClip {
  const HighlightClip({
    required this.rank,
    required this.startTime,
    required this.duration,
    required this.label,
    required this.viralScore,
    required this.reason,
  });

  final int rank;
  final int startTime;
  final int duration;
  final String label;
  final int viralScore;
  final String reason;

  factory HighlightClip.fromJson(Map<String, dynamic> json) {
    int n(Object? v, int d) => v is num ? v.toInt() : d;
    return HighlightClip(
      rank: n(json['rank'], 1),
      startTime: n(json['start_time'], 0),
      duration: n(json['duration'], 30),
      label: (json['label'] as String?) ?? '',
      viralScore: n(json['viral_score'], 85),
      reason: (json['reason'] as String?) ?? 'AI Peak',
    );
  }
}

/// Title, channel and picture of a YouTube video (for the preview card).
class VideoMetaInfo {
  const VideoMetaInfo({required this.title, required this.author, required this.thumbnailUrl, required this.durationSeconds});

  final String title;
  final String author;
  final String thumbnailUrl;
  final int durationSeconds;
}

class ViralSeoPack {
  const ViralSeoPack({required this.viralTitle, required this.hashtags});

  final String viralTitle;
  final String hashtags;
}

/// The server address the person typed: trimmed, no trailing slashes, `https://` added when missing.
String cleanServerUrl(String url) {
  var u = url.trim().replaceAll(RegExp(r'/+$'), '');
  if (u.isNotEmpty && !RegExp(r'^https?://', caseSensitive: false).hasMatch(u)) u = 'https://$u';
  return u;
}

bool isYoutubeLink(String url) {
  final u = url.toLowerCase();
  return u.contains('youtube.com') || u.contains('youtu.be');
}

/// Platform-specific viral title and hashtags (youtube, reels, tiktok).
ViralSeoPack generateViralSeo(VideoMetaInfo? meta, String langMode, String platform) {
  final baseTitle = (meta?.title ?? 'Insane Highlight Moment').trim();
  final shortTitle = baseTitle.length > 65 ? '${baseTitle.substring(0, 62)}...' : baseTitle;
  final isBurmese = langMode == 'my' || langMode == 'en_to_my';

  final viralTitle = isBurmese ? '🔥 $shortTitle | မကြည့်ရင်နောင်တရမယ်!' : '🔥 $shortTitle — Wait till the end!';

  final cleanAuthor = (meta?.author ?? '').replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();

  final platformTags = switch (platform) {
    'reels' => ['#reels', '#fbreels', '#facebookreels', '#viralreels'],
    'tiktok' => ['#tiktok', '#fyp', '#foryou', '#foryoupage', '#viral'],
    _ => ['#shorts', '#youtubeshorts', '#viralshorts', '#trending'],
  };

  final tagList = <String>[
    ...platformTags,
    if (isBurmese) '#myanmar',
    if (isBurmese) '#myanmarviral',
    if (cleanAuthor.isNotEmpty) '#$cleanAuthor',
  ];
  return ViralSeoPack(viralTitle: viralTitle, hashtags: tagList.join(' '));
}

/// The Quick Local job: a 9:16 piece of the person's own video, made by the phone's renderer (Media3).
/// [sourceMs] is the length of the video (0 = unknown). The original file is only read.
Map<String, Object?> buildLocalShortJob({
  required String name,
  required String videoUri,
  required double aspect,
  required int sourceMs,
  required int startSeconds,
  required int durationSeconds,
  required bool blurBackground,
}) {
  var s = startSeconds * 1000;
  if (sourceMs > 0 && s >= sourceMs) s = 0;
  var e = s + durationSeconds.clamp(1, 600) * 1000;
  if (sourceMs > 0 && e > sourceMs) e = sourceMs;
  return buildRenderJob(
    name: name,
    videoUri: videoUri,
    timeline: Timeline(pieces: [VideoPiece(s, e)], originalVolume: 1.0, burnSubtitles: false),
    sourceSubtitles: const [],
    settings: RenderSettings(height: 1080, ratio: OutRatio.r9x16, fill: blurBackground ? FillMode.blur : FillMode.crop),
    aspect: aspect > 0 ? aspect : 16 / 9,
  );
}
