/// Moving effects: camera shake, hits, zoom pulses and flashes of light (Effects tab).
///
/// A "camera" effect moves and zooms the whole picture over time; a "light" effect lays a flash of colour over it. Both are
/// plain formulas of the time since the effect started, so the editor preview and the renderer
/// (RenderEngine.kt `camPose` / `lightAlpha`) draw the same movement. The "random" ones (glitch, flicker) use a fixed
/// integer hash, never a random number, so every render of the same video is identical. Plain Dart.
library;

import 'dart:math' as math;

/// Camera effects: [cameraFx] -> how it moves.
const cameraFx = {'shake', 'beat', 'impact', 'pulse', 'push', 'glitch'};

/// Light effects.
const lightFx = {'flash', 'flicker', 'strobe', 'beatlight', 'bloom', 'leak', 'glow', 'halation', 'corona'};

/// Texture effects (a grainy, scan-lined or dotted layer over the picture; the export draws them, the editor preview does not).
const textureFx = {'grain', 'oldfilm', 'vhs', 'halftone', 'flare'};

/// Colour of a light effect (ARGB).
int lightColor(String fx) => switch (fx) {
      'leak' => 0xFFFF9800,
      'halation' => 0xFFFF6A3D,
      'corona' => 0xFFFFD27F,
      _ => 0xFFFFFFFF,
    };

/// Where the picture is: [dx], [dy] move it (share of the frame width / height, right and down are +), [scale] zooms it.
class CamPose {
  const CamPose({this.dx = 0, this.dy = 0, this.scale = 1});

  final double dx;
  final double dy;
  final double scale;

  bool get isRest => dx == 0 && dy == 0 && scale == 1;
}

/// A number 0 to 1 that only depends on [n] (the same on every run and on every device).
double hash01(int n) => ((n * 2654435761) & 0xFFFFFFFF) / 4294967296.0;

double _beatEnv(double t) => math.exp(-6 * (t % 0.5));

/// The pose of camera effect [fx] with strength [a] (0.03 to 0.95), [tMs] after it started, lasting [spanMs].
CamPose cameraPose(String fx, double a, int tMs, int spanMs) {
  if (spanMs <= 0 || tMs < 0) return const CamPose();
  final t = tMs / 1000.0;
  const tau = 2 * math.pi;
  switch (fx) {
    case 'shake':
      return CamPose(
        dx: a * 0.03 * (math.sin(tau * 7 * t) + 0.5 * math.sin(tau * 13 * t + 1)),
        dy: a * 0.03 * (math.sin(tau * 9 * t + 2) + 0.5 * math.sin(tau * 17 * t)),
        scale: 1 + a * 0.08,
      );
    case 'beat':
      final e = _beatEnv(t);
      return CamPose(dx: a * 0.05 * e * math.sin(tau * 14 * t), dy: a * 0.05 * e * math.cos(tau * 11 * t), scale: 1 + a * 0.10 * e + a * 0.03);
    case 'impact':
      final e = math.exp(-8 * t);
      return CamPose(dx: a * 0.07 * e * math.sin(tau * 12 * t), dy: a * 0.05 * e * math.cos(tau * 9 * t), scale: 1 + a * 0.15 * e);
    case 'pulse':
      return CamPose(scale: 1 + a * 0.18 * _beatEnv(t));
    case 'push':
      final x = (tMs / spanMs).clamp(0.0, 1.0).toDouble();
      return CamPose(scale: 1 + a * 0.3 * x * x * (3 - 2 * x));
    case 'glitch':
      final k = (t * 12).floor();
      if (hash01(k) <= 0.62) return const CamPose();
      return CamPose(dx: a * 0.08 * (hash01(k + 7919) - 0.5) * 2, dy: a * 0.02 * (hash01(k + 104729) - 0.5) * 2, scale: 1 + a * 0.03);
  }
  return const CamPose();
}

/// How strong the flash of light [fx] is (0 to 1) [tMs] after it started, with strength [a].
double lightAlpha(String fx, double a, int tMs, int spanMs) {
  if (spanMs <= 0 || tMs < 0) return 0;
  final t = tMs / 1000.0;
  double v;
  switch (fx) {
    case 'flash':
      v = a * 0.9 * math.exp(-6 * t);
    case 'flicker':
      final k = (t * 16).floor();
      v = hash01(k) > 0.5 ? a * 0.6 * hash01(k + 31) : 0;
    case 'strobe':
      v = (t * 8) % 1 < 0.5 ? a * 0.7 : 0;
    case 'beatlight':
      v = a * 0.5 * _beatEnv(t);
    case 'bloom':
      v = a * 0.25 * (0.5 - 0.5 * math.cos(math.pi * t));
    case 'leak':
      v = a * 0.35 * (0.5 + 0.5 * math.sin(2 * math.pi * 0.3 * t));
    case 'glow':
      v = a * 0.22;
    case 'halation':
      v = a * 0.2;
    case 'corona':
      v = a * 0.25 * (0.85 + 0.15 * math.sin(2 * math.pi * 0.5 * t));
    default:
      v = 0;
  }
  return v.clamp(0.0, 1.0).toDouble();
}
