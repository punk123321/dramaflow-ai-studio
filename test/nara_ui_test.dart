// The "Download Offline Burmese Voice (Nara Mini v1)" card, its place in the two offline screens, and the draft fields.
import 'package:aistudio/core/nara/nara_voice.dart';
import 'package:aistudio/core/original_recap.dart';
import 'package:aistudio/core/recap_to_recap.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/data/handoff_repo.dart';
import 'package:aistudio/platform/nara_mini_model_manager.dart';
import 'package:aistudio/platform/offline_speech.dart';
import 'package:aistudio/platform/original_recap_renderer.dart';
import 'package:aistudio/state/original_recap_controller.dart';
import 'package:aistudio/ui/nara_voice_card.dart';
import 'package:aistudio/ui/original_recap_studio_screen.dart';
import 'package:aistudio/ui/recap_to_recap_screen.dart';
import 'package:aistudio/platform/recap_to_recap_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// No disk and no network: the state the card draws is set by hand.
class _FakeManager extends NaraMiniModelManager {
  _FakeManager({Set<NaraVoice>? installed, this.finishWith}) {
    installedVoices = installed ?? {};
  }
  final Set<NaraVoice>? finishWith;
  final asked = <List<NaraVoice>>[];
  bool cancelled = false;
  bool _b = false;

  @override
  bool get busy => _b;
  @override
  Future<void> refresh() async {}
  @override
  void cancel() => cancelled = true;

  void startFake(double p, String msg) {
    _b = true;
    phase = NaraPhase.downloading;
    progress = p;
    message = msg;
    notifyListeners();
  }

  @override
  Future<bool> download(Iterable<NaraVoice> voices) async {
    asked.add(voices.toList());
    startFake(0.4, 'Shoon · encoder.onnx · 3.0 MB');
    if (finishWith != null) {
      installedVoices = {...installedVoices, ...finishWith!};
      _b = false;
      phase = NaraPhase.done;
      progress = 1;
      message = 'Offline Burmese အသံ ဆွဲပြီးပါပြီ ✓';
      notifyListeners();
    }
    return true;
  }
}

class _MemDocs extends HandoffRepo {
  final m = <String, String>{};
  @override
  Future<String?> getDoc(int projectId, String kind) async => m['$projectId/$kind'];
  @override
  Future<void> setDoc(int projectId, String kind, String content) async => m['$projectId/$kind'] = content;
}

Widget _card(_FakeManager m, {List<NaraPicker>? pickers, bool enabled = true}) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: NaraVoiceCard(manager: m, enabled: enabled, pickers: pickers ?? [NaraPicker(key: 'p1', label: 'အသံ', value: 'ko-banyar', onChanged: (_) {})]),
        ),
      ),
    );

void main() {
  group('NaraVoiceCard', () {
    testWidgets('not downloaded: badge says so and the download button asks for the chosen voices', (t) async {
      final m = _FakeManager(finishWith: {NaraVoice.koBanyar});
      await t.pumpWidget(_card(m));
      expect(find.text('မဆွဲရသေးပါ'), findsOneWidget);
      expect(find.text('Download Offline Burmese Voice (Nara Mini v1)'), findsOneWidget);
      expect(t.widget<FilledButton>(find.byKey(const Key('nara-download'))).onPressed, isNotNull);
      await t.tap(find.byKey(const Key('nara-download')));
      await t.pump();
      expect(m.asked.single, [NaraVoice.koBanyar]);
      expect(find.text('Ready ✓ Installed'), findsOneWidget);
      expect(t.widget<FilledButton>(find.byKey(const Key('nara-download'))).onPressed, isNull);
      expect(find.text('Offline Burmese Voice ထည့်ပြီးပါပြီ'), findsOneWidget);
    });

    testWidgets('progress bar, message and cancel while downloading', (t) async {
      final m = _FakeManager();
      await t.pumpWidget(_card(m));
      m.startFake(0.4, 'Shoon · encoder.onnx · 3.0 MB');
      await t.pump();
      expect(find.byKey(const Key('nara-progress')), findsOneWidget);
      expect(t.widget<LinearProgressIndicator>(find.byKey(const Key('nara-progress'))).value, 0.4);
      expect(find.text('Shoon · encoder.onnx · 3.0 MB'), findsOneWidget);
      expect(find.text('ဆွဲနေတယ်…'), findsOneWidget);
      expect(t.widget<FilledButton>(find.byKey(const Key('nara-download'))).onPressed, isNull);
      await t.tap(find.byKey(const Key('nara-cancel')));
      expect(m.cancelled, isTrue);
    });

    testWidgets('an error is shown in the card and the button is available again', (t) async {
      final m = _FakeManager();
      await t.pumpWidget(_card(m));
      m.phase = NaraPhase.error;
      m.message = 'အင်တာနက်ဖြင့် မဆွဲနိုင်ပါ';
      m.notifyListeners();
      await t.pump();
      expect(find.byKey(const Key('nara-message')), findsOneWidget);
      expect(t.widget<FilledButton>(find.byKey(const Key('nara-download'))).onPressed, isNotNull);
    });

    testWidgets('a picker lists the four voices (installed ones ticked) and reports the choice', (t) async {
      final m = _FakeManager(installed: {NaraVoice.shoon});
      String? picked;
      await t.pumpWidget(_card(m, pickers: [NaraPicker(key: 'p1', label: 'အသံ', value: 'ko-banyar', onChanged: (v) => picked = v)]));
      await t.tap(find.byKey(const Key('p1')));
      await t.pumpAndSettle();
      for (final v in NaraVoice.values) {
        expect(find.textContaining(v.name), findsWidgets);
      }
      expect(find.text('${NaraVoice.shoon.label}  ✓'), findsOneWidget);
      await t.tap(find.text(NaraVoice.thazin.label).last);
      await t.pumpAndSettle();
      expect(picked, 'thazin');
    });

    testWidgets('Ready needs every wanted voice (Dual-Voice: main + sidekick)', (t) async {
      final m = _FakeManager(installed: {NaraVoice.koBanyar});
      await t.pumpWidget(_card(m, pickers: [
        NaraPicker(key: 'a', label: 'Main', value: 'ko-banyar', onChanged: (_) {}),
        NaraPicker(key: 'b', label: 'Sidekick', value: 'shoon', onChanged: (_) {}),
      ]));
      expect(find.text('မဆွဲရသေးပါ'), findsOneWidget);
      await t.tap(find.byKey(const Key('nara-download')));
      await t.pump();
      expect(m.asked.single.toSet(), {NaraVoice.koBanyar, NaraVoice.shoon});
    });

    testWidgets('disabled while a render runs', (t) async {
      await t.pumpWidget(_card(_FakeManager(), enabled: false));
      expect(t.widget<FilledButton>(find.byKey(const Key('nara-download'))).onPressed, isNull);
    });
  });

  group('drafts', () {
    test('Original: the offline voices are saved and a damaged value falls back', () {
      final d = const OriginalDraft(naraMain: 'htet-myat', naraSide: 'thazin').encode();
      final back = OriginalDraft.decode(d);
      expect(back.naraMain, 'htet-myat');
      expect(back.naraSide, 'thazin');
      expect(OriginalDraft.decode('{"naraMain":"nope","naraSide":3}').naraMain, 'ko-banyar');
      expect(OriginalDraft.decode('{"naraMain":"nope","naraSide":3}').naraSide, 'shoon');
      expect(OriginalDraft.decode(null).naraMain, 'ko-banyar');
      // the online voices are untouched
      expect(const OriginalDraft().mainVoice, 'Ko Banyar');
    });

    test('Recap to Recap: the offline voice is saved', () {
      expect(RecapDraft.decode(const RecapDraft(naraVoice: 'thazin').encode()).naraVoice, 'thazin');
      expect(RecapDraft.decode('{"naraVoice":"x"}').naraVoice, 'ko-banyar');
      expect(const RecapDraft().naraVoice, 'ko-banyar');
    });
  });

  group('screens', () {
    testWidgets('Original Recap Studio, offline Step 3: the card replaces the system-TTS note; the sidekick picker appears with Dual-Voice', (t) async {
      t.view.physicalSize = const Size(900, 7000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final docs = _MemDocs();
      docs.m['-1/${OriginalRecapController.draftKind}'] = const OriginalDraft(mode: OriginalMode.offline, step: 2, dualVoice: true).encode();
      final c = OriginalRecapController(docs: docs, readClipboard: () async => null, loadGeminiKey: () async => '', loadLinked: () async => '');
      await t.pumpWidget(MaterialApp(home: OriginalRecapStudioScreen(key: UniqueKey(), controller: c)));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('or-nara-card')), findsOneWidget);
      expect(find.byKey(const Key('nara-download')), findsOneWidget);
      expect(find.byKey(const Key('or-nara-main')), findsOneWidget);
      expect(find.byKey(const Key('or-nara-side')), findsOneWidget);
      expect(find.byKey(const Key('or-engine')), findsNothing);

      await t.tap(find.byKey(const Key('or-nara-main')));
      await t.pumpAndSettle();
      await t.tap(find.text(NaraVoice.htetMyat.label).last);
      await t.pumpAndSettle();
      expect(c.draft.naraMain, 'htet-myat');
      expect(c.draft.naraSide, 'shoon');
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });

    testWidgets('Original Recap Studio, offline without Dual-Voice: one picker only', (t) async {
      t.view.physicalSize = const Size(900, 7000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final docs = _MemDocs();
      docs.m['-1/${OriginalRecapController.draftKind}'] = const OriginalDraft(mode: OriginalMode.offline, step: 2).encode();
      final c = OriginalRecapController(docs: docs, readClipboard: () async => null, loadGeminiKey: () async => '', loadLinked: () async => '');
      await t.pumpWidget(MaterialApp(home: OriginalRecapStudioScreen(key: UniqueKey(), controller: c)));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('or-nara-main')), findsOneWidget);
      expect(find.byKey(const Key('or-nara-side')), findsNothing);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });

    testWidgets('Original Recap Studio: a "no offline voice" failure shows the download card next to the message', (t) async {
      t.view.physicalSize = const Size(900, 7000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final docs = _MemDocs();
      docs.m['-1/${OriginalRecapController.draftKind}'] = OriginalDraft(
        mode: OriginalMode.offline,
        step: 3,
        localUri: 'file:///v.mp4',
        localMs: 60000,
        localAspect: 1.77,
        scenes: const [OriginalScene(id: 1, sourceStart: 1, sourceEnd: 7, text: 'မင်္ဂလာပါ။')],
      ).encode();
      final c = OriginalRecapController(docs: docs, renderer: _NoVoiceRenderer(), readClipboard: () async => null, loadGeminiKey: () async => '', loadLinked: () async => '');
      await t.pumpWidget(MaterialApp(home: OriginalRecapStudioScreen(key: UniqueKey(), controller: c)));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('or-nara-prompt')), findsNothing);
      await t.tap(find.byKey(const Key('or-render')));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('or-error')), findsOneWidget);
      expect(c.needsNaraDownload, isTrue);
      expect(find.byKey(const Key('or-nara-prompt')), findsOneWidget);
      expect(find.byKey(const Key('nara-download')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });

    testWidgets('Recap to Recap, offline mode: the card with one voice picker', (t) async {
      t.view.physicalSize = const Size(900, 6000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final docs = _MemDocs();
      docs.m['-1/recap_to_recap_draft'] = const RecapDraft(mode: RecapMode.offline).encode();
      await t.pumpWidget(MaterialApp(home: RecapToRecapScreen(key: UniqueKey(), docs: docs, service: RecapToRecapService(), loadGeminiKey: () async => '', loadBackendUrl: () async => '')));
      await t.pump();
      await t.pump();
      expect(find.byKey(const Key('r2r-nara-card')), findsOneWidget);
      expect(find.byKey(const Key('r2r-nara-voice')), findsOneWidget);
      expect(find.byKey(const Key('nara-download')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });
}

/// Fails the way the router does when Nara is not downloaded and the phone has no Burmese voice.
class _NoVoiceRenderer extends OriginalRecapRenderer {
  @override
  Future<OriginalOfflineResult> render({
    required String name,
    required String videoUri,
    required int sourceMs,
    required double sourceAspect,
    required List<OriginalScene> scenes,
    required bool vertical,
    required bool burnSubtitles,
    required bool blurLowerThird,
    required bool enhanceColor,
    required bool moodBgm,
    required bool videoHasSound,
    required bool makeShorts,
    required List<String> thumbnailTexts,
    MusicTrack? bgm,
    NaraVoice mainVoice = NaraVoice.koBanyar,
    NaraVoice sidekickVoice = NaraVoice.shoon,
    bool dualVoice = false,
    void Function(double progress, String status)? onProgress,
    bool Function()? canceled,
  }) async =>
      throw NaraDownloadNeededException(mainVoice);
}
