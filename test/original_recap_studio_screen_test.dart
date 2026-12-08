import 'package:aistudio/core/original_recap.dart';
import 'package:aistudio/data/handoff_repo.dart';
import 'package:aistudio/platform/original_recap_service.dart';
import 'package:aistudio/state/original_recap_controller.dart';
import 'package:aistudio/ui/original_recap_studio_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemDocs extends HandoffRepo {
  final m = <String, String>{};
  @override
  Future<String?> getDoc(int projectId, String kind) async => m['$projectId/$kind'];
  @override
  Future<void> setDoc(int projectId, String kind, String content) async => m['$projectId/$kind'] = content;
}

class _FakeService extends OriginalRecapService {
  String? lastPersona;
  String? lastUrl;
  bool? lastDual;
  String? lastKey;
  int analyzeCalls = 0;
  @override
  Future<bool> checkHealth(String baseUrl) async => baseUrl.isNotEmpty;
  @override
  Future<OriginalScriptPlan> analyze({
    required String baseUrl,
    String? youtubeUrl,
    String? srtText,
    required String language,
    required String personaId,
    String customStyle = '',
    required int lengthMinutes,
    required bool coldOpen,
    required bool dualVoice,
    required bool visionSheet,
    SeriesMemory? series,
    String? geminiApiKey,
  }) async {
    analyzeCalls++;
    lastKey = geminiApiKey;
    lastPersona = personaId;
    lastUrl = youtubeUrl;
    lastDual = dualVoice;
    if (youtubeUrl == 'boom') throw Exception('download failed');
    return const OriginalScriptPlan(
      sourceId: 'src1',
      title: 'Big Fight',
      durationSec: 120,
      viralTitles: ['Title A'],
      scenes: [
        OriginalScene(id: 1, sourceStart: 3, sourceEnd: 9, text: 'Hook words', isHook: true, shortClip: true),
        OriginalScene(id: 2, sourceStart: 20, sourceEnd: 28, text: 'Second words', speaker: 'sidekick'),
      ],
    );
  }
}

const _json = '{"video_title":"T","viral_titles":["V1"],"thumbnail_texts":["W"],'
    '"updated_series_memory":{"series_name":"My Show","episode_number":2,"character_nicknames":{"Ko Aung":"Uncle"},"previous_summary":"s","running_jokes":[]},'
    '"scenes":['
    '{"source_start":1,"source_end":7,"commentator_text":"Alpha","speaker":"main","mood":"funny","short_clip":true},'
    '{"source_start":10,"source_end":18,"commentator_text":"Beta","speaker":"sidekick","mood":"tense"}]}';

class _H {
  _H(this.t, this.c, this.docs, this.svc);
  final WidgetTester t;
  final OriginalRecapController c;
  final _MemDocs docs;
  final _FakeService svc;

  Future<void> tapKey(String k) async {
    await t.tap(find.byKey(Key(k)));
    await t.pump();
    await t.pump();
  }

  Future<void> next() => tapKey('or-next');

  /// Unmounts and disposes so no timer is left pending.
  Future<void> done() async {
    await t.pumpWidget(const SizedBox());
    c.dispose();
  }
}

Future<_H> _pump(WidgetTester t, {String? saved, String? savedSeries, String? clipboard, String key = 'GKEY', String linked = ''}) async {
  t.view.physicalSize = const Size(900, 7000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final docs = _MemDocs();
  if (saved != null) docs.m['-1/${OriginalRecapController.draftKind}'] = saved;
  if (savedSeries != null) docs.m['-1/${OriginalRecapController.seriesKind}'] = savedSeries;
  final svc = _FakeService();
  final c = OriginalRecapController(service: svc, docs: docs, readClipboard: () async => clipboard, loadGeminiKey: () async => key, loadLinked: () async => linked);
  await t.pumpWidget(MaterialApp(home: OriginalRecapStudioScreen(key: UniqueKey(), controller: c)));
  await t.pump();
  await t.pump();
  return _H(t, c, docs, svc);
}

List<String> _texts(WidgetTester t) => [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? ''];

void main() {
  testWidgets('opens on Step 1 (Online) with the sections of the design and no mirror / flip anywhere', (t) async {
    final h = await _pump(t);
    expect(find.text('Original Recap Studio'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      expect(find.byKey(Key('or-step-$i')), findsOneWidget);
    }
    for (final k in ['or-backend', 'or-url', 'or-vision', 'or-series', 'or-next']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(find.byKey(const Key('or-back')), findsNothing);
    expect(find.text('Series Memory / Character Bible'), findsOneWidget);
    for (final x in _texts(t)) {
      expect(x.toLowerCase(), isNot(contains('mirror')));
      expect(x.toLowerCase(), isNot(contains('flip')));
    }
    await h.done();
  });

  testWidgets('a saved draft and the saved series come back', (t) async {
    final saved = const OriginalDraft(mode: OriginalMode.offline, personaId: 'teashop_buddy', lengthMin: 10).encode();
    final lib = const SeriesLibrary().put(const SeriesMemory(seriesName: 'Old Show', episodeNumber: 5)).encode();
    final h = await _pump(t, saved: saved, savedSeries: lib);
    expect(h.c.draft.mode, OriginalMode.offline);
    expect(h.c.draft.personaId, 'teashop_buddy');
    expect(h.c.library.names, ['Old Show']);
    expect(find.byKey(const Key('or-pick-video')), findsOneWidget);
    expect(find.byKey(const Key('or-backend')), findsNothing);
    await h.done();
  });

  testWidgets('Series Memory: typing saves it per series on this phone; picking a saved one fills the fields', (t) async {
    final h = await _pump(t);
    await h.tapKey('or-series');
    await t.enterText(find.byKey(const Key('or-series-name')), 'My Show');
    await t.pump();
    await t.enterText(find.byKey(const Key('or-series-ep')), '3');
    await t.enterText(find.byKey(const Key('or-series-nicks')), 'Ko Aung = Uncle\nMa Mya = Queen');
    await t.enterText(find.byKey(const Key('or-series-summary')), 'Last time...');
    await t.pump();
    expect(h.c.draft.series.seriesName, 'My Show');
    expect(h.c.draft.series.episodeNumber, 3);
    expect(h.c.draft.series.characterNicknames, {'Ko Aung': 'Uncle', 'Ma Mya': 'Queen'});
    expect(h.c.library.names, ['My Show']);
    await t.pump(const Duration(seconds: 2));
    final saved = SeriesLibrary.decode(h.docs.m['-1/${OriginalRecapController.seriesKind}']);
    expect(saved.items['My Show']!.previousSummary, 'Last time...');
    expect(saved.items['My Show']!.episodeNumber, 3);
    await h.done();
  });

  testWidgets('Online: Backend URL shows the health chip; Generate Script fills the scenes', (t) async {
    final h = await _pump(t);
    await t.enterText(find.byKey(const Key('or-backend')), 'https://a.trycloudflare.com');
    await h.tapKey('or-health-check');
    expect(find.text('online'), findsOneWidget);
    await t.enterText(find.byKey(const Key('or-url')), 'https://youtu.be/x');
    await h.next();
    expect(find.byKey(const Key('or-personas')), findsOneWidget);
    expect(kStorytellingPersonas.length, 10);
    await h.tapKey('or-persona-teashop_buddy');
    await t.tap(find.text('10 min'));
    await t.pump();
    await h.tapKey('or-dual');
    expect(h.c.draft.personaId, 'teashop_buddy');
    expect(h.c.draft.lengthMin, 10);
    expect(h.c.draft.dualVoice, isTrue);
    await h.tapKey('or-generate');
    await t.pump();
    expect(h.svc.lastPersona, 'teashop_buddy');
    expect(h.svc.lastUrl, 'https://youtu.be/x');
    expect(h.svc.lastDual, isTrue);
    expect(h.svc.lastKey, 'GKEY');
    expect(h.c.draft.scenes.length, 2);
    expect(find.byKey(const Key('or-info')), findsOneWidget);
    await h.done();
  });

  testWidgets('Online: a YouTube link is needed (notes alone are not enough for the server); no key shows a warning', (t) async {
    final h = await _pump(t, key: '');
    await t.enterText(find.byKey(const Key('or-backend')), 'https://a.trycloudflare.com');
    await h.next();
    expect(find.textContaining('Gemini key မရှိသေးဘူး'), findsOneWidget);
    await h.tapKey('or-generate');
    await t.pump();
    expect(h.svc.analyzeCalls, 0);
    expect(find.byKey(const Key('or-error')), findsOneWidget);
    await h.done();
  });

  testWidgets('Online: the Backend URL follows the saved one address (…/orig); a hand-typed one is kept', (t) async {
    final h = await _pump(t, linked: 'https://new.trycloudflare.com/orig');
    expect(h.c.draft.backendUrl, 'https://new.trycloudflare.com/orig');
    await h.done();
    final h2 = await _pump(t, saved: const OriginalDraft(backendUrl: 'https://old.trycloudflare.com/orig').encode(), linked: 'https://new.trycloudflare.com/orig');
    expect(h2.c.draft.backendUrl, 'https://new.trycloudflare.com/orig');
    await h2.done();
    final h3 = await _pump(t, saved: const OriginalDraft(backendUrl: 'https://mine.example.com').encode(), linked: 'https://new.trycloudflare.com/orig');
    expect(h3.c.draft.backendUrl, 'https://mine.example.com');
    await h3.done();
  });

  testWidgets('Online: a server error is shown in red', (t) async {
    final h = await _pump(t);
    await t.enterText(find.byKey(const Key('or-backend')), 'https://a.trycloudflare.com');
    await t.enterText(find.byKey(const Key('or-url')), 'boom');
    await h.next();
    await h.tapKey('or-generate');
    await t.pump();
    expect(find.text('download failed'), findsOneWidget);
    await h.done();
  });

  testWidgets('Offline: contact sheet needs a video; paste JSON makes scenes and offers the series memory', (t) async {
    final h = await _pump(t);
    await t.tap(find.text('Offline'));
    await t.pump();
    expect(find.byKey(const Key('or-pick-video')), findsOneWidget);
    expect(find.byKey(const Key('or-pick-srt')), findsOneWidget);
    expect(find.byKey(const Key('or-backend')), findsNothing);
    expect(t.widget<OutlinedButton>(find.byKey(const Key('or-sheet'))).onPressed, isNull);
    await h.next();
    expect(find.byKey(const Key('or-copy-prompt')), findsOneWidget);
    expect(find.byKey(const Key('or-generate')), findsNothing);

    await h.tapKey('or-paste-json');
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('or-paste-box')), 'oops');
    await t.tap(find.byKey(const Key('or-paste-go')));
    await t.pumpAndSettle();
    expect(h.c.draft.scenes, isEmpty);
    expect(find.byKey(const Key('or-error')), findsOneWidget);

    await h.tapKey('or-paste-json');
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('or-paste-box')), _json);
    await t.tap(find.byKey(const Key('or-paste-go')));
    await t.pumpAndSettle();
    expect(h.c.draft.scenes.length, 2);
    expect(h.c.draft.scenes[1].speaker, 'sidekick');
    expect(h.c.draft.viralTitles, ['V1']);
    expect(find.byKey(const Key('or-memory-apply')), findsOneWidget);
    await h.tapKey('or-memory-apply');
    expect(h.c.draft.series.seriesName, 'My Show');
    expect(h.c.library.names, ['My Show']);
    expect(find.byKey(const Key('or-memory-apply')), findsNothing);
    await h.done();
  });

  testWidgets('Offline: a Gemini answer on the clipboard is offered when coming back, and applied only on tap', (t) async {
    final h = await _pump(t, saved: const OriginalDraft(mode: OriginalMode.offline, step: 1).encode(), clipboard: _json);
    expect(h.c.draft.scenes, isEmpty);
    await h.c.checkClipboard();
    await t.pump();
    expect(find.byKey(const Key('or-offer-accept')), findsOneWidget);
    expect(h.c.draft.scenes, isEmpty);
    await h.tapKey('or-offer-accept');
    expect(h.c.draft.scenes.length, 2);
    expect(find.byKey(const Key('or-offer-accept')), findsNothing);
    await h.done();
  });

  testWidgets('Step 3: voices follow the engine; banter shows the sidekick; offline has no Auto SFX', (t) async {
    final h = await _pump(t, saved: const OriginalDraft(step: 2).encode());
    expect(find.byKey(const Key('or-engine')), findsOneWidget);
    expect(find.byKey(const Key('or-main-voice')), findsOneWidget);
    expect(find.byKey(const Key('or-side-voice')), findsNothing);
    // The server (v2.1.0) adds no sound effects and no music, so those two switches are off online as well.
    expect(t.widget<Switch>(find.descendant(of: find.byKey(const Key('or-sfx')), matching: find.byType(Switch))).onChanged, isNull);
    expect(t.widget<Switch>(find.descendant(of: find.byKey(const Key('or-bgm')), matching: find.byType(Switch))).onChanged, isNull);

    await t.tap(find.text('Edge-TTS'));
    await t.pump();
    expect(h.c.draft.engine, 'edge_tts');
    expect(h.c.draft.mainVoice, 'my-MM-ThihaNeural');
    expect(h.c.draft.sidekickVoice, 'my-MM-NilarNeural');

    await h.tapKey('or-advanced');
    expect(find.byKey(const Key('or-subs')), findsOneWidget);
    expect(find.byKey(const Key('or-blur')), findsOneWidget);
    expect(find.byKey(const Key('or-color')), findsOneWidget);

    await t.tap(find.text('Offline'));
    await t.pump();
    expect(find.byKey(const Key('or-engine')), findsNothing);
    expect(t.widget<Switch>(find.descendant(of: find.byKey(const Key('or-sfx')), matching: find.byType(Switch))).onChanged, isNull);
    await h.done();
  });

  testWidgets('Step 4: edit text, flip the speaker badge, delete, aspect, shorts; Render needs scenes', (t) async {
    final scenes = [
      const OriginalScene(id: 1, sourceStart: 1, sourceEnd: 7, text: 'Alpha'),
      const OriginalScene(id: 2, sourceStart: 10, sourceEnd: 18, text: 'Beta', speaker: 'sidekick'),
    ];
    final h = await _pump(t, saved: OriginalDraft(step: 3, scenes: scenes).encode());
    expect(find.text('Scene 1'), findsOneWidget);
    expect(find.text('sidekick'), findsOneWidget);
    expect(find.byKey(const Key('or-aspect')), findsOneWidget);
    expect(find.byKey(const Key('or-shorts')), findsOneWidget);
    expect(find.byKey(const Key('or-thumbs')), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('or-render'))).onPressed, isNotNull);

    await t.enterText(find.byKey(const Key('or-text-0')), 'New words');
    await t.pump();
    expect(h.c.draft.scenes[0].text, 'New words');
    await h.tapKey('or-speaker-0');
    expect(h.c.draft.scenes[0].speaker, 'sidekick');
    await h.tapKey('or-short-1');
    expect(h.c.draft.scenes[1].shortClip, isTrue);
    await t.tap(find.text('9:16'));
    await t.pump();
    expect(h.c.draft.vertical, isTrue);

    await h.tapKey('or-del-0');
    expect(h.c.draft.scenes.length, 1);
    expect(h.c.draft.scenes.single.text, 'Beta');
    expect(h.c.draft.scenes.single.id, 1);
    await h.tapKey('or-add-scene');
    expect(h.c.draft.scenes.length, 2);
    await h.tapKey('or-del-0');
    await h.tapKey('or-del-0');
    expect(h.c.draft.scenes, isEmpty);
    expect(t.widget<FilledButton>(find.byKey(const Key('or-render'))).onPressed, isNull);
    await h.done();
  });

  testWidgets('Back and Next move between the four steps and the step is remembered', (t) async {
    final h = await _pump(t);
    await h.next();
    expect(h.c.draft.step, 1);
    expect(find.byKey(const Key('or-back')), findsOneWidget);
    await h.next();
    await h.next();
    expect(h.c.draft.step, 3);
    expect(find.byKey(const Key('or-next')), findsNothing);
    expect(find.byKey(const Key('or-render')), findsOneWidget);
    await h.tapKey('or-back');
    expect(h.c.draft.step, 2);
    await t.pump(const Duration(seconds: 2));
    expect(OriginalDraft.decode(h.docs.m['-1/${OriginalRecapController.draftKind}']).step, 2);
    await h.done();
  });
}
