import 'package:aistudio/core/recap_to_recap.dart';
import 'package:aistudio/data/handoff_repo.dart';
import 'package:aistudio/platform/recap_to_recap_service.dart';
import 'package:aistudio/ui/recap_to_recap_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemDocs extends HandoffRepo {
  final m = <String, String>{};
  @override
  Future<String?> getDoc(int projectId, String kind) async => m['$projectId/$kind'];
  @override
  Future<void> setDoc(int projectId, String kind, String content) async => m['$projectId/$kind'] = content;
}

class _FakeService extends RecapToRecapService {
  String? lastKey;
  String? lastStyle;
  @override
  Future<bool> checkHealth(String baseUrl) async => true;
  @override
  Future<RecapAnalysis> analyze({
    required String baseUrl,
    required String youtubeUrl,
    required String language,
    required String style,
    String customStyle = '',
    required bool enableHook,
    int maxScenes = 10,
    String? geminiApiKey,
  }) async {
    lastKey = geminiApiKey;
    lastStyle = style;
    if (youtubeUrl == 'boom') throw Exception('download failed');
    return const RecapAnalysis(
      sourceId: 'src1',
      title: 'Big Fight',
      durationSec: 120,
      scenes: [
        RecapScene(id: 1, sourceStart: 3, sourceEnd: 9, text: 'Hook words', motion: 'punch_zoom', isHook: true),
        RecapScene(id: 2, sourceStart: 20, sourceEnd: 28, text: 'Second words'),
      ],
    );
  }
}

const _json = '{"video_title":"T","scenes":['
    '{"source_start":1,"source_end":7,"commentator_text":"Alpha","motion_type":"face_zoom_in"},'
    '{"source_start":10,"source_end":18,"commentator_text":"Beta","motion_type":"action_zoom_out"},'
    '{"source_start":30,"source_end":36,"commentator_text":"Gamma","motion_type":"none"}]}';

Future<(_MemDocs, _FakeService)> _pump(WidgetTester t, {String? saved, String linked = ''}) async {
  t.view.physicalSize = const Size(900, 6000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final docs = _MemDocs();
  if (saved != null) docs.m['-1/recap_to_recap_draft'] = saved;
  final svc = _FakeService();
  await t.pumpWidget(MaterialApp(home: RecapToRecapScreen(key: UniqueKey(), docs: docs, service: svc, loadGeminiKey: () async => 'GKEY', loadBackendUrl: () async => linked)));
  await t.pump();
  await t.pump();
  return (docs, svc);
}

void main() {
  testWidgets('starts Online with the sections of the design, and has no mirror option', (t) async {
    await _pump(t);
    expect(find.text('Recap to Recap'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    for (final x in ['Commentator Style', 'Fight / Sports', 'Movie / Drama', 'News / Analyst', 'Hype / Shorts', 'Custom', 'Target Language', 'Motion & Visual Polish', 'Lower-Third Soft Blur', 'Subtle Color Enhancement', 'Auto BGM Ducking', 'Face Zoom In', 'Action Zoom Out', 'Punch Zoom', 'Render MP4']) {
      expect(find.textContaining(x), findsWidgets, reason: x);
    }
    expect(find.byKey(const Key('r2r-aspect')), findsOneWidget);
    expect(find.byKey(const Key('r2r-backend')), findsOneWidget);
    final all = [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? ''];
    // The only mention is the note that the app does not do it.
    expect(all.where((x) => x.toLowerCase().contains('mirror') && !x.contains('မပါဘူး')), isEmpty);
    expect(find.byType(Switch).evaluate().length, greaterThanOrEqualTo(5));
    expect(t.widget<FilledButton>(find.byKey(const Key('r2r-render'))).onPressed, isNull);
  });

  testWidgets('Online analyze fills the scenes, sends the Gemini key and shows the info', (t) async {
    final (_, svc) = await _pump(t);
    await t.enterText(find.byKey(const Key('r2r-url')), 'https://youtu.be/x');
    await t.enterText(find.byKey(const Key('r2r-backend')), 'https://a.trycloudflare.com');
    await t.tap(find.byKey(const Key('r2r-style-hype_shorts')));
    await t.pump();
    await t.tap(find.byKey(const Key('r2r-analyze')));
    await t.pump();
    await t.pump();
    expect(svc.lastKey, 'GKEY');
    expect(svc.lastStyle, 'hype_shorts');
    expect(find.text('Scene 1 · HOOK'), findsOneWidget);
    expect(find.text('Scene 2'), findsOneWidget);
    expect(find.text('Hook words'), findsOneWidget);
    expect(find.byKey(const Key('r2r-info')), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('r2r-render'))).onPressed, isNotNull);
  });

  testWidgets('Online analyze error is shown in red text', (t) async {
    await _pump(t);
    await t.enterText(find.byKey(const Key('r2r-url')), 'boom');
    await t.enterText(find.byKey(const Key('r2r-backend')), 'https://a.trycloudflare.com');
    await t.tap(find.byKey(const Key('r2r-analyze')));
    await t.pump();
    await t.pump();
    expect(find.text('download failed'), findsOneWidget);
  });

  testWidgets('Offline: Gemini JSON paste makes editable scenes; edit, motion, delete, add; draft is saved', (t) async {
    final (docs, _) = await _pump(t);
    await t.tap(find.text('Offline'));
    await t.pump();
    expect(find.byKey(const Key('r2r-paste')), findsOneWidget);
    expect(find.byKey(const Key('r2r-backend')), findsNothing);

    await t.enterText(find.byKey(const Key('r2r-paste')), 'oops');
    await t.tap(find.byKey(const Key('r2r-read-json')));
    await t.pump();
    expect(find.byKey(const Key('r2r-error')), findsOneWidget);

    await t.enterText(find.byKey(const Key('r2r-paste')), _json);
    await t.tap(find.byKey(const Key('r2r-read-json')));
    await t.pump();
    expect(find.text('Scene 3'), findsOneWidget);
    expect(find.byKey(const Key('r2r-error')), findsNothing);

    await t.enterText(find.byKey(const Key('r2r-text-1')), 'Beta edited');
    await t.enterText(find.byKey(const Key('r2r-start-1')), '0:12');
    await t.tap(find.byKey(const Key('r2r-motion-1-punch_zoom')));
    await t.pump();

    await t.tap(find.byKey(const Key('r2r-del-0')));
    await t.pump();
    expect(find.text('Scene 3'), findsNothing);
    expect(find.text('Alpha'), findsNothing);

    await t.tap(find.byKey(const Key('r2r-add-scene')));
    await t.pump();
    expect(find.text('Scene 3'), findsOneWidget);

    await t.pump(const Duration(seconds: 2));
    final d = RecapDraft.decode(docs.m['-1/recap_to_recap_draft']);
    expect(d.mode, RecapMode.offline);
    expect(d.scenes.length, 3);
    expect(d.scenes[0].text, 'Beta edited');
    expect(d.scenes[0].sourceStart, 12);
    expect(d.scenes[0].motion, 'punch_zoom');
    expect(d.scenes[1].text, 'Gamma');
    expect(d.scenes.map((s) => s.id), [1, 2, 3]);
  });

  testWidgets('motion preset changes every scene; polish switches and aspect are saved', (t) async {
    final (docs, _) = await _pump(t);
    await t.tap(find.text('Offline'));
    await t.pump();
    await t.enterText(find.byKey(const Key('r2r-paste')), _json);
    await t.tap(find.byKey(const Key('r2r-read-json')));
    await t.pump();
    await t.tap(find.byKey(const Key('r2r-motion-action_zoom_out')));
    await t.tap(find.byKey(const Key('r2r-blur')));
    await t.tap(find.byKey(const Key('r2r-color')));
    await t.tap(find.descendant(of: find.byKey(const Key('r2r-aspect')), matching: find.text('9:16')));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    final d = RecapDraft.decode(docs.m['-1/recap_to_recap_draft']);
    expect(d.scenes.every((s) => s.motion == 'action_zoom_out'), isTrue);
    expect(d.blurLowerThird, isTrue);
    expect(d.enhanceColor, isTrue);
    expect(d.vertical, isTrue);
  });

  testWidgets('the Backend URL follows the one Colab address saved in Settings', (t) async {
    // Nothing typed yet: filled from the one address.
    await _pump(t, linked: 'https://new.trycloudflare.com/r2r');
    expect(t.widget<TextField>(find.byKey(const Key('r2r-backend'))).controller!.text, 'https://new.trycloudflare.com/r2r');
  });

  testWidgets('an old address that came from the one address is replaced, a hand-typed one is kept', (t) async {
    final old = const RecapDraft(backendUrl: 'https://old.trycloudflare.com/r2r').encode();
    await _pump(t, saved: old, linked: 'https://new.trycloudflare.com/r2r');
    expect(t.widget<TextField>(find.byKey(const Key('r2r-backend'))).controller!.text, 'https://new.trycloudflare.com/r2r');
    final mine = const RecapDraft(backendUrl: 'https://mine.example.com').encode();
    await _pump(t, saved: mine, linked: 'https://new.trycloudflare.com/r2r');
    expect(t.widget<TextField>(find.byKey(const Key('r2r-backend'))).controller!.text, 'https://mine.example.com');
  });

  testWidgets('a saved draft comes back', (t) async {
    final saved = const RecapDraft(
      mode: RecapMode.offline,
      style: 'custom',
      customStyle: 'funny uncle',
      notes: 'my notes',
      scenes: [RecapScene(id: 1, sourceStart: 1, sourceEnd: 9, text: 'Saved scene')],
    ).encode();
    await _pump(t, saved: saved);
    expect(find.text('Saved scene'), findsOneWidget);
    expect(find.text('funny uncle'), findsOneWidget);
    expect(find.text('my notes'), findsOneWidget);
    expect(find.byKey(const Key('r2r-download')), findsOneWidget);
  });
}
