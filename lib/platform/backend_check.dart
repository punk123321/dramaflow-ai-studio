import 'dart:io';

import '../core/backend_link.dart';

/// Asks the six servers behind the one address whether they are up (their own `health` pages). Never throws.
Future<BackendStatus> checkBackendLink(BackendLink l, {Duration timeout = const Duration(seconds: 8)}) async {
  Future<bool> ok(String url) async {
    final c = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await c.getUrl(Uri.parse(url));
      final res = await req.close().timeout(timeout);
      await res.drain<void>();
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      c.close(force: true);
    }
  }

  final r = await Future.wait([
    ok('${l.recapUrl}/health'),
    ok('${l.newsUrl}/health'),
    ok('${l.shortsUrl}/health'),
    ok('${l.dhammaUrl}/api/health'),
    ok('${l.r2rUrl}/health'),
    ok('${l.originalUrl}/health'),
  ]);
  return BackendStatus(recap: r[0], news: r[1], shorts: r[2], dhamma: r[3], r2r: r[4], original: r[5]);
}
