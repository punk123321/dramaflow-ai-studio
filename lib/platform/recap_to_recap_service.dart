import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/recap_to_recap.dart';
import '../core/shorts.dart' show cleanServerUrl;

/// What the Colab server finds in a YouTube video.
class RecapAnalysis {
  const RecapAnalysis({required this.sourceId, required this.title, required this.durationSec, required this.scenes});
  final String sourceId;
  final String title;
  final double durationSec;
  final List<RecapScene> scenes;
}

/// Where a render job on the server stands.
class RecapJobStatus {
  const RecapJobStatus({required this.status, required this.progress, required this.step, this.error});
  final String status; // queued | processing | completed | failed
  final int progress; // 0..100
  final String step;
  final String? error;

  bool get done => status == 'completed';
  bool get failed => status == 'failed';
}

/// Online mode: the person's own Colab server (tools/recap_to_recap/recap_backend.py).
/// Plain dart:io, no extra package. Every error is an [Exception] with a readable text.
class RecapToRecapService {
  RecapToRecapService({this.connectTimeout = const Duration(seconds: 20), this.analyzeTimeout = const Duration(minutes: 15)});

  final Duration connectTimeout;

  /// Downloading and listening to a long video takes a while on Colab.
  final Duration analyzeTimeout;

  static const _prefix = '/api/recap-to-recap';

  Future<(int, String)> _send(String method, String url, {Object? body, Duration? timeout}) async {
    final t = timeout ?? const Duration(seconds: 60);
    final client = HttpClient()..connectionTimeout = connectTimeout;
    try {
      final req = await client.openUrl(method, Uri.parse(url));
      req.headers.set('Accept', 'application/json');
      // ngrok shows a warning page instead of the answer unless this is sent.
      req.headers.set('ngrok-skip-browser-warning', 'true');
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(t);
      final text = await res.transform(utf8.decoder).join().timeout(t);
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
    throw Exception('Server ပြန်ဖြေချက် ဖတ်မရပါ (Recap to Recap server မဟုတ်ဘူး ဖြစ်နိုင်တယ်)');
  }

  String _base(String baseUrl) {
    final b = cleanServerUrl(baseUrl);
    if (b.isEmpty) throw Exception('Backend URL ထည့်ပါ');
    return b;
  }

  /// True when `/health` answers `ok` or `online`.
  Future<bool> checkHealth(String baseUrl) async {
    final b = cleanServerUrl(baseUrl);
    if (b.isEmpty) return false;
    try {
      final (st, body) = await _send('GET', '$b/health', timeout: const Duration(seconds: 15));
      if (st != 200) return false;
      final m = jsonDecode(body);
      return m is Map && (m['status'] == 'ok' || m['status'] == 'online');
    } catch (_) {
      return false;
    }
  }

  /// Downloads the video on the server, reads its captions (or listens) and writes the scenes.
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
    final (st, body) = await _send(
      'POST',
      '${_base(baseUrl)}$_prefix/analyze',
      timeout: analyzeTimeout,
      body: {
        'youtube_url': youtubeUrl.trim(),
        'target_language': language,
        'commentator_style': style,
        if (style == 'custom' && customStyle.trim().isNotEmpty) 'custom_style_prompt': customStyle.trim(),
        'enable_hook': enableHook,
        'motion_preset': 'smart_mix',
        // The app never mirrors the picture.
        'framing_mode': 'none',
        'max_scenes': maxScenes,
        if (geminiApiKey != null && geminiApiKey.trim().isNotEmpty) 'gemini_api_key': geminiApiKey.trim(),
      },
    );
    final m = _object(st, body);
    final id = m['source_id'];
    if (id is! String || id.isEmpty) throw Exception('Server က source id မပေးပါ');
    final list = (m['scenes'] as List?) ?? const [];
    final scenes = <RecapScene>[
      for (var i = 0; i < list.length && i < maxRecapScenes; i++)
        if (list[i] is Map) RecapScene.fromJson(Map<String, dynamic>.from(list[i] as Map), i + 1),
    ];
    if (scenes.isEmpty) throw Exception('Server က scene တစ်ခုမှ မပေးပါ');
    return RecapAnalysis(
      sourceId: id,
      title: (m['video_title'] ?? '').toString(),
      durationSec: (m['duration'] as num?)?.toDouble() ?? 0,
      scenes: renumberScenes(scenes),
    );
  }

  /// Starts the render on the server and returns the job id.
  Future<String> startRender({
    required String baseUrl,
    required String sourceId,
    required String language,
    required List<RecapScene> scenes,
    required bool vertical,
    required bool burnSubtitles,
    required bool blurLowerThird,
    required bool enhanceColor,
    required bool bgmDucking,
    String? bgmBase64,
    double bgmVolume = 0.28,
  }) async {
    final (st, body) = await _send('POST', '${_base(baseUrl)}$_prefix/render', timeout: const Duration(minutes: 5), body: {
      'source_id': sourceId,
      'target_language': language,
      'burn_subtitles': burnSubtitles,
      'output_aspect': vertical ? '9:16' : '16:9',
      'blur_lower_third': blurLowerThird,
      'enhance_color': enhanceColor,
      if (bgmBase64 != null && bgmBase64.isNotEmpty) 'bgm_base64': bgmBase64,
      'bgm_volume': bgmVolume,
      'enable_bgm_ducking': bgmDucking,
      'scenes': [for (final s in scenes) s.toJson()],
    });
    final id = _object(st, body)['job_id'];
    if (id is! String || id.isEmpty) throw Exception('Server က job id မပေးပါ');
    return id;
  }

  Future<RecapJobStatus> status(String baseUrl, String jobId) async {
    final (st, body) = await _send('GET', '${_base(baseUrl)}$_prefix/status/${Uri.encodeComponent(jobId)}', timeout: const Duration(seconds: 30));
    final m = _object(st, body);
    return RecapJobStatus(
      status: (m['status'] ?? 'queued').toString(),
      progress: ((m['progress'] as num?) ?? 0).toInt().clamp(0, 100).toInt(),
      step: (m['step'] ?? '').toString(),
      error: m['error_message']?.toString(),
    );
  }

  /// Polls until the job ends. Throws with the server's reason when it failed. [onUpdate] gets every poll.
  Future<void> waitForRender({
    required String baseUrl,
    required String jobId,
    required void Function(RecapJobStatus s) onUpdate,
    Duration every = const Duration(seconds: 3),
    Duration giveUpAfter = const Duration(minutes: 45),
    bool Function()? canceled,
  }) async {
    final sw = Stopwatch()..start();
    var errors = 0;
    while (true) {
      if (canceled != null && canceled()) throw Exception('ရပ်လိုက်ပါပြီ');
      if (sw.elapsed > giveUpAfter) throw Exception('Render ကြာလွန်းလို့ ရပ်လိုက်ပါပြီ');
      try {
        final s = await status(baseUrl, jobId);
        errors = 0;
        onUpdate(s);
        if (s.failed) throw _ServerFailed(s.error ?? 'Render မအောင်မြင်ပါ');
        if (s.done) return;
      } on _ServerFailed catch (e) {
        throw Exception(e.message);
      } catch (e) {
        // A short network break (the phone sleeps, Colab is busy) is not the end of the job.
        if (++errors >= 5) rethrow;
      }
      await Future<void>.delayed(every);
    }
  }

  /// Saves the rendered MP4 to [savePath]; [onProgress] gets 0..1.
  Future<void> download({
    required String baseUrl,
    required String jobId,
    required String savePath,
    required void Function(double progress) onProgress,
  }) async {
    final client = HttpClient()..connectionTimeout = connectTimeout;
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse('${_base(baseUrl)}$_prefix/download/${Uri.encodeComponent(jobId)}'));
      req.headers.set('ngrok-skip-browser-warning', 'true');
      final res = await req.close().timeout(const Duration(minutes: 2));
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

class _ServerFailed implements Exception {
  _ServerFailed(this.message);
  final String message;
}
