import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/dhamma_online.dart';
import 'dhamma_channel.dart';

/// The server said no, or could not be reached. [message] is ready to show.
class DhammaApiException implements Exception {
  DhammaApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Talks to the person's own Dhamma Studio Hub server on Colab (tools/dhamma_hub/server.py). Every call can fail: the
/// tunnel address changes whenever the notebook restarts, so callers must show [DhammaApiException.message].
class DhammaApi {
  DhammaApi(this.base, {this.pin = ''});

  /// `https://xxxx.trycloudflare.com` (already cleaned by `normalizeServerUrl`).
  final String base;
  final String pin;
  HttpClient? _http;

  HttpClient get _client => _http ??= HttpClient()..connectionTimeout = const Duration(seconds: 15);

  void close() => _http?.close(force: true);

  Uri _uri(String path, [Map<String, String>? query]) => Uri.parse(base).replace(path: path, queryParameters: query, fragment: '');

  Future<HttpClientRequest> _open(String method, String path, {Map<String, String>? query}) async {
    final r = await _client.openUrl(method, _uri(path, query));
    if (pin.isNotEmpty) r.headers.set('X-Dhamma-Pin', pin);
    return r;
  }

  /// A request with an optional JSON body. Returns the status and the reply text.
  Future<(int, String)> _send(String method, String path, {Object? json, Map<String, String>? query, Duration timeout = const Duration(seconds: 30)}) async {
    try {
      final r = await _open(method, path, query: query);
      if (json != null) {
        final bytes = utf8.encode(jsonEncode(json));
        r.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
        r.contentLength = bytes.length;
        r.add(bytes);
      }
      final resp = await r.close().timeout(timeout);
      final body = await resp.transform(utf8.decoder).join().timeout(timeout);
      return (resp.statusCode, body);
    } on DhammaApiException {
      rethrow;
    } on TimeoutException {
      throw DhammaApiException('Server က မဖြေပါ (အချိန်ကုန်)');
    } on SocketException {
      throw DhammaApiException('Server ကို မရောက်ပါ — Colab ပိတ်သွား / လိပ်စာ ပြောင်းသွားတာ ဖြစ်နိုင်တယ်');
    } on HandshakeException {
      throw DhammaApiException('လုံခြုံရေး ချိတ်ဆက်မှု မအောင်ပါ');
    } on HttpException catch (e) {
      throw DhammaApiException('Server error: ${e.message}');
    }
  }

  Future<Map<String, Object?>> _ok(String method, String path, {Object? json, Map<String, String>? query, Duration timeout = const Duration(seconds: 30)}) async {
    final (status, body) = await _send(method, path, json: json, query: query, timeout: timeout);
    if (status != 200) throw DhammaApiException(dhammaErrorText(status, body));
    try {
      final m = jsonDecode(body);
      if (m is Map) return m.cast<String, Object?>();
    } catch (_) {}
    throw DhammaApiException('Server ရဲ့ အဖြေ မမှန်ပါ');
  }

  /// Null when the server does not answer (that is the Offline state, not an error).
  Future<DhammaHealth?> health() async {
    try {
      final (status, body) = await _send('GET', '/api/health', timeout: const Duration(seconds: 6));
      return status == 200 ? DhammaHealth.tryParse(body) : null;
    } on DhammaApiException {
      return null;
    }
  }

  Future<bool> pinRequired() async {
    final m = await _ok('GET', '/api/auth/status', timeout: const Duration(seconds: 8));
    return m['pin_required'] == true;
  }

  /// True when the PIN is right (or none is needed).
  Future<bool> verifyPin() async {
    final (status, _) = await _send('POST', '/api/auth/verify', json: {'pin': pin}, timeout: const Duration(seconds: 8));
    return status == 200;
  }

  /// Sends a file the app cannot open as a path (a `content://` link) piece by piece, 5 MB at a time, repeating a piece up
  /// to 3 times. Returns the path on the server. [cancelled] is asked between pieces.
  Future<String> uploadUri(
    String uri,
    int size,
    String fileName, {
    void Function(int percent)? onProgress,
    bool Function()? cancelled,
  }) async {
    final plan = chunkPlan(size);
    if (plan.isEmpty) throw DhammaApiException('ဖိုင် အရွယ်အစား မသိရပါ');
    final id = dhammaUploadId(DateTime.now().millisecondsSinceEpoch, uri.hashCode);
    final kind = dhammaUploadKind(fileName);
    String? finalPath;
    for (final c in plan) {
      if (cancelled?.call() == true) throw DhammaApiException('ရပ်လိုက်ပါပြီ');
      final Uint8List bytes;
      try {
        bytes = await DhammaChannel.readUriChunk(uri, c.offset, c.length);
      } catch (e) {
        throw DhammaApiException('ဖုန်းထဲက ဖိုင်ကို ဖတ်မရပါ: $e');
      }
      Object? last;
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final m = await _postChunk(id, c.index, plan.length, fileName, kind, bytes);
          if (m['completed'] == true && m['path'] is String) finalPath = m['path'] as String;
          last = null;
          break;
        } on DhammaApiException catch (e) {
          last = e;
          if (e.message.contains('PIN')) rethrow;
          await Future<void>.delayed(Duration(seconds: 1 + attempt * 2));
        }
      }
      if (last != null) throw last as DhammaApiException;
      onProgress?.call(((c.index + 1) * 100 / plan.length).round());
    }
    if (finalPath == null) throw DhammaApiException('Upload မပြည့်စုံပါ (server က ဖိုင်ကို ပေါင်းမပေးပါ)');
    return finalPath;
  }

  Future<Map<String, Object?>> _postChunk(String id, int index, int total, String fileName, String kind, Uint8List bytes) async {
    final boundary = '----dhamma${DateTime.now().microsecondsSinceEpoch}';
    final head = StringBuffer();
    void field(String k, String v) => head.write('--$boundary\r\nContent-Disposition: form-data; name="$k"\r\n\r\n$v\r\n');
    field('upload_id', id);
    field('chunk_index', '$index');
    field('total_chunks', '$total');
    field('filename', fileName.replaceAll('"', '_'));
    field('kind', kind);
    head.write('--$boundary\r\nContent-Disposition: form-data; name="file"; filename="chunk.bin"\r\nContent-Type: application/octet-stream\r\n\r\n');
    final headBytes = utf8.encode(head.toString());
    final tailBytes = utf8.encode('\r\n--$boundary--\r\n');
    try {
      final r = await _open('POST', '/api/upload/chunk');
      r.headers.set('Content-Type', 'multipart/form-data; boundary=$boundary');
      r.contentLength = headBytes.length + bytes.length + tailBytes.length;
      r.add(headBytes);
      r.add(bytes);
      r.add(tailBytes);
      final resp = await r.close().timeout(const Duration(minutes: 3));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) throw DhammaApiException(dhammaErrorText(resp.statusCode, body));
      final m = jsonDecode(body);
      if (m is Map) return m.cast<String, Object?>();
      throw DhammaApiException('Server ရဲ့ အဖြေ မမှန်ပါ');
    } on DhammaApiException {
      rethrow;
    } on TimeoutException {
      throw DhammaApiException('Upload အချိန်ကုန်သွားတယ်');
    } on SocketException {
      throw DhammaApiException('Upload ပြတ်သွားတယ် — အင်တာနက် / Colab စစ်ပါ');
    } on HttpException catch (e) {
      throw DhammaApiException('Upload error: ${e.message}');
    }
  }

  Future<({String path, List<DriveEntry> items})> driveBrowse(String path) async {
    final (status, body) = await _send('GET', '/api/drive/browse', query: {'path': path});
    if (status != 200) throw DhammaApiException(dhammaErrorText(status, body));
    final r = parseDriveBrowse(body);
    if (r == null) throw DhammaApiException('Server ရဲ့ အဖြေ မမှန်ပါ');
    return r;
  }

  /// Length in seconds of a file already on the server.
  Future<double> probe(String serverPath) async {
    final m = await _ok('GET', '/api/probe', query: {'path': serverPath});
    return ((m['duration'] as num?) ?? 0).toDouble();
  }

  Future<String> startExport(Map<String, Object?> body) async {
    final m = await _ok('POST', '/api/export', json: body, timeout: const Duration(minutes: 2));
    final id = m['job_id'];
    if (id is! String) throw DhammaApiException('Server က job နံပါတ် မပေးပါ');
    return id;
  }

  Future<DhammaJob> exportStatus(String id) async {
    final m = await _ok('GET', '/api/export/status/$id', timeout: const Duration(seconds: 15));
    return DhammaJob.tryParse(m) ?? (throw DhammaApiException('Server ရဲ့ အဖြေ မမှန်ပါ'));
  }

  Future<void> cancelExport(String id) async {
    await _ok('POST', '/api/export/cancel/$id', timeout: const Duration(seconds: 10));
  }

  Future<String> startWhisper(Map<String, Object?> body) async {
    final m = await _ok('POST', '/api/whisper/transcribe', json: body);
    final id = m['whisper_id'];
    if (id is! String) throw DhammaApiException('Server က job နံပါတ် မပေးပါ');
    return id;
  }

  Future<DhammaJob> whisperStatus(String id) async {
    final m = await _ok('GET', '/api/whisper/status/$id', timeout: const Duration(seconds: 15));
    return DhammaJob.tryParse(m) ?? (throw DhammaApiException('Server ရဲ့ အဖြေ မမှန်ပါ'));
  }

  /// Saves the finished video of [jobId] into [dest] (a file on the phone), reporting 0-100 when the size is known.
  Future<void> download(String jobId, File dest, {void Function(int percent)? onProgress}) => _downloadPath('/api/download/$jobId', dest, onProgress);

  /// Saves a finished video that is kept on the server (`/api/download/file/<name>`) into [dest].
  Future<void> downloadFile(String filename, File dest, {void Function(int percent)? onProgress}) => _downloadPath('/api/download/file/$filename', dest, onProgress);

  Future<void> _downloadPath(String path, File dest, void Function(int percent)? onProgress) async {
    try {
      final r = await _open('GET', path);
      final resp = await r.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) {
        final body = await resp.transform(utf8.decoder).join();
        throw DhammaApiException(dhammaErrorText(resp.statusCode, body));
      }
      final total = resp.contentLength;
      var got = 0;
      final sink = dest.openWrite();
      try {
        await for (final part in resp) {
          sink.add(part);
          got += part.length;
          if (total > 0) onProgress?.call((got * 100 / total).round());
        }
      } finally {
        await sink.close();
      }
    } on DhammaApiException {
      rethrow;
    } on TimeoutException {
      throw DhammaApiException('Download အချိန်ကုန်သွားတယ်');
    } on SocketException {
      throw DhammaApiException('Download ပြတ်သွားတယ်');
    } on HttpException catch (e) {
      throw DhammaApiException('Download error: ${e.message}');
    }
  }
  /// Bytes of a GET on the server (a background picture, a stored preacher photo), or null when it is not there.
  Future<Uint8List?> _bytes(String path, {Map<String, String>? query}) async {
    try {
      final r = await _open('GET', path, query: query);
      final resp = await r.close().timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final b = BytesBuilder(copy: false);
      await for (final part in resp) {
        b.add(part);
      }
      return b.takeBytes();
    } catch (_) {
      return null;
    }
  }

  /// A file the server shows under `/assets/` (the 20 background pictures).
  Future<Uint8List?> fetchAsset(String name) => _bytes('/assets/$name');

  /// A file on the server's disk or Drive (`/api/stream?path=`), e.g. a stored preacher photo.
  Future<Uint8List?> fetchStream(String serverPath) => _bytes('/api/stream', query: {'path': serverPath});

  /// The preacher photos stored on the server (Drive `DhammaStudioHub/Sayadaws`).
  Future<List<({String name, String path})>> sayadaws() async {
    final j = await _ok('GET', '/api/sayadaws');
    final items = j['items'];
    if (items is! List) return const [];
    return [
      for (final e in items)
        if (e is Map && e['name'] is String && e['path'] is String) (name: e['name'] as String, path: e['path'] as String),
    ];
  }

  /// Sends a test message through the person's Telegram bot (`/api/telegram/test`). Throws with the server's reason.
  Future<void> telegramTest(String token, String chatId) async {
    await _ok('POST', '/api/telegram/test', json: {'bot_token': token.trim(), 'chat_id': chatId.trim()});
  }

  /// The finished videos kept on the server, newest first (at most 25), and its free disk (`GET /api/exports`).
  Future<({List<({String name, double mb, int created})> items, double diskFreeGb})> exports() async {
    final j = await _ok('GET', '/api/exports');
    final list = j['exports'];
    final items = <({String name, double mb, int created})>[
      if (list is List)
        for (final e in list)
          if (e is Map && e['filename'] is String) (name: e['filename'] as String, mb: (e['size_mb'] as num?)?.toDouble() ?? 0, created: (e['created'] as num?)?.toInt() ?? 0),
    ];
    return (items: items, diskFreeGb: (j['disk_free_gb'] as num?)?.toDouble() ?? 0);
  }

  /// Deletes one finished video on the server. Returns the free disk in GB afterwards.
  Future<double> deleteExport(String filename) async {
    final j = await _ok('DELETE', '/api/exports/$filename');
    return (j['disk_free_gb'] as num?)?.toDouble() ?? 0;
  }

  /// Empties the server's upload and chunk folders (`POST /api/cleanup`). Returns MB freed and free disk in GB.
  Future<({double freedMb, double diskFreeGb})> cleanup() async {
    final j = await _ok('POST', '/api/cleanup', timeout: const Duration(seconds: 60));
    return (freedMb: (j['freed_mb'] as num?)?.toDouble() ?? 0, diskFreeGb: (j['disk_free_gb'] as num?)?.toDouble() ?? 0);
  }

  /// Keeps a preacher photo in the server's Drive library (`POST /api/sayadaws/save`, multipart: name + file).
  Future<void> saveSayadaw(String name, File photo) async {
    final bytes = await photo.readAsBytes();
    final boundary = '----dhamma${DateTime.now().microsecondsSinceEpoch}';
    final head = StringBuffer()
      ..write('--$boundary\r\nContent-Disposition: form-data; name="name"\r\n\r\n${name.replaceAll('\r', ' ').replaceAll('\n', ' ')}\r\n')
      ..write('--$boundary\r\nContent-Disposition: form-data; name="file"; filename="monk.png"\r\nContent-Type: application/octet-stream\r\n\r\n');
    final headBytes = utf8.encode(head.toString());
    final tailBytes = utf8.encode('\r\n--$boundary--\r\n');
    try {
      final r = await _open('POST', '/api/sayadaws/save');
      r.headers.set('Content-Type', 'multipart/form-data; boundary=$boundary');
      r.contentLength = headBytes.length + bytes.length + tailBytes.length;
      r.add(headBytes);
      r.add(bytes);
      r.add(tailBytes);
      final resp = await r.close().timeout(const Duration(minutes: 1));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) throw DhammaApiException(dhammaErrorText(resp.statusCode, body));
    } on DhammaApiException {
      rethrow;
    } on TimeoutException {
      throw DhammaApiException('ပုံသိမ်းတာ အချိန်ကုန်သွားတယ်');
    } on SocketException {
      throw DhammaApiException('ပုံသိမ်းတာ ပြတ်သွားတယ် — အင်တာနက် / Colab စစ်ပါ');
    } on HttpException catch (e) {
      throw DhammaApiException('Server error: ${e.message}');
    }
  }
}
