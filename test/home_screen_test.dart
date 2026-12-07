import 'package:aistudio/core/theme.dart';
import 'package:aistudio/data/project_repo.dart';
import 'package:aistudio/data/segment_repo.dart';
import 'package:aistudio/state/project_store.dart';
import 'package:aistudio/ui/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const _needProject = 'Project တစ်ခု အရင်ဖန်တီးပါ။';

Future<void> _pumpHome(WidgetTester t) async {
  await t.binding.setSurfaceSize(const Size(420, 2200));
  addTearDown(() => t.binding.setSurfaceSize(null));
  final store = ProjectStore(ProjectRepo(), SegmentRepo())..loading = false;
  await t.pumpWidget(ChangeNotifierProvider<ProjectStore>.value(
    value: store,
    child: MaterialApp(theme: buildTheme(), home: HomeScreen(onOpenWorkflow: () {}, onOpenLibrary: () {})),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Home shows four category cards and the standalone tools, nothing twice', (t) async {
    await _pumpHome(t);
    for (final title in ['Recap', 'Voice', 'Subtitle', 'Video', 'Publish']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('Recap · Video · Queue'), findsOneWidget);
    expect(find.text('TTS / MP3 · Dhamma'), findsOneWidget);
    expect(find.text('Subtitle Studio'), findsOneWidget);
    expect(find.text('Index · Scene · Editor · Render'), findsOneWidget);
    expect(find.text('Creator · Library · Fair Use · Upload'), findsOneWidget);

    expect(find.text('Tools & Channels'), findsOneWidget);
    for (final title in ['Nursery Song', 'News Video', 'သတင်း (RSS)', 'Backup / Restore', 'Shorts Studio']) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    // The items that live inside a card are not on the page itself.
    for (final title in ['Recap Studio', 'Video Recap', 'Recap Queue', 'Recap to Recap', 'Original Recap Studio', 'Creator Studio', 'Drama Library', 'Copyright & Fair Use', 'Upload & Thumbnail', 'TTS / MP3', 'Dhamma Studio', 'Video Index', 'Scene Studio', 'Video Editor', 'Render Center']) {
      expect(find.text(title), findsNothing, reason: title);
    }
  });

  testWidgets('each card opens a sheet with its own items', (t) async {
    await _pumpHome(t);
    final sheets = {
      'hubRecap': ['Recap Studio', 'Video Recap', 'Recap Queue', 'Recap to Recap', 'Original Recap Studio'],
      'hubVoice': ['TTS / MP3', 'Dhamma Studio'],
      'hubVideo': ['Video Index', 'Scene Studio', 'Video Editor', 'Render Center'],
      'hubPublish': ['Creator Studio', 'Drama Library', 'Copyright & Fair Use', 'Upload & Thumbnail'],
    };
    for (final e in sheets.entries) {
      await t.tap(find.byKey(Key(e.key)));
      await t.pumpAndSettle();
      for (final title in e.value) {
        expect(find.text(title), findsOneWidget, reason: '${e.key}: $title');
      }
      // Close the sheet by tapping outside it.
      await t.tapAt(const Offset(200, 20));
      await t.pumpAndSettle();
      expect(find.text(e.value.first), findsNothing);
    }
  });

  testWidgets('no technical wording on Home or in the sheets', (t) async {
    await _pumpHome(t);
    final banned = RegExp(r'colab|\bapi\b|url#token|chunk|bitrate|\bfps\b|web app|handoff', caseSensitive: false);
    List<String> texts() => [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? ''];
    for (final x in texts()) {
      expect(banned.hasMatch(x), isFalse, reason: 'Home: $x');
    }
    for (final key in ['hubRecap', 'hubVoice', 'hubVideo', 'hubPublish']) {
      await t.tap(find.byKey(Key(key)));
      await t.pumpAndSettle();
      for (final x in texts()) {
        expect(banned.hasMatch(x), isFalse, reason: '$key: $x');
      }
      await t.tapAt(const Offset(200, 20));
      await t.pumpAndSettle();
    }
  });

  testWidgets('Voice card has ONE Dhamma entry (the old Hub and Offline entries are merged)', (t) async {
    await _pumpHome(t);
    await t.tap(find.byKey(const Key('hubVoice')));
    await t.pumpAndSettle();
    expect(find.text('Dhamma Studio'), findsOneWidget);
    expect(find.text('Dhamma Studio Hub'), findsNothing);
    expect(find.text('Dhamma (Offline)'), findsNothing);
  });

  testWidgets('a project-dependent row asks for a project and closes the sheet', (t) async {
    await _pumpHome(t);
    await t.tap(find.byKey(const Key('hubPublish')));
    await t.pumpAndSettle();
    await t.tap(find.text('Copyright & Fair Use'));
    await t.pumpAndSettle();
    expect(find.text(_needProject), findsOneWidget);
    expect(find.text('Copyright & Fair Use'), findsNothing);
  });

  testWidgets('Subtitle card opens straight away and asks for a project when there is none', (t) async {
    await _pumpHome(t);
    await t.tap(find.byKey(const Key('hubSubtitle')));
    await t.pumpAndSettle();
    expect(find.text(_needProject), findsOneWidget);
  });
}
