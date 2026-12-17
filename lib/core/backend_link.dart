/// ONE address for every Colab backend. The all-in-one notebook's gateway gives a single `https://….trycloudflare.com#TOKEN`;
/// the News Video, Shorts Studio and Dhamma Studio addresses are all that same address (News and Shorts behind a prefix).
library;

import 'news_video.dart';

class BackendLink {
  const BackendLink({required this.base, required this.token});

  /// `https://xxxx.trycloudflare.com` (no trailing slash, no prefix).
  final String base;
  final String token;

  /// Recap / Creator Studio / Nursery / Colab render (the DramaFlow server answers at the root).
  String get recapUrl => base;

  /// News Video (the gateway sends `/news/...` to the News server with the prefix removed). It uses the same token.
  String get newsUrl => '$base/news';

  /// Shorts Studio (`/shorts/...`).
  String get shortsUrl => '$base/shorts';

  /// Recap to Recap server (`/r2r/...`; the gateway removes the prefix, so the server still sees `/api/recap-to-recap/...`).
  String get r2rUrl => '$base/r2r';

  /// Original Recap Studio server (`/orig/...`; the gateway removes the prefix, so the server still sees `/api/original-recap/...`).
  String get originalUrl => '$base/orig';

  /// Dhamma Studio Hub (the gateway answers `/`, `/api/...` and `/assets/...` with it).
  String get dhammaUrl => base;
}

/// Reads what the Launcher prints (`URL#TOKEN`). A `/news`, `/shorts`, `/r2r` or `/orig` tail is cut off, so pasting the wrong line still gives
/// the one address. Null when there is no usable web address or no token.
BackendLink? parseBackendLink(String text) {
  final c = parseConnect(text);
  if (c == null || c.token.isEmpty) return null;
  var base = c.url;
  for (final tail in const ['/news', '/shorts', '/r2r', '/orig']) {
    if (base.endsWith(tail)) base = base.substring(0, base.length - tail.length);
  }
  return BackendLink(base: base, token: c.token);
}

/// Which of the six servers behind the one address answered.
class BackendStatus {
  const BackendStatus({this.recap = false, this.news = false, this.shorts = false, this.dhamma = false, this.r2r = false, this.original = false});
  final bool recap;
  final bool news;
  final bool shorts;
  final bool dhamma;
  final bool r2r;
  final bool original;
  int get count => [recap, news, shorts, dhamma, r2r, original].where((x) => x).length;
}
