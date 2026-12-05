import 'dart:convert';
import 'dart:io';

import 'package:aistudio/core/shorts.dart';
import 'package:aistudio/platform/shorts_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pure helpers', () {
    test('cleanServerUrl', () {
      expect(cleanServerUrl('  abc.trycloudflare.com/ '), 'https://abc.trycloudflare.com');
      expect(cleanServerUrl('http://x.y//'), 'http://x.y');
      expect(cleanServerUrl('   '), '');
    });

    test('isYoutubeLink', () {
      expect(isYoutubeLink('https://youtu.be/abc'), isTrue);
      expect(isYoutubeLink('https://www.tiktok.com/x'), isFalse);
    });

    test('HighlightClip.fromJson fills defaults', () {
      final c = HighlightClip.fromJson({'rank': 2, 'start_time': 40.0, 'label': 'Goal'});
      expect(c.rank, 2);
      expect(c.startTime, 40);
      expect(c.duration, 30);
      expect(c.viralScore, 85);
      expect(c.reason, 'AI Peak');
    });

    test('viral SEO per platform and language', () {
      const meta = VideoMetaInfo(title: 'Big Match', author: 'Some Channel!', thumbnailUrl: '', durationSeconds: 0);
      final my = generateViralSeo(meta, 'my', 'tiktok');
      expect(my.viralTitle, contains('မကြည့်ရင်'));
      expect(my.hashtags, contains('#fyp'));
      expect(my.hashtags, contains('#myanmar'));
      expect(my.hashtags, contains('#somechannel'));
      final en = generateViralSeo(null, 'en', 'youtube');
      expect(en.viralTitle, contains('Wait till the end'));
      expect(en.hashtags, contains('#shorts'));
      expect(en.hashtags, isNot(contains('#myanmar')));
      final long = generateViralSeo(VideoMetaInfo(title: 'x' * 100, author: '', thumbnailUrl: '', durationSeconds: 0), 'en', 'reels');
      expect(long.viralTitle, contains('...'));
    });

    test('local job is a 1080x1920 cut that keeps the sound', () {
      final job = buildLocalShortJob(
          name: 'n', videoUri: 'content://v', aspect: 16 / 9, sourceMs: 120000, startSeconds: 10, durationSeconds: 30, blurBackground: false);
      expect(job['outW'], 1080);
      expect(job['outH'], 1920);
      expect(job['fit'], 'crop');
      expect(job['originalVolume'], 1.0);
      final p = (job['pieces'] as List).single as Map;
      expect(p['s'], 10000);
      expect(p['e'], 40000);
      final blur = buildLocalShortJob(
          name: 'n', videoUri: 'content://v', aspect: 16 / 9, sourceMs: 120000, startSeconds: 10, durationSeconds: 30, blurBackground: true);
      expect(blur['fit'], 'blur');
    });

    test('local job stays inside the video', () {
      final job = buildLocalShortJob(
          name: 'n', videoUri: 'u', aspect: 9 / 16, sourceMs: 20000, startSeconds: 15, durationSeconds: 30, blurBackground: false);
      final p = (job['pieces'] as List).single as Map;
      expect(p['s'], 15000);
      expect(p['e'], 20000);
      final past = buildLocalShortJob(
          name: 'n', videoUri: 'u', aspect: 16 / 9, sourceMs: 20000, startSeconds: 99, durationSeconds: 10, blurBackground: false);
      expect(((past['pieces'] as List).single as Map)['s'], 0);
    });
  });

  group('ShortsApiService against a fake server', () {
    late HttpServer server;
    late String base;
    final seen = <String>[];
    Object? lastBody;

    setUp(() async {
      seen.clear();
      lastBody = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = 'http://127.0.0.1:${server.port}/';
      server.listen((req) async {
        seen.add('${req.method} ${req.uri.path}');
        final raw = await utf8.decoder.bind(req).join();
        if (raw.isNotEmpty) lastBody = jsonDecode(raw);
        Future<void> json(Object o, [int code = 200]) async {
          req.response.statusCode = code;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(o));
          await req.response.close();
        }

        switch (req.uri.path) {
          case '/health':
            return json({'status': 'online'});
          case '/find-highlights':
            return json({
              'highlights': [
                {'rank': 1, 'start_time': 33, 'duration': 25, 'label': 'Peak', 'viral_score': 97, 'reason': 'Heatmap'},
              ]
            });
          case '/process-short':
            return json({'job_id': 'j1'});
          case '/status/j1':
            return json({'status': 'completed'});
          case '/download/j1':
            req.response.headers.contentType = ContentType.binary;
            req.response.add(List.filled(1000, 7));
            return req.response.close();
          case '/bad':
            return json({'detail': 'yt-dlp failed'}, 500);
        }
        return json({'detail': 'nope'}, 404);
      });
    });

    tearDown(() => server.close(force: true));

    test('health', () async {
      final api = ShortsApiService();
      expect(await api.checkHealth(base), isTrue);
      expect(await api.checkHealth(''), isFalse);
      expect(await api.checkHealth('http://127.0.0.1:1'), isFalse);
    });

    test('highlights, job, status, download', () async {
      final api = ShortsApiService();
      final clips = await api.findHighlights(baseUrl: base, videoUrl: ' https://youtu.be/x ', clipDuration: 25);
      expect(clips.single.startTime, 33);
      expect((lastBody as Map)['url'], 'https://youtu.be/x');
      expect((lastBody as Map)['clip_duration'], 25);

      final id = await api.startCloudJob(
          baseUrl: base, videoUrl: 'u', startTime: 5, duration: 30, language: 'my', framing: 'blur_bg', burnSubtitles: false);
      expect(id, 'j1');
      expect((lastBody as Map)['framing'], 'blur_bg');
      expect((lastBody as Map)['burn_subtitles'], false);
      expect((await api.getJobStatus(base, id))['status'], 'completed');

      final dir = await Directory.systemTemp.createTemp('shorts_test');
      final out = '${dir.path}/o.mp4';
      var last = 0.0;
      await api.downloadVideo(baseUrl: base, jobId: id, savePath: out, onProgress: (p) => last = p);
      expect(File(out).lengthSync(), 1000);
      expect(last, 1.0);
      await dir.delete(recursive: true);
    });

    test('server error text is shown', () async {
      final api = ShortsApiService();
      expect(ShortsApiService.errorText(500, '{"detail":"yt-dlp failed"}'), 'yt-dlp failed');
      expect(ShortsApiService.errorText(502, '<html>'), 'Server error 502');
      await expectLater(api.getJobStatus(base, 'missing'), throwsA(predicate((e) => e.toString().contains('nope'))));
    });
  });
}
