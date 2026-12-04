/// Pure helpers for talking to the person's own Dhamma Studio Hub server on Colab (tools/dhamma_hub/server.py): the upload
/// plan, the request bodies and the readers of the replies. Plain data work, tested without a phone or a server.
library;

import 'dart:convert';

import 'dhamma_offline.dart';

/// 5 MB per piece: a tunnel drops long uploads, small pieces can be repeated one by one.
const dhammaChunkBytes = 5 * 1024 * 1024;

/// One piece of an upload.
class ChunkSpec {
  const ChunkSpec(this.index, this.offset, this.length);
  final int index;
  final int offset;
  final int length;
}

/// Cuts [size] bytes into pieces of at most [chunk] bytes. An empty file has no pieces.
List<ChunkSpec> chunkPlan(int size, {int chunk = dhammaChunkBytes}) {
  if (size <= 0 || chunk <= 0) return const [];
  final out = <ChunkSpec>[];
  for (var off = 0, i = 0; off < size; off += chunk, i++) {
    out.add(ChunkSpec(i, off, off + chunk <= size ? chunk : size - off));
  }
  return out;
}

/// What the server accepts in an upload id (letters, digits, `_`, `-`).
String dhammaUploadId(int nowMs, int salt) => 'u${nowMs}_${salt.abs() % 100000}';

/// The kind word of a file name for `/api/upload/chunk`.
String dhammaUploadKind(String fileName) {
  final ext = fileName.toLowerCase().split('.').last;
  if (const {'mp3', 'm4a', 'wav', 'ogg', 'aac', 'flac', 'wma', 'opus'}.contains(ext)) return 'audio';
  if (const {'mp4', 'mov', 'mkv', 'webm', '3gp'}.contains(ext)) return 'video';
  if (const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext)) return 'image';
  return 'other';
}

/// 720p or 1080p of the chosen shape (the shorter side is 720 or 1080).
(int, int) dhammaSize(DhammaShape shape, bool hd) => hd ? ((shape.width * 3 ~/ 2), (shape.height * 3 ~/ 2)) : (shape.width, shape.height);

/// The sound options of a Colab export.
class DhammaAudioOptions {
  const DhammaAudioOptions({this.normalize = false, this.denoise = false, this.trimSilence = false, this.fade = false, this.bell = false});
  final bool normalize;
  final bool denoise;
  final bool trimSilence;
  final bool fade;
  final bool bell;
}

/// Body of `POST /api/export`. [pngBase64] is the picture made on the phone (the server only needs to put the sound under it).
/// [size] (width, height) replaces the 720p / 1080p of [shape] when the person chose a size on the Export page.
Map<String, Object?> buildDhammaExportBody({
  required String serverAudioPath,
  required String pngBase64,
  required DhammaShape shape,
  required bool hd,
  required String title,
  String speaker = '',
  DhammaAudioOptions audio = const DhammaAudioOptions(),
  String? srtPath,
  bool saveToDrive = false,
  (int, int)? size,
  String mode = 'static',
  int? previewSeconds,
  String? clipStart,
  String? clipEnd,
  String ticker = '',
  String? bgmPath,
  double bgmVolume = 0.12,
  String? telegramToken,
  String? telegramChatId,
  bool telegramMedia = true,
}) {
  final (w, h) = size ?? dhammaSize(shape, hd);
  String? clean(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
  final tg = clean(telegramToken), chat = clean(telegramChatId);
  return {
    'audio_path': serverAudioPath,
    'width': w,
    'height': h,
    'mode': mode,
    'full_png': 'data:image/png;base64,$pngBase64',
    'normalize_audio': audio.normalize,
    'denoise_audio': audio.denoise,
    'trim_silence': audio.trimSilence,
    'intro_outro_fade': audio.fade,
    'add_bell': audio.bell,
    'publishing_bundle': false,
    'save_to_drive': saveToDrive,
    'title_slug': 'dhamma_${dhammaSlug(title)}',
    'speaker_name': speaker.trim(),
    if (srtPath != null && srtPath.isNotEmpty) 'srt_path': srtPath,
    if (previewSeconds != null) 'preview_seconds': previewSeconds,
    if (clean(clipStart) != null) 'clip_start': clean(clipStart),
    if (clean(clipEnd) != null) 'clip_end': clean(clipEnd),
    if (ticker.trim().isNotEmpty) 'ticker_text': ticker.trim(),
    if (bgmPath != null && bgmPath.isNotEmpty) ...{'bgm_path': bgmPath, 'bgm_volume': bgmVolume},
    if (tg != null && chat != null) ...{'telegram_bot_token': tg, 'telegram_chat_id': chat, 'telegram_send_media': telegramMedia},
  };
}

/// Body of `POST /api/whisper/transcribe`.
Map<String, Object?> buildWhisperBody(String serverAudioPath, {String language = 'my', String model = 'small'}) => {
      'audio_path': serverAudioPath,
      'language': const {'my', 'en', 'auto'}.contains(language) ? language : 'my',
      'model_size': const {'tiny', 'base', 'small', 'medium', 'large-v3-turbo'}.contains(model) ? model : 'small',
    };

/// State of an export or a Whisper job on the server.
class DhammaJob {
  const DhammaJob({required this.status, required this.percent, required this.stage, this.detail = '', this.filename, this.srtPath, this.error, this.count = 0});

  /// queued | running | done | error | cancelled
  final String status;
  final int percent;
  final String stage;
  final String detail;
  final String? filename;
  final String? srtPath;
  final String? error;
  final int count;

  bool get finished => status == 'done' || status == 'error' || status == 'cancelled';
  bool get ok => status == 'done';

  static DhammaJob? tryParse(Object? json) {
    if (json is! Map) return null;
    final st = json['status'];
    if (st is! String) return null;
    String? str(Object? v) => v is String && v.isNotEmpty ? v : null;
    return DhammaJob(
      status: st,
      percent: ((json['percent'] as num?) ?? 0).toInt().clamp(0, 100),
      stage: (json['stage'] as String?) ?? '',
      detail: (json['detail'] as String?) ?? '',
      filename: str(json['filename']),
      srtPath: str(json['srt_path']),
      error: str(json['error']),
      count: ((json['count'] as num?) ?? 0).toInt(),
    );
  }
}

/// A folder or an audio file in the Drive browser.
class DriveEntry {
  const DriveEntry({required this.name, required this.path, required this.isDir, this.sizeText = ''});
  final String name;
  final String path;
  final bool isDir;
  final String sizeText;
}

/// Reads `GET /api/drive/browse`: the folder's own path and its entries. Null when damaged.
({String path, List<DriveEntry> items})? parseDriveBrowse(String body) {
  try {
    final m = jsonDecode(body);
    if (m is! Map || m['path'] is! String || m['items'] is! List) return null;
    final items = <DriveEntry>[
      for (final i in m['items'] as List)
        if (i is Map && i['name'] is String && i['path'] is String)
          DriveEntry(name: i['name'] as String, path: i['path'] as String, isDir: i['is_dir'] == true, sizeText: (i['size_str'] as String?) ?? ''),
    ];
    return (path: m['path'] as String, items: items);
  } catch (_) {
    return null;
  }
}

/// The parent folder of a Drive path, never above `/content/drive` (the server refuses anything else).
String driveParent(String path) {
  final p = path.replaceAll(RegExp(r'/+$'), '');
  if (!p.startsWith('/content/drive')) return '/content/drive/MyDrive';
  final i = p.lastIndexOf('/');
  final up = i <= 0 ? '/content/drive' : p.substring(0, i);
  return up.length < '/content/drive'.length ? '/content/drive' : up;
}

/// What `GET /api/health` tells.
class DhammaHealth {
  const DhammaHealth({required this.gpu, required this.driveMounted, required this.diskFreeGb, required this.queue});
  final String gpu;
  final bool driveMounted;
  final double diskFreeGb;
  final int queue;

  static DhammaHealth? tryParse(String body) {
    try {
      final m = jsonDecode(body);
      if (m is! Map || m['ok'] != true) return null;
      return DhammaHealth(
        gpu: (m['gpu'] as String?) ?? '',
        driveMounted: m['drive_mounted'] == true,
        diskFreeGb: ((m['disk_free_gb'] as num?) ?? 0).toDouble(),
        queue: ((m['queue_size'] as num?) ?? 0).toInt(),
      );
    } catch (_) {
      return null;
    }
  }

  String get label => gpu.isEmpty ? 'Colab CPU' : 'Colab GPU';
}

/// Words for the status badge in the top bar.
String dhammaBadge(DhammaHealth? h, {bool checking = false}) {
  if (checking) return '⏳ စစ်နေတယ်…';
  return h == null ? '🟡 Offline (Local Mode)' : '🟢 Online (${h.label})';
}

/// The error text of a server reply (FastAPI puts it in `detail`), shortened. Empty body gives the status code.
String dhammaErrorText(int status, String body) {
  try {
    final m = jsonDecode(body);
    final d = m is Map ? m['detail'] : null;
    if (d is String && d.isNotEmpty) return d.length > 200 ? '${d.substring(0, 200)}…' : d;
  } catch (_) {}
  return switch (status) {
    401 => 'PIN မမှန်ပါ',
    404 => 'မတွေ့ပါ (server အဟောင်း ဖြစ်နိုင်တယ်)',
    _ => 'Server error $status',
  };
}
