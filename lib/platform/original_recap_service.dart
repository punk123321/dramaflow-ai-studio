import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/original_recap.dart';
import '../core/recap_to_recap.dart' show recapLanguages;
import '../core/shorts.dart' show cleanServerUrl;

/// Where a render job on the server stands, with what it has made so far.
class OriginalJobStatus {
  const OriginalJobStatus({required this.status, required this.progress, required this.step, this.error, this.outputs = const OriginalOutputs()});
  final String status; // queued | processing | completed | failed
  final int progress; // 0..100
  final String step;
  final String? error;
  final OriginalOutputs outputs;

  bool get done => status == 'completed';
  bool get failed => status == 'failed';
}

/// The files and texts of a finished job. The server may name them in more than one way; every known name is read.
class OriginalOutputs {
  const OriginalOutputs({this.masterUrl, this.shortsUrls = const [], this.thumbnailUrls = const [], this.viralTitles = const [], this.thumbnailTexts = const []});
  final String? masterUrl;
  final List<String> shortsUrls;
  final List<String> thumbnailUrls;
  final List<String> viralTitles;
  final List<String> thumbnailTexts;

  static String? _first(Map m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  static List<String> _urls(Map m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v is List) {
        final out = <String>[];
        for (final e in v) {
          if (e is String && e.trim().isNotEmpty) out.add(e.trim());
          if (e is Map) {
            final u = _first(e, const ['url', 'download_url', 'path']);
            if (u != null) out.add(u);
          }
        }
        if (out.isNotEmpty) return out;
      }
    }
    return const [];
  }

  static List<String> _texts(Object? v) => [
        if (v is List)
          for (final e in v)
            if (e.toString().trim().isNotEmpty) e.toString().trim(),
      ];

  factory OriginalOutputs.fromStatus(Map<String, dynamic> m) {
    final r = m['result'] is Map ? {...m, ...Map<String, dynamic>.from(m['result'] as Map)} : m;
    return OriginalOutputs(
      masterUrl: _first(r, const ['output_url', 'master_url', 'download_url', 'video_url']),
      shortsUrls: _urls(r, const ['shorts_urls', 'viral_shorts', 'shorts']),
      thumbnailUrls: _urls(r, const ['thumbnail_urls', 'thumbnails']),
      viralTitles: _texts(r['viral_titles']),
      thumbnailTexts: _texts(r['thumbnail_texts']),
    );
  }
}

/// Online mode: the person's own Colab server (`original_recap_backend.py`). Plain dart:io, no extra package.
/// Every request carries `ngrok-skip-browser-warning: true`. Every error is an [Exception] with a readable text.
class OriginalRecapService {
  OriginalRecapService({this.connectTimeout = const Duration(seconds: 20), this.analyzeTimeout = const Duration(minutes: 20)});

  final Duration connectTimeout;
  final Duration analyzeTimeout;

  static const _prefix = '/api/original-recap';

  Future<(int, String)> _send(String method, String url, {Object? body, Duration? timeout}) async {
    final t = timeout ?? const Duration(seconds: 60);
    final client = HttpClient()..connectionTimeout = connectTimeout;
    try {
      final req = await client.openUrl(method, Uri.parse(url));
      req.headers.set('Accept', 'application/json');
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
    throw Exception('Server ပြန်ဖြေချက် ဖတ်မရပါ (Original Recap server မဟုတ်ဘူး ဖြစ်နိုင်တယ်)');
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

  /// Writes the story script on the server. [youtubeUrl] or [srtText] (or both) is the source.
  Future<OriginalScriptPlan> analyze({
    required String baseUrl,
    String? youtubeUrl,
    String? srtText,
    required String language,
    required String personaId,
    String customStyle = '',
    required int lengthMinutes,
    required bool coldOpen,
    required bool dualVoice,
    required bool visionSheet,
    SeriesMemory? series,
    String? geminiApiKey,
  }) async {
    final yt = youtubeUrl?.trim() ?? '';
    final srt = srtText?.trim() ?? '';
    if (yt.isEmpty && srt.isEmpty) throw Exception('YouTube link (သို့) စာတန်း/မှတ်စု ထည့်ပါ');
    final (st, body) = await _send(
      'POST',
      '${_base(baseUrl)}$_prefix/analyze',
      timeout: analyzeTimeout,
      body: {
        'youtube_url': yt.isEmpty ? null : yt,
        'source_video_path': null,
        'srt_text': srt.isEmpty ? null : srt,
        'target_language': recapLanguages.containsKey(language) ? language : 'my',
        'style_id': personaId,
        'custom_style_prompt': personaId == 'custom' && customStyle.trim().isNotEmpty ? customStyle.trim() : null,
        'target_duration_minutes': lengthMinutes,
        'enable_cold_open_hook': coldOpen,
        'enable_dual_voice_banter': dualVoice,
        'enable_vision_contact_sheet': visionSheet,
        'series_memory': series == null || series.isEmpty ? null : series.toJson(),
        'gemini_api_key': geminiApiKey == null || geminiApiKey.trim().isEmpty ? null : geminiApiKey.trim(),
      },
    );
    return originalPlanFromMap(_object(st, body));
  }

  /// Starts the render on the server and returns the job id.
  Future<String> startRender({
    required String baseUrl,
    required String sourceId,
    required String language,
    required String engine,
    required String mainVoice,
    required String sidekickVoice,
    required bool dualVoice,
    required bool vertical,
    required bool burnSubtitles,
    required bool blurLowerThird,
    required bool enhanceColor,
    required bool autoSfx,
    required bool moodBgm,
    required bool generateShorts,
    required bool generateThumbnails,
    required List<OriginalScene> scenes,
  }) async {
    final (st, body) = await _send('POST', '${_base(baseUrl)}$_prefix/render', timeout: const Duration(minutes: 5), body: {
      'source_id': sourceId,
      'target_language': recapLanguages.containsKey(language) ? language : 'my',
      'tts_engine': engine,
      'main_voice': mainVoice,
      'sidekick_voice': dualVoice ? sidekickVoice : null,
      'output_aspect': vertical ? '9:16' : '16:9',
      'burn_subtitles': burnSubtitles,
      'blur_lower_third': blurLowerThird,
      'enhance_color': enhanceColor,
      'enable_auto_sfx': autoSfx,
      'enable_mood_bgm': moodBgm,
      'generate_viral_shorts': generateShorts,
      'generate_thumbnails': generateThumbnails,
      // A switched-off sound effect is sent as "no effect", so the server needs no extra rule.
      'scenes': [for (final s in scenes) autoSfx ? s.toJson() : s.copyWith(sfx: null).toJson()],
    });
    final id = _object(st, body)['job_id'];
    if (id is! String || id.isEmpty) throw Exception('Server က job id မပေးပါ');
    return id;
  }

  Future<OriginalJobStatus> status(String baseUrl, String jobId) async {
    final (st, body) = await _send('GET', '${_base(baseUrl)}$_prefix/status/${Uri.encodeComponent(jobId)}', timeout: const Duration(seconds: 30));
    final m = _object(st, body);
    return OriginalJobStatus(
      status: (m['status'] ?? 'queued').toString(),
      progress: ((m['progress'] as num?) ?? 0).toInt().clamp(0, 100).toInt(),
      step: (m['step'] ?? '').toString(),
      error: m['error_message']?.toString() ?? m['error']?.toString(),
      outputs: OriginalOutputs.fromStatus(m),
    );
  }

  /// Polls until the job ends and returns the last status (with the outputs). Throws with the server's reason when it failed.
  Future<OriginalJobStatus> waitForRender({
    required String baseUrl,
    required String jobId,
    required void Function(OriginalJobStatus s) onUpdate,
    Duration every = const Duration(seconds: 3),
    Duration giveUpAfter = const Duration(minutes: 60),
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
        if (s.done) return s;
      } on _ServerFailed catch (e) {
        throw Exception(e.message);
      } catch (e) {
        // A short network break (the phone sleeps, Colab is busy) is not the end of the job.
        if (++errors >= 5) rethrow;
      }
      await Future<void>.delayed(every);
    }
  }

  /// The address of a file the server named: a full link stays, a path is added to the Backend URL.
  String resolveUrl(String baseUrl, String urlOrPath) {
    if (urlOrPath.startsWith('http://') || urlOrPath.startsWith('https://')) return urlOrPath;
    final b = _base(baseUrl);
    return urlOrPath.startsWith('/') ? '$b$urlOrPath' : '$b/$urlOrPath';
  }

  /// The master video's download address when the server names none (server v2.1.0 saves it as `<job_id>_master`).
  String defaultDownloadUrl(String baseUrl, String jobId) => '${_base(baseUrl)}$_prefix/download/${Uri.encodeComponent('${jobId}_master')}';

  /// Saves one file of the server to [savePath]; [onProgress] gets 0..1.
  Future<void> download({required String url, required String savePath, required void Function(double progress) onProgress}) async {
    final client = HttpClient()..connectionTimeout = connectTimeout;
    IOSink? sink;
    try {
      final req = await client.getUrl(Uri.parse(url));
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
      if (got == 0) throw Exception('ဖိုင် အလွတ်ပါ');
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
