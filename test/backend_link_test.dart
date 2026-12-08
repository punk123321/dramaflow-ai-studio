import 'dart:io';

import 'package:aistudio/core/backend_link.dart';
import 'package:aistudio/core/news_video.dart';
import 'package:aistudio/data/app_db.dart';
import 'package:aistudio/data/backend_link_repo.dart';
import 'package:aistudio/data/handoff_repo.dart';
import 'package:aistudio/data/news_video_repo.dart';
import 'package:aistudio/data/recap_backend_repo.dart';
import 'package:aistudio/platform/backend_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('parse', () {
    test('URL#TOKEN gives the one address and the derived ones', () {
      final l = parseBackendLink('  https://abc-def.trycloudflare.com/#SECRET ')!;
      expect(l.base, 'https://abc-def.trycloudflare.com');
      expect(l.token, 'SECRET');
      expect(l.recapUrl, 'https://abc-def.trycloudflare.com');
      expect(l.newsUrl, 'https://abc-def.trycloudflare.com/news');
      expect(l.shortsUrl, 'https://abc-def.trycloudflare.com/shorts');
      expect(l.r2rUrl, 'https://abc-def.trycloudflare.com/r2r');
      expect(l.originalUrl, 'https://abc-def.trycloudflare.com/orig');
      expect(l.dhammaUrl, 'https://abc-def.trycloudflare.com');
    });

    test('a /news or /shorts tail is cut off', () {
      expect(parseBackendLink('https://x.trycloudflare.com/news#T')!.base, 'https://x.trycloudflare.com');
      expect(parseBackendLink('https://x.trycloudflare.com/shorts#T')!.base, 'https://x.trycloudflare.com');
      expect(parseBackendLink('https://x.trycloudflare.com/r2r#T')!.base, 'https://x.trycloudflare.com');
      expect(parseBackendLink('https://x.trycloudflare.com/orig#T')!.base, 'https://x.trycloudflare.com');
    });

    test('no token or no address gives null', () {
      expect(parseBackendLink('https://x.trycloudflare.com'), isNull);
      expect(parseBackendLink('hello'), isNull);
      expect(parseBackendLink(''), isNull);
    });
  });

  group('save', () {
    setUp(() async {
      await AppDb.closeForTest();
      await databaseFactory.deleteDatabase(p.join(await databaseFactory.getDatabasesPath(), 'dramaflow.db'));
    });

    test('one save fills every module and keeps the other News Video settings', () async {
      await NewsVideoRepo().save(const NewsVideoSettings(provider: 'pexels', keys: {'pexels': 'K1'}, imageCount: 12));
      final repo = BackendLinkRepo();
      expect(await repo.load(), isNull);
      await repo.save(const BackendLink(base: 'https://x.trycloudflare.com', token: 'TT'));

      final recap = await RecapBackendRepo().load();
      expect((recap.url, recap.token), ('https://x.trycloudflare.com', 'TT'));
      final news = await NewsVideoRepo().load();
      expect((news.url, news.token), ('https://x.trycloudflare.com/news', 'TT'));
      expect(news.provider, 'pexels');
      expect(news.keys['pexels'], 'K1');
      expect(news.imageCount, 12);
      final docs = HandoffRepo();
      expect(await docs.getDoc(-1, 'shorts_server_url'), 'https://x.trycloudflare.com/shorts');
      expect(await docs.getDoc(-1, 'dhamma_url'), 'https://x.trycloudflare.com');

      final back = (await repo.load())!;
      expect((back.base, back.token), ('https://x.trycloudflare.com', 'TT'));
    });
  });

  group('check', () {
    test('each server is reported by its own health page', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final seen = <String>[];
      server.listen((req) async {
        seen.add(req.uri.path);
        req.response.statusCode = const {'/health', '/news/health', '/api/health', '/orig/health'}.contains(req.uri.path) ? 200 : 404;
        await req.response.close();
      });
      final r = await checkBackendLink(BackendLink(base: 'http://127.0.0.1:${server.port}', token: 't'));
      expect((r.recap, r.news, r.shorts, r.dhamma, r.r2r, r.original), (true, true, false, true, false, true));
      expect(r.count, 4);
      expect(seen..sort(), ['/api/health', '/health', '/news/health', '/orig/health', '/r2r/health', '/shorts/health']);
      await server.close(force: true);
    });

    test('nothing listening: all down, no exception', () async {
      final r = await checkBackendLink(const BackendLink(base: 'http://127.0.0.1:1', token: 't'), timeout: const Duration(seconds: 2));
      expect(r.count, 0);
    });
  });
}
