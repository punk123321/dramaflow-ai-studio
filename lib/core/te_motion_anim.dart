/// In / Out / Loop animations for text, arrows, pictures and shapes (the Animation tab).
///
/// One function says where an effect is, how it is turned and scaled, and how see-through it is, at a moment of its life.
/// The editor preview and the renderer (RenderEngine.kt `animSettings`) use the same formulas, so what is seen in the
/// preview is what is drawn. Plain Dart, tested without a phone.
library;

import 'dart:math' as math;

/// Names as the Animation tab shows them (the first, "None", means no animation).
const animPresetNames = ['None', 'Drop', 'Rise', 'Spin', 'Flip', 'Swing', 'Squash'];
const animPhaseNames = ['In', 'Out', 'Loop'];

/// How long an In or Out animation takes.
const animEdgeMs = 500;

/// Where the effect is at one moment: [dx], [dy] move it (share of the picture width / height, down and right are +),
/// [rotDeg] turns it clockwise, [sx], [sy] scale it, [alpha] multiplies its opacity.
class AnimPose {
  const AnimPose({this.dx = 0, this.dy = 0, this.rotDeg = 0, this.sx = 1, this.sy = 1, this.alpha = 1});

  final double dx;
  final double dy;
  final double rotDeg;
  final double sx;
  final double sy;
  final double alpha;

  bool get isRest => dx == 0 && dy == 0 && rotDeg == 0 && sx == 1 && sy == 1 && alpha == 1;
}

/// 'Drop' -> 'drop'; anything that is not an animation (including 'None') -> ''.
String animKey(Object? preset) {
  if (preset is! String) return '';
  final i = animPresetNames.indexOf(preset);
  return i <= 0 ? '' : preset.toLowerCase();
}

/// 'In' -> 'in', 'Out' -> 'out', 'Loop' -> 'loop'; anything else -> 'in'.
String animPhaseKey(Object? phase) => phase is String && animPhaseNames.contains(phase) ? phase.toLowerCase() : 'in';

/// [preset] and [phase] are the lower-case keys, [tMs] the time since the effect started and [spanMs] its length.
AnimPose animPose(String preset, String phase, int tMs, int spanMs) {
  if (preset.isEmpty || spanMs <= 0) return const AnimPose();
  final int t = tMs.clamp(0, spanMs).toInt();
  final int d = math.min(animEdgeMs, spanMs ~/ 2).clamp(1, animEdgeMs).toInt();

  if (phase == 'loop') {
    final w = 2 * math.pi * t / 1000.0;
    switch (preset) {
      case 'drop':
        return AnimPose(dy: 0.03 * math.sin(w));
      case 'rise':
        return AnimPose(dy: -0.03 * math.sin(w).abs());
      case 'spin':
        return AnimPose(rotDeg: 360.0 * ((t % 2000) / 2000.0));
      case 'flip':
        return AnimPose(sx: math.max(0.02, math.cos(math.pi * t / 1000.0).abs()));
      case 'swing':
        return AnimPose(rotDeg: 15.0 * math.sin(w));
      case 'squash':
        final s = 0.15 * math.sin(w);
        return AnimPose(sx: 1 + s, sy: 1 - s);
    }
    return const AnimPose();
  }

  // In: away -> here over the first [d] ms. Out: here -> away over the last [d] ms. 0 = here, 1 = fully away.
  final double p = (phase == 'out' ? ((t - (spanMs - d)) / d).clamp(0.0, 1.0) : 1.0 - (t / d).clamp(0.0, 1.0)).toDouble();
  final double a = p * p;
  if (a == 0) return const AnimPose();
  switch (preset) {
    case 'drop':
      return AnimPose(dy: -0.3 * a, alpha: 1 - a);
    case 'rise':
      return AnimPose(dy: 0.3 * a, alpha: 1 - a);
    case 'spin':
      return AnimPose(rotDeg: 360.0 * a, sx: 1 - 0.7 * a, sy: 1 - 0.7 * a, alpha: 1 - a);
    case 'flip':
      return AnimPose(sx: math.max(0.02, math.cos(a * math.pi / 2)), alpha: 1 - a * 0.5);
    case 'swing':
      return AnimPose(rotDeg: 25.0 * a, alpha: 1 - a * 0.5);
    case 'squash':
      return AnimPose(sx: 1 + 0.5 * a, sy: 1 - 0.5 * a, alpha: 1 - a);
  }
  return const AnimPose();
}
