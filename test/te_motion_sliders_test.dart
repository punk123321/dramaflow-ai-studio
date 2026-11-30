import 'package:aistudio/core/te_compile.dart';
import 'package:aistudio/core/te_motion_sliders.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> base(String kind, {double size = 0.1}) => {'kind': kind, 'x': 0.5, 'y': 0.5, 'size': size, 'color': 0xFFFFFFFF, 'text': 'hi'};

void main() {
  test('unknown or missing kind gives no sliders', () {
    expect(motionSlidersFor({}), isEmpty);
    expect(motionSlidersFor({'kind': 'nope'}), isEmpty);
  });

  test('a label gets position and size; an arrow also gets a turn; a blur box a blur strength', () {
    expect(motionSlidersFor(base('label')).map((s) => s.key), ['x', 'y', 'size']);
    expect(motionSlidersFor(base('arrow')).map((s) => s.key), ['x', 'y', 'size', 'angle']);
    expect(motionSlidersFor(base('blurBox')).map((s) => s.key), ['x', 'y', 'size', 'strength']);
  });

  test('full-picture looks have no position; fade has nothing to slide', () {
    expect(motionSlidersFor(base('vignette')).map((s) => s.key), ['size']);
    expect(motionSlidersFor(base('tint')).map((s) => s.key), ['size']);
    expect(motionSlidersFor(base('fade')), isEmpty);
  });

  test('read: saved number inside the range, a missing or odd value uses the default, outside is clamped', () {
    final size = motionSlidersFor(base('label')).firstWhere((s) => s.key == 'size');
    expect(size.read({'size': 0.2}), 0.2);
    expect(size.read({}), 0.08);
    expect(size.read({'size': 'x'}), 0.08);
    expect(size.read({'size': 9}), 0.4);
    expect(size.read({'size': double.nan}), 0.08);
  });

  test('write: clamped to the range, rounded, other parameters kept', () {
    final size = motionSlidersFor(base('label')).firstWhere((s) => s.key == 'size');
    final p = base('label');
    expect(size.write(p, 0.123456)['size'], 0.123);
    expect(size.write(p, -5)['size'], 0.03);
    expect(size.write(p, 5)['size'], 0.4);
    expect(size.write(p, 0.2)['text'], 'hi');
    final angle = motionSlidersFor(base('arrow')).firstWhere((s) => s.key == 'angle');
    expect(angle.write(base('arrow'), 120.6)['angle'], 121);
  });

  test('every value a slider can write is accepted by the export (motionFromParams)', () {
    for (final kind in ['label', 'arrow', 'box', 'circle', 'spot', 'blurBox', 'vignette', 'tint', 'bars', 'shade']) {
      for (final s in motionSlidersFor(base(kind))) {
        for (final v in [s.min, s.max, (s.min + s.max) / 2]) {
          final p = s.write(base(kind), v);
          expect(motionFromParams(p), isNotNull, reason: '$kind ${s.key}=$v');
        }
      }
    }
  });
}
