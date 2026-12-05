/// Dhamma Studio Hub Pro v14 (tools/dhamma_hub/index.html) as plain data: the 20 colour themes, 20 layout templates and
/// 20 backgrounds, the text defaults and the whole editing state. Pure Dart (no Flutter), so it is tested without a phone.
/// Numbers and names are copied from the v14 page so the native screen looks and draws the same.
library;

import 'dart:convert';
import 'dart:math' as math;

double _d(Object? v, double def, double lo, double hi) {
  final x = v is num ? v.toDouble() : def;
  return x < lo ? lo : (x > hi ? hi : x);
}

int _i(Object? v, int def, int lo, int hi) {
  final x = v is num ? v.toInt() : def;
  return x < lo ? lo : (x > hi ? hi : x);
}

/// `rgba(r,g,b,a)` as an ARGB int.
int _rgba(int r, int g, int b, double a) => ((a * 255).round() << 24) | (r << 16) | (g << 8) | b;

class V14Theme {
  const V14Theme(this.key, this.label, this.swatchA, this.swatchB, this.primary, this.glow, this.tint, this.card);
  final String key;
  final String label;
  final int swatchA;
  final int swatchB;
  final int primary;
  final int glow;
  final int tint;
  final int card;
}

final v14Themes = <V14Theme>[
  V14Theme('gold', '🟠 ရွှေ · အညို', 0xFF662F08, 0xFFDF9326, 0xFFD99329, 0xFFFFD484, _rgba(46, 22, 6, 0.24), _rgba(16, 10, 4, 0.56)),
  V14Theme('forest', '🌲 တောရိပ်', 0xFF173F10, 0xFF5EA31C, 0xFF63A826, 0xFFC2F284, _rgba(14, 38, 12, 0.28), _rgba(8, 22, 7, 0.58)),
  V14Theme('lotus', '🪷 ကြာပန်း', 0xFF69123F, 0xFFD92B7E, 0xFFD93282, 0xFFFFA2CF, _rgba(54, 12, 34, 0.28), _rgba(26, 6, 16, 0.58)),
  V14Theme('night', '🌙 ညဘက်', 0xFF10192B, 0xFF384B68, 0xFF698CB8, 0xFFC4DCFA, _rgba(12, 22, 42, 0.34), _rgba(8, 14, 26, 0.62)),
  V14Theme('crimson', '🏮 သင်္ကန်းရောင်', 0xFF4F0D12, 0xFFB93524, 0xFFC73A26, 0xFFFFB099, _rgba(56, 12, 10, 0.28), _rgba(26, 8, 6, 0.60)),
  V14Theme('saffron', '🧡 ကသစ်ရွှေဝါ', 0xFF7C3A04, 0xFFF59E0B, 0xFFF59E0B, 0xFFFDE68A, _rgba(66, 32, 6, 0.26), _rgba(28, 14, 4, 0.56)),
  V14Theme('emerald', '💚 မြစိမ်း', 0xFF064E3B, 0xFF10B981, 0xFF10B981, 0xFFA7F3D0, _rgba(6, 44, 34, 0.30), _rgba(4, 24, 18, 0.60)),
  V14Theme('royal', '💙 နီလာပြာ', 0xFF1E1B4B, 0xFF4F46E5, 0xFF6366F1, 0xFFC7D2FE, _rgba(18, 16, 52, 0.34), _rgba(10, 10, 32, 0.62)),
  V14Theme('amber', '🌅 ဆည်းဆာ', 0xFF78200D, 0xFFEA580C, 0xFFEA580C, 0xFFFED7AA, _rgba(64, 20, 10, 0.28), _rgba(26, 10, 6, 0.58)),
  V14Theme('sandalwood', '🪵 စန္ဒကူး', 0xFF4A3222, 0xFFB07D56, 0xFFC08A60, 0xFFF3D5B5, _rgba(42, 28, 18, 0.28), _rgba(22, 14, 9, 0.60)),
  V14Theme('jade', '🍵 ကျောက်စိမ်း', 0xFF115E59, 0xFF14B8A6, 0xFF2DD4BF, 0xFF99F6E4, _rgba(10, 48, 46, 0.30), _rgba(6, 26, 24, 0.60)),
  V14Theme('ivory', '🤍 ဆင်စွယ်ဖြူ', 0xFF44403C, 0xFFD6D3D1, 0xFFE7E5E4, 0xFFFAFAF9, _rgba(28, 25, 23, 0.32), _rgba(20, 18, 16, 0.62)),
  V14Theme('rose', '🌸 နှင်းဆီ', 0xFF881337, 0xFFF43F5E, 0xFFFB7185, 0xFFFECDD3, _rgba(64, 12, 28, 0.28), _rgba(28, 6, 14, 0.60)),
  V14Theme('indigo', '🌌 မိုးကောင်းကင်', 0xFF0C4A6E, 0xFF0284C7, 0xFF38BDF8, 0xFFBAE6FD, _rgba(10, 38, 62, 0.32), _rgba(6, 20, 34, 0.62)),
  V14Theme('bronze', '🥉 ကြေးဝါ', 0xFF451A03, 0xFFB45309, 0xFFD97706, 0xFFFCD34D, _rgba(48, 20, 4, 0.28), _rgba(20, 10, 4, 0.60)),
  V14Theme('bamboo', '🎋 ဝါးစိမ်း', 0xFF365314, 0xFF84CC16, 0xFFA3E635, 0xFFECFCCB, _rgba(26, 42, 10, 0.28), _rgba(14, 22, 6, 0.60)),
  V14Theme('plum', '🍇 ခရမ်းရင့်', 0xFF581C87, 0xFFA855F7, 0xFFC084FC, 0xFFE9D5FF, _rgba(44, 14, 68, 0.32), _rgba(22, 8, 36, 0.62)),
  V14Theme('silver', '🪙 ငွေရောင်', 0xFF1E293B, 0xFF94A3B8, 0xFFCBD5E1, 0xFFF1F5F9, _rgba(18, 24, 36, 0.34), _rgba(10, 14, 22, 0.62)),
  V14Theme('ruby', '❤️ ပတ္တမြား', 0xFF7F1D1D, 0xFFDC2626, 0xFFEF4444, 0xFFFECACA, _rgba(58, 12, 12, 0.30), _rgba(28, 6, 6, 0.62)),
  V14Theme('obsidian', '🖤 နက်ရွှေ', 0xFF09090B, 0xFFD4AF37, 0xFFD4AF37, 0xFFFEF08A, _rgba(8, 8, 10, 0.42), _rgba(6, 6, 8, 0.70)),
];

class V14Template {
  const V14Template(this.key, this.name, this.svg);
  final String key;
  final String name;

  /// The small picture of the layout (v14's own SVG, drawn by `V14ThumbPainter`).
  final String svg;
}

const v14Templates = <V14Template>[
  V14Template('classic', 'Classic Frame', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="6" y="7" width="88" height="38" rx="6" fill="rgba(0,0,0,0.35)" stroke="#ffd585" stroke-width="1.5"/><rect x="13" y="16" width="46" height="5" rx="2" fill="#fff"/><rect x="13" y="25" width="32" height="3.5" rx="1.5" fill="#ffd98e"/><rect x="68" y="13" width="19" height="19" rx="5" fill="#fff3d6" opacity="0.85"/></svg>'''),
  V14Template('center', 'Center Title', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><line x1="25" y1="14" x2="75" y2="14" stroke="#ffd585" stroke-width="1.2"/><rect x="20" y="21" width="60" height="5" rx="2" fill="#fff"/><rect x="30" y="30" width="40" height="3.5" rx="1.5" fill="#ffd98e"/><line x1="25" y1="39" x2="75" y2="39" stroke="#ffd585" stroke-width="1.2"/></svg>'''),
  V14Template('lower', 'Lower Third', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="0" y="30" width="100" height="22" fill="rgba(0,0,0,0.65)"/><rect x="0" y="30" width="100" height="2" fill="#f5b850"/><rect x="10" y="35" width="50" height="4.5" rx="2" fill="#fff"/><rect x="10" y="42" width="34" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('quote', 'Quote Style', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="12" y="6" width="76" height="40" rx="7" fill="rgba(0,0,0,0.4)" stroke="#ffd585" stroke-width="1.2"/><rect x="22" y="20" width="56" height="4.5" rx="2" fill="#fff"/><rect x="31" y="29" width="38" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('split', 'Split Panel', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="0" y="0" width="50" height="52" fill="rgba(0,0,0,0.65)"/><line x1="50" y1="0" x2="50" y2="52" stroke="#f5b850" stroke-width="1.5"/><rect x="8" y="18" width="34" height="4.5" rx="2" fill="#fff"/><rect x="8" y="26" width="24" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('royal_arch', 'Royal Arch', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><path d="M10,46 L10,16 Q50,2 90,16 L90,46 Z" fill="rgba(0,0,0,0.45)" stroke="#ffd585" stroke-width="1.5"/><rect x="24" y="22" width="52" height="5" rx="2" fill="#fff"/><rect x="32" y="31" width="36" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('minimal_line', 'Minimal Line', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="14" y="22" width="56" height="5" rx="2" fill="#fff"/><line x1="14" y1="31" x2="62" y2="31" stroke="#ffd585" stroke-width="1.5"/><rect x="14" y="35" width="36" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('glass_card', 'Glass Card', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="10" y="12" width="80" height="28" rx="10" fill="rgba(255,255,255,0.16)" stroke="rgba(255,255,255,0.45)" stroke-width="1"/><rect x="20" y="20" width="60" height="4.5" rx="2" fill="#fff"/><rect x="30" y="28" width="40" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('corner_l', 'Corner Kanote', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><path d="M8,18 L8,8 L18,8 M82,8 L92,8 L92,18 M8,34 L8,44 L18,44 M82,44 L92,44 L92,34" fill="none" stroke="#ffd585" stroke-width="2"/><rect x="22" y="20" width="56" height="5" rx="2" fill="#fff"/><rect x="32" y="29" width="36" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('cinema_bar', 'Cinema Bars', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="0" y="0" width="100" height="8" fill="#000"/><rect x="0" y="44" width="100" height="8" fill="#000"/><rect x="18" y="21" width="64" height="5" rx="2" fill="#fff"/><rect x="28" y="29" width="44" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('side_accent', 'Side Accent', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="12" y="14" width="4" height="24" rx="2" fill="#ffd585"/><rect x="22" y="18" width="54" height="5" rx="2" fill="#fff"/><rect x="22" y="28" width="38" height="3.5" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('top_banner', 'Top Banner', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="0" y="0" width="100" height="22" fill="rgba(0,0,0,0.65)"/><rect x="0" y="22" width="100" height="2" fill="#f5b850"/><rect x="20" y="7" width="60" height="4.5" rx="2" fill="#fff"/><rect x="30" y="14" width="40" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('float_pill', 'Floating Pill', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="10" y="18" width="80" height="20" rx="10" fill="rgba(0,0,0,0.58)" stroke="#ffd585" stroke-width="1.3"/><rect x="22" y="23" width="56" height="4.5" rx="2" fill="#fff"/><rect x="32" y="30" width="36" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('double_ring', 'Double Frame', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="4" y="4" width="92" height="44" rx="4" fill="none" stroke="#ffd585" stroke-width="1.5"/><rect x="8" y="8" width="84" height="36" rx="2" fill="none" stroke="#ffd585" stroke-width="0.8" opacity="0.7"/><rect x="22" y="21" width="56" height="4.5" rx="2" fill="#fff"/></svg>'''),
  V14Template('right_panel', 'Right Panel', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="50" y="0" width="50" height="52" fill="rgba(0,0,0,0.65)"/><line x1="50" y1="0" x2="50" y2="52" stroke="#f5b850" stroke-width="1.5"/><rect x="58" y="18" width="34" height="4.5" rx="2" fill="#fff"/><rect x="58" y="26" width="24" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('lotus_crest', 'Lotus Crest', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><circle cx="50" cy="13" r="4.5" fill="#ffd585"/><rect x="18" y="22" width="64" height="5" rx="2" fill="#fff"/><rect x="28" y="31" width="44" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('editorial', 'Editorial', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="8" y="26" width="64" height="18" rx="4" fill="rgba(0,0,0,0.58)"/><rect x="14" y="30" width="48" height="4.5" rx="2" fill="#fff"/><rect x="14" y="37" width="32" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('golden_glow', 'Golden Glow', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><ellipse cx="50" cy="26" rx="38" ry="16" fill="rgba(240,179,80,0.28)"/><rect x="20" y="20" width="60" height="5" rx="2" fill="#fff"/><rect x="30" y="29" width="40" height="3" rx="1.5" fill="#ffd98e"/></svg>'''),
  V14Template('pagoda_base', 'Pagoda Base', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><polygon points="10,46 18,32 82,32 90,46" fill="rgba(0,0,0,0.62)" stroke="#ffd585" stroke-width="1.2"/><rect x="24" y="36" width="52" height="4" rx="2" fill="#fff"/></svg>'''),
  V14Template('clean_pure', 'Clean Pure', r'''<svg viewBox="0 0 100 52" width="100%" height="100%"><rect x="20" y="20" width="60" height="5" rx="2" fill="#fff"/><rect x="30" y="29" width="40" height="3.5" rx="1.5" fill="#ffd98e"/></svg>'''),
];

class V14Background {
  const V14Background(this.key, this.label);
  final String key;
  final String label;
}

const v14Backgrounds = <V14Background>[
  V14Background('pagoda', '🛕 ရွှေတိဂုံ · ဆည်းဆာ'),
  V14Background('ubein', '🌉 ဦးပိန်တံတား · မန္တလေး'),
  V14Background('inle', '🚣 အင်းလေး · တံငါသည်'),
  V14Background('kyaiktiyo', '⛰️ ကျိုက်ထီးရိုး · ရွှေ'),
  V14Background('bagan', '🌅 ပုဂံ · နေဝင်ချိန်'),
  V14Background('buddha', '🙏 ရွှေရုပ်ပွားတော် · ဘုရားခန်း'),
  V14Background('lotus_pond', '🪷 ကြာကန် · ငြိမ်းအေးခြင်း'),
  V14Background('forest_mist', '🌲 တောရိပ် · မြူခိုး'),
  V14Background('monastery', '🏛️ ဘုန်းကြီးကျောင်း · ရှေးဟောင်း'),
  V14Background('candle', '🕯️ ဆီမီး · ပူဇော်ခြင်း'),
  V14Background('mountain_dawn', '🏔️ တောင်တန်း · မနက်ခင်း'),
  V14Background('bamboo', '🎋 ဝါးတော · တရားရိပ်'),
  V14Background('waterfall', '💧 ရေတံခွန် · တောတွင်း'),
  V14Background('fullmoon', '🌕 လပြည့်ည · ငြိမ်းချမ်းခြင်း'),
  V14Background('bodhi', '🌳 ဗောဓိညောင်ပင် · အရိပ်'),
  V14Background('river_calm', '🌊 ဧရာဝတီ · ဆည်းဆာ'),
  V14Background('clouds_gold', '☁️ ရွှေတိမ်တိုက် · ကောင်းကင်'),
  V14Background('zen_stones', '🪨 တရားထိုင် · ကျောက်တုံး'),
  V14Background('incense', '🪔 အမွှေးတိုင် · မီးခိုးငွေ့'),
  V14Background('royal_dark', '✨ ရွှေနက် · ကနုတ်နောက်ခံ'),
];

V14Theme v14Theme(String key) => v14Themes.firstWhere((t) => t.key == key, orElse: () => v14Themes.first);

/// Templates that centre the title and the preacher's name (until the person drags a text).
const v14CenteredTemplates = {'center', 'quote', 'royal_arch', 'glass_card', 'corner_l', 'cinema_bar', 'float_pill', 'double_ring', 'lotus_crest', 'golden_glow', 'pagoda_base', 'clean_pure'};

/// Page 3 of v14: the three texts (title, speaker, footer). x / y are on the 1280 x 720 grid, whatever the shape.
class V14Text {
  V14Text(this.val, this.size, this.color, this.glow, this.stroke, this.x, this.y);
  String val;
  int size;
  int color;
  int glow;
  int stroke;
  double x;
  double y;

  Map<String, Object?> toJson() => {'val': val, 'size': size, 'color': color, 'glow': glow, 'stroke': stroke, 'x': x, 'y': y};

  void load(Object? j) {
    if (j is! Map) return;
    val = (j['val'] as String?) ?? val;
    size = ((j['size'] as num?) ?? size).toInt();
    color = ((j['color'] as num?) ?? color).toInt();
    glow = ((j['glow'] as num?) ?? glow).toInt();
    stroke = ((j['stroke'] as num?) ?? stroke).toInt();
    x = ((j['x'] as num?) ?? x).toDouble();
    y = ((j['y'] as num?) ?? y).toDouble();
  }
}

const v14DefaultPos = {'title': (112.0, 400.0), 'speaker': (112.0, 462.0), 'footer': (640.0, 540.0)};

/// 16:9, 9:16 and 1:1, with the size of the preview canvas and of the three export sizes (720 / 1080 / 1440 on the short side).
enum V14Aspect {
  wide('16:9', '16:9 YT', 1280, 720),
  tall('9:16', '9:16 TikTok', 720, 1280),
  square('1:1', '1:1 FB', 1080, 1080);

  const V14Aspect(this.tag, this.label, this.cw, this.ch);
  final String tag;
  final String label;

  /// The preview canvas size (the same as v14's `canvas.width / height`).
  final int cw;
  final int ch;

  double get ratio => cw / ch;

  /// Export tiers: width, height, MB per hour (v14 `syncResButtonsForAspect`).
  List<(int, int, int, String)> get tiers => switch (this) {
        V14Aspect.tall => const [(720, 1280, 220, 'HD 720p'), (1080, 1920, 380, 'Full HD 1080p'), (1440, 2560, 640, '2K QHD')],
        V14Aspect.square => const [(720, 720, 180, 'HD 720p'), (1080, 1080, 320, 'Full HD 1080p'), (1440, 1440, 540, '2K QHD')],
        V14Aspect.wide => const [(1280, 720, 220, 'HD 720p'), (1920, 1080, 380, 'Full HD 1080p'), (2560, 1440, 640, '2K QHD')],
      };
}

/// The whole of what the person edits (v14 `state`). Pictures are kept as file paths here; the screen loads them.
class V14State {
  V14Aspect aspect = V14Aspect.wide;
  bool goldTitle = false;
  bool showSafeZone = false;
  bool coverZoom = false;
  String bgPreset = 'pagoda';
  String? bgImagePath; // own picture (replaces the preset)
  String theme = 'gold';
  String template = 'classic';
  double tplSize = 1.0;
  String font = 'Noto Sans Myanmar';
  bool customPosUsed = false;
  int resTier = 1;

  bool blendOn = false;
  String? blendPath;
  bool blendBuddha = false; // the "built-in" Buddha picture lives on the server
  double blendOpacity = 0.38;
  double blendScale = 1.0;
  String blendPos = 'center';
  String blendMode = 'screen';

  bool monkOn = false;
  String? monkPath;
  String monkStyle = 'circle';
  double monkSize = 1.0;
  double monkX = 82;

  bool logoOn = false;
  String? logoPath;
  String logoPos = 'tl';
  double logoSize = 1.0;
  double logoOpacity = 0.95;

  bool effectsOn = false;
  String effectType = 'gold';
  int effectDensity = 30;

  bool stickersOn = false;
  bool waveform = true;
  bool subscribe = true;
  bool wheel = false;

  final texts = <String, V14Text>{
    'title': V14Text('သတိပဋ္ဌာန် တရားတော်', 56, 0xFFFFFFFF, 14, 0, 112, 400),
    'speaker': V14Text('ဆရာတော် အရှင်သူမြတ်', 32, 0xFFFFD68A, 10, 0, 112, 462),
    'footer': V14Text('🙏 သာဓု သာဓု သာဓု 🙏', 25, 0xFFF5EFE6, 8, 0, 640, 540),
  };

  V14Text get title => texts['title']!;
  V14Text get speaker => texts['speaker']!;
  V14Text get footer => texts['footer']!;

  bool get centeredTemplate => v14CenteredTemplates.contains(template);

  void resetTextPos() {
    customPosUsed = false;
    for (final e in v14DefaultPos.entries) {
      texts[e.key]!
        ..x = e.value.$1
        ..y = e.value.$2;
    }
  }

  Map<String, Object?> toJson() => {
        'aspect': aspect.index,
        'goldTitle': goldTitle,
        'safe': showSafeZone,
        'zoom': coverZoom,
        'bgPreset': bgPreset,
        'bgImage': bgImagePath,
        'theme': theme,
        'template': template,
        'tplSize': tplSize,
        'font': font,
        'customPos': customPosUsed,
        'resTier': resTier,
        'blend': {'on': blendOn, 'path': blendPath, 'buddha': blendBuddha, 'opacity': blendOpacity, 'scale': blendScale, 'pos': blendPos, 'mode': blendMode},
        'monk': {'on': monkOn, 'path': monkPath, 'style': monkStyle, 'size': monkSize, 'x': monkX},
        'logo': {'on': logoOn, 'path': logoPath, 'pos': logoPos, 'size': logoSize, 'opacity': logoOpacity},
        'effects': {'on': effectsOn, 'type': effectType, 'density': effectDensity},
        'stickers': {'on': stickersOn, 'waveform': waveform, 'subscribe': subscribe, 'wheel': wheel},
        'texts': {for (final e in texts.entries) e.key: e.value.toJson()},
      };

  String encode() => jsonEncode(toJson());

  /// Reads what [toJson] wrote. A damaged or older draft keeps the defaults for what it cannot read.
  void load(Object? raw) {
    if (raw is! Map) return;
    T? pick<T>(Map<dynamic, dynamic> m, String k) {
      final v = m[k];
      return v is T ? v : null;
    }

    Map<dynamic, dynamic> sub(String k) => raw[k] is Map ? raw[k] as Map : const {};
    aspect = V14Aspect.values[_i(raw['aspect'], 0, 0, V14Aspect.values.length - 1)];
    goldTitle = pick<bool>(raw, 'goldTitle') ?? goldTitle;
    showSafeZone = pick<bool>(raw, 'safe') ?? showSafeZone;
    coverZoom = pick<bool>(raw, 'zoom') ?? coverZoom;
    final bp = pick<String>(raw, 'bgPreset');
    if (bp != null && v14Backgrounds.any((b) => b.key == bp)) bgPreset = bp;
    bgImagePath = pick<String>(raw, 'bgImage');
    final th = pick<String>(raw, 'theme');
    if (th != null && v14Themes.any((t) => t.key == th)) theme = th;
    final tp = pick<String>(raw, 'template');
    if (tp != null && v14Templates.any((t) => t.key == tp)) template = tp;
    tplSize = _d(raw['tplSize'], tplSize, 0.7, 1.35);
    font = pick<String>(raw, 'font') ?? font;
    customPosUsed = pick<bool>(raw, 'customPos') ?? customPosUsed;
    resTier = _i(raw['resTier'], resTier, 0, 2);

    final b = sub('blend');
    blendOn = pick<bool>(b, 'on') ?? blendOn;
    blendPath = pick<String>(b, 'path');
    blendBuddha = pick<bool>(b, 'buddha') ?? blendBuddha;
    blendOpacity = _d(b['opacity'], blendOpacity, 0.1, 0.85);
    blendScale = _d(b['scale'], blendScale, 0.55, 1.5);
    blendPos = pick<String>(b, 'pos') ?? blendPos;
    blendMode = pick<String>(b, 'mode') ?? blendMode;

    final m = sub('monk');
    monkOn = pick<bool>(m, 'on') ?? monkOn;
    monkPath = pick<String>(m, 'path');
    monkStyle = pick<String>(m, 'style') ?? monkStyle;
    monkSize = _d(m['size'], monkSize, 0.55, 1.65);
    monkX = _d(m['x'], monkX, 12, 88);

    final l = sub('logo');
    logoOn = pick<bool>(l, 'on') ?? logoOn;
    logoPath = pick<String>(l, 'path');
    logoPos = pick<String>(l, 'pos') ?? logoPos;
    logoSize = _d(l['size'], logoSize, 0.5, 1.7);
    logoOpacity = _d(l['opacity'], logoOpacity, 0.25, 1.0);

    final e = sub('effects');
    effectsOn = pick<bool>(e, 'on') ?? effectsOn;
    effectType = pick<String>(e, 'type') ?? effectType;
    effectDensity = _i(e['density'], effectDensity, 12, 65);

    final s = sub('stickers');
    stickersOn = pick<bool>(s, 'on') ?? stickersOn;
    waveform = pick<bool>(s, 'waveform') ?? waveform;
    subscribe = pick<bool>(s, 'subscribe') ?? subscribe;
    wheel = pick<bool>(s, 'wheel') ?? wheel;

    final t = sub('texts');
    for (final e in texts.entries) {
      e.value.load(t[e.key]);
    }
  }
}

/// v14 `updateEstimates`: about how big the file is and how long Colab takes.
({int mb, String time}) v14Estimate({required int mbPerHour, required double hours, required String mode, required bool videoCover}) {
  final mult = (mode == 'animated' || videoCover) ? 2.4 : 1.0;
  final mb = (mbPerHour * hours * mult).round();
  return (mb: mb < 5 ? 5 : mb, time: (mode == 'animated' || videoCover) ? '~ ၁-၂ မိနစ်' : '~ ၁၅-၄၀ စက္ကန့်');
}

/// Dragging a text on the preview (v14 `pointerdown / pointermove`). Points are on the 1280 x 720 grid.
class V14Drag {
  V14Drag(this.key, this.dx, this.dy);
  final String key;
  final double dx;
  final double dy;
}

/// The text nearest to the touch (within 95 units), or null. Marks the positions as chosen by the person.
V14Drag? v14BeginDrag(V14State s, double px, double py) {
  final centered = s.centeredTemplate;
  String? best;
  var minD = 95.0;
  for (final k in const ['title', 'speaker', 'footer']) {
    final cfg = s.texts[k]!;
    final refX = (k != 'footer' && centered && !s.customPosUsed) ? 640.0 : cfg.x;
    final dy = (py - cfg.y).abs();
    final dx = (px - refX).abs();
    final dist = (dy < 48 && dx < 380) ? dy : math.sqrt((px - refX) * (px - refX) + (py - cfg.y) * (py - cfg.y));
    if (dist < minD) {
      minD = dist;
      best = k;
    }
  }
  if (best == null) return null;
  if (!s.customPosUsed && centered && best != 'footer') s.texts[best]!.x = 420;
  s.customPosUsed = true;
  final t = s.texts[best]!;
  return V14Drag(best, px - t.x, py - t.y);
}

/// Moves the dragged text. Returns true while the footer is snapped to the centre line.
bool v14MoveDrag(V14State s, V14Drag d, double px, double py) {
  var nx = px - d.dx;
  var ny = py - d.dy;
  nx = nx < 30 ? 30 : (nx > 1250 ? 1250 : nx);
  ny = ny < 45 ? 45 : (ny > 685 ? 685 : ny);
  var snap = false;
  if (d.key == 'footer' && (nx - 640).abs() < 18) {
    nx = 640;
    snap = true;
  }
  s.texts[d.key]!
    ..x = nx
    ..y = ny;
  return snap;
}

/// Quick chips of well-known preachers (v14 `FAMOUS_SAYADAWS`): a tap fills the speaker name.
const v14FamousSayadaws = <String>[
  'မိုးကုတ်ဆရာတော်ဘုရားကြီး',
  'သီတဂူဆရာတော်ဘုရားကြီး',
  'ပါမောက္ခချုပ်ဆရာတော် ဒေါက်တာနန္ဒမာလာဘိဝံသ',
  'ဖြူးဆရာတော်ဘုရားကြီး',
  'မဟာစည်ဆရာတော်ဘုရားကြီး',
  'ဖားအောက်တောရဆရာတော်ဘုရားကြီး',
  'ချမ်းမြေ့ဆရာတော်ဘုရားကြီး',
  'အရှင်ဆေကိန္ဒ',
  'ဗန်းမော်ဆရာတော်ဘုရားကြီး',
  'ရွှေပါရမီတောရဆရာတော်',
];
