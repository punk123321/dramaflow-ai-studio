/// Recap to Recap: the plan (scenes), the Gemini copy-paste bridge, the draft and the render job.
/// Plain data work, tested without a phone or a server.
library;

import 'dart:convert';

import 'render_plan.dart';
import 'srt.dart';
import 'timeline.dart';

enum RecapMode { online, offline }

/// Commentator styles (the key goes to the server / the prompt).
const recapStyles = <String, String>{
  'fight_sports': 'Fight / Sports',
  'movie_drama': 'Movie / Drama',
  'news_analyst': 'News / Analyst',
  'hype_shorts': 'Hype / Shorts',
  'custom': 'Custom',
};

const recapLanguages = <String, String>{
  'my': 'မြန်မာ',
  'en': 'English',
  'th': 'ไทย',
  'ja': '日本語',
  'ko': '한국어',
  'zh': '中文',
};

/// How the picture moves in a scene.
const recapMotions = <String, String>{
  'face_zoom_in': 'Face Zoom In',
  'action_zoom_out': 'Action Zoom Out',
  'punch_zoom': 'Punch Zoom',
  'none': 'ငြိမ်',
};

const maxRecapScenes = 40;

/// One scene of the new recap: a piece of the source video and the words spoken over it.
class RecapScene {
  const RecapScene({
    required this.id,
    required this.sourceStart,
    required this.sourceEnd,
    required this.text,
    this.motion = 'face_zoom_in',
    this.isHook = false,
  });

  final int id;

  /// Seconds in the source video.
  final double sourceStart;
  final double sourceEnd;
  final String text;
  final String motion;
  final bool isHook;

  double get length => sourceEnd - sourceStart;

  RecapScene copyWith({int? id, double? sourceStart, double? sourceEnd, String? text, String? motion, bool? isHook}) => RecapScene(
        id: id ?? this.id,
        sourceStart: sourceStart ?? this.sourceStart,
        sourceEnd: sourceEnd ?? this.sourceEnd,
        text: text ?? this.text,
        motion: motion ?? this.motion,
        isHook: isHook ?? this.isHook,
      );

  /// Reads a scene from the server or from Gemini. A `mirror_frame` / `flip` field is ignored: the app never flips the picture.
  factory RecapScene.fromJson(Map<String, dynamic> j, int fallbackId) {
    final m = (j['motion_type'] ?? j['motion'] ?? 'face_zoom_in').toString();
    return RecapScene(
      id: (j['id'] as num?)?.toInt() ?? fallbackId,
      sourceStart: parseRecapTimestamp(j['source_start'] ?? j['start'], 0),
      sourceEnd: parseRecapTimestamp(j['source_end'] ?? j['end'], 6),
      text: (j['commentator_text'] ?? j['text'] ?? '').toString().trim(),
      motion: recapMotions.containsKey(m) ? m : 'none',
      isHook: j['is_hook'] == true,
    );
  }

  /// The shape the Colab server reads (`mirror_frame` is always false).
  Map<String, dynamic> toJson() => {
        'id': id,
        'source_start': sourceStart,
        'source_end': sourceEnd,
        'commentator_text': text,
        'motion_type': motion,
        'mirror_frame': false,
        'is_hook': isHook,
      };
}

/// A number of seconds, `m:ss`, `h:mm:ss` or `m:ss.s`. [fallback] when it cannot be read.
double parseRecapTimestamp(Object? v, double fallback) {
  if (v == null) return fallback;
  if (v is num) return v.toDouble();
  final s = v.toString().trim().replaceAll(',', '.');
  final n = double.tryParse(s);
  if (n != null) return n;
  final parts = s.split(':');
  if (parts.length < 2 || parts.length > 3) return fallback;
  final nums = parts.map(double.tryParse).toList();
  if (nums.any((x) => x == null)) return fallback;
  final p = nums.cast<double>();
  return p.length == 2 ? p[0] * 60 + p[1] : p[0] * 3600 + p[1] * 60 + p[2];
}

/// `1:05.5` for 65.5 seconds.
String formatRecapTime(double seconds) {
  final s = seconds < 0 ? 0.0 : seconds;
  final m = s ~/ 60;
  final rest = s - m * 60;
  final r = rest.toStringAsFixed(1).padLeft(4, '0');
  return '$m:$r';
}

class RecapPlan {
  const RecapPlan({required this.title, required this.scenes});
  final String title;
  final List<RecapScene> scenes;
}

/// The text the person copies into Gemini chat (offline bridge). [sourceNotes] is the transcript or notes.
String buildGeminiOfflinePrompt({
  required String targetLanguage,
  required String commentatorStyle,
  String? customStyle,
  required bool enableHook,
  required int maxScenes,
  required String sourceNotes,
  double? durationSeconds,
}) {
  final style = recapStyles[commentatorStyle] ?? commentatorStyle;
  final custom = customStyle != null && customStyle.trim().isNotEmpty ? ' (${customStyle.trim()})' : '';
  final lang = recapLanguages[targetLanguage] ?? targetLanguage;
  final dur = durationSeconds != null && durationSeconds > 0 ? '\n- Source video length: ${durationSeconds.toStringAsFixed(0)} seconds (every time must be inside 0..this)' : '';
  return '''
You are helping build a "Recap to Recap" video: a NEW recap with commentary, made of short pieces of the source video.
Create the recap plan from the source material below using ONLY valid JSON (no text outside the JSON).

SETTINGS:
- Target Language: $lang
- Commentator Style: $style$custom
- Enable Hook: $enableHook
- Max Scenes: $maxScenes$dur

MOTION TYPES ALLOWED:
- "face_zoom_in": dialogue, talking, close-up reactions
- "action_zoom_out": wide action, fights, big movement, scene reveal
- "punch_zoom": the hook or a sudden high-impact moment
- "none": steady shot

OUTPUT JSON SCHEMA:
{
  "video_title": "string",
  "scenes": [
    {
      "id": 1,
      "source_start": 42.0,
      "source_end": 48.5,
      "commentator_text": "Written in $lang, $style tone",
      "motion_type": "punch_zoom",
      "is_hook": true
    }
  ]
}

RULES:
1. source_start and source_end are realistic numbers in seconds; each scene is 4 to 14 seconds.
2. commentator_text is the commentator's own words (analysis, reaction, story), natural to speak aloud - not a copy of the video's own dialogue.
3. If Enable Hook is true, scene 1 is a short hook (is_hook: true) taken from a dramatic moment.
4. Return ONLY raw valid JSON.

SOURCE TRANSCRIPT / TIMESTAMPS / NOTES:
$sourceNotes
''';
}

/// Reads what Gemini pasted back: with or without ``` fences, with text around it. Throws [FormatException] when it is not a plan.
RecapPlan parseGeminiJsonResponse(String raw) {
  var s = raw.trim();
  final a = s.indexOf('{');
  final b = s.lastIndexOf('}');
  if (a == -1 || b <= a) throw const FormatException('JSON မတွေ့ပါ — Gemini ပြန်ပေးတဲ့ စာကို အကုန် ကူးထည့်ပါ');
  s = s.substring(a, b + 1);
  final Object? decoded;
  try {
    decoded = jsonDecode(s);
  } on FormatException {
    throw const FormatException('JSON ပုံစံ မမှန်ပါ — Gemini ကို "JSON ပဲ ပြန်ပေးပါ" လို့ ပြောပြီး ပြန်ယူပါ');
  }
  if (decoded is! Map) throw const FormatException('JSON ပုံစံ မမှန်ပါ');
  final list = decoded['scenes'];
  if (list is! List || list.isEmpty) throw const FormatException('scenes မပါပါ');
  final scenes = <RecapScene>[];
  for (var i = 0; i < list.length && scenes.length < maxRecapScenes; i++) {
    final e = list[i];
    if (e is Map) scenes.add(RecapScene.fromJson(Map<String, dynamic>.from(e), i + 1));
  }
  if (scenes.isEmpty) throw const FormatException('scenes မပါပါ');
  return RecapPlan(title: (decoded['video_title'] ?? '').toString().trim(), scenes: _renumber(scenes));
}

List<RecapScene> _renumber(List<RecapScene> l) => [for (var i = 0; i < l.length; i++) l[i].copyWith(id: i + 1)];

List<RecapScene> renumberScenes(List<RecapScene> l) => _renumber(l);

/// Problems that stop a render (empty list) or deserve a warning. [durationSec] 0 = unknown.
List<String> checkRecapScenes(List<RecapScene> scenes, double durationSec) {
  final out = <String>[];
  if (scenes.isEmpty) out.add('Scene မရှိသေးပါ');
  for (final s in scenes) {
    if (s.sourceEnd - s.sourceStart < 0.5) out.add('Scene ${s.id}: ကြာချိန် ၀.၅ စက္ကန့်ထက် တိုနေတယ် (အဆုံး > အစ ဖြစ်ရမယ်)');
    if (durationSec > 0 && s.sourceStart >= durationSec) out.add('Scene ${s.id}: video အဆုံး (${formatRecapTime(durationSec)}) ကျော်နေတယ်');
    if (s.text.trim().isEmpty) out.add('Scene ${s.id}: စာသား မရှိပါ (အသံ/စာတန်း မပါမယ်)');
  }
  return out;
}

/// What is saved between sessions.
class RecapDraft {
  const RecapDraft({
    this.mode = RecapMode.online,
    this.url = '',
    this.backendUrl = '',
    this.style = 'movie_drama',
    this.customStyle = '',
    this.language = 'my',
    this.autoHook = true,
    this.vertical = false,
    this.blurLowerThird = false,
    this.enhanceColor = false,
    this.bgmDucking = true,
    this.burnSubtitles = true,
    this.naraVoice = 'ko-banyar',
    this.notes = '',
    this.title = '',
    this.scenes = const [],
    this.sourceId = '',
    this.sourceUri = '',
    this.sourceName = '',
    this.sourceMs = 0,
    this.sourceAspect = 0,
    this.sourceHasSound = false,
  });

  final RecapMode mode;
  final String url;
  final String backendUrl;
  final String style;
  final String customStyle;
  final String language;
  final bool autoHook;
  final bool vertical;
  final bool blurLowerThird;
  final bool enhanceColor;
  final bool bgmDucking;
  final bool burnSubtitles;

  /// Offline narration: the Nara Mini v1 voice id (`ko-banyar`, `htet-myat`, `shoon`, `thazin`).
  final String naraVoice;
  final String notes;
  final String title;
  final List<RecapScene> scenes;

  /// Online: the id the server gave the downloaded video. Offline: the video on this phone (a link), its name, length and shape.
  final String sourceId;
  final String sourceUri;
  final String sourceName;
  final int sourceMs;
  final double sourceAspect;
  final bool sourceHasSound;

  RecapDraft copyWith({
    RecapMode? mode,
    String? url,
    String? backendUrl,
    String? style,
    String? customStyle,
    String? language,
    bool? autoHook,
    bool? vertical,
    bool? blurLowerThird,
    bool? enhanceColor,
    bool? bgmDucking,
    bool? burnSubtitles,
    String? naraVoice,
    String? notes,
    String? title,
    List<RecapScene>? scenes,
    String? sourceId,
    String? sourceUri,
    String? sourceName,
    int? sourceMs,
    double? sourceAspect,
    bool? sourceHasSound,
  }) =>
      RecapDraft(
        mode: mode ?? this.mode,
        url: url ?? this.url,
        backendUrl: backendUrl ?? this.backendUrl,
        style: style ?? this.style,
        customStyle: customStyle ?? this.customStyle,
        language: language ?? this.language,
        autoHook: autoHook ?? this.autoHook,
        vertical: vertical ?? this.vertical,
        blurLowerThird: blurLowerThird ?? this.blurLowerThird,
        enhanceColor: enhanceColor ?? this.enhanceColor,
        bgmDucking: bgmDucking ?? this.bgmDucking,
        burnSubtitles: burnSubtitles ?? this.burnSubtitles,
        naraVoice: naraVoice ?? this.naraVoice,
        notes: notes ?? this.notes,
        title: title ?? this.title,
        scenes: scenes ?? this.scenes,
        sourceId: sourceId ?? this.sourceId,
        sourceUri: sourceUri ?? this.sourceUri,
        sourceName: sourceName ?? this.sourceName,
        sourceMs: sourceMs ?? this.sourceMs,
        sourceAspect: sourceAspect ?? this.sourceAspect,
        sourceHasSound: sourceHasSound ?? this.sourceHasSound,
      );

  String encode() => jsonEncode({
        'mode': mode.name,
        'url': url,
        'backendUrl': backendUrl,
        'style': style,
        'customStyle': customStyle,
        'language': language,
        'autoHook': autoHook,
        'vertical': vertical,
        'blurLowerThird': blurLowerThird,
        'enhanceColor': enhanceColor,
        'bgmDucking': bgmDucking,
        'burnSubtitles': burnSubtitles,
        'naraVoice': naraVoice,
        'notes': notes,
        'title': title,
        'scenes': [for (final s in scenes) s.toJson()],
        'sourceId': sourceId,
        'sourceUri': sourceUri,
        'sourceName': sourceName,
        'sourceMs': sourceMs,
        'sourceAspect': sourceAspect,
        'sourceHasSound': sourceHasSound,
      });

  /// A damaged or empty draft gives the default one.
  static RecapDraft decode(String? raw) {
    if (raw == null || raw.isEmpty) return const RecapDraft();
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return const RecapDraft();
      String str(String k, String d) => j[k] is String ? j[k] as String : d;
      bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      final scenes = <RecapScene>[];
      final l = j['scenes'];
      if (l is List) {
        for (var i = 0; i < l.length && scenes.length < maxRecapScenes; i++) {
          if (l[i] is Map) scenes.add(RecapScene.fromJson(Map<String, dynamic>.from(l[i] as Map), i + 1));
        }
      }
      final style = str('style', 'movie_drama');
      final lang = str('language', 'my');
      return RecapDraft(
        mode: j['mode'] == 'offline' ? RecapMode.offline : RecapMode.online,
        url: str('url', ''),
        backendUrl: str('backendUrl', ''),
        style: recapStyles.containsKey(style) ? style : 'movie_drama',
        customStyle: str('customStyle', ''),
        language: recapLanguages.containsKey(lang) ? lang : 'my',
        autoHook: b('autoHook', true),
        vertical: b('vertical', false),
        blurLowerThird: b('blurLowerThird', false),
        enhanceColor: b('enhanceColor', false),
        bgmDucking: b('bgmDucking', true),
        burnSubtitles: b('burnSubtitles', true),
        naraVoice: const {'ko-banyar', 'htet-myat', 'shoon', 'thazin'}.contains(str('naraVoice', '')) ? str('naraVoice', '') : 'ko-banyar',
        notes: str('notes', ''),
        title: str('title', ''),
        scenes: scenes,
        sourceId: str('sourceId', ''),
        sourceUri: str('sourceUri', ''),
        sourceName: str('sourceName', ''),
        sourceMs: j['sourceMs'] is num ? (j['sourceMs'] as num).toInt() : 0,
        sourceAspect: j['sourceAspect'] is num ? (j['sourceAspect'] as num).toDouble() : 0,
        sourceHasSound: b('sourceHasSound', false),
      );
    } catch (_) {
      return const RecapDraft();
    }
  }
}

ZoomMode _zoomOf(String motion) => switch (motion) {
      'face_zoom_in' || 'punch_zoom' => ZoomMode.zoomIn,
      'action_zoom_out' => ZoomMode.zoomOut,
      _ => ZoomMode.none,
    };

/// What the render step makes from the scenes (on the phone). The narration of a scene starts where its piece starts;
/// a piece is made longer when its narration is longer (never past the end of the video).
class RecapRenderPlan {
  const RecapRenderPlan({required this.pieces, required this.voices, required this.subtitles, required this.skipped});
  final List<VideoPiece> pieces;
  final List<VoiceItem> voices;

  /// On the OUTPUT timeline.
  final List<SrtEntry> subtitles;

  /// Scene ids left out (empty or past the end of the video).
  final List<int> skipped;
}

/// [voices] maps a scene id to its narration (path + length). Pieces play in the order of [scenes].
RecapRenderPlan planRecapRender({
  required List<RecapScene> scenes,
  required int sourceMs,
  Map<int, ({String path, int durationMs})> voices = const {},
  bool enhanceColor = false,
}) {
  final pieces = <VideoPiece>[];
  final vs = <VoiceItem>[];
  final subs = <SrtEntry>[];
  final skipped = <int>[];
  var cursor = 0;
  for (final s in scenes) {
    var a = (s.sourceStart * 1000).round();
    var b = (s.sourceEnd * 1000).round();
    if (a < 0) a = 0;
    if (sourceMs > 0 && b > sourceMs) b = sourceMs;
    if (b - a < 500) {
      skipped.add(s.id);
      continue;
    }
    final v = voices[s.id];
    if (v != null && v.durationMs > b - a) {
      final want = a + v.durationMs + 150;
      b = sourceMs > 0 && want > sourceMs ? sourceMs : want;
    }
    final len = b - a;
    pieces.add(VideoPiece(a, b, _zoomOf(s.motion), null, false, enhanceColor ? const LookAdjust(0, 0.05, 0.08) : null));
    if (v != null) vs.add(VoiceItem(source: v.path, label: 'Scene ${s.id}', durationMs: v.durationMs, offsetMs: cursor));
    final text = s.text.trim();
    if (text.isNotEmpty) subs.add(SrtEntry(subs.length + 1, cursor, cursor + len, text));
    cursor += len;
  }
  return RecapRenderPlan(pieces: pieces, voices: vs, subtitles: subs, skipped: skipped);
}

/// The Media3 render job of the whole recap. A soft blur strip over the bottom 14 % (so the new subtitles are easy to read)
/// is a blur box over the whole video. The original file is only read.
Map<String, Object?> buildRecapRenderJob({
  required String name,
  required String videoUri,
  required double sourceAspect,
  required RecapRenderPlan plan,
  required bool vertical,
  required bool burnSubtitles,
  required bool blurLowerThird,
  MusicTrack? music,
  double originalVolume = 0.0,
}) {
  final aspect = sourceAspect > 0.2 && sourceAspect < 5 ? sourceAspect : 16 / 9;
  final job = buildRenderJob(
    name: name,
    videoUri: videoUri,
    timeline: Timeline(pieces: plan.pieces, voices: plan.voices, music: music, burnSubtitles: burnSubtitles, originalVolume: originalVolume),
    sourceSubtitles: const [],
    settings: RenderSettings(height: 1080, ratio: vertical ? OutRatio.r9x16 : OutRatio.r16x9, fill: FillMode.crop),
    aspect: aspect,
    censors: [
      if (blurLowerThird)
        {
          's': 0,
          'e': plan.pieces.fold<int>(0, (a, p) => a + p.lengthMs) + 1000,
          'x': 0.5,
          'y': 0.93,
          'w': 1.0,
          // The box height is w * ar * aspect of the SOURCE picture: 14 % of the height.
          'ar': 0.14 / aspect,
          'str': 25.0,
        },
    ],
  );
  // The subtitles are already on the output timeline (a scene can reuse a moment of the source).
  job['subtitles'] = [for (final s in plan.subtitles) {'s': s.startMs, 'e': s.endMs, 't': s.text}];
  return job;
}

/// Presets for the motion of every scene: `smart_mix` (hook = punch zoom, then face zoom in and action zoom out in turn),
/// or one of [recapMotions] for all.
List<RecapScene> applyMotionPreset(List<RecapScene> l, String preset) => [
      for (var i = 0; i < l.length; i++)
        l[i].copyWith(
          motion: preset == 'smart_mix'
              ? (l[i].isHook ? 'punch_zoom' : (i.isEven ? 'face_zoom_in' : 'action_zoom_out'))
              : (recapMotions.containsKey(preset) ? preset : l[i].motion),
        ),
    ];

/// A name for the finished file: letters and digits only.
String recapFileName(String title) {
  final t = title.trim().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  final short = t.length > 40 ? t.substring(0, 40) : t;
  return 'recap_${short.isEmpty ? 'video' : short}';
}
