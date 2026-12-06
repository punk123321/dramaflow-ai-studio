import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aistudio/core/recap_to_recap.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/platform/audio_channel.dart';
import 'package:aistudio/platform/offline_recap_renderer.dart';
import 'package:aistudio/platform/recap_to_recap_service.dart';
import 'package:aistudio/platform/render_channel.dart';
import 'package:flutter_test/flutter_test.dart';

const _goodJson = '''
Here is your plan:
```json
{"video_title":"Big Fight","scenes":[
 {"id":7,"source_start":"0:42","source_end":48.5,"commentator_text":"  Hook line ","motion_type":"punch_zoom","mirror_frame":true,"is_hook":true},
 {"id":9,"source_start":"1:05.5","source_end":"1:12","commentator_text":"Second","motion_type":"weird"},
 {"source_start":100,"source_end":110,"text":"Third","motion":"action_zoom_out"}
]}
```
Hope it helps!
''';

void main() {
  group('timestamps', () {
    test('numbers, m:ss, h:mm:ss, junk', () {
      expect(parseRecapTimestamp(12, 0), 12);
      expect(parseRecapTimestamp('1:05', 0), 65);
      expect(parseRecapTimestamp('1:05.5', 0), 65.5);
      expect(parseRecapTimestamp('1:02:03', 0), 3723);
      expect(parseRecapTimestamp('4,5', 0), 4.5);
      expect(parseRecapTimestamp('abc', 9), 9);
      expect(parseRecapTimestamp(null, 3), 3);
      expect(parseRecapTimestamp('1:2:3:4', 7), 7);
    });
    test('formatRecapTime', () {
      expect(formatRecapTime(65.5), '1:05.5');
      expect(formatRecapTime(5), '0:05.0');
      expect(formatRecapTime(-3), '0:00.0');
    });
  });

  group('Gemini bridge', () {
    test('prompt has the settings, the schema and no mirror', () {
      final p = buildGeminiOfflinePrompt(
        targetLanguage: 'my',
        commentatorStyle: 'fight_sports',
        customStyle: null,
        enableHook: true,
        maxScenes: 8,
        sourceNotes: '[1.0s - 2.0s] hello',
        durationSeconds: 120,
      );
      expect(p, contains('Fight / Sports'));
      expect(p, contains('မြန်မာ'));
      expect(p, contains('Max Scenes: 8'));
      expect(p, contains('face_zoom_in'));
      expect(p, contains('[1.0s - 2.0s] hello'));
      expect(p, contains('120 seconds'));
      expect(p.toLowerCase(), isNot(contains('mirror')));
      expect(p.toLowerCase(), isNot(contains('flip')));
    });

    test('custom style is added', () {
      final p = buildGeminiOfflinePrompt(targetLanguage: 'en', commentatorStyle: 'custom', customStyle: 'funny uncle', enableHook: false, maxScenes: 5, sourceNotes: 'x');
      expect(p, contains('Custom (funny uncle)'));
    });

    test('parses fenced JSON with text around it, renumbers, ignores mirror', () {
      final plan = parseGeminiJsonResponse(_goodJson);
      expect(plan.title, 'Big Fight');
      expect(plan.scenes.length, 3);
      expect([for (final s in plan.scenes) s.id], [1, 2, 3]);
      expect(plan.scenes[0].sourceStart, 42);
      expect(plan.scenes[0].text, 'Hook line');
      expect(plan.scenes[0].isHook, isTrue);
      expect(plan.scenes[0].motion, 'punch_zoom');
      expect(plan.scenes[1].sourceStart, 65.5);
      expect(plan.scenes[1].motion, 'none');
      expect(plan.scenes[2].motion, 'action_zoom_out');
      expect(plan.scenes[2].text, 'Third');
      expect(jsonEncode(plan.scenes[0].toJson()), contains('"mirror_frame":false'));
    });

    test('bad text gives a readable error', () {
      expect(() => parseGeminiJsonResponse('no json here'), throwsA(isA<FormatException>()));
      expect(() => parseGeminiJsonResponse('{ not json }'), throwsA(isA<FormatException>()));
      expect(() => parseGeminiJsonResponse('{"scenes": []}'), throwsA(isA<FormatException>()));
      expect(() => parseGeminiJsonResponse('{"video_title":"x"}'), throwsA(isA<FormatException>()));
    });

    test('at most maxRecapScenes', () {
      final many = jsonEncode({'scenes': [for (var i = 0; i < 80; i++) {'source_start': i, 'source_end': i + 5, 'commentator_text': 't'}]});
      expect(parseGeminiJsonResponse(many).scenes.length, maxRecapScenes);
    });
  });

  group('checks and presets', () {
    test('checkRecapScenes', () {
      expect(checkRecapScenes(const [], 0), isNotEmpty);
      final l = [
        const RecapScene(id: 1, sourceStart: 5, sourceEnd: 5.2, text: 'a'),
        const RecapScene(id: 2, sourceStart: 500, sourceEnd: 510, text: ''),
      ];
      final p = checkRecapScenes(l, 100);
      expect(p.where((x) => x.startsWith('Scene 1')).length, 1);
      expect(p.where((x) => x.startsWith('Scene 2')).length, 2);
      expect(checkRecapScenes([const RecapScene(id: 1, sourceStart: 1, sourceEnd: 9, text: 'ok')], 100), isEmpty);
    });

    test('applyMotionPreset', () {
      final l = [
        const RecapScene(id: 1, sourceStart: 0, sourceEnd: 5, text: 'a', isHook: true),
        const RecapScene(id: 2, sourceStart: 5, sourceEnd: 9, text: 'b'),
        const RecapScene(id: 3, sourceStart: 9, sourceEnd: 14, text: 'c'),
      ];
      expect([for (final s in applyMotionPreset(l, 'smart_mix')) s.motion], ['punch_zoom', 'action_zoom_out', 'face_zoom_in']);
      expect([for (final s in applyMotionPreset(l, 'action_zoom_out')) s.motion], ['action_zoom_out', 'action_zoom_out', 'action_zoom_out']);
    });

    test('recapFileName', () {
      expect(recapFileName('  Big Fight!! 2 '), 'recap_Big_Fight_2');
      expect(recapFileName('???'), 'recap_video');
    });
  });

  group('draft', () {
    test('round trip keeps everything', () {
      final d = RecapDraft(
        mode: RecapMode.offline,
        url: 'https://youtu.be/x',
        backendUrl: 'https://a.trycloudflare.com',
        style: 'hype_shorts',
        language: 'en',
        autoHook: false,
        vertical: true,
        blurLowerThird: true,
        enhanceColor: true,
        bgmDucking: false,
        burnSubtitles: false,
        notes: 'n',
        title: 'T',
        scenes: const [RecapScene(id: 1, sourceStart: 1, sourceEnd: 7, text: 'hi', motion: 'face_zoom_in')],
        sourceId: 'abc',
        sourceUri: 'file:///x.mp4',
        sourceName: 'x',
        sourceMs: 90000,
        sourceAspect: 1.7,
        sourceHasSound: true,
      );
      final r = RecapDraft.decode(d.encode());
      expect(r.mode, RecapMode.offline);
      expect(r.style, 'hype_shorts');
      expect(r.language, 'en');
      expect(r.autoHook, isFalse);
      expect(r.vertical, isTrue);
      expect(r.blurLowerThird && r.enhanceColor, isTrue);
      expect(r.bgmDucking, isFalse);
      expect(r.burnSubtitles, isFalse);
      expect(r.scenes.single.text, 'hi');
      expect(r.sourceId, 'abc');
      expect(r.sourceMs, 90000);
      expect(r.sourceHasSound, isTrue);
    });

    test('damaged or empty gives the default', () {
      expect(RecapDraft.decode(null).scenes, isEmpty);
      expect(RecapDraft.decode('').mode, RecapMode.online);
      expect(RecapDraft.decode('{oops').style, 'movie_drama');
      expect(RecapDraft.decode('[1,2]').language, 'my');
      expect(RecapDraft.decode('{"style":"zzz","language":"zz"}').style, 'movie_drama');
    });
  });

  group('render plan', () {
    const scenes = [
      RecapScene(id: 1, sourceStart: 10, sourceEnd: 14, text: 'One', motion: 'punch_zoom'),
      RecapScene(id: 2, sourceStart: 30, sourceEnd: 30.2, text: 'Too short'),
      RecapScene(id: 3, sourceStart: 50, sourceEnd: 56, text: 'Three', motion: 'action_zoom_out'),
      RecapScene(id: 4, sourceStart: 200, sourceEnd: 210, text: 'Past the end'),
      RecapScene(id: 5, sourceStart: 90, sourceEnd: 98, text: 'Five', motion: 'none'),
    ];

    test('pieces, skipped scenes, output-timeline subtitles', () {
      final plan = planRecapRender(scenes: scenes, sourceMs: 100000);
      expect(plan.skipped, [2, 4]);
      expect(plan.pieces.length, 3);
      expect(plan.pieces[0].zoom, ZoomMode.zoomIn);
      expect(plan.pieces[1].zoom, ZoomMode.zoomOut);
      expect(plan.pieces[2].zoom, ZoomMode.none);
      expect(plan.subtitles[0].startMs, 0);
      expect(plan.subtitles[0].endMs, 4000);
      expect(plan.subtitles[1].startMs, 4000);
      expect(plan.subtitles[1].endMs, 10000);
      expect(plan.subtitles[2].startMs, 10000);
      expect(plan.pieces.every((p) => p.flipH == false && p.flipV == false), isTrue);
    });

    test('a long narration lengthens its piece, never past the end', () {
      final plan = planRecapRender(
        scenes: const [RecapScene(id: 1, sourceStart: 10, sourceEnd: 14, text: 'x'), RecapScene(id: 2, sourceStart: 95, sourceEnd: 99, text: 'y')],
        sourceMs: 100000,
        voices: const {1: (path: '/a.wav', durationMs: 9000), 2: (path: '/b.wav', durationMs: 20000)},
      );
      expect(plan.pieces[0].endMs - plan.pieces[0].startMs, 9150);
      expect(plan.pieces[1].endMs, 100000);
      expect(plan.voices[0].offsetMs, 0);
      expect(plan.voices[1].offsetMs, 9150);
    });

    test('colour enhancement adds a gentle look to every piece', () {
      final plan = planRecapRender(scenes: scenes, sourceMs: 100000, enhanceColor: true);
      expect(plan.pieces.every((p) => p.look != null), isTrue);
      expect(planRecapRender(scenes: scenes, sourceMs: 100000).pieces.every((p) => p.look == null), isTrue);
    });

    test('render job: vertical crop, blur strip, narration lanes, own subtitle times', () {
      final plan = planRecapRender(scenes: scenes, sourceMs: 100000, voices: const {1: (path: '/a.wav', durationMs: 2000)});
      final job = buildRecapRenderJob(
        name: 'recap_x',
        videoUri: 'file:///v.mp4',
        sourceAspect: 16 / 9,
        plan: plan,
        vertical: true,
        burnSubtitles: true,
        blurLowerThird: true,
        music: const MusicTrack(source: '/m.mp3', name: 'm', durationMs: 60000, volume: 0.12),
      );
      expect(job['videoUri'], 'file:///v.mp4');
      expect(job['outW'], lessThan(job['outH'] as int));
      expect(job['fit'], 'crop');
      expect((job['pieces'] as List).length, 3);
      expect((job['pieces'] as List).every((p) => !(p as Map).containsKey('fh') && !p.containsKey('fv')), isTrue);
      final c = (job['censors'] as List).single as Map;
      expect(c['y'], closeTo(0.93, 0.001));
      expect(c['e'], greaterThan(10000));
      expect((job['music'] as Map)['vol'], 0.12);
      expect(((job['voiceLanes'] as List).single as List).length, 1);
      expect((job['subtitles'] as List).length, 3);
      expect(((job['subtitles'] as List)[1] as Map)['s'], 4000);
      final plain = buildRecapRenderJob(name: 'a', videoUri: 'file:///v.mp4', sourceAspect: 16 / 9, plan: plan, vertical: false, burnSubtitles: false, blurLowerThird: false);
      expect(plain.containsKey('censors'), isFalse);
      expect(plain['burn'], isFalse);
    });
  });

  group('server service', () {
    late HttpServer server;
    late String base;
    final seen = <String, dynamic>{};
    var polls = 0;

    setUp(() async {
      seen.clear();
      polls = 0;
      server = await HttpServer.bind('127.0.0.1', 0);
      base = 'http://127.0.0.1:${server.port}/';
      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        seen['${req.method} ${req.uri.path}'] = body.isEmpty ? null : jsonDecode(body);
        seen['ngrok'] = req.headers.value('ngrok-skip-browser-warning');
        Future<void> json(Object o, [int code = 200]) async {
          req.response.statusCode = code;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(o));
          await req.response.close();
        }

        switch (req.uri.path) {
          case '/health':
            return json({'status': 'ok'});
          case '/api/recap-to-recap/analyze':
            if ((seen['POST /api/recap-to-recap/analyze'] as Map)['youtube_url'] == 'bad') return json({'detail': 'download failed'}, 500);
            return json({
              'source_id': 'src1',
              'video_title': 'Title',
              'duration': 120.5,
              'scenes': [
                {'id': 1, 'source_start': 3.0, 'source_end': 9.0, 'commentator_text': 'A', 'motion_type': 'punch_zoom', 'mirror_frame': true, 'is_hook': true},
                {'id': 2, 'source_start': 20.0, 'source_end': 28.0, 'commentator_text': 'B', 'motion_type': 'face_zoom_in'},
              ],
            });
          case '/api/recap-to-recap/render':
            return json({'job_id': 'job1', 'status': 'queued'});
          case '/api/recap-to-recap/status/job1':
            polls++;
            if (polls == 1) return json({'status': 'processing', 'progress': 40, 'step': 'Processing scene 1/2'});
            return json({'status': 'completed', 'progress': 100, 'step': 'Done'});
          case '/api/recap-to-recap/status/bad':
            return json({'status': 'failed', 'progress': 20, 'step': 'Error', 'error_message': 'ffmpeg exploded'});
          case '/api/recap-to-recap/download/job1':
            req.response.headers.contentType = ContentType('video', 'mp4');
            req.response.add(List.filled(5000, 7));
            return req.response.close();
        }
        return json({'detail': 'nope'}, 404);
      });
    });
    tearDown(() => server.close(force: true));

    test('health', () async {
      expect(await RecapToRecapService().checkHealth(base), isTrue);
      expect(await RecapToRecapService().checkHealth(''), isFalse);
      expect(await RecapToRecapService().checkHealth('http://127.0.0.1:1'), isFalse);
      expect(seen['ngrok'], 'true');
    });

    test('analyze sends the settings (never mirror) and reads the scenes', () async {
      final r = await RecapToRecapService().analyze(
        baseUrl: base,
        youtubeUrl: ' https://youtu.be/x ',
        language: 'my',
        style: 'custom',
        customStyle: 'funny',
        enableHook: true,
        geminiApiKey: 'KEY',
      );
      final sent = seen['POST /api/recap-to-recap/analyze'] as Map;
      expect(sent['youtube_url'], 'https://youtu.be/x');
      expect(sent['commentator_style'], 'custom');
      expect(sent['custom_style_prompt'], 'funny');
      expect(sent['framing_mode'], 'none');
      expect(sent['gemini_api_key'], 'KEY');
      expect(seen['ngrok'], 'true');
      expect(r.sourceId, 'src1');
      expect(r.durationSec, 120.5);
      expect(r.scenes.length, 2);
      expect(r.scenes[0].isHook, isTrue);
      expect(jsonEncode(r.scenes[0].toJson()), contains('"mirror_frame":false'));
    });

    test('analyze error shows the server reason', () async {
      expect(
        RecapToRecapService().analyze(baseUrl: base, youtubeUrl: 'bad', language: 'my', style: 'movie_drama', enableHook: true),
        throwsA(predicate((e) => e.toString().contains('download failed'))),
      );
      expect(
        RecapToRecapService().analyze(baseUrl: '', youtubeUrl: 'x', language: 'my', style: 'movie_drama', enableHook: true),
        throwsA(predicate((e) => e.toString().contains('Backend URL'))),
      );
    });

    test('render, poll, download', () async {
      final svc = RecapToRecapService();
      final id = await svc.startRender(
        baseUrl: base,
        sourceId: 'src1',
        language: 'my',
        scenes: const [RecapScene(id: 1, sourceStart: 1, sourceEnd: 5, text: 'x')],
        vertical: true,
        burnSubtitles: true,
        blurLowerThird: true,
        enhanceColor: false,
        bgmDucking: true,
      );
      expect(id, 'job1');
      final sent = seen['POST /api/recap-to-recap/render'] as Map;
      expect(sent['output_aspect'], '9:16');
      expect(sent['blur_lower_third'], isTrue);
      expect(sent['enhance_color'], isFalse);
      expect(((sent['scenes'] as List).single as Map)['mirror_frame'], isFalse);

      final updates = <int>[];
      await svc.waitForRender(baseUrl: base, jobId: id, every: const Duration(milliseconds: 10), onUpdate: (s) => updates.add(s.progress));
      expect(updates, [40, 100]);

      final tmp = await Directory.systemTemp.createTemp('r2r');
      final progress = <double>[];
      await svc.download(baseUrl: base, jobId: id, savePath: '${tmp.path}/o.mp4', onProgress: progress.add);
      expect(File('${tmp.path}/o.mp4').lengthSync(), 5000);
      expect(progress.last, 1.0);
      await tmp.delete(recursive: true);
    });

    test('a failed job throws the server reason', () async {
      expect(
        RecapToRecapService().waitForRender(baseUrl: base, jobId: 'bad', every: const Duration(milliseconds: 10), onUpdate: (_) {}),
        throwsA(predicate((e) => e.toString().contains('ffmpeg exploded'))),
      );
    });

    test('cancel stops the wait', () async {
      expect(
        RecapToRecapService().waitForRender(baseUrl: base, jobId: 'job1', every: const Duration(milliseconds: 10), onUpdate: (_) {}, canceled: () => true),
        throwsA(predicate((e) => e.toString().contains('ရပ်'))),
      );
    });
  });

  group('offline renderer', () {
    const scenes = [
      RecapScene(id: 1, sourceStart: 10, sourceEnd: 14, text: 'One'),
      RecapScene(id: 2, sourceStart: 20, sourceEnd: 26, text: 'Two', motion: 'action_zoom_out'),
    ];

    test('speaks, builds the job, reports progress, cleans up the voices', () async {
      final events = StreamController<RenderEvent>.broadcast();
      final spoken = <String>[];
      final deleted = <String>[];
      Map<String, Object?>? job;
      final r = OfflineRecapRenderer(
        speak: (text, name, rate) async {
          spoken.add(name);
          return AudioFile(source: '/v/$name.wav', durationMs: 3000, sizeBytes: 10);
        },
        start: (j) async {
          job = j;
          scheduleMicrotask(() {
            events.add(const RenderProgress(50));
            events.add(const RenderDone(path: '/out/r.mp4', sizeBytes: 1234, durationMs: 9000, height: 1080));
          });
        },
        events: events.stream,
        deleteAudio: (p) async => deleted.add(p),
      );
      final progress = <double>[];
      final res = await r.render(
        name: 'recap_x',
        videoUri: 'file:///v.mp4',
        sourceMs: 100000,
        sourceAspect: 16 / 9,
        scenes: scenes,
        vertical: false,
        burnSubtitles: true,
        blurLowerThird: false,
        enhanceColor: false,
        bgmDucking: true,
        videoHasSound: true,
        bgm: const MusicTrack(source: '/m.mp3', name: 'm', durationMs: 1000),
        onProgress: (p, s) => progress.add(p),
      );
      expect(spoken, ['r2r_scene_1', 'r2r_scene_2']);
      expect(res.path, '/out/r.mp4');
      expect(res.sizeBytes, 1234);
      expect(deleted, ['/v/r2r_scene_1.wav', '/v/r2r_scene_2.wav']);
      expect(progress.last, closeTo(0.65, 0.001));
      expect(job!['originalVolume'], 0.18);
      expect((job!['music'] as Map)['vol'], 0.12);
      expect((job!['voiceLanes'] as List).length, 1);
      expect((job!['pieces'] as List).length, 2);
      await events.close();
    });

    test('a failed render throws and still cleans up', () async {
      final events = StreamController<RenderEvent>.broadcast();
      final deleted = <String>[];
      final r = OfflineRecapRenderer(
        speak: (t, n, rate) async => AudioFile(source: '/v/$n.wav', durationMs: 1000, sizeBytes: 1),
        start: (j) async => scheduleMicrotask(() => events.add(const RenderFailed('codec missing'))),
        events: events.stream,
        deleteAudio: (p) async => deleted.add(p),
      );
      await expectLater(
        r.render(name: 'x', videoUri: 'file:///v.mp4', sourceMs: 100000, sourceAspect: 1.7, scenes: scenes, vertical: false, burnSubtitles: true, blurLowerThird: false, enhanceColor: false, bgmDucking: true, videoHasSound: false),
        throwsA(predicate((e) => e.toString().contains('codec missing'))),
      );
      expect(deleted.length, 2);
      await events.close();
    });

    test('nothing to render', () async {
      final r = OfflineRecapRenderer(
        speak: (t, n, rate) async => AudioFile(source: '/v/$n.wav', durationMs: 1000, sizeBytes: 1),
        start: (j) async => fail('must not start'),
        events: const Stream.empty(),
        deleteAudio: (p) async {},
      );
      await expectLater(
        r.render(name: 'x', videoUri: 'file:///v.mp4', sourceMs: 5000, sourceAspect: 1.7, scenes: const [RecapScene(id: 1, sourceStart: 20, sourceEnd: 30, text: 'x')], vertical: false, burnSubtitles: true, blurLowerThird: false, enhanceColor: false, bgmDucking: true, videoHasSound: false),
        throwsA(predicate((e) => e.toString().contains('scene မရှိ'))),
      );
    });
  });
}
