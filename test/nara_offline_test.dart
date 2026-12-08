// Nara Mini v1 offline voice: the model manager (files, verification, download state) and the TTS routing (Nara first, system
// text-to-speech only when the voice is not downloaded, a clear "download it" error when neither can speak).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aistudio/core/nara/nara_voice.dart';
import 'package:aistudio/core/recap_to_recap.dart';
import 'package:aistudio/platform/audio_channel.dart';
import 'package:aistudio/platform/nara_mini_model_manager.dart';
import 'package:aistudio/platform/nara_mini_tts.dart';
import 'package:aistudio/platform/nara_tts_channel.dart';
import 'package:aistudio/platform/offline_recap_renderer.dart';
import 'package:aistudio/platform/offline_speech.dart';
import 'package:aistudio/platform/original_recap_renderer.dart';
import 'package:aistudio/platform/render_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

final String _voiceJson = File('test/fixtures/nara_shoon_voice.json').readAsStringSync();
const _min = 100; // the real minimum is 64 KB; the fake model files are small

List<int> _onnx(int n) => List<int>.generate(300, (i) => (i * 7 + n) & 0xff);

class _FakeNet implements NaraDownloader {
  _FakeNet(this.files, {this.sums = '', this.failAt});
  final Map<String, List<int>> files; // path under the repo -> bytes
  final String sums;
  final String? failAt;
  final fetched = <String>[];

  String _rel(Uri u) => u.path.replaceFirst('/', '');

  @override
  Future<int?> size(Uri url) async => files[_rel(url)]?.length;

  @override
  Future<void> fetch(Uri url, File dest, void Function(int, int?) onBytes, {bool Function()? canceled}) async {
    final rel = _rel(url);
    fetched.add(rel);
    if (failAt != null && rel.contains(failAt!)) throw const SocketException('offline');
    final b = files[rel];
    if (b == null) throw HttpException('HTTP 404', uri: url);
    await dest.parent.create(recursive: true);
    await dest.writeAsBytes(b);
    onBytes(b.length ~/ 2, b.length);
    onBytes(b.length, b.length);
  }

  @override
  Future<String> text(Uri url) async {
    if (_rel(url) == 'SHA256SUMS' && sums.isNotEmpty) return sums;
    throw HttpException('HTTP 404', uri: url);
  }
}

Map<String, List<int>> _repo(Iterable<NaraVoice> voices) => {
      for (final v in voices) ...{
        'onnx/${v.id}/encoder.onnx': _onnx(1),
        'onnx/${v.id}/decoder.onnx': _onnx(2),
        'onnx/${v.id}/voice.json': utf8.encode(_voiceJson),
      },
    };

NaraMiniModelManager _manager(Directory root, NaraDownloader net, {Future<String> Function(String)? sha}) => NaraMiniModelManager(
      downloader: net,
      rootDir: () async => root,
      sha256: sha ?? (path) async => 'unused',
      minModelBytes: _min,
      baseUrl: 'https://example.test/',
    );

Future<void> _install(Directory root, NaraVoice v) async {
  final dir = Directory(p.join(root.path, v.id))..createSync(recursive: true);
  File(p.join(dir.path, 'encoder.onnx')).writeAsBytesSync(_onnx(1));
  File(p.join(dir.path, 'decoder.onnx')).writeAsBytesSync(_onnx(2));
  File(p.join(dir.path, 'voice.json')).writeAsStringSync(_voiceJson);
}

class _FakeEngine extends NaraEngine {
  final requests = <NaraRequest>[];
  Object? error;
  bool released = false;
  @override
  Future<NaraWav> synthesizeToWav(NaraRequest r) async {
    if (error != null) throw error!;
    requests.add(r);
    return NaraWav(path: r.outputPath, durationMs: 4000, sizeBytes: 192044);
  }

  @override
  Future<void> release() async => released = true;
}

void main() {
  late Directory tmp;
  late Directory root;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('nara_test_');
    root = Directory(p.join(tmp.path, 'models', 'nara_mini_v1'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('voices', () {
    test('four speakers, ids as in the model repository', () {
      expect(NaraVoice.values.map((v) => v.id), ['ko-banyar', 'htet-myat', 'shoon', 'thazin']);
      expect(NaraVoice.fromId('Ko Banyar'), NaraVoice.koBanyar);
      expect(NaraVoice.fromId('thazin'), NaraVoice.thazin);
      expect(NaraVoice.fromId('nope'), isNull);
      expect(NaraVoice.defaultMain.male, isTrue);
      expect(NaraVoice.defaultSide.male, isFalse);
    });

    test('voice.json: vocabulary, centres, style rows', () {
      final m = NaraVoiceMeta.parse(_voiceJson);
      expect(m.vocab.length, 178);
      expect(m.centers.length, m.styleRows);
      expect(m.sampleRate, 24000);
      expect(() => NaraVoiceMeta.parse('{}'), throwsFormatException);
      expect(() => NaraVoiceMeta.parse('[]'), throwsFormatException);
    });
  });

  group('model manager — files', () {
    test('nothing there -> not installed', () async {
      final m = _manager(root, _FakeNet({}));
      expect(await m.isInstalled(NaraVoice.shoon), isFalse);
      await m.refresh();
      expect(m.installedVoices, isEmpty);
      await expectLater(m.loadMeta(NaraVoice.shoon), throwsA(isA<NaraNotInstalledException>()));
    });

    test('complete files -> installed, meta loads', () async {
      await _install(root, NaraVoice.shoon);
      final m = _manager(root, _FakeNet({}));
      expect(await m.isInstalled(NaraVoice.shoon), isTrue);
      expect(await m.isInstalled(NaraVoice.thazin), isFalse);
      await m.refresh();
      expect(m.installedVoices, {NaraVoice.shoon});
      expect((await m.loadMeta(NaraVoice.shoon)).vocab, isNotEmpty);
    });

    test('a Git-LFS pointer text instead of a model is NOT accepted', () async {
      await _install(root, NaraVoice.shoon);
      File(p.join(root.path, 'shoon', 'encoder.onnx')).writeAsStringSync('version https://git-lfs.github.com/spec/v1\noid sha256:abc\nsize 12345678\n${' ' * 200}');
      expect(await _manager(root, _FakeNet({})).isInstalled(NaraVoice.shoon), isFalse);
    });

    test('too small model file or damaged voice.json -> not installed', () async {
      await _install(root, NaraVoice.shoon);
      File(p.join(root.path, 'shoon', 'decoder.onnx')).writeAsBytesSync([1, 2, 3]);
      expect(await _manager(root, _FakeNet({})).isInstalled(NaraVoice.shoon), isFalse);
      await _install(root, NaraVoice.thazin);
      File(p.join(root.path, 'thazin', 'voice.json')).writeAsStringSync('{"vocab": {}}' + ' ' * 100);
      expect(await _manager(root, _FakeNet({})).isInstalled(NaraVoice.thazin), isFalse);
    });

    test('remove deletes the voice folder', () async {
      await _install(root, NaraVoice.shoon);
      final m = _manager(root, _FakeNet({}));
      await m.refresh();
      expect(m.isReady(NaraVoice.shoon), isTrue);
      await m.remove(NaraVoice.shoon);
      expect(m.isReady(NaraVoice.shoon), isFalse);
      expect(Directory(p.join(root.path, 'shoon')).existsSync(), isFalse);
    });

    test('SHA256SUMS lines are parsed (spaces, *binary marker, ./ prefix, junk lines)', () {
      final h = 'a' * 64;
      final h2 = 'B' * 64;
      final m = NaraMiniModelManager.parseSums('$h  onnx/shoon/encoder.onnx\n$h2 *./onnx/shoon/decoder.onnx\nnot a hash  x\n\n$h\n');
      expect(m['onnx/shoon/encoder.onnx'], h);
      expect(m['onnx/shoon/decoder.onnx'], 'b' * 64);
      expect(m.length, 2);
    });
  });

  group('model manager — download', () {
    test('downloads the three files, checks them, installs, reports progress', () async {
      final net = _FakeNet(_repo([NaraVoice.koBanyar]));
      final m = _manager(root, net);
      final seen = <NaraPhase>[];
      final progress = <double>[];
      m.addListener(() {
        seen.add(m.phase);
        progress.add(m.progress);
      });
      final ok = await m.download([NaraVoice.koBanyar]);
      expect(ok, isTrue);
      expect(m.phase, NaraPhase.done);
      expect(m.progress, 1);
      expect(m.isReady(NaraVoice.koBanyar), isTrue);
      expect(net.fetched, ['onnx/ko-banyar/encoder.onnx', 'onnx/ko-banyar/decoder.onnx', 'onnx/ko-banyar/voice.json']);
      expect(seen, contains(NaraPhase.downloading));
      expect(seen, contains(NaraPhase.verifying));
      expect(progress.every((x) => x >= 0 && x <= 1), isTrue);
      // no half-downloaded file is left
      expect(Directory(p.join(root.path, 'ko-banyar')).listSync().where((f) => f.path.endsWith('.part')), isEmpty);
    });

    test('two voices for Dual-Voice Banter; an installed one is not fetched again', () async {
      await _install(root, NaraVoice.koBanyar);
      final net = _FakeNet(_repo(NaraVoice.values));
      final m = _manager(root, net);
      expect(await m.download([NaraVoice.koBanyar, NaraVoice.shoon]), isTrue);
      expect(net.fetched.where((f) => f.contains('ko-banyar')), isEmpty);
      expect(net.fetched.where((f) => f.contains('/shoon/')).length, 3);
      expect(m.installedVoices, {NaraVoice.koBanyar, NaraVoice.shoon});
    });

    test('everything already installed -> done, no network', () async {
      await _install(root, NaraVoice.shoon);
      final net = _FakeNet({});
      final m = _manager(root, net);
      expect(await m.download([NaraVoice.shoon]), isTrue);
      expect(net.fetched, isEmpty);
      expect(m.phase, NaraPhase.done);
    });

    test('SHA-256 from the repository is checked: a wrong hash deletes the file and fails', () async {
      final net = _FakeNet(_repo([NaraVoice.shoon]), sums: '${'0' * 64}  onnx/shoon/encoder.onnx\n');
      final m = _manager(root, net, sha: (_) async => '1' * 64);
      expect(await m.download([NaraVoice.shoon]), isFalse);
      expect(m.phase, NaraPhase.error);
      expect(m.message, contains('SHA-256'));
      expect(m.isReady(NaraVoice.shoon), isFalse);
      expect(File(p.join(root.path, 'shoon', 'encoder.onnx')).existsSync(), isFalse);
      expect(File(p.join(root.path, 'shoon', 'encoder.onnx.part')).existsSync(), isFalse);
    });

    test('SHA-256 that matches installs', () async {
      final net = _FakeNet(_repo([NaraVoice.shoon]), sums: '${'c' * 64}  onnx/shoon/encoder.onnx\n${'c' * 64}  onnx/shoon/decoder.onnx\n${'c' * 64}  onnx/shoon/voice.json\n');
      final hashed = <String>[];
      final m = _manager(root, net, sha: (path) async {
        hashed.add(p.basename(path));
        return 'C' * 64;
      });
      expect(await m.download([NaraVoice.shoon]), isTrue);
      expect(hashed.length, 3);
    });

    test('a file that is a Git-LFS pointer (or tiny) is refused', () async {
      final repo = _repo([NaraVoice.shoon]);
      repo['onnx/shoon/decoder.onnx'] = utf8.encode('version https://git-lfs.github.com/spec/v1\n${' ' * 300}');
      final m = _manager(root, _FakeNet(repo));
      expect(await m.download([NaraVoice.shoon]), isFalse);
      expect(m.phase, NaraPhase.error);
      expect(m.isReady(NaraVoice.shoon), isFalse);
    });

    test('no internet -> a friendly Burmese message, nothing half-installed', () async {
      final m = _manager(root, _FakeNet(_repo([NaraVoice.shoon]), failAt: 'decoder'));
      expect(await m.download([NaraVoice.shoon]), isFalse);
      expect(m.phase, NaraPhase.error);
      expect(m.message, contains('အင်တာနက်'));
      expect(m.isReady(NaraVoice.shoon), isFalse);
      expect(m.busy, isFalse);
    });

    test('a 404 is reported, the next try works', () async {
      final repo = _repo([NaraVoice.shoon])..remove('onnx/shoon/voice.json');
      final m = _manager(root, _FakeNet(repo));
      expect(await m.download([NaraVoice.shoon]), isFalse);
      expect(m.phase, NaraPhase.error);
      expect(await _manager(root, _FakeNet(_repo([NaraVoice.shoon]))).download([NaraVoice.shoon]), isTrue);
    });

    test('cancel stops cleanly', () async {
      late NaraMiniModelManager m;
      final net = _CancelNet(_repo([NaraVoice.shoon]), () => m.cancel());
      m = _manager(root, net);
      expect(await m.download([NaraVoice.shoon]), isFalse);
      expect(m.phase, NaraPhase.idle);
      expect(m.isReady(NaraVoice.shoon), isFalse);
      expect(m.busy, isFalse);
    });

    test('a second download while one runs is ignored', () async {
      final gate = Completer<void>();
      final m = _manager(root, _SlowNet(_repo([NaraVoice.shoon]), gate.future));
      final first = m.download([NaraVoice.shoon]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(m.busy, isTrue);
      expect(await m.download([NaraVoice.shoon]), isFalse);
      gate.complete();
      expect(await first, isTrue);
    });
  });

  group('offline speech routing', () {
    NaraMiniTts tts(NaraMiniModelManager m, _FakeEngine e) => NaraMiniTts(manager: m, engine: e, outputPathFor: (name) async => p.join(tmp.path, '${NaraMiniTts.safeName(name)}.wav'));

    test('Nara is used when the voice is downloaded; the system voice is not touched', () async {
      await _install(root, NaraVoice.koBanyar);
      final e = _FakeEngine();
      final used = <SpeechEngineUsed>[];
      var systemCalls = 0;
      final s = OfflineSpeech(
        nara: tts(_manager(root, _FakeNet({})), e),
        system: (t, n, r, pt) async {
          systemCalls++;
          return AudioFile(source: '/sys/$n.wav', durationMs: 1, sizeBytes: 1);
        },
        onEngine: used.add,
      );
      final f = await s.speak('ဒီနေ့ ကျွန်တော်တို့ ပြောပြမယ့် ဇာတ်လမ်းက တကယ်ကို အံ့သြစရာကောင်းပါတယ်။', 'r2r scene/1', voice: NaraVoice.koBanyar, rate: 1.1);
      expect(systemCalls, 0);
      expect(used, [SpeechEngineUsed.nara]);
      expect(f.durationMs, 4000);
      expect(p.basename(f.source), 'r2r_scene_1.wav');
      final r = e.requests.single;
      expect(r.voice, 'ko-banyar');
      expect(r.speed, 1.1);
      expect(r.modelDir, endsWith('ko-banyar'));
      expect(r.pieces, isNotEmpty);
      expect(r.pieces.first.tokens, isNotEmpty);
      expect(r.pieces.every((x) => x.tokens.length <= 508), isTrue);
    });

    test('speed is kept inside what the model can do', () async {
      await _install(root, NaraVoice.shoon);
      final e = _FakeEngine();
      final n = tts(_manager(root, _FakeNet({})), e);
      await n.speak('မင်္ဂလာပါ။', 'a', voice: NaraVoice.shoon, rate: 9);
      await n.speak('မင်္ဂလာပါ။', 'b', voice: NaraVoice.shoon, rate: 0.01);
      expect(e.requests.map((r) => r.speed), [2.0, 0.5]);
    });

    test('Dual-Voice: each speaker gets its own voice (all four work offline)', () async {
      for (final v in NaraVoice.values) {
        await _install(root, v);
      }
      final e = _FakeEngine();
      final s = OfflineSpeech(nara: tts(_manager(root, _FakeNet({})), e), system: (t, n, r, pt) async => throw StateError('system must not be used'));
      for (final v in NaraVoice.values) {
        await s.speak('မင်္ဂလာပါ။', 'x_${v.id}', voice: v);
      }
      expect(e.requests.map((r) => r.voice), ['ko-banyar', 'htet-myat', 'shoon', 'thazin']);
      expect(OriginalRecapRenderer.voiceOf('main', true, NaraVoice.koBanyar, NaraVoice.shoon), NaraVoice.koBanyar);
      expect(OriginalRecapRenderer.voiceOf('sidekick', true, NaraVoice.koBanyar, NaraVoice.shoon), NaraVoice.shoon);
      expect(OriginalRecapRenderer.voiceOf('sidekick', false, NaraVoice.koBanyar, NaraVoice.shoon), NaraVoice.koBanyar);
    });

    test('not downloaded -> the phone voice speaks', () async {
      final e = _FakeEngine();
      final used = <SpeechEngineUsed>[];
      final s = OfflineSpeech(
        nara: tts(_manager(root, _FakeNet({})), e),
        system: (t, n, r, pt) async => AudioFile(source: '/sys/$n.wav', durationMs: 2000, sizeBytes: 5),
        onEngine: used.add,
      );
      final f = await s.speak('မင်္ဂလာပါ။', 'n1', voice: NaraVoice.shoon, pitch: 1.2);
      expect(f.source, '/sys/n1.wav');
      expect(used, [SpeechEngineUsed.system]);
      expect(e.requests, isEmpty);
    });

    test('not downloaded and the phone has no Burmese voice -> a clear "download it" error, not a dead end', () async {
      final s = OfflineSpeech(
        nara: tts(_manager(root, _FakeNet({})), _FakeEngine()),
        system: (t, n, r, pt) async => throw PlatformException(code: 'no_burmese', message: 'Burmese voice is not installed on this phone'),
      );
      await expectLater(
        s.speak('မင်္ဂလာပါ။', 'n1', voice: NaraVoice.shoon),
        throwsA(isA<NaraDownloadNeededException>().having((e) => e.message, 'message', allOf(contains('Download Offline Burmese Voice'), contains('Nara Mini v1')))),
      );
    });

    test('Nara installed but failing -> falls back to the phone voice; if that fails too the real reason is shown', () async {
      await _install(root, NaraVoice.shoon);
      final e = _FakeEngine()..error = PlatformException(code: 'nara_failed', message: 'ဖုန်း memory မလုံလောက်ပါ');
      final used = <SpeechEngineUsed>[];
      final ok = OfflineSpeech(nara: tts(_manager(root, _FakeNet({})), e), system: (t, n, r, pt) async => AudioFile(source: '/sys/$n.wav', durationMs: 1, sizeBytes: 1), onEngine: used.add);
      expect((await ok.speak('မင်္ဂလာပါ။', 'a', voice: NaraVoice.shoon)).source, '/sys/a.wav');
      expect(used, [SpeechEngineUsed.system]);

      final bad = OfflineSpeech(nara: tts(_manager(root, _FakeNet({})), e), system: (t, n, r, pt) async => throw PlatformException(code: 'no_burmese', message: 'no voice'));
      await expectLater(bad.speak('မင်္ဂလာပါ။', 'a', voice: NaraVoice.shoon), throwsA(predicate((x) => x.toString().contains('memory မလုံလောက်ပါ') && x.toString().contains('Nara'))));
    });

    test('English-only text says so (the phone voice would not read it better)', () async {
      await _install(root, NaraVoice.shoon);
      final s = OfflineSpeech(nara: tts(_manager(root, _FakeNet({})), _FakeEngine()), system: (t, n, r, pt) async => throw StateError('system must not be used'));
      await expectLater(s.speak('Hello world', 'a', voice: NaraVoice.shoon), throwsA(isA<NaraNoSpeechException>()));
    });

    test('release frees the engine and never throws', () async {
      final e = _FakeEngine();
      await OfflineSpeech(nara: tts(_manager(root, _FakeNet({})), e), system: (t, n, r, pt) async => throw StateError('x')).release();
      expect(e.released, isTrue);
    });
  });

  group('renderers use the routing', () {
    test('Recap to Recap offline: the clips come from Nara (chosen voice), reach the render job unchanged, then are cleaned up', () async {
      await _install(root, NaraVoice.thazin);
      final e = _FakeEngine();
      final events = StreamController<RenderEvent>.broadcast();
      final deleted = <String>[];
      Map<String, Object?>? job;
      final speech = OfflineSpeech(
        nara: NaraMiniTts(manager: _manager(root, _FakeNet({})), engine: e, outputPathFor: (n) async => '/files/audio/$n.wav'),
        system: (t, n, r, pt) async => throw StateError('system must not be used'),
      );
      final r = OfflineRecapRenderer(
        speech: speech,
        start: (j) async {
          job = j;
          scheduleMicrotask(() => events.add(const RenderDone(path: '/out/r.mp4', sizeBytes: 10, durationMs: 9000, height: 1080)));
        },
        events: events.stream,
        deleteAudio: (path) async => deleted.add(path),
      );
      final res = await r.render(
        name: 'recap_x',
        videoUri: 'file:///v.mp4',
        sourceMs: 100000,
        sourceAspect: 16 / 9,
        scenes: const [
          RecapScene(id: 1, sourceStart: 10, sourceEnd: 14, text: 'မင်္ဂလာပါ။'),
          RecapScene(id: 2, sourceStart: 20, sourceEnd: 26, text: 'ဒီနေ့ ဇာတ်လမ်းက အံ့သြစရာကောင်းပါတယ်။'),
        ],
        vertical: false,
        burnSubtitles: true,
        blurLowerThird: false,
        enhanceColor: false,
        bgmDucking: true,
        videoHasSound: true,
        naraVoice: NaraVoice.thazin,
      );
      expect(res.path, '/out/r.mp4');
      expect(e.requests.map((x) => x.voice), ['thazin', 'thazin']);
      expect(e.released, isTrue);
      expect((job!['voiceLanes'] as List).length, 1);
      expect(deleted, ['/files/audio/r2r_scene_1.wav', '/files/audio/r2r_scene_2.wav']);
      await events.close();
    });
  });
}

class _CancelNet extends _FakeNet {
  _CancelNet(super.files, this.onFetch);
  final void Function() onFetch;
  @override
  Future<void> fetch(Uri url, File dest, void Function(int, int?) onBytes, {bool Function()? canceled}) async {
    onFetch(); // the person taps Cancel while the first file is coming
    await super.fetch(url, dest, onBytes, canceled: canceled);
  }
}

class _SlowNet extends _FakeNet {
  _SlowNet(super.files, this.gate);
  final Future<void> gate;
  @override
  Future<void> fetch(Uri url, File dest, void Function(int, int?) onBytes, {bool Function()? canceled}) async {
    await gate;
    await super.fetch(url, dest, onBytes, canceled: canceled);
  }
}
