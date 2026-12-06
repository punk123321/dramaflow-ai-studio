import 'package:aistudio/ui/quick_voice_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.dramaflow.aistudio/media');
  final calls = <MethodCall>[];
  var recording = false;

  setUp(() {
    calls.clear();
    recording = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'ttsSynthesize':
          return {'path': '/audio/tts1.wav', 'durationMs': 2500, 'sizeBytes': 4000};
        case 'recordStart':
          recording = true;
          return null;
        case 'recordStop':
          recording = false;
          return {'path': '/audio/mic1.m4a', 'durationMs': 3000, 'sizeBytes': 5000};
        case 'pickAudio':
          return {'source': 'content://x/a.mp3', 'durationMs': 9000, 'sizeBytes': 100, 'name': 'a.mp3'};
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> open(WidgetTester t, {String initialText = '', void Function(QuickVoiceResult?)? onResult}) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                final r = await showQuickVoiceSheet(ctx, initialText: initialText);
                onResult?.call(r);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  List<String> names() => [for (final c in calls) c.method];

  testWidgets('initial text is pre-filled', (t) async {
    await open(t, initialText: 'မင်္ဂလာပါ');
    expect(find.text('မင်္ဂလာပါ'), findsOneWidget);
    expect(find.text('အသံထုတ်မယ်'), findsOneWidget);
    expect(find.text('● အသံသွင်းမယ်'), findsOneWidget);
    expect(find.text('ဖိုင်ရွေး'), findsOneWidget);
    expect(find.text('ဒီအသံကို သုံးမယ်'), findsNothing);
  });

  testWidgets('empty text: asks for text and never calls the engine', (t) async {
    await open(t, initialText: '   ');
    await t.tap(find.byKey(const Key('quickVoiceSpeak')));
    await t.pumpAndSettle();
    expect(find.textContaining('စာသား အရင်ရိုက်'), findsOneWidget);
    expect(names(), isNot(contains('ttsSynthesize')));
  });

  testWidgets('TTS: speed goes to the engine, the clip can be used', (t) async {
    QuickVoiceResult? got;
    var done = false;
    await open(t, initialText: 'hello', onResult: (r) {
      got = r;
      done = true;
    });
    await t.tap(find.byKey(const Key('quickVoiceSpeak')));
    await t.pumpAndSettle();
    final synth = calls.firstWhere((c) => c.method == 'ttsSynthesize');
    expect((synth.arguments as Map)['text'], 'hello');
    expect((synth.arguments as Map)['rate'], 1.0);
    expect(find.text('ဒီအသံကို သုံးမယ်'), findsOneWidget);

    await t.tap(find.byKey(const Key('quickVoiceUse')));
    await t.pumpAndSettle();
    expect(done, isTrue);
    expect(got!.source, '/audio/tts1.wav');
    expect(got!.kind, QuickVoiceKind.tts);
    expect(got!.durationMs, 2500);
    expect(got!.label, 'TTS');
    // A used clip is not deleted.
    expect(names(), isNot(contains('deleteFile')));
  });

  testWidgets('missing Burmese voice shows a clear message', (t) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'ttsSynthesize') throw PlatformException(code: 'no_burmese');
      return null;
    });
    await open(t, initialText: 'x');
    await t.tap(find.byKey(const Key('quickVoiceSpeak')));
    await t.pumpAndSettle();
    expect(find.textContaining('မြန်မာအသံ မထည့်ထားပါ'), findsOneWidget);
    expect(find.text('ဒီအသံကို သုံးမယ်'), findsNothing);
  });

  testWidgets('mic: stopping the recording uses it at once', (t) async {
    QuickVoiceResult? got;
    await open(t, onResult: (r) => got = r);
    await t.tap(find.byKey(const Key('quickVoiceMic')));
    await t.pumpAndSettle();
    expect(recording, isTrue);
    expect(find.text('■ ရပ်ပြီး သုံးမယ်'), findsOneWidget);
    await t.tap(find.byKey(const Key('quickVoiceMic')));
    await t.pumpAndSettle();
    expect(recording, isFalse);
    expect(find.byType(QuickVoiceSheet), findsNothing);
    expect(got!.kind, QuickVoiceKind.mic);
    expect(got!.source, '/audio/mic1.m4a');
    expect(got!.label, 'Mic');
    expect(got!.durationMs, 3000);
    // A used clip is kept.
    expect(names(), isNot(contains('deleteFile')));
  });

  testWidgets('file picker gives a preview, then an imported clip; a replaced clip of the app is removed', (t) async {
    QuickVoiceResult? got;
    await open(t, initialText: 'hi', onResult: (r) => got = r);
    await t.tap(find.byKey(const Key('quickVoiceSpeak')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('quickVoiceFile')));
    await t.pumpAndSettle();
    expect(calls.where((c) => c.method == 'deleteFile').map((c) => (c.arguments as Map)['path']), ['/audio/tts1.wav']);
    expect(find.text('ဒီအသံကို သုံးမယ်'), findsOneWidget);
    await t.tap(find.byKey(const Key('quickVoiceUse')));
    await t.pumpAndSettle();
    expect(got!.kind, QuickVoiceKind.imported);
    expect(got!.label, 'a.mp3');
    expect(got!.source, 'content://x/a.mp3');
  });

  testWidgets('closing without using: stops playback, deletes the unused clip, returns null', (t) async {
    QuickVoiceResult? got = const QuickVoiceResult(source: 's', label: 'l', durationMs: 1, sizeBytes: 1, kind: QuickVoiceKind.mic);
    await open(t, initialText: 'hi', onResult: (r) => got = r);
    await t.tap(find.byKey(const Key('quickVoiceSpeak')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('quickVoicePlay')));
    await t.pumpAndSettle();
    expect(names(), contains('playAudio'));

    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();
    expect(find.byType(QuickVoiceSheet), findsNothing);
    expect(got, isNull);
    expect(names(), contains('stopAudio'));
    expect(calls.where((c) => c.method == 'deleteFile').map((c) => (c.arguments as Map)['path']), ['/audio/tts1.wav']);
  });

  testWidgets('closing while recording stops the recording', (t) async {
    await open(t);
    await t.tap(find.byKey(const Key('quickVoiceMic')));
    await t.pumpAndSettle();
    expect(recording, isTrue);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();
    expect(recording, isFalse);
    expect(names(), contains('recordStop'));
  });
}
