import 'package:aistudio/core/nursery.dart';
import 'package:flutter_test/flutter_test.dart';

NurseryPackScene _scene(int n, {String line = 'la la', double s = -1, double e = -1}) => NurseryPackScene(
      number: n,
      action: 'action $n',
      line: line,
      imagePrompt: 'image $n. No text.',
      videoPrompt: 'video $n.',
      startSec: s,
      endSec: e,
    );

void main() {
  group('master prompt', () {
    test('songwriter mode asks for the style + lyrics format and carries the twist', () {
      final p = buildMasterPrompt(topic: 'Brush teeth', cast: 'Mimi, Bobo', lang: NurseryLang.english, tempo: 'Upbeat & Bouncy (115 BPM)', twist: 'a funny sneeze part');
      expect(p, contains('SUNO STYLE:'));
      expect(p, contains('LYRICS:'));
      expect(p, contains('Brush teeth'));
      expect(p, contains('Mimi, Bobo'));
      expect(p, contains('a funny sneeze part'));
      expect(p, contains('do not copy'));
    });

    test('episode mode asks for JSON with the keys the importer reads, and has no brand names', () {
      final p = buildMasterPrompt(
        mode: NurseryPromptMode.episode,
        topic: 'Space rocket',
        cast: 'Mimi',
        scenes: 7,
        ratio: '9:16',
        style: NurseryStyle.clay,
        twist: 'add animal sounds',
      );
      for (final k in ['music_style_prompt', 'lyrics', 'scenes', 'scene_num', 'start_sec', 'end_sec', 'action_desc', 'lyric_sub', 'image_prompt', 'video_prompt', 'seo', 'titles', 'description', 'tags']) {
        expect(p, contains('"$k"'), reason: k);
      }
      expect(p, contains('Scenes: 7'));
      expect(p, contains('9:16'));
      expect(p, contains('add animal sounds'));
      expect(p, contains('Return ONLY valid JSON'));
      for (final bad in ['cocomelon', 'pinkfong', 'super simple', 'pixar']) {
        expect(p.toLowerCase(), isNot(contains(bad)), reason: bad);
      }
    });

    test('scene count is kept between 4 and 12; empty cast and twist are handled', () {
      expect(buildMasterPrompt(mode: NurseryPromptMode.episode, scenes: 99), contains('Scenes: 12'));
      expect(buildMasterPrompt(mode: NurseryPromptMode.episode, scenes: 1), contains('Scenes: 4'));
      final p = buildMasterPrompt(mode: NurseryPromptMode.episode);
      expect(p, contains('a cute original cartoon character'));
      expect(p, isNot(contains('Special creative twist')));
    });
  });

  group('importing an AI answer', () {
    const json = '''
{
  "music_style_prompt": "Bouncy kids pop, 115 BPM, ukulele",
  "lyrics": "[Verse 1]\\nHello hello\\nWave your hands",
  "scenes": [
    {"scene_num": 1, "timestamp": "00:00 - 00:08", "start_sec": 0, "end_sec": 8, "action_desc": "Wave", "lyric_sub": "Hello hello", "image_prompt": "img one", "video_prompt": "vid one"},
    {"scene_num": 2, "start_sec": 8, "end_sec": 20.5, "action_desc": "Dance", "lyric_sub": "Wave your hands", "image_prompt": "img two", "video_prompt": "vid two"},
    "not a scene"
  ],
  "seo": {"titles": ["T1", "T2", ""], "description": "Desc #kids", "tags": ["a", "b"]}
}''';

    test('plain JSON', () {
      final e = parseEpisodeJson(json)!;
      expect(e.style, contains('115 BPM'));
      expect(e.lyrics, startsWith('[Verse 1]\nHello'));
      expect(e.scenes.length, 2);
      expect(e.scenes[1].number, 2);
      expect(e.scenes[1].startSec, 8);
      expect(e.scenes[1].endSec, 20.5);
      expect(e.scenes.every((s) => s.hasTime), isTrue);
      expect(e.titles, ['T1', 'T2']);
      expect(e.description, 'Desc #kids');
      expect(e.tags, 'a, b');
    });

    test('inside a code fence and with chatter around it', () {
      expect(parseEpisodeJson('Sure! Here it is:\n```json\n$json\n```\nEnjoy!')!.scenes.length, 2);
      expect(parseEpisodeJson('Here you go $json hope it helps')!.scenes.length, 2);
    });

    test('lyrics only, or scenes without times, still import', () {
      final a = parseEpisodeJson('{"lyrics":"[Chorus]\\nLa la"}')!;
      expect(a.scenes, isEmpty);
      expect(a.lyrics, contains('La la'));
      final b = parseEpisodeJson('{"scenes":[{"action_desc":"x","lyric_sub":"y"}]}')!;
      expect(b.scenes.single.hasTime, isFalse);
      expect(b.scenes.single.number, 1);
    });

    test('a plain song, broken JSON or other JSON is not an episode (null)', () {
      expect(parseEpisodeJson('SUNO STYLE:\nhappy\n\nLYRICS:\n[Verse 1]\nla la'), isNull);
      expect(parseEpisodeJson('{"lyrics": '), isNull);
      expect(parseEpisodeJson('{"hello": 1}'), isNull);
      expect(parseEpisodeJson('[1,2,3]'), isNull);
      expect(parseEpisodeJson(''), isNull);
    });
  });

  group('remix', () {
    test('an own idea is used; a second remix replaces the first', () {
      final s = _scene(3);
      final a = remixScene(s, note: 'rainy day with umbrellas');
      expect(a.imagePrompt, contains('Variation: rainy day with umbrellas.'));
      expect(a.videoPrompt, contains('Variation: rainy day with umbrellas.'));
      expect(a.action, s.action);
      expect(a.number, 3);
      final b = remixScene(a, note: 'snow');
      expect('Variation:'.allMatches(b.imagePrompt).length, 1);
      expect(b.imagePrompt, contains('Variation: snow.'));
      expect(b.imagePrompt, startsWith('image 3. No text.'));
    });

    test('no idea: one of the built-in looks by round, all different', () {
      final s = _scene(1);
      final seen = <String>{for (var i = 0; i < nurseryRemixLooks.length; i++) remixScene(s, round: i).imagePrompt};
      expect(seen.length, nurseryRemixLooks.length);
      expect(remixScene(s, round: nurseryRemixLooks.length).imagePrompt, remixScene(s, round: 0).imagePrompt);
      expect(remixScene(s, round: -1).imagePrompt, contains('Variation:'));
    });
  });

  group('beat and times', () {
    test('beat interval and lyric lines', () {
      expect(beatMs(120), 500);
      expect(beatMs(115), 522);
      expect(beatMs(1), beatMs(40));
      expect(beatMs(9999), beatMs(220));
      expect(karaokeLines('[Verse 1]\nHello there\n(clap hands)\n\nSing along\r\n[Chorus]'), ['Hello there', 'Sing along']);
      expect(karaokeLines('[Intro]'), hasLength(2)); // a fallback so the simulator always has something to show
    });

    test('clock formats', () {
      expect(nurseryClock(0), '00:00');
      expect(nurseryClock(75.9), '01:15');
      expect(nurseryClock(-5), '00:00');
      expect(srtClock(3661.5), '01:01:01,500');
      expect(srtClock(0.04), '00:00:00,040');
      expect(srtClock(double.nan), '00:00:00,000');
    });

    test('scene times: given by the AI, or the song shared by weights, or 8 s a scene', () {
      final given = [_scene(1, s: 0, e: 6), _scene(2, s: 6, e: 20)];
      expect(planSceneTimes(given, songSec: 100), [(0.0, 6.0), (6.0, 20.0)]);
      final plain = [_scene(1), _scene(2), _scene(3)];
      expect(planSceneTimes(plain), [(0.0, 8.0), (8.0, 16.0), (16.0, 24.0)]);
      final w = planSceneTimes([_scene(1), _scene(2)], songSec: 90, weights: [1, 2]);
      expect(w[0].$1, 0);
      expect(w[0].$2, closeTo(30, 1e-9));
      expect(w[1].$2, closeTo(90, 1e-9));
      expect(planSceneTimes([_scene(1), _scene(2)], songSec: 10, weights: [1]), [(0.0, 5.0), (5.0, 10.0)]); // wrong count -> equal
      expect(planSceneTimes([_scene(1), _scene(2)], songSec: 10, weights: [0, 0]), [(0.0, 5.0), (5.0, 10.0)]);
      expect(planSceneTimes(const []), isEmpty);
    });

    test('render weights: AI lengths first, then lyric lengths, else equal', () {
      final ly = splitScenes('[Verse 1]\nHello hello there\n[Chorus]\nLa la');
      expect(ly.length, 2);
      expect(renderWeights([_scene(1, s: 0, e: 4), _scene(2, s: 4, e: 10)], ly), [4.0, 6.0]);
      expect(renderWeights([_scene(1), _scene(2)], ly), sceneWeights(ly));
      expect(renderWeights([_scene(1), _scene(2), _scene(3)], ly), isEmpty);
      expect(renderWeights(const [], const []), isEmpty);
    });
  });

  group('exports', () {
    test('draft srt: numbered, timed, empty lines skipped', () {
      final sc = [_scene(1, line: 'Hello'), _scene(2, line: '  '), _scene(3, line: 'Bye')];
      final srt = buildDraftSrt(sc, [(0.0, 8.0), (8.0, 16.0), (16.0, 24.5)]);
      expect(srt, '1\n00:00:00,000 --> 00:00:08,000\nHello\n\n2\n00:00:16,000 --> 00:00:24,500\nBye\n\n');
      expect(buildDraftSrt(sc, const []), isEmpty);
    });

    test('bible has the style, lyrics, every scene with its times, and the upload text', () {
      final seo = buildSeo(topic: 'Brush teeth', hero: nurseryCharacters[0].desc);
      final t = buildBible(style: 'Bouncy pop', lyrics: '[Verse 1]\nHi', scenes: [_scene(1), _scene(2)], spans: const [(0.0, 8.0), (8.0, 16.0)], seo: seo);
      expect(t, contains('PRODUCTION BIBLE'));
      expect(t, contains('Bouncy pop'));
      expect(t, contains('[Scene 1 | 00:00 - 00:08]'));
      expect(t, contains('[Scene 2 | 00:08 - 00:16]'));
      expect(t, contains('IMG: image 2.'));
      expect(t, contains('VID: video 1.'));
      expect(t, contains('TITLES:'));
      expect(t, contains('TAGS:'));
      expect(buildBible(scenes: [_scene(1)]), isNot(contains('TITLES:')));
    });
  });

  group('saved episodes', () {
    test('encode / decode, newest first, same id replaced, capped, damaged data ignored', () {
      var list = <NurserySaved>[];
      for (var i = 1; i <= 3; i++) {
        list = upsertSaved(list, NurserySaved(id: i, title: 'e$i', updated: i * 10, draft: '{}'));
      }
      expect(list.map((e) => e.id), [3, 2, 1]);
      list = upsertSaved(list, const NurserySaved(id: 1, title: 'again', updated: 99, draft: '{"a":1}'));
      expect(list.map((e) => e.id), [1, 3, 2]);
      expect(list.first.title, 'again');
      expect(upsertSaved([for (var i = 0; i < 40; i++) NurserySaved(id: i + 1, title: '$i', updated: 0, draft: '')], const NurserySaved(id: 500, title: 'n', updated: 0, draft: '')).length, 30);
      final back = decodeSaved(encodeSaved(list));
      expect(back.map((e) => e.id), [1, 3, 2]);
      expect(back.first.draft, '{"a":1}');
      expect(back.first.updated, 99);
      expect(decodeSaved(null), isEmpty);
      expect(decodeSaved('nope'), isEmpty);
      expect(decodeSaved('{"a":1}'), isEmpty);
      expect(decodeSaved('[{"id":1},{"id":"x","draft":"d"},5,{"id":7,"draft":"ok"}]').single.id, 7);
    });

    test('titles', () {
      expect(episodeTitle('  Brush   your teeth ', ''), 'Brush your teeth');
      expect(episodeTitle('x' * 80, '').length, 51);
      expect(episodeTitle('', ''), 'Untitled episode');
      expect(episodeTitle('', nurseryCharacters[0].desc), startsWith('Song with '));
    });
  });

  group('draft with the new fields', () {
    test('everything survives a save and load', () {
      final d = const NurseryDraft().copyWith(
        mode: 1,
        twist: 'funny sneeze',
        pack: [_scene(1, s: 0, e: 5), _scene(2)],
        seoTitles: ['A', 'B'],
        seoTags: 'x, y',
        seoDesc: 'Desc',
        episodeId: 1700000000000,
        whisper: 0,
        speed: 2,
        res: 1,
        kenBurns: false,
        loudnorm: false,
        fades: true,
      );
      final r = NurseryDraft.decode(d.encode());
      expect(r.mode, 1);
      expect(r.twist, 'funny sneeze');
      expect(r.pack.length, 2);
      expect(r.pack[0].hasTime, isTrue);
      expect(r.pack[0].endSec, 5);
      expect(r.pack[1].hasTime, isFalse);
      expect(r.pack[1].imagePrompt, 'image 2. No text.');
      expect(r.seoTitles, ['A', 'B']);
      expect(r.seoTags, 'x, y');
      expect(r.seoDesc, 'Desc');
      expect(r.episodeId, 1700000000000);
      expect(r.whisper, 0);
      expect(r.speed, 2);
      expect(r.res, 1);
      expect(r.kenBurns, isFalse);
      expect(r.loudnorm, isFalse);
      expect(r.fades, isTrue);
    });

    test('old saves and damaged values fall back to safe defaults', () {
      final old = NurseryDraft.decode('{"topic":"x","scenes":6}');
      expect(old.pack, isEmpty);
      expect(old.mode, 0);
      expect(old.kenBurns, isTrue);
      expect(old.loudnorm, isTrue);
      expect(old.fades, isFalse);
      expect(old.whisper, 2);
      final bad = NurseryDraft.decode('{"mode":9,"whisper":-4,"speed":50,"res":7,"kenBurns":"yes","pack":[1,{"n":"x"},{"n":2,"a":"ok"}],"seoTitles":[1,"",  "T"],"episodeId":-3}');
      expect(bad.mode, NurseryPromptMode.values.length - 1);
      expect(bad.whisper, 0);
      expect(bad.speed, nurserySpeeds.length - 1);
      expect(bad.res, nurseryResolutions.length - 1);
      expect(bad.kenBurns, isTrue);
      expect(bad.pack.single.number, 2);
      expect(bad.pack.single.action, 'ok');
      expect(bad.seoTitles, ['T']);
      expect(bad.episodeId, 0);
    });
  });
}
