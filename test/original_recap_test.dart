import 'dart:convert';
import 'dart:io';

import 'package:aistudio/core/original_recap.dart';
import 'package:aistudio/platform/original_recap_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _plan = '''
Here you go:
```json
{"video_title":"Big Fight","viral_titles":["A","B","C"],"thumbnail_texts":["WOW","NO WAY"],
 "updated_series_memory":{"series_name":"My Show","episode_number":3,"character_nicknames":{"Ko Aung":"Uncle"},"previous_summary":"Ep2 recap","running_jokes":["the cat"]},
 "scenes":[
  {"id":1,"source_start":"01:30","source_end":"01:40","commentator_text":"Hook!","speaker":"main","mood":"tense","sfx":"vine_boom","motion_type":"punch_zoom","is_hook":true,"short_clip":true},
  {"id":2,"source_start":10,"source_end":20,"commentator_text":"Then...","speaker":"sidekick","mood":"weird","sfx":"nope","motion_type":"spin","short_clip":false}
 ]}
```
Enjoy!''';

void main() {
  group('plan parsing', () {
    test('reads fenced JSON with text around it', () {
      final p = parseOriginalPlanJson(_plan);
      expect(p.title, 'Big Fight');
      expect(p.viralTitles, ['A', 'B', 'C']);
      expect(p.thumbnailTexts, ['WOW', 'NO WAY']);
      expect(p.scenes.length, 2);
      expect(p.scenes[0].sourceStart, 90);
      expect(p.scenes[0].sourceEnd, 100);
      expect(p.scenes[0].sfx, 'vine_boom');
      expect(p.scenes[0].isHook, isTrue);
      expect(p.scenes[0].shortClip, isTrue);
      expect(p.scenes[1].speaker, 'sidekick');
    });

    test('unknown mood, sfx and motion fall back to safe values', () {
      final s = parseOriginalPlanJson(_plan).scenes[1];
      expect(s.mood, 'epic');
      expect(s.sfx, isNull);
      expect(s.motion, 'none');
    });

    test('series memory comes back from the plan', () {
      final m = parseOriginalPlanJson(_plan).updatedSeries!;
      expect(m.seriesName, 'My Show');
      expect(m.episodeNumber, 3);
      expect(m.characterNicknames['Ko Aung'], 'Uncle');
      expect(m.runningJokes, ['the cat']);
    });

    test('bad input throws FormatException', () {
      expect(() => parseOriginalPlanJson('no json here'), throwsFormatException);
      expect(() => parseOriginalPlanJson('{"scenes": []}'), throwsFormatException);
      expect(() => parseOriginalPlanJson('{not json}'), throwsFormatException);
    });

    test('looksLikeOriginalPlan', () {
      expect(looksLikeOriginalPlan(_plan), isTrue);
      expect(looksLikeOriginalPlan('hello world'), isFalse);
      expect(looksLikeOriginalPlan(null), isFalse);
    });

    test('scene ids are renumbered from 1', () {
      final l = renumberOriginal([const OriginalScene(id: 9, sourceStart: 0, sourceEnd: 5, text: 'a'), const OriginalScene(id: 4, sourceStart: 5, sourceEnd: 9, text: 'b')]);
      expect(l.map((e) => e.id), [1, 2]);
    });
  });

  group('scene model', () {
    test('toJson / fromJson round trip', () {
      const s = OriginalScene(id: 2, sourceStart: 3, sourceEnd: 9, text: 'x', speaker: 'sidekick', mood: 'funny', sfx: 'whoosh', motion: 'punch_zoom', isHook: true, shortClip: true);
      final back = OriginalScene.fromJson(s.toJson(), 1);
      expect(back.toJson(), s.toJson());
    });

    test('copyWith can clear the sfx', () {
      const s = OriginalScene(id: 1, sourceStart: 0, sourceEnd: 5, text: 'x', sfx: 'whoosh');
      expect(s.copyWith(sfx: null).sfx, isNull);
      expect(s.copyWith(text: 'y').sfx, 'whoosh');
    });
  });

  group('shorts', () {
    OriginalScene sc(int i, double a, double b, bool short) => OriginalScene(id: i, sourceStart: a, sourceEnd: b, text: 't$i', shortClip: short);

    test('only marked scenes, in order, renumbered', () {
      final r = pickShortScenes([sc(1, 0, 10, false), sc(2, 10, 20, true), sc(3, 20, 30, false), sc(4, 40, 50, true)]);
      expect(r.map((e) => e.text), ['t2', 't4']);
      expect(r.map((e) => e.id), [1, 2]);
    });

    test('stops before going past the limit', () {
      final r = pickShortScenes([sc(1, 0, 30, true), sc(2, 30, 60, true), sc(3, 60, 70, true)], maxSec: 58);
      expect(r.length, 1);
    });

    test('a single scene longer than the limit is trimmed', () {
      final r = pickShortScenes([sc(1, 0, 100, true)], maxSec: 58);
      expect(r.single.length, 58);
    });

    test('none marked gives an empty list', () {
      expect(pickShortScenes([sc(1, 0, 10, false)]), isEmpty);
    });
  });

  group('prompt', () {
    test('compressSrtForPrompt keeps the whole film when long', () {
      final b = StringBuffer();
      for (var i = 0; i < 600; i++) {
        final s = i * 2;
        String t(int x) => '00:${(x ~/ 60).toString().padLeft(2, '0')}:${(x % 60).toString().padLeft(2, '0')},000';
        b.writeln('${i + 1}\n${t(s)} --> ${t(s + 1)}\nline $i\n');
      }
      final out = compressSrtForPrompt(b.toString(), maxLines: 100);
      final lines = out.split('\n');
      expect(lines.length, 100);
      expect(lines.first, contains('line 0'));
      expect(int.parse(RegExp(r'line (\d+)').firstMatch(lines.last)!.group(1)!), greaterThan(500));
    });

    test('master prompt carries the settings, the memory and the notes', () {
      final p = buildOriginalMasterPrompt(
        personaId: 'comedy_roast',
        lengthMinutes: 5,
        coldOpen: true,
        dualVoice: true,
        hasContactSheet: true,
        series: const SeriesMemory(seriesName: 'My Show', characterNicknames: {'A': 'B'}),
        sourceNotes: 'NOTES-HERE',
        durationSeconds: 600,
      );
      expect(p, contains('NOTES-HERE'));
      expect(p, contains('My Show'));
      expect(p, contains('Contact Sheet'));
      expect(p, contains('Dual-Voice Banter: true'));
      expect(p, contains('600 seconds'));
      expect(p.toLowerCase(), isNot(contains('mirror')));
      expect(p.toLowerCase(), isNot(contains('flip')));
    });

    test('no contact sheet and no memory', () {
      final p = buildOriginalMasterPrompt(personaId: 'custom', customStyle: 'MY STYLE', lengthMinutes: 3, coldOpen: false, dualVoice: false, hasContactSheet: false, sourceNotes: 'n');
      expect(p, contains('MY STYLE'));
      expect(p, contains('Series Memory / Character Bible: None'));
      expect(p, isNot(contains('attaching a 4x4')));
    });

    test('there are ten personas with unique ids', () {
      expect(kStorytellingPersonas.length, 10);
      expect({for (final p in kStorytellingPersonas) p.id}.length, 10);
      expect(kStorytellingPersonas.any((p) => p.id == 'custom'), isTrue);
    });
  });

  group('series memory', () {
    test('nickname text round trip', () {
      final m = SeriesMemory.parseNicknames('Ko Aung = Uncle\n\nMa Mya = Queen\nbad line');
      expect(m, {'Ko Aung': 'Uncle', 'Ma Mya': 'Queen'});
      expect(SeriesMemory.parseNicknames(SeriesMemory.nicknamesText(m)), m);
    });

    test('library put / remove / encode / decode', () {
      var lib = const SeriesLibrary();
      lib = lib.put(const SeriesMemory(seriesName: 'B', episodeNumber: 2));
      lib = lib.put(const SeriesMemory(seriesName: 'A', previousSummary: 'x'));
      lib = lib.put(const SeriesMemory(seriesName: '  '));
      expect(lib.names, ['A', 'B']);
      final back = SeriesLibrary.decode(lib.encode());
      expect(back.names, ['A', 'B']);
      expect(back.items['B']!.episodeNumber, 2);
      expect(back.remove('A').names, ['B']);
    });

    test('decode of garbage is empty', () {
      expect(SeriesLibrary.decode('nope').names, isEmpty);
      expect(SeriesLibrary.decode(null).names, isEmpty);
      expect(SeriesLibrary.decode('[1,2]').names, isEmpty);
    });
  });

  group('draft', () {
    test('round trip keeps everything', () {
      final d = OriginalDraft(
        mode: OriginalMode.offline,
        step: 2,
        backendUrl: 'https://x.trycloudflare.com',
        url: 'https://youtu.be/abc',
        personaId: 'teashop_buddy',
        lengthMin: 10,
        dualVoice: true,
        engine: 'edge_tts',
        mainVoice: 'my-MM-NilarNeural',
        vertical: true,
        series: const SeriesMemory(seriesName: 'S', episodeNumber: 4, characterNicknames: {'a': 'b'}),
        scenes: [const OriginalScene(id: 1, sourceStart: 1, sourceEnd: 9, text: 'hello', shortClip: true)],
        viralTitles: const ['T1'],
      );
      final back = OriginalDraft.decode(d.encode());
      expect(back.mode, OriginalMode.offline);
      expect(back.step, 2);
      expect(back.personaId, 'teashop_buddy');
      expect(back.lengthMin, 10);
      expect(back.engine, 'edge_tts');
      expect(back.mainVoice, 'my-MM-NilarNeural');
      expect(back.vertical, isTrue);
      expect(back.series.seriesName, 'S');
      expect(back.series.characterNicknames, {'a': 'b'});
      expect(back.scenes.single.text, 'hello');
      expect(back.viralTitles, ['T1']);
    });

    test('unknown values and garbage fall back to defaults', () {
      expect(OriginalDraft.decode('garbage').scenes, isEmpty);
      final d = OriginalDraft.decode(jsonEncode({'personaId': 'zzz', 'lengthMin': 7, 'engine': 'edge_tts', 'mainVoice': 'Ko Banyar'}));
      expect(d.personaId, 'gripping_story');
      expect(d.lengthMin, 5);
      expect(d.mainVoice, 'my-MM-ThihaNeural');
    });

    test('the draft has no mirror or flip option', () {
      final keys = const OriginalDraft().encode().toLowerCase();
      expect(keys, isNot(contains('mirror')));
      expect(keys, isNot(contains('flip')));
    });
  });

  group('service (fake server)', () {
    late HttpServer server;
    late String base;
    final seen = <String, Map<String, String>>{};
    final bodies = <String, Object?>{};
    var polls = 0;

    setUp(() async {
      seen.clear();
      bodies.clear();
      polls = 0;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = 'http://127.0.0.1:${server.port}';
      server.listen((req) async {
        final path = req.uri.path;
        seen[path] = {'ngrok': req.headers.value('ngrok-skip-browser-warning') ?? ''};
        final raw = await utf8.decoder.bind(req).join();
        bodies[path] = raw.isEmpty ? null : jsonDecode(raw);
        Future<void> json(Object o, [int code = 200]) async {
          req.response.statusCode = code;
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(o));
          await req.response.close();
        }

        if (path == '/health') return json({'status': 'online'});
        if (path == '/api/original-recap/analyze') {
          if ((bodies[path] as Map)['youtube_url'] == 'bad') return json({'detail': 'download failed'}, 500);
          return json({'source_id': 's1', 'video_title': 'T', 'duration': 120, 'scenes': [{'source_start': 1, 'source_end': 8, 'commentator_text': 'Hi'}]});
        }
        if (path == '/api/original-recap/render') return json({'job_id': 'j1'});
        if (path == '/api/original-recap/status/j1') {
          polls++;
          if (polls < 2) return json({'status': 'processing', 'progress': 40, 'step': 'tts'});
          return json({
            'status': 'completed',
            'progress': 100,
            'output_url': '/files/master.mp4',
            'shorts_urls': ['/files/s1.mp4'],
            'thumbnail_urls': [{'url': '/files/t1.jpg'}],
            'viral_titles': ['VT'],
            'thumbnail_texts': ['TT'],
          });
        }
        if (path == '/files/master.mp4') {
          req.response.add(List<int>.filled(2048, 7));
          return req.response.close();
        }
        return json({'detail': 'nope'}, 404);
      });
    });

    tearDown(() => server.close(force: true));

    test('health uses the ngrok header', () async {
      expect(await OriginalRecapService().checkHealth(base), isTrue);
      expect(seen['/health']!['ngrok'], 'true');
      expect(await OriginalRecapService().checkHealth('http://127.0.0.1:1'), isFalse);
    });

    test('analyze sends the settings and reads scenes', () async {
      final plan = await OriginalRecapService().analyze(
        baseUrl: base,
        youtubeUrl: 'https://youtu.be/x',
        language: 'my',
        personaId: 'comedy_roast',
        lengthMinutes: 5,
        coldOpen: true,
        dualVoice: true,
        visionSheet: false,
        series: const SeriesMemory(seriesName: 'S'),
        geminiApiKey: ' KEY1 ',
      );
      expect(plan.sourceId, 's1');
      expect(plan.scenes.single.text, 'Hi');
      expect(seen['/api/original-recap/analyze']!['ngrok'], 'true');
      final b = bodies['/api/original-recap/analyze'] as Map;
      expect(b['style_id'], 'comedy_roast');
      expect(b['target_duration_minutes'], 5);
      expect(b['enable_dual_voice_banter'], true);
      expect(b['enable_vision_contact_sheet'], false);
      expect((b['series_memory'] as Map)['series_name'], 'S');
      expect(b['gemini_api_key'], 'KEY1');
      expect(b.keys.any((k) => k.toString().contains('mirror') || k.toString().contains('flip')), isFalse);
    });

    test('analyze needs a source and shows the server reason', () async {
      await expectLater(OriginalRecapService().analyze(baseUrl: base, language: 'my', personaId: 'x', lengthMinutes: 3, coldOpen: false, dualVoice: false, visionSheet: false), throwsA(isA<Exception>()));
      await expectLater(
        OriginalRecapService().analyze(baseUrl: base, youtubeUrl: 'bad', language: 'my', personaId: 'x', lengthMinutes: 3, coldOpen: false, dualVoice: false, visionSheet: false),
        throwsA(predicate((e) => e.toString().contains('download failed'))),
      );
    });

    test('render body: aspect, sidekick only with banter, sfx cleared when off', () async {
      const scenes = [OriginalScene(id: 1, sourceStart: 0, sourceEnd: 5, text: 'a', sfx: 'whoosh')];
      Future<Map> run({required bool dual, required bool sfx, required bool vertical}) async {
        final id = await OriginalRecapService().startRender(
          baseUrl: base,
          sourceId: 's1',
          language: 'my',
          engine: 'nara_mini',
          mainVoice: 'Ko Banyar',
          sidekickVoice: 'Shoon',
          dualVoice: dual,
          vertical: vertical,
          burnSubtitles: true,
          blurLowerThird: false,
          enhanceColor: false,
          autoSfx: sfx,
          moodBgm: true,
          generateShorts: true,
          generateThumbnails: true,
          scenes: scenes,
        );
        expect(id, 'j1');
        return bodies['/api/original-recap/render'] as Map;
      }

      var b = await run(dual: true, sfx: true, vertical: false);
      expect(b['output_aspect'], '16:9');
      expect(b['sidekick_voice'], 'Shoon');
      expect((b['scenes'] as List).first['sfx'], 'whoosh');
      b = await run(dual: false, sfx: false, vertical: true);
      expect(b['output_aspect'], '9:16');
      expect(b['sidekick_voice'], isNull);
      expect((b['scenes'] as List).first['sfx'], isNull);
      expect(seen['/api/original-recap/render']!['ngrok'], 'true');
    });

    test('wait for render reads every kind of output, then downloads', () async {
      final svc = OriginalRecapService();
      final updates = <int>[];
      final s = await svc.waitForRender(baseUrl: base, jobId: 'j1', every: const Duration(milliseconds: 10), onUpdate: (u) => updates.add(u.progress));
      expect(updates, [40, 100]);
      expect(s.done, isTrue);
      expect(s.outputs.masterUrl, '/files/master.mp4');
      expect(s.outputs.shortsUrls, ['/files/s1.mp4']);
      expect(s.outputs.thumbnailUrls, ['/files/t1.jpg']);
      expect(s.outputs.viralTitles, ['VT']);
      expect(s.outputs.thumbnailTexts, ['TT']);
      expect(svc.resolveUrl(base, '/files/master.mp4'), '$base/files/master.mp4');
      expect(svc.resolveUrl(base, 'https://x.y/z.mp4'), 'https://x.y/z.mp4');
      expect(svc.defaultDownloadUrl(base, 'j1'), '$base/api/original-recap/download/j1_master');

      final dir = await Directory.systemTemp.createTemp('orsvc');
      addTearDown(() => dir.delete(recursive: true));
      final file = '${dir.path}/m.mp4';
      double last = 0;
      await svc.download(url: svc.resolveUrl(base, '/files/master.mp4'), savePath: file, onProgress: (p) => last = p);
      expect(File(file).lengthSync(), 2048);
      expect(last, 1.0);
      expect(seen['/files/master.mp4']!['ngrok'], 'true');
    });
  });
}
