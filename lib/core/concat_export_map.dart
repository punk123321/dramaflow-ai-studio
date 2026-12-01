/// Which Concat catalogue effects the export can really draw, and as what.
///
/// The export has a small set of real tools: a colour look (brightness, contrast, colour strength and a warm/cool colour
/// cast), a whole-picture Gaussian blur, a mirror/flip, and the motion-graphic overlays (tint, vignette ...). A Concat
/// effect is mapped onto one of them with values scaled by the strength slider (-100..100). Everything else (shake, glitch,
/// transitions, audio effects ...) has no export tool yet: [concatExportPlan] returns null and the editor marks it as
/// preview only. These are approximations of the look, not copies of Concat's own filters. Plain Dart.
library;

import 'audio_fx.dart';
import 'te_camera.dart' show lightColor;
import 'transformative_plan.dart';

/// What to write into the project: the tool and its parameters.
class ConcatExportPlan {
  const ConcatExportPlan(this.tool, this.params, {this.partial = false, this.spanMs});

  final TransformTool tool;
  final Map<String, Object?> params;

  /// Only the colour part of the look is drawn (the grain, scan lines, glow ... of the original are not).
  final bool partial;

  /// For a transition: how long the operation lasts (it is centred on the cut point, and the strength slider sets the length).
  final int? spanMs;
}

/// Transitions the export can draw: a dip to a colour and back, centred on the cut. A real cross-dissolve, wipe, push, etc.
/// needs two pictures at once and is not built, so those stay preview only.
const Map<String, int> _transitionColours = {
  'concat.fade-black': 0xFF000000,
  'concat.fade-white': 0xFFFFFFFF,
  'concat.flash-transition': 0xFFFFFFFF,
  'concat.film-burn': 0xFFFF9800,
  'concat.light-leak-flash': 0xFFFF9800,
  'concat.light-leak-transition': 0xFFFF9800,
};

/// Transitions that only get the colour of the original (no film burn / light leak texture).
const Set<String> _transitionPartial = {'concat.film-burn', 'concat.light-leak-flash', 'concat.light-leak-transition'};

/// Shortest and longest transition (ms).
const int minTransitionMs = 400;
const int maxTransitionMs = 2000;

/// brightness, contrast, colour strength, red, green, blue at +100 %.
typedef _Look = (double, double, double, double, double, double);

const Map<String, _Look> _filterLooks = {
  'concat.adjust': (0.05, 0.1, 0.1, 0, 0, 0),
  'concat.after-hours': (-0.12, 0.25, -0.15, -0.08, 0, 0.1),
  'concat.aquamarine': (0.05, 0.1, 0.25, -0.1, 0.06, 0.1),
  'concat.autumn': (0, 0.1, 0.15, 0.15, 0.02, -0.15),
  'concat.bleach-bypass': (0, 0.35, -0.5, 0, 0, 0),
  'concat.blush': (0.06, -0.05, 0, 0.1, 0, 0.02),
  'concat.bronze': (0, 0.2, -0.3, 0.15, 0.05, -0.15),
  'concat.city-lights': (-0.05, 0.25, 0.35, 0, 0, 0.08),
  'concat.classic-chrome': (-0.03, 0.15, -0.3, 0.03, 0, 0.02),
  'concat.clean': (0.02, 0.08, 0.1, 0, 0, 0),
  'concat.cloudless-sky': (0, 0.1, 0.15, -0.08, 0, 0.12),
  'concat.contrast-pop': (0, 0.4, 0.1, 0, 0, 0),
  'concat.cool': (0, 0, 0, -0.1, 0, 0.12),
  'concat.cool-blue': (-0.03, 0.15, -0.1, -0.12, 0, 0.2),
  'concat.cyberpunk': (-0.05, 0.3, 0.35, 0.1, -0.08, 0.2),
  'concat.delicious': (0.04, 0.15, 0.4, 0.12, 0, -0.08),
  'concat.dreamy': (0.1, -0.2, -0.1, 0.05, 0, 0.05),
  'concat.falling-dust': (0.03, -0.1, -0.25, 0.1, 0.04, -0.08),
  'concat.film': (0, 0.2, -0.1, 0.06, 0, -0.04),
  'concat.fresh': (0.08, 0.12, 0.25, -0.03, 0.04, 0),
  'concat.golden-hour': (0.04, 0.08, 0.15, 0.2, 0.05, -0.18),
  'concat.high-contrast-mono': (0, 0.5, -1, 0, 0, 0),
  'concat.indie': (-0.02, 0.1, -0.2, -0.04, 0.06, 0.02),
  'concat.instant-print': (0.06, -0.12, -0.15, 0.1, 0.03, -0.04),
  'concat.landscape-pop': (0, 0.2, 0.4, -0.04, 0.06, 0.06),
  'concat.linen': (0.07, -0.15, -0.2, 0.07, 0.04, -0.02),
  'concat.luminous': (0.1, -0.05, 0, 0.04, 0.02, 0),
  'concat.mint-haze': (0.06, -0.12, -0.2, -0.05, 0.1, 0.02),
  'concat.mono': (0, 0.15, -1, 0, 0, 0),
  'concat.moody': (-0.1, 0.25, -0.35, 0.06, 0, -0.04),
  'concat.natural': (0.03, 0.05, 0.05, 0.03, 0, 0),
  'concat.neon': (-0.05, 0.35, 0.5, 0.12, -0.1, 0.2),
  'concat.night': (0.1, -0.05, -0.15, -0.1, 0, 0.15),
  'concat.noir': (-0.08, 0.4, -0.7, -0.05, 0, 0.05),
  'concat.pink-fuzz': (0.06, -0.2, 0, 0.12, -0.03, 0.08),
  'concat.point-and-shoot': (0.1, 0.3, 0.1, 0, 0, 0),
  'concat.retro-70s': (0.04, -0.1, -0.25, 0.18, 0.08, -0.2),
  'concat.retro-cartoon': (0, 0.3, 0.6, 0, 0, 0),
  'concat.rosy': (0.05, -0.05, 0.05, 0.12, -0.02, 0.04),
  'concat.sci-fi': (-0.03, 0.2, -0.3, -0.1, 0.02, 0.15),
  'concat.silver': (0.05, -0.1, -1, -0.03, 0, 0.04),
  'concat.soft-light': (0.06, -0.2, -0.05, 0, 0, 0),
  'concat.spooky': (-0.1, 0.3, -0.4, -0.1, 0.08, 0.06),
  'concat.super-8': (0.02, -0.05, -0.2, 0.15, 0.04, -0.15),
  'concat.teal-orange': (0, 0.25, 0.15, 0.12, -0.04, -0.12),
  'concat.tropical': (0.05, 0.12, 0.45, -0.05, 0.08, 0.05),
  'concat.vaporwave': (0, 0.2, 0.5, 0.15, -0.1, 0.2),
  'concat.vhs': (0.03, -0.1, -0.15, 0.05, 0, 0.05),
  'concat.vibrance': (0, 0.05, 0.35, 0, 0, 0),
  'concat.vintage': (0.04, -0.15, -0.3, 0.14, 0.06, -0.14),
  'concat.vivid': (0, 0.25, 0.5, 0, 0, 0),
  'concat.walnut': (-0.02, 0.12, -0.1, 0.14, 0.04, -0.12),
  'concat.warm': (0, 0, 0, 0.12, 0.02, -0.12),
  'concat.wet-street': (-0.03, 0.1, -0.35, -0.08, 0.02, 0.1),
  'concat.whitewash': (0.12, -0.2, -0.2, -0.02, 0, 0.03),
  'concat.window-seat': (0.05, -0.12, -0.1, 0.03, 0, 0),
  'concat.winter-cool': (0.02, -0.12, -0.35, -0.1, 0, 0.15),
};

/// Filters whose real look also has texture (grain, scan lines, dust, glow, ink edges): only the colour is drawn.
const Set<String> _colourOnly = {
  'concat.vhs',
  'concat.super-8',
  'concat.falling-dust',
  'concat.retro-cartoon',
  'concat.dreamy',
  'concat.film',
  'concat.point-and-shoot',
  'concat.instant-print',
  'concat.city-lights',
  'concat.neon',
  'concat.teal-orange',
  'concat.cyberpunk',
};

/// Moving effects: catalogue id -> (camera or light, the formula name, only part of the look is drawn).
const Map<String, (String, String, bool)> _movingEffects = {
  'concat.shake': ('camera', 'shake', false),
  'concat.beat-shake': ('camera', 'beat', false),
  'concat.prism-shake': ('camera', 'shake', true), // no red / green / blue split
  'concat.impact': ('camera', 'impact', false),
  'concat.zoom-pulse': ('camera', 'pulse', false),
  'concat.zoom-blur': ('camera', 'push', true), // a slow push in, no radial blur
  'concat.glitch': ('camera', 'glitch', true), // jumps sideways, no torn colour bands
  'concat.flash': ('light', 'flash', false),
  'concat.flicker': ('light', 'flicker', false),
  'concat.strobe': ('light', 'strobe', false),
  'concat.beat-pulse': ('light', 'beatlight', false),
  'concat.rgb-flash': ('light', 'flash', true), // a white flash, no colour split
  'concat.bloom-pulse': ('light', 'bloom', true), // a soft white breathing, no real bloom
  'concat.light-leak': ('light', 'leak', true), // warm light, no drifting leak shape
  'concat.glow': ('light', 'glow', true), // a soft veil of light, not a bloom around the bright parts
  'concat.halation': ('light', 'halation', true), // a warm red-orange veil, not a halo at the edges of highlights
  'concat.corona': ('light', 'corona', true), // a warm veil that breathes slowly
  // Texture layers over the whole picture (export only): the real effect works on the picture itself, these only lay a pattern on it.
  'concat.film-grain': ('texture', 'grain', false),
  'concat.old-film': ('texture', 'oldfilm', true), // grain, dark corners, scratches and specks; no flicker or gate weave
  'concat.vhs-tracking': ('texture', 'vhs', true), // scan lines and a moving noise band; no colour bleed
  'concat.halftone': ('texture', 'halftone', true), // a dot pattern laid on the picture, the picture itself is not turned into dots
  'concat.lens-flare': ('texture', 'flare', true), // a fixed flare in one corner, it does not follow a light source
};

double _r(num v) => double.parse(v.toStringAsFixed(3));

Map<String, Object?> _look(String id, String kind, double pct, double b, double c, double s, double r, double g, double bl) => {
      'concatId': id,
      'concatKind': kind,
      'intensity': pct.round(),
      'brightness': _r(b.clamp(-0.6, 0.6)),
      'contrast': _r(c.clamp(-0.6, 0.6)),
      'saturation': _r(s.clamp(-1.0, 1.0)),
      'red': _r(r.clamp(-0.5, 0.5)),
      'green': _r(g.clamp(-0.5, 0.5)),
      'blue': _r(bl.clamp(-0.5, 0.5)),
    };

/// The export plan for a catalogue item at strength [pct] (-100..100), or null when the export cannot draw it yet.
ConcatExportPlan? concatExportPlan(String id, String kind, double pct) {
  final signed = (pct / 100.0).clamp(-1.0, 1.0);
  final mag = signed.abs();

  final look = _filterLooks[id];
  if (kind == 'filter' && look != null) {
    return ConcatExportPlan(
      TransformTool.colorGrade,
      _look(id, kind, pct, look.$1 * signed, look.$2 * signed, look.$3 * signed, look.$4 * signed, look.$5 * signed, look.$6 * signed),
      partial: _colourOnly.contains(id),
    );
  }
  if (kind == 'transition') {
    final colour = _transitionColours[id];
    if (colour == null) return null;
    return ConcatExportPlan(
      TransformTool.motionGraphics,
      {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'kind': 'fade',
        'dir': 'dip',
        'x': 0.5,
        'y': 0.5,
        'size': 0.5,
        'color': colour,
      },
      partial: _transitionPartial.contains(id),
      spanMs: (minTransitionMs + mag * (maxTransitionMs - minTransitionMs)).round(),
    );
  }
  if (kind == 'audio') {
    final fx = audioFxIdFor(id);
    if (fx == null) return null;
    return ConcatExportPlan(
      TransformTool.motionGraphics,
      {
        'kind': 'tint',
        'x': 0.5,
        'y': 0.5,
        'size': 0.2,
        'color': 0xFF000000,
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        // The picture is untouched: only the sound of the covered pieces changes. `previewOnly` keeps it out of the picture preview.
        'previewOnly': true,
        'audioFx': fx,
        'amount': _r(signed),
      },
      partial: audioFxPartial.contains(fx),
    );
  }
  if (kind != 'effect') return null;

  final moving = _movingEffects[id];
  if (moving != null) {
    final (what, fx, partial) = moving;
    return ConcatExportPlan(
      TransformTool.motionGraphics,
      {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'kind': what,
        'fx': fx,
        'x': 0.5,
        'y': 0.5,
        'size': _r((0.05 + mag * 0.9).clamp(0.03, 0.95)),
        'color': what == 'light' ? lightColor(fx) : 0xFFFFFFFF,
      },
      partial: partial,
    );
  }
  switch (id) {
    case 'concat.contrast':
      return ConcatExportPlan(TransformTool.colorGrade, _look(id, kind, pct, 0, 0.6 * signed, 0, 0, 0, 0));
    case 'concat.exposure':
      return ConcatExportPlan(TransformTool.colorGrade, _look(id, kind, pct, 0.4 * signed, 0, 0, 0, 0, 0));
    case 'concat.saturation':
      return ConcatExportPlan(TransformTool.colorGrade, _look(id, kind, pct, 0, 0, signed, 0, 0, 0));
    case 'concat.white-balance':
      return ConcatExportPlan(TransformTool.colorGrade, _look(id, kind, pct, 0, 0, 0, 0.25 * signed, 0, -0.25 * signed));
    case 'concat.gaussian-blur':
      return ConcatExportPlan(TransformTool.blur, {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'strength': double.parse((1.0 + mag * 49.0).toStringAsFixed(1)),
      });
    case 'concat.blur-frame':
      return ConcatExportPlan(
        TransformTool.blur,
        {'concatId': id, 'concatKind': kind, 'intensity': pct.round(), 'strength': double.parse((1.0 + mag * 29.0).toStringAsFixed(1))},
        partial: true, // a plain blur of the whole picture
      );
    case 'concat.motion-blur':
      return ConcatExportPlan(
        TransformTool.blur,
        {'concatId': id, 'concatKind': kind, 'intensity': pct.round(), 'strength': double.parse((1.0 + mag * 14.0).toStringAsFixed(1))},
        partial: true, // a round blur, not a smear in one direction
      );
    case 'concat.duotone':
      return ConcatExportPlan(TransformTool.colorGrade, _look(id, kind, pct, 0, 0.15 * signed, -0.9 * mag, 0.18 * signed, 0, -0.18 * signed), partial: true);
    case 'concat.color-wheels':
      return ConcatExportPlan(TransformTool.colorGrade, _look(id, kind, pct, 0, 0.1 * signed, 0.2 * signed, 0.1 * signed, 0, -0.1 * signed), partial: true);
    case 'concat.curves':
      return ConcatExportPlan(TransformTool.colorGrade, _look(id, kind, pct, 0.03 * signed, 0.35 * signed, 0, 0, 0, 0), partial: true);
    case 'concat.mirror':
      return ConcatExportPlan(TransformTool.mirrorFlip, {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'horizontal': true,
        'vertical': pct < 0,
      });
    case 'concat.vignette':
      return ConcatExportPlan(TransformTool.motionGraphics, {
        'concatId': id,
        'concatKind': kind,
        'intensity': pct.round(),
        'kind': 'vignette',
        'x': 0.5,
        'y': 0.5,
        'size': _r((0.1 + mag * 0.85).clamp(0.1, 0.95)),
        'color': 0xFF000000,
      });
  }
  return null;
}

/// True when the export can draw this catalogue item.
bool concatExportable(String id, String kind) => concatExportPlan(id, kind, 50) != null;

/// An effect the export cannot draw yet: a motion-graphic placeholder that only the editor's preview reads.
/// `previewOnly` makes the export skip it (and say so) instead of drawing something that is not this effect.
Map<String, Object?> concatPreviewOnlyParams(String id, String kind, double pct) => {
      'kind': 'tint',
      'x': 0.5,
      'y': 0.5,
      'size': 0.2,
      'color': 0xFF000000,
      'concatId': id,
      'concatKind': kind,
      'intensity': pct.round(),
      'previewOnly': true,
    };

/// Is this operation one of those preview-only placeholders?
bool isPreviewOnlyOp(TransformOp op) => op.params['previewOnly'] == true && !isAudioFxOp(op);

/// A sound-effect operation: it has no picture of its own (the editor draws nothing for it) and changes the sound only in the export.
bool isAudioFxOp(TransformOp op) => op.params['audioFx'] is String;
