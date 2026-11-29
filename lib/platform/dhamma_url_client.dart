import 'dart:convert';
import 'dart:io';

import '../core/dhamma.dart';
import '../core/news_video.dart';

/// Asks the person's DramaFlow backend (the address and token already saved for the other modules) where the Dhamma Studio
/// Hub that runs next to it can be reached, so that address does not have to be pasted by hand. Returns null when there is
/// no backend saved, it does not answer, it is an older backend without `/dhamma/url`, or Dhamma is not running there.
Future<String?> fetchDhammaUrl(NewsVideoSettings s, {Duration timeout = const Duration(seconds: 8)}) async {
  if (!s.ready) return null;
  final c = HttpClient()..connectionTimeout = timeout;
  try {
    final req = await c.getUrl(Uri.parse('${s.url}/dhamma/url'));
    req.headers.set('x-app-token', s.token);
    final resp = await req.close().timeout(timeout);
    final body = await resp.transform(utf8.decoder).join();
    if (resp.statusCode != 200) return null;
    return parseDhammaUrlReply(body);
  } catch (_) {
    return null;
  } finally {
    c.close(force: true);
  }
}
