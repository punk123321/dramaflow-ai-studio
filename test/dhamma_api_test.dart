import 'dart:convert';
import 'dart:io';

import 'package:aistudio/platform/dhamma_api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late DhammaApi api;
  final seen = <String>[];
  String? savedBody;

  setUp(() async {
    seen.clear();
    savedBody = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      seen.add('${req.method} ${req.uri.path} pin=${req.headers.value('X-Dhamma-Pin')}');
      Future<void> json(Object o, [int code = 200]) async {
        req.response.statusCode = code;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode(o));
        await req.response.close();
      }

      if (req.uri.path == '/api/exports' && req.method == 'GET') {
        await json({
          'exports': [
            {'filename': 'a b.mp4', 'size_mb': 12.5, 'created': 100},
            {'nope': 1},
          ],
          'disk_free_gb': 41.2,
        });
      } else if (req.uri.path.startsWith('/api/exports/') && req.method == 'DELETE') {
        await json({'ok': true, 'disk_free_gb': 50});
      } else if (req.uri.path == '/api/cleanup') {
        await json({'ok': true, 'freed_mb': 7.5, 'disk_free_gb': 60});
      } else if (req.uri.path == '/api/sayadaws/save') {
        savedBody = latin1.decode(await req.fold<List<int>>([], (a, b) => a..addAll(b)));
        await json({'ok': true});
      } else if (req.uri.path.startsWith('/api/download/file/')) {
        req.response.add(utf8.encode('VIDEO'));
        await req.response.close();
      } else {
        await json({'detail': 'nope'}, 404);
      }
    });
    api = DhammaApi('http://127.0.0.1:${server.port}', pin: '1234');
  });

  tearDown(() async {
    api.close();
    await server.close(force: true);
  });

  test('the list of kept videos, delete and cleanup read the server reply', () async {
    final r = await api.exports();
    expect(r.items.length, 1);
    expect(r.items.first.name, 'a b.mp4');
    expect(r.items.first.mb, 12.5);
    expect(r.diskFreeGb, 41.2);
    expect(await api.deleteExport('a b.mp4'), 50);
    final c = await api.cleanup();
    expect(c.freedMb, 7.5);
    expect(c.diskFreeGb, 60);
    expect(seen, everyElement(endsWith('pin=1234')));
    expect(seen[1], startsWith('DELETE /api/exports/'));
  });

  test('a kept video is saved to a file and a photo goes up as a multipart form', () async {
    final dir = await Directory.systemTemp.createTemp('dhamma_api_');
    addTearDown(() => dir.delete(recursive: true));
    final out = File('${dir.path}/x.mp4');
    await api.downloadFile('x.mp4', out);
    expect(await out.readAsString(), 'VIDEO');

    final photo = File('${dir.path}/p.png')..writeAsBytesSync([1, 2, 3, 4]);
    await api.saveSayadaw('Sayadaw U Test', photo);
    expect(savedBody, contains('name="name"'));
    expect(savedBody, contains('Sayadaw U Test'));
    expect(savedBody, contains('name="file"'));
  });

  test('a server error becomes a DhammaApiException', () async {
    await expectLater(api.probe('/x'), throwsA(isA<DhammaApiException>()));
  });
}
