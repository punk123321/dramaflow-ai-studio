import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/shorts.dart';

export '../core/shorts.dart' show HighlightClip;

/// Talks to the person's own Shorts Studio server on Colab (tools/shorts_studio/server.py).
/// Plain dart:io, no extra package. Errors are thrown as [Exception] with a readable text.
class ShortsApiService {
  ShortsApiService({this.connectTimeout = const Duration(seconds: 20), this.replyTimeout = const Duration(minutes: 5)});

  final Duration connectTimeout;
  final Duration replyTimeout;

  Future<(int, String)> _send(String method, String url, {Object? body, Duration? timeout}) async {
    final client = HttpClient()..connectionTimeout = connectTimeout;
    try {
      final req = await client.openUrl(method, Uri.parse(url));
      req.headers.set('Accept', 'application/json');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(timeout ?? replyTimeout);
      final text = await res.transform(utf8.decoder).join().timeout(timeout ?? replyTimeout);
      return (res.statusCode, text);
    } on TimeoutException {
      throw Exception('Server က မဖြေပါ (အချိန်ကုန်သွားပါပြီ)');
    } on SocketException catch (e) {
      throw Exception('Server ကို မချိတ်နိုင်ပါ: ${e.message}');
    } on HandshakeException {
      throw Exception('Server ချိတ်ဆက်မှု (https) မအောင်မြင်ပါ — URL ပြန်စစ်ပါ');
    } on FormatException {
      throw Exception('Server URL ပုံစံ မမှန်ပါ');
    } finally {
      client.close(force: true);
    }
  }

  static String errorText(int status, String body) {
    try {
      final m = jsonDecode(body);
      final d = m is Map ? (m['detail'] ?? m['error']) : null;
      if (d is String && d.isNotEmpty) return d.length > 300 ? '${d.substring(0, 300)}…' : d;
    } catch (_) {}
    return 'Server error $status';
  }

  Map<String, dynamic> _object(int status, String body) {
    if (status < 200 || status >= 300) throw Exception(errorText(status, body));
    try {
      final m = jsonDecode(body);
      if (m is Map) return Map<String, dynamic>.from(m);
    } catch (_) {}
    throw Exception('Server ပြန်ဖြေချက် ဖတ်မရပါ (Shorts server မဟုတ်ဘူး ဖြစ်နိုင်တယ်)');
  }

  /// True when the Colab server answers `/health` with status online.
  Future<bool> checkHealth(String baseUrl) async {
    final base = cleanServerUrl(baseUrl);
    if (base.isEmpty) return false;
    try {
      final (st, body) = await _send('GET', '$base/health', timeout: const Duration(seconds: 15));
      if (st != 200) return false;
      final m = jsonDecode(body);
      return m is Map && m['status'] == 'online';
    } catch (_) {
      return false;
    }
  }

  /// AI highlight finder (YouTube heatmap + audio energy fallback on the server).
  Future<List<HighlightClip>> findHighlights({
    required String baseUrl,
    required String videoUrl,
    int clipDuration = 30,
    int maxClips = 4,
    int preRoll = 15,
  }) async {
    final (st, body) = await _send('POST', '${cleanServerUrl(baseUrl)}/find-highlights',
        body: {'url': videoUrl.trim(), 'clip_duration': clipDuration, 'max_clips': maxClips, 'pre_roll': preRoll});
    final m = _object(st, body);
    final list = (m['highlights'] as List?) ?? const [];
    return [for (final e in list) if (e is Map) HighlightClip.fromJson(Map<String, dynamic>.from(e))];
  }

  /// Starts a cloud AI short job and returns its id.
  Future<String> startCloudJob({
    required String baseUrl,
    required String videoUrl,
    required int startTime,
    required int duration,
    required String language, // "en", "my", "en_to_my"
    required String framing, // "action_track", "face_track", "blur_bg"
    required bool burnSubtitles,
  }) async {
    final (st, body) = await _send('POST', '${cleanServerUrl(baseUrl)}/process-short', body: {
      'url': videoUrl.trim(),
      'start_time': startTime,
      'duration': duration,
      'language': language,
      'framing': framing,
      'burn_subtitles': burnSubtitles,
    });
    final id = _object(st, body)['job_id'];
    if (id is! String || id.isEmpty) throw Exception('Server က job id မပေးပါ');
    return id;
  }

  Future<Map<String, dynamic>> getJobStatus(String baseUrl, String jobId) async {
    final (st, body) = await _send('GET', '${cleanServerUrl(baseUrl)}/status/${Uri.encodeComponent(jobId)}', timeout: const Duration(seconds: 30));
    return _object(st, body);
  }

  /// Saves the rendered MP4 to [savePath]; [onProgress] gets 0..1 when the server tells the size.
  Future<void> downloadVideo({
    required String baseUrl,
    required String jobId,
    required String savePath,
    required void Function(double progress) onProgress,
  }) async {
    final client = HttpClient()..connectionTimeout = connectTimeout;
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse('${cleanServerUrl(baseUrl)}/download/${Uri.encodeComponent(jobId)}'));
      final res = await req.close().timeout(replyTimeout);
      if (res.statusCode != 200) {
        final text = await res.transform(utf8.decoder).join();
        throw Exception(errorText(res.statusCode, text));
      }
      final total = res.contentLength;
      var got = 0;
      sink = File(savePath).openWrite();
      await for (final chunk in res.timeout(const Duration(minutes: 2))) {
        got += chunk.length;
        sink.add(chunk);
        if (total > 0) onProgress((got / total).clamp(0.0, 1.0).toDouble());
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (got == 0) throw Exception('ဗီဒီယို ဖိုင် အလွတ်ပါ');
      onProgress(1.0);
    } on TimeoutException {
      throw Exception('ဒေါင်းလုဒ် ရပ်သွားပါပြီ (အချိန်ကုန်)');
    } on SocketException catch (e) {
      throw Exception('ဒေါင်းလုဒ် မအောင်မြင်ပါ: ${e.message}');
    } finally {
      await sink?.close().catchError((_) {});
      client.close(force: true);
    }
  }
}
