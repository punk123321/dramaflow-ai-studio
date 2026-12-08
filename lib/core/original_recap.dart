/// Original-to-Recap Studio: the story plan (scenes, series memory), the personas, the Gemini copy-paste bridge,
/// the draft and the conversion to the app's own render job. Plain data work, tested without a phone or a server.
library;

import 'dart:convert';

import 'recap_to_recap.dart';
import 'srt.dart';

enum OriginalMode { online, offline }

const originalMoods = <String, String>{'funny': 'ဟာသ', 'tense': 'သည်းထိတ်', 'emotional': 'ခံစားချက်', 'epic': 'Epic'};
const originalSfx = <String, String>{'record_scratch': 'Record scratch', 'vine_boom': 'Vine boom', 'dramatic_hit': 'Dramatic hit', 'whoosh': 'Whoosh'};
const originalLengths = <int>[3, 5, 10];
const maxOriginalScenes = 80;

/// The voice engines of the Colab server. Offline, the phone's own text-to-speech is used (see [OriginalScene.speaker]).
const originalEngines = <String, String>{'nara_mini': 'Nara Mini v1', 'edge_tts': 'Edge-TTS'};
const naraVoices = <String, String>{'Ko Banyar': 'Ko Banyar', 'Htet Myat': 'Htet Myat', 'Shoon': 'Shoon', 'Thazin': 'Thazin'};
const edgeVoices = <String, String>{'my-MM-ThihaNeural': 'Thiha (ယောက်ျား)', 'my-MM-NilarNeural': 'Nilar (မိန်းမ)'};

Map<String, String> voicesOf(String engine) => engine == 'edge_tts' ? edgeVoices : naraVoices;

class StorytellingPersona {
  final String id;
  final String label;
  final String emoji;
  final String prompt;

  const StorytellingPersona({
    required this.id,
    required this.label,
    required this.emoji,
    required this.prompt,
  });
}

const List<StorytellingPersona> kStorytellingPersonas = [
  StorytellingPersona(
    id: 'comedy_roast',
    label: 'ဟာသ + ခနဲ့ (Roast)',
    emoji: '😂',
    prompt:
        'You are a hilarious Burmese movie/drama roast storyteller. Use natural spoken Burmese (စကားပြောဟန်). Give characters funny, memorable Burmese nicknames (e.g., အချေမင်းသား, ဦးလေးကြီး). Roast silly character decisions and insert witty punchlines.',
  ),
  StorytellingPersona(
    id: 'teashop_buddy',
    label: 'လက်ဖက်ရည်ဆိုင် ဘော်ဒါ',
    emoji: '☕',
    prompt:
        'You are telling a movie story to your close friend at a Myanmar teashop. Use casual, warm spoken Burmese (e.g., ဟေ့ကောင် မင်းသိလား...). Make it lively and relatable.',
  ),
  StorytellingPersona(
    id: 'gripping_story',
    label: 'ဆွဲဆောင်မှုရှိ Storytelling',
    emoji: '🎬',
    prompt:
        'You are a master Burmese cinematic storyteller. Start with a strong Cold Open Hook from a peak moment, then rewind to the beginning. Use curiosity gaps every few scenes so viewers cannot click away.',
  ),
  StorytellingPersona(
    id: 'xianxia_epic',
    label: 'သိုင်း / ဖန်တစီ (Epic)',
    emoji: '⚔️',
    prompt:
        'You are an epic Burmese Xianxia and Wuxia cultivation narrator. Build hype around realms, hidden masters, face-slapping revenge moments, and power-ups.',
  ),
  StorytellingPersona(
    id: 'fight_hype',
    label: 'အက်ရှင် / ပွဲကြေညာ',
    emoji: '🥊',
    prompt:
        'You are a high-energy Burmese combat sports and action commentator. Deliver punchy play-by-play narration emphasizing heavy hits, counters, and turning points.',
  ),
  StorytellingPersona(
    id: 'suspense_thriller',
    label: 'သည်းထိတ်ရင်ဖို (Thriller)',
    emoji: '🕵️',
    prompt:
        'You are a tense Burmese mystery and thriller narrator. Highlight hidden clues, betrayals, and shocking plot twists with a calm, gripping tone.',
  ),
  StorytellingPersona(
    id: 'emotional_drama',
    label: 'အချစ် / ခံစားချက် (Drama)',
    emoji: '💔',
    prompt:
        'You are a heartfelt Burmese drama storyteller. Focus on deep emotions, sacrifices, romance, and bittersweet moments using warm, expressive Burmese.',
  ),
  StorytellingPersona(
    id: 'horror_dark',
    label: 'သရဲ / ခြောက်ခြားဖွယ်',
    emoji: '👻',
    prompt:
        'You are a late-night Burmese horror storyteller. Use eerie pacing, unsettling details, and slow-burn dread.',
  ),
  StorytellingPersona(
    id: 'genz_viral',
    label: 'ခေတ်လူငယ် (Shorts/TikTok)',
    emoji: '⚡',
    prompt:
        'You are a fast-paced Gen-Z Burmese viral recap creator. Use short punchy sentences, modern slang, instant hooks, and zero filler.',
  ),
  StorytellingPersona(
    id: 'custom',
    label: 'ကိုယ်ပိုင်စတိုင် (Custom)',
    emoji: '✍️',
    prompt: 'Follow the user custom storytelling instructions carefully in natural spoken Burmese.',
  ),
];

/// The person's notes about a series, kept per series name so the next episode keeps the same nicknames and jokes.
class SeriesMemory {
  const SeriesMemory({
    this.seriesName = '',
    this.episodeNumber = 1,
    this.characterNicknames = const {},
    this.previousSummary = '',
    this.runningJokes = const [],
  });

  final String seriesName;
  final int episodeNumber;
  final Map<String, String> characterNicknames;
  final String previousSummary;
  final List<String> runningJokes;

  bool get isEmpty => seriesName.trim().isEmpty && previousSummary.trim().isEmpty && characterNicknames.isEmpty && runningJokes.isEmpty;

  SeriesMemory copyWith({String? seriesName, int? episodeNumber, Map<String, String>? characterNicknames, String? previousSummary, List<String>? runningJokes}) => SeriesMemory(
        seriesName: seriesName ?? this.seriesName,
        episodeNumber: episodeNumber ?? this.episodeNumber,
        characterNicknames: characterNicknames ?? this.characterNicknames,
        previousSummary: previousSummary ?? this.previousSummary,
        runningJokes: runningJokes ?? this.runningJokes,
      );

  factory SeriesMemory.fromJson(Map<String, dynamic> j) {
    final nicks = <String, String>{};
    final rn = j['character_nicknames'];
    if (rn is Map) {
      rn.forEach((k, v) {
        final a = k.toString().trim();
        final b = v.toString().trim();
        if (a.isNotEmpty && b.isNotEmpty) nicks[a] = b;
      });
    }
    final jokes = <String>[
      if (j['running_jokes'] is List)
        for (final e in j['running_jokes'] as List)
          if (e.toString().trim().isNotEmpty) e.toString().trim(),
    ];
    final ep = j['episode_number'] is num ? (j['episode_number'] as num).toInt() : int.tryParse('${j['episode_number']}') ?? 1;
    return SeriesMemory(
      seriesName: (j['series_name'] ?? '').toString().trim(),
      episodeNumber: ep < 1 ? 1 : ep,
      characterNicknames: nicks,
      previousSummary: (j['previous_summary'] ?? '').toString().trim(),
      runningJokes: jokes,
    );
  }

  Map<String, dynamic> toJson() => {
        'series_name': seriesName,
        'episode_number': episodeNumber,
        'character_nicknames': characterNicknames,
        'previous_summary': previousSummary,
        'running_jokes': runningJokes,
      };

  /// `Name=Nickname` lines (one per line) <-> the map, for the text box.
  static Map<String, String> parseNicknames(String text) {
    final m = <String, String>{};
    for (final line in text.split('\n')) {
      final i = line.indexOf('=') >= 0 ? line.indexOf('=') : line.indexOf(':');
      if (i <= 0) continue;
      final a = line.substring(0, i).trim();
      final b = line.substring(i + 1).trim();
      if (a.isNotEmpty && b.isNotEmpty) m[a] = b;
    }
    return m;
  }

  static String nicknamesText(Map<String, String> m) => m.entries.map((e) => '${e.key} = ${e.value}').join('\n');
}

/// Every series the person saved (name -> memory). Stored as one small document.
class SeriesLibrary {
  const SeriesLibrary([this.items = const {}]);
  final Map<String, SeriesMemory> items;

  List<String> get names => items.keys.toList()..sort();

  SeriesLibrary put(SeriesMemory m) {
    final n = m.seriesName.trim();
    if (n.isEmpty) return this;
    return SeriesLibrary({...items, n: m.copyWith(seriesName: n)});
  }

  SeriesLibrary remove(String name) => SeriesLibrary({...items}..remove(name));

  String encode() => jsonEncode({for (final e in items.entries) e.key: e.value.toJson()});

  static SeriesLibrary decode(String? raw) {
    if (raw == null || raw.isEmpty) return const SeriesLibrary();
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return const SeriesLibrary();
      final out = <String, SeriesMemory>{};
      j.forEach((k, v) {
        if (v is Map) out[k.toString()] = SeriesMemory.fromJson(Map<String, dynamic>.from(v)).copyWith(seriesName: k.toString());
      });
      return SeriesLibrary(out);
    } catch (_) {
      return const SeriesLibrary();
    }
  }
}

/// One scene: a piece of the source video, the words, who says them and the feel.
class OriginalScene {
  const OriginalScene({
    required this.id,
    required this.sourceStart,
    required this.sourceEnd,
    required this.text,
    this.speaker = 'main',
    this.mood = 'epic',
    this.sfx,
    this.motion = 'face_zoom_in',
    this.isHook = false,
    this.shortClip = false,
  });

  final int id;
  final double sourceStart;
  final double sourceEnd;
  final String text;
  final String speaker; // main | sidekick
  final String mood;
  final String? sfx;
  final String motion;
  final bool isHook;
  final bool shortClip;

  double get length => sourceEnd - sourceStart;

  OriginalScene copyWith({
    int? id,
    double? sourceStart,
    double? sourceEnd,
    String? text,
    String? speaker,
    String? mood,
    Object? sfx = _keep,
    String? motion,
    bool? isHook,
    bool? shortClip,
  }) =>
      OriginalScene(
        id: id ?? this.id,
        sourceStart: sourceStart ?? this.sourceStart,
        sourceEnd: sourceEnd ?? this.sourceEnd,
        text: text ?? this.text,
        speaker: speaker ?? this.speaker,
        mood: mood ?? this.mood,
        sfx: identical(sfx, _keep) ? this.sfx : sfx as String?,
        motion: motion ?? this.motion,
        isHook: isHook ?? this.isHook,
        shortClip: shortClip ?? this.shortClip,
      );

  static const _keep = Object();

  /// Reads a scene from the server or from Gemini. Unknown words fall back to a safe value.
  factory OriginalScene.fromJson(Map<String, dynamic> j, int fallbackId) {
    final sp = (j['speaker'] ?? 'main').toString();
    final mood = (j['mood'] ?? 'epic').toString();
    final sfx = j['sfx']?.toString();
    final mo = (j['motion_type'] ?? j['motion'] ?? 'face_zoom_in').toString();
    return OriginalScene(
      id: (j['id'] as num?)?.toInt() ?? fallbackId,
      sourceStart: parseRecapTimestamp(j['source_start'] ?? j['start'], 0),
      sourceEnd: parseRecapTimestamp(j['source_end'] ?? j['end'], 8),
      text: (j['commentator_text'] ?? j['text'] ?? '').toString().trim(),
      speaker: sp == 'sidekick' ? 'sidekick' : 'main',
      mood: originalMoods.containsKey(mood) ? mood : 'epic',
      sfx: sfx != null && originalSfx.containsKey(sfx) ? sfx : null,
      motion: recapMotions.containsKey(mo) ? mo : 'none',
      isHook: j['is_hook'] == true,
      shortClip: j['short_clip'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'source_start': sourceStart,
        'source_end': sourceEnd,
        'commentator_text': text,
        'speaker': speaker,
        'mood': mood,
        'sfx': sfx,
        'motion_type': motion,
        'is_hook': isHook,
        'short_clip': shortClip,
      };
}

List<OriginalScene> renumberOriginal(List<OriginalScene> l) => [for (var i = 0; i < l.length; i++) l[i].copyWith(id: i + 1)];

/// What the server or Gemini gives back.
class OriginalScriptPlan {
  const OriginalScriptPlan({
    this.sourceId,
    this.title = '',
    this.durationSec = 0,
    this.contactSheetUrl,
    this.viralTitles = const [],
    this.thumbnailTexts = const [],
    this.updatedSeries,
    required this.scenes,
  });

  final String? sourceId;
  final String title;
  final double durationSec;
  final String? contactSheetUrl;
  final List<String> viralTitles;
  final List<String> thumbnailTexts;
  final SeriesMemory? updatedSeries;
  final List<OriginalScene> scenes;
}

List<String> _strings(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e.toString().trim().isNotEmpty) e.toString().trim(),
    ].take(6).toList();

/// Builds a plan from an already decoded JSON map (the server's answer or Gemini's JSON). Throws [FormatException].
OriginalScriptPlan originalPlanFromMap(Map<String, dynamic> m) {
  final list = m['scenes'];
  if (list is! List || list.isEmpty) throw const FormatException('scenes မပါပါ');
  final scenes = <OriginalScene>[];
  for (var i = 0; i < list.length && scenes.length < maxOriginalScenes; i++) {
    if (list[i] is Map) scenes.add(OriginalScene.fromJson(Map<String, dynamic>.from(list[i] as Map), i + 1));
  }
  if (scenes.isEmpty) throw const FormatException('scenes မပါပါ');
  final mem = m['updated_series_memory'];
  return OriginalScriptPlan(
    sourceId: m['source_id']?.toString(),
    title: (m['video_title'] ?? '').toString().trim(),
    durationSec: (m['duration'] as num?)?.toDouble() ?? 0,
    contactSheetUrl: m['contact_sheet_url']?.toString(),
    viralTitles: _strings(m['viral_titles']),
    thumbnailTexts: _strings(m['thumbnail_texts']),
    updatedSeries: mem is Map ? SeriesMemory.fromJson(Map<String, dynamic>.from(mem)) : null,
    scenes: renumberOriginal(scenes),
  );
}

/// Reads what Gemini pasted back: with or without ``` fences, with text around it.
OriginalScriptPlan parseOriginalPlanJson(String raw) {
  final s = raw.trim();
  final a = s.indexOf('{');
  final b = s.lastIndexOf('}');
  if (a == -1 || b <= a) throw const FormatException('JSON မတွေ့ပါ — Gemini ပြန်ပေးတဲ့ စာကို အကုန် ကူးထည့်ပါ');
  final Object? decoded;
  try {
    decoded = jsonDecode(s.substring(a, b + 1));
  } on FormatException {
    throw const FormatException('JSON ပုံစံ မမှန်ပါ — Gemini ကို "JSON ပဲ ပြန်ပေးပါ" လို့ ပြောပြီး ပြန်ယူပါ');
  }
  if (decoded is! Map) throw const FormatException('JSON ပုံစံ မမှန်ပါ');
  return originalPlanFromMap(Map<String, dynamic>.from(decoded));
}

/// True when [text] is a script plan (used to offer it when the person comes back from Gemini with it on the clipboard).
bool looksLikeOriginalPlan(String? text) {
  if (text == null || text.length < 40 || !text.contains('scenes')) return false;
  try {
    parseOriginalPlanJson(text);
    return true;
  } catch (_) {
    return false;
  }
}

/// A long SRT made short for a chat: `[start-end s] text` lines. When there are more than [maxLines], every n-th line is
/// kept so the whole film is still covered (the end of the story is not cut off).
String compressSrtForPrompt(String rawSrt, {int maxLines = 220}) {
  final entries = parseSrt(rawSrt).entries;
  final cleaned = <String>[];
  for (final e in entries) {
    final t = e.text.replaceAll(RegExp(r'<[^>]+>'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty) continue;
    cleaned.add('[${(e.startMs / 1000).round()}-${(e.endMs / 1000).round()}s] $t');
  }
  if (cleaned.length <= maxLines) return cleaned.join('\n');
  final step = cleaned.length / maxLines;
  return [for (var i = 0; i < maxLines; i++) cleaned[(i * step).floor()]].join('\n');
}

const _promptLang = {'my': 'Burmese (natural spoken Burmese)', 'en': 'English', 'th': 'Thai', 'ja': 'Japanese', 'ko': 'Korean', 'zh': 'Chinese'};

/// The one text the person copies into Gemini chat (offline bridge).
String buildOriginalMasterPrompt({
  required String personaId,
  String customStyle = '',
  String language = 'my',
  required int lengthMinutes,
  required bool coldOpen,
  required bool dualVoice,
  required bool hasContactSheet,
  SeriesMemory? series,
  required String sourceNotes,
  double? durationSeconds,
}) {
  final persona = kStorytellingPersonas.firstWhere((p) => p.id == personaId, orElse: () => kStorytellingPersonas.first);
  final personaText = personaId == 'custom' && customStyle.trim().isNotEmpty ? customStyle.trim() : persona.prompt;
  final scenes = (lengthMinutes * 5).clamp(8, 60).toInt();
  final lang = _promptLang[language] ?? language;
  final memory = series == null || series.isEmpty ? 'None' : jsonEncode(series.toJson());
  final dur = durationSeconds != null && durationSeconds > 0 ? '\n- Source video length: ${durationSeconds.toStringAsFixed(0)} seconds (every time must be inside 0..this)' : '';
  final sheet = hasContactSheet
      ? 'I am attaching a 4x4 timestamped Contact Sheet image of the video: use the faces, expressions and action in it to make the commentary more accurate and funnier.\n'
      : '';
  return '''
You are creating an Original-to-Recap script: a NEW recap with the commentator's own words, made of short pieces of the source video.
$sheet
SETTINGS:
- Persona: $personaText
- Target Language: $lang
- Target Length: about $lengthMinutes minutes (about $scenes scenes)$dur
- Cold Open Hook: $coldOpen
- Dual-Voice Banter: $dualVoice (if true, alternate the "main" storyteller and a witty "sidekick" who reacts)
- Series Memory / Character Bible: $memory

RULES:
1. Pick the most engaging, funny or dramatic scenes. Skip boring filler. Each scene is 4 to 14 seconds of the source.
2. commentator_text is the commentator's own words (story, reaction, joke), natural to speak aloud - not a copy of the video's own dialogue.
3. If Cold Open Hook is true, scene 1 is a peak moment ("is_hook": true), then scene 2 starts the story from the beginning.
4. Mark 2 or 3 peak or funniest scenes with "short_clip": true (they become a vertical short).
5. Give every scene a "mood" (funny | tense | emotional | epic) and an optional "sfx" (record_scratch | vine_boom | dramatic_hit | whoosh | null) and a "motion_type" (face_zoom_in | action_zoom_out | punch_zoom | none).
6. Write 3 clickable "viral_titles" and 3 short "thumbnail_texts" in $lang.
7. Return ONLY raw valid JSON (no text outside the JSON).

OUTPUT JSON SCHEMA:
{
  "video_title": "string",
  "viral_titles": ["...", "...", "..."],
  "thumbnail_texts": ["...", "...", "..."],
  "updated_series_memory": {
    "series_name": "...",
    "episode_number": 1,
    "character_nicknames": {"Original Name": "Funny Nickname"},
    "previous_summary": "...",
    "running_jokes": ["..."]
  },
  "scenes": [
    {
      "id": 1,
      "source_start": 450.0,
      "source_end": 460.0,
      "commentator_text": "...",
      "speaker": "main",
      "mood": "tense",
      "sfx": "dramatic_hit",
      "motion_type": "punch_zoom",
      "is_hook": true,
      "short_clip": true
    }
  ]
}

SOURCE TRANSCRIPT / NOTES:
$sourceNotes
''';
}

/// The scenes for the vertical short: the scenes marked `short_clip`, in order, up to [maxSec] in all.
List<OriginalScene> pickShortScenes(List<OriginalScene> all, {double maxSec = 58, bool renumber = true}) {
  final out = <OriginalScene>[];
  var total = 0.0;
  for (final s in all) {
    if (!s.shortClip || s.length < 0.5) continue;
    if (total + s.length > maxSec) {
      if (out.isEmpty) out.add(s.copyWith(sourceEnd: s.sourceStart + maxSec));
      break;
    }
    out.add(s);
    total += s.length;
  }
  return renumber ? renumberOriginal(out) : out;
}

/// The same scenes as plain recap scenes (what the render plan reads). Ids follow the list order.
List<RecapScene> toRecapScenes(List<OriginalScene> l) => [
      for (var i = 0; i < l.length; i++)
        RecapScene(id: i + 1, sourceStart: l[i].sourceStart, sourceEnd: l[i].sourceEnd, text: l[i].text, motion: l[i].motion, isHook: l[i].isHook),
    ];

List<String> checkOriginalScenes(List<OriginalScene> l, double durationSec) => checkRecapScenes(toRecapScenes(l), durationSec);

const _naraIds = {'ko-banyar', 'htet-myat', 'shoon', 'thazin'};
String _naraId(String v, String d) => _naraIds.contains(v) ? v : d;

/// Everything the wizard keeps between sessions.
class OriginalDraft {
  const OriginalDraft({
    this.mode = OriginalMode.online,
    this.step = 0,
    this.backendUrl = '',
    this.url = '',
    this.visionSheet = true,
    this.localUri = '',
    this.localName = '',
    this.localMs = 0,
    this.localAspect = 0,
    this.srtName = '',
    this.notes = '',
    this.series = const SeriesMemory(),
    this.personaId = 'gripping_story',
    this.customStyle = '',
    this.lengthMin = 5,
    this.coldOpen = true,
    this.dualVoice = false,
    this.language = 'my',
    this.engine = 'nara_mini',
    this.mainVoice = 'Ko Banyar',
    this.sidekickVoice = 'Shoon',
    this.naraMain = 'ko-banyar',
    this.naraSide = 'shoon',
    this.autoSfx = true,
    this.moodBgm = true,
    this.vertical = false,
    this.autoShorts = true,
    this.autoThumbs = true,
    this.burnSubtitles = true,
    this.blurLowerThird = false,
    this.enhanceColor = false,
    this.title = '',
    this.sourceId = '',
    this.viralTitles = const [],
    this.thumbnailTexts = const [],
    this.scenes = const [],
  });

  final OriginalMode mode;
  final int step;
  final String backendUrl;
  final String url;
  final bool visionSheet;
  final String localUri;
  final String localName;
  final int localMs;
  final double localAspect;
  final String srtName;
  final String notes;
  final SeriesMemory series;
  final String personaId;
  final String customStyle;
  final int lengthMin;
  final bool coldOpen;
  final bool dualVoice;
  final String language;
  final String engine;
  final String mainVoice;
  final String sidekickVoice;

  /// Offline narration (Nara Mini v1 on the phone): the main and the sidekick voice ids (`ko-banyar`, `htet-myat`, `shoon`, `thazin`).
  final String naraMain;
  final String naraSide;
  final bool autoSfx;
  final bool moodBgm;
  final bool vertical;
  final bool autoShorts;
  final bool autoThumbs;
  final bool burnSubtitles;
  final bool blurLowerThird;
  final bool enhanceColor;
  final String title;
  final String sourceId;
  final List<String> viralTitles;
  final List<String> thumbnailTexts;
  final List<OriginalScene> scenes;

  OriginalDraft copyWith({
    OriginalMode? mode,
    int? step,
    String? backendUrl,
    String? url,
    bool? visionSheet,
    String? localUri,
    String? localName,
    int? localMs,
    double? localAspect,
    String? srtName,
    String? notes,
    SeriesMemory? series,
    String? personaId,
    String? customStyle,
    int? lengthMin,
    bool? coldOpen,
    bool? dualVoice,
    String? language,
    String? engine,
    String? mainVoice,
    String? sidekickVoice,
    String? naraMain,
    String? naraSide,
    bool? autoSfx,
    bool? moodBgm,
    bool? vertical,
    bool? autoShorts,
    bool? autoThumbs,
    bool? burnSubtitles,
    bool? blurLowerThird,
    bool? enhanceColor,
    String? title,
    String? sourceId,
    List<String>? viralTitles,
    List<String>? thumbnailTexts,
    List<OriginalScene>? scenes,
  }) =>
      OriginalDraft(
        mode: mode ?? this.mode,
        step: step ?? this.step,
        backendUrl: backendUrl ?? this.backendUrl,
        url: url ?? this.url,
        visionSheet: visionSheet ?? this.visionSheet,
        localUri: localUri ?? this.localUri,
        localName: localName ?? this.localName,
        localMs: localMs ?? this.localMs,
        localAspect: localAspect ?? this.localAspect,
        srtName: srtName ?? this.srtName,
        notes: notes ?? this.notes,
        series: series ?? this.series,
        personaId: personaId ?? this.personaId,
        customStyle: customStyle ?? this.customStyle,
        lengthMin: lengthMin ?? this.lengthMin,
        coldOpen: coldOpen ?? this.coldOpen,
        dualVoice: dualVoice ?? this.dualVoice,
        language: language ?? this.language,
        engine: engine ?? this.engine,
        mainVoice: mainVoice ?? this.mainVoice,
        sidekickVoice: sidekickVoice ?? this.sidekickVoice,
        naraMain: naraMain ?? this.naraMain,
        naraSide: naraSide ?? this.naraSide,
        autoSfx: autoSfx ?? this.autoSfx,
        moodBgm: moodBgm ?? this.moodBgm,
        vertical: vertical ?? this.vertical,
        autoShorts: autoShorts ?? this.autoShorts,
        autoThumbs: autoThumbs ?? this.autoThumbs,
        burnSubtitles: burnSubtitles ?? this.burnSubtitles,
        blurLowerThird: blurLowerThird ?? this.blurLowerThird,
        enhanceColor: enhanceColor ?? this.enhanceColor,
        title: title ?? this.title,
        sourceId: sourceId ?? this.sourceId,
        viralTitles: viralTitles ?? this.viralTitles,
        thumbnailTexts: thumbnailTexts ?? this.thumbnailTexts,
        scenes: scenes ?? this.scenes,
      );

  String encode() => jsonEncode({
        'mode': mode.name,
        'step': step,
        'backendUrl': backendUrl,
        'url': url,
        'visionSheet': visionSheet,
        'localUri': localUri,
        'localName': localName,
        'localMs': localMs,
        'localAspect': localAspect,
        'srtName': srtName,
        'notes': notes,
        'series': series.toJson(),
        'personaId': personaId,
        'customStyle': customStyle,
        'lengthMin': lengthMin,
        'coldOpen': coldOpen,
        'dualVoice': dualVoice,
        'language': language,
        'engine': engine,
        'mainVoice': mainVoice,
        'sidekickVoice': sidekickVoice,
        'naraMain': naraMain,
        'naraSide': naraSide,
        'autoSfx': autoSfx,
        'moodBgm': moodBgm,
        'vertical': vertical,
        'autoShorts': autoShorts,
        'autoThumbs': autoThumbs,
        'burnSubtitles': burnSubtitles,
        'blurLowerThird': blurLowerThird,
        'enhanceColor': enhanceColor,
        'title': title,
        'sourceId': sourceId,
        'viralTitles': viralTitles,
        'thumbnailTexts': thumbnailTexts,
        'scenes': [for (final s in scenes) s.toJson()],
      });

  /// A damaged or empty draft gives the default one.
  static OriginalDraft decode(String? raw) {
    if (raw == null || raw.isEmpty) return const OriginalDraft();
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return const OriginalDraft();
      String str(String k, String d) => j[k] is String ? j[k] as String : d;
      bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      int i(String k, int d) => j[k] is num ? (j[k] as num).toInt() : d;
      final scenes = <OriginalScene>[];
      final l = j['scenes'];
      if (l is List) {
        for (var n = 0; n < l.length && scenes.length < maxOriginalScenes; n++) {
          if (l[n] is Map) scenes.add(OriginalScene.fromJson(Map<String, dynamic>.from(l[n] as Map), n + 1));
        }
      }
      final persona = str('personaId', 'gripping_story');
      final lang = str('language', 'my');
      final engine = originalEngines.containsKey(str('engine', 'nara_mini')) ? str('engine', 'nara_mini') : 'nara_mini';
      final len = i('lengthMin', 5);
      return OriginalDraft(
        mode: j['mode'] == 'offline' ? OriginalMode.offline : OriginalMode.online,
        step: i('step', 0).clamp(0, 3).toInt(),
        backendUrl: str('backendUrl', ''),
        url: str('url', ''),
        visionSheet: b('visionSheet', true),
        localUri: str('localUri', ''),
        localName: str('localName', ''),
        localMs: i('localMs', 0),
        localAspect: j['localAspect'] is num ? (j['localAspect'] as num).toDouble() : 0,
        srtName: str('srtName', ''),
        notes: str('notes', ''),
        series: j['series'] is Map ? SeriesMemory.fromJson(Map<String, dynamic>.from(j['series'] as Map)) : const SeriesMemory(),
        personaId: kStorytellingPersonas.any((p) => p.id == persona) ? persona : 'gripping_story',
        customStyle: str('customStyle', ''),
        lengthMin: originalLengths.contains(len) ? len : 5,
        coldOpen: b('coldOpen', true),
        dualVoice: b('dualVoice', false),
        language: recapLanguages.containsKey(lang) ? lang : 'my',
        engine: engine,
        mainVoice: voicesOf(engine).containsKey(str('mainVoice', '')) ? str('mainVoice', '') : voicesOf(engine).keys.first,
        sidekickVoice: voicesOf(engine).containsKey(str('sidekickVoice', '')) ? str('sidekickVoice', '') : voicesOf(engine).keys.last,
        naraMain: _naraId(str('naraMain', ''), 'ko-banyar'),
        naraSide: _naraId(str('naraSide', ''), 'shoon'),
        autoSfx: b('autoSfx', true),
        moodBgm: b('moodBgm', true),
        vertical: b('vertical', false),
        autoShorts: b('autoShorts', true),
        autoThumbs: b('autoThumbs', true),
        burnSubtitles: b('burnSubtitles', true),
        blurLowerThird: b('blurLowerThird', false),
        enhanceColor: b('enhanceColor', false),
        title: str('title', ''),
        sourceId: str('sourceId', ''),
        viralTitles: _strings(j['viralTitles']),
        thumbnailTexts: _strings(j['thumbnailTexts']),
        scenes: scenes,
      );
    } catch (_) {
      return const OriginalDraft();
    }
  }
}
