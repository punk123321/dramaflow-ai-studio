/// Which small sliders a motion-graphics effect gets in the editor (position, size, turn, blur strength) and how a slider
/// value is written back into the effect's parameters. The limits are the ones `motionFromParams` (te_compile.dart) accepts,
/// so a slider can never save a value the export would throw away. Plain Dart, tested without a phone.
library;

import 'te_compile.dart';

/// One slider: the parameter [key], its label, its range and the value used while the effect has none yet.
class MotionSlider {
  const MotionSlider(this.key, this.label, this.min, this.max, this.def, {this.whole = false});

  final String key;
  final String label;
  final double min;
  final double max;
  final double def;

  /// Whole numbers only (degrees, blur strength).
  final bool whole;

  /// The value the slider shows for [params]: the saved number inside the range, else [def].
  double read(Map<String, Object?> params) {
    final v = params[key];
    final n = v is num && v.isFinite ? v.toDouble() : def;
    return n.clamp(min, max).toDouble();
  }

  /// [params] with this slider's value [v] written (clamped to the range, rounded).
  Map<String, Object?> write(Map<String, Object?> params, double v) {
    final c = v.clamp(min, max).toDouble();
    final out = whole ? c.round().toDouble() : double.parse(c.toStringAsFixed(3));
    return {...params, key: out};
  }
}

MotionKind? _kindOf(Map<String, Object?> params) {
  final k = params['kind'];
  for (final v in MotionKind.values) {
    if (v.name == k) return v;
  }
  return null;
}

bool _hasPosition(MotionKind k) => switch (k) {
      MotionKind.label ||
      MotionKind.arrow ||
      MotionKind.image ||
      MotionKind.box ||
      MotionKind.circle ||
      MotionKind.spot ||
      MotionKind.blurBox =>
        true,
      _ => false,
    };

/// The sliders for a motion-graphics effect with [params]; empty when the kind is unknown or has nothing to slide
/// (then the editor keeps the full editor).
List<MotionSlider> motionSlidersFor(Map<String, Object?> params) {
  final k = _kindOf(params);
  if (k == null) return const [];
  final out = <MotionSlider>[];
  if (_hasPosition(k)) {
    out
      ..add(const MotionSlider('x', 'ဘယ်-ညာ', 0, 1, 0.5))
      ..add(const MotionSlider('y', 'အပေါ်-အောက်', 0, 1, 0.5));
  }
  switch (k) {
    case MotionKind.label:
    case MotionKind.arrow:
      out.add(const MotionSlider('size', 'အရွယ်', 0.03, 0.4, 0.08));
    case MotionKind.image:
      out.add(const MotionSlider('size', 'အရွယ်', 0.03, 0.6, 0.25));
    case MotionKind.box:
    case MotionKind.circle:
    case MotionKind.spot:
    case MotionKind.blurBox:
      out.add(const MotionSlider('size', 'အကျယ်', 0.03, 0.95, 0.3));
    case MotionKind.vignette:
      out.add(const MotionSlider('size', 'အား', 0.1, 0.95, 0.6));
    case MotionKind.tint:
      out.add(const MotionSlider('size', 'အားပြင်း', 0.03, 0.6, 0.2));
    case MotionKind.shade:
      out.add(const MotionSlider('size', 'အရွယ်', 0.05, 0.6, 0.25));
    case MotionKind.bars:
      out.add(const MotionSlider('size', 'တန်းအမြင့်', 0.03, 0.3, 0.1));
    case MotionKind.frame:
      out.add(const MotionSlider('size', 'အထူ', 0.005, 0.05, 0.012));
    case MotionKind.camera:
    case MotionKind.light:
    case MotionKind.texture:
      out.add(const MotionSlider('size', 'အား', 0.03, 0.95, 0.4));
    case MotionKind.fade:
      break;
  }
  if (k == MotionKind.arrow) out.add(const MotionSlider('angle', 'လှည့်', 0, 359, 0, whole: true));
  if (k == MotionKind.blurBox) out.add(const MotionSlider('strength', 'ဝါးမှု', minCensorBlur, maxCensorBlur, 25, whole: true));
  return out;
}
