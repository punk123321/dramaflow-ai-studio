import 'package:aistudio/core/theme.dart';
import 'package:aistudio/data/app_db.dart';
import 'package:aistudio/data/recap_backend_repo.dart';
import 'package:aistudio/ui/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Real database work runs outside the test clock: wait for it in small steps until [done] (at most ~10 s).
Future<void> settle(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('Settings: one address box saves the Colab backend; a half address is refused', (t) async {
    await t.runAsync(() async {
      await AppDb.closeForTest();
      await databaseFactory.deleteDatabase(p.join(await databaseFactory.getDatabasesPath(), 'dramaflow.db'));
    });
    await t.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: const SettingsScreen()));
    await settle(t, () => find.byKey(const Key('backendField')).evaluate().isNotEmpty);

    expect(find.text('Colab Backend'), findsOneWidget);
    expect(find.byKey(const Key('backendField')), findsOneWidget);

    await t.enterText(find.byKey(const Key('backendField')), 'https://x.trycloudflare.com');
    await t.tap(find.byKey(const Key('backendSave')));
    await t.pump();
    expect(find.textContaining('URL#TOKEN တစ်ကြောင်းလုံး'), findsOneWidget);

    await t.enterText(find.byKey(const Key('backendField')), 'https://x.trycloudflare.com#TOK');
    await t.tap(find.byKey(const Key('backendSave')));
    await settle(t, () => find.textContaining('လေးခုလုံး ဒီ address').evaluate().isNotEmpty);
    expect(find.textContaining('လေးခုလုံး ဒီ address'), findsOneWidget);

    final saved = await t.runAsync(() => RecapBackendRepo().load());
    expect((saved!.url, saved.token), ('https://x.trycloudflare.com', 'TOK'));
    expect(find.text('✓ Recap'), findsNothing); // not checked yet
    expect(find.text('· Recap'), findsOneWidget);
  });
}
