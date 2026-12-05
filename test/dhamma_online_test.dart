import 'dart:convert';

import 'package:aistudio/core/dhamma_offline.dart';
import 'package:aistudio/core/dhamma_online.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chunk plan covers the file exactly, last piece is short', () {
    final p = chunkPlan(12 * 1024 * 1024);
    expect(p.length, 3);
    expect(p.map((c) => c.index), [0, 1, 2]);
    expect(p[0].offset, 0);
    expect(p[1].offset, dhammaChunkBytes);
    expect(p.last.length, 2 * 1024 * 1024);
    expect(p.fold<int>(0, (s, c) => s + c.length), 12 * 1024 * 1024);
    expect(chunkPlan(dhammaChunkBytes).length, 1);
    expect(chunkPlan(0), isEmpty);
    expect(chunkPlan(10, chunk: 4).map((c) => c.length), [4, 4, 2]);
  });

  test('upload id only has letters, digits, _ and -', () {
    expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(dhammaUploadId(1700000000000, -42)), true);
  });

  test('upload kind from the file name', () {
    expect(dhammaUploadKind('Talk.MP3'), 'audio');
    expect(dhammaUploadKind('a.mp4'), 'video');
    expect(dhammaUploadKind('a.PNG'), 'image');
    expect(dhammaUploadKind('a.zip'), 'other');
    expect(dhammaUploadKind('noext'), 'other');
  });

  test('size: 720p and 1080p of each shape', () {
    expect(dhammaSize(DhammaShape.wide, false), (1280, 720));
    expect(dhammaSize(DhammaShape.wide, true), (1920, 1080));
    expect(dhammaSize(DhammaShape.tall, true), (1080, 1920));
    expect(dhammaSize(DhammaShape.square, true), (1080, 1080));
  });

  test('export body has what the server needs', () {
    final b = buildDhammaExportBody(
      serverAudioPath: '/content/dhamma_pro/data/uploads/1_a_talk.mp3',
      pngBase64: base64Encode([1, 2, 3]),
      shape: DhammaShape.wide,
      hd: true,
      title: 'Metta Sutta',
      speaker: ' Sayadaw ',
      audio: const DhammaAudioOptions(normalize: true, bell: true),
      srtPath: '/x/auto.srt',
    );
    expect(b['audio_path'], '/content/dhamma_pro/data/uploads/1_a_talk.mp3');
    expect(b['mode'], 'static');
    expect(b['width'], 1920);
    expect(b['height'], 1080);
    expect((b['full_png'] as String).startsWith('data:image/png;base64,'), true);
    expect(b['normalize_audio'], true);
    expect(b['denoise_audio'], false);
    expect(b['add_bell'], true);
    expect(b['title_slug'], 'dhamma_Metta_Sutta');
    expect(b['speaker_name'], 'Sayadaw');
    expect(b['srt_path'], '/x/auto.srt');
    expect(buildDhammaExportBody(serverAudioPath: 'p', pngBase64: '', shape: DhammaShape.tall, hd: false, title: '').containsKey('srt_path'), false);
  });

  test('whisper body only takes known languages and models', () {
    expect(buildWhisperBody('/a.mp3')['language'], 'my');
    expect(buildWhisperBody('/a.mp3', language: 'xx', model: 'huge')['model_size'], 'small');
    expect(buildWhisperBody('/a.mp3', language: 'auto', model: 'medium')['language'], 'auto');
  });

  test('job reply', () {
    final j = DhammaJob.tryParse({'status': 'running', 'percent': 150, 'stage': 'FFmpeg', 'filename': null});
    expect(j!.percent, 100);
    expect(j.finished, false);
    final d = DhammaJob.tryParse({'status': 'done', 'percent': 100, 'stage': 'ok', 'filename': 'x.mp4', 'srt_path': '/s.srt', 'count': 12});
    expect(d!.ok && d.finished, true);
    expect(d.filename, 'x.mp4');
    expect(d.srtPath, '/s.srt');
    expect(DhammaJob.tryParse({'status': 'error', 'error': 'boom'})!.error, 'boom');
    expect(DhammaJob.tryParse('nope'), isNull);
    expect(DhammaJob.tryParse({'percent': 1}), isNull);
  });

  test('drive browse reply and parent folder', () {
    final r = parseDriveBrowse(jsonEncode({
      'path': '/content/drive/MyDrive/Talks',
      'items': [
        {'name': 'Old', 'path': '/content/drive/MyDrive/Talks/Old', 'is_dir': true, 'size_str': ''},
        {'name': 'a.mp3', 'path': '/content/drive/MyDrive/Talks/a.mp3', 'is_dir': false, 'size_str': '12.0 MB'},
        {'bad': 1},
      ],
    }));
    expect(r!.items.length, 2);
    expect(r.items.first.isDir, true);
    expect(r.items.last.sizeText, '12.0 MB');
    expect(parseDriveBrowse('{}'), isNull);
    expect(parseDriveBrowse('x'), isNull);
    expect(driveParent('/content/drive/MyDrive/Talks'), '/content/drive/MyDrive');
    expect(driveParent('/content/drive/MyDrive'), '/content/drive');
    expect(driveParent('/content/drive'), '/content/drive');
    expect(driveParent('/etc/passwd'), '/content/drive/MyDrive');
  });

  test('health reply and badge', () {
    final h = DhammaHealth.tryParse(jsonEncode({'ok': true, 'gpu': 'T4', 'drive_mounted': true, 'disk_free_gb': 40.5, 'queue_size': 1}));
    expect(h!.label, 'Colab GPU');
    expect(h.driveMounted, true);
    expect(DhammaHealth.tryParse(jsonEncode({'ok': true}))!.label, 'Colab CPU');
    expect(DhammaHealth.tryParse(jsonEncode({'ok': false})), isNull);
    expect(DhammaHealth.tryParse('<html>'), isNull);
    expect(dhammaBadge(h), contains('🟢'));
    expect(dhammaBadge(null), contains('🟡'));
    expect(dhammaBadge(null, checking: true), contains('⏳'));
  });

  test('error text', () {
    expect(dhammaErrorText(401, '{"detail":"PIN မှားယွင်းနေပါသည် (Unauthorized)"}'), contains('PIN'));
    expect(dhammaErrorText(404, ''), contains('မတွေ့'));
    expect(dhammaErrorText(500, 'oops'), 'Server error 500');
    expect(dhammaErrorText(400, jsonEncode({'detail': 'x' * 300})).length, lessThan(210));
  });
}
