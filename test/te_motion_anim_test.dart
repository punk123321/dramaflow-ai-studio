import 'package:aistudio/core/te_compile.dart';
import 'package:aistudio/core/te_motion_anim.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const presets = ['drop', 'rise', 'spin', 'flip', 'swing', 'squash'];

  test('names map to keys; None and unknown mean no animation', () {
    expect(animKey('Drop'), 'drop');
    expect(animKey('Squash'), 'squash');
    expect(animKey('None'), '');
    expect(animKey('Zoom'), '');
    expect(animKey(null), '');
    expect(animPhaseKey('Loop'), 'loop');
    expect(animPhaseKey('x'), 'in');
    expect(animPhaseKey(null), 'in');
  });

  test('In: starts away, ends at rest after 0.5 s; Out: rests, then goes away at the end', () {
    for (final p in presets) {
      final start = animPose(p, 'in', 0, 3000);
      expect(start.isRest, isFalse, reason: '$p in start');
      expect(animPose(p, 'in', 500, 3000).isRest, isTrue, reason: '$p in end');
      expect(animPose(p, 'in', 2000, 3000).isRest, isTrue, reason: '$p in later');
      expect(animPose(p, 'out', 1000, 3000).isRest, isTrue, reason: '$p out early');
      expect(animPose(p, 'out', 3000, 3000).isRest, isFalse, reason: '$p out end');
    }
  });

  test('In is a smooth way from away to rest (never jumps back)', () {
    for (final p in presets) {
      var last = -1.0;
      for (var t = 0; t <= 500; t += 50) {
        final a = animPose(p, 'in', t, 3000);
        final away = (a.dx.abs() + a.dy.abs() + (a.rotDeg.abs() / 360) + (1 - a.sx).abs() + (1 - a.sy).abs());
        if (last >= 0) expect(away, lessThanOrEqualTo(last + 1e-9), reason: '$p at $t');
        last = away;
      }
    }
  });

  test('drop comes from above, rise from below; the effect fades in as it arrives', () {
    expect(animPose('drop', 'in', 0, 3000).dy, lessThan(0));
    expect(animPose('rise', 'in', 0, 3000).dy, greaterThan(0));
    expect(animPose('drop', 'in', 0, 3000).alpha, 0);
    expect(animPose('drop', 'in', 250, 3000).alpha, inExclusiveRange(0, 1));
  });

  test('Loop never stands still and always comes back to the start of its cycle', () {
    for (final p in presets) {
      final a = animPose(p, 'loop', 250, 5000);
      expect(a.isRest, isFalse, reason: p);
    }
    final s0 = animPose('swing', 'loop', 0, 5000);
    final s1 = animPose('swing', 'loop', 1000, 5000);
    expect(s0.rotDeg, closeTo(s1.rotDeg, 1e-9));
    expect(animPose('spin', 'loop', 0, 5000).rotDeg, closeTo(animPose('spin', 'loop', 2000, 5000).rotDeg, 1e-9));
  });

  test('a short effect shortens the In / Out time and nothing breaks at a zero length', () {
    expect(animPose('drop', 'in', 0, 0).isRest, isTrue);
    expect(animPose('drop', 'in', 100, 200).isRest, isTrue); // 200 ms effect: 100 ms edge, already there
    expect(animPose('drop', 'in', 0, 200).isRest, isFalse);
    expect(animPose('', 'in', 0, 3000).isRest, isTrue);
    expect(animPose('unknown', 'in', 0, 3000).isRest, isTrue);
  });

  group('from the effect parameters to the render job', () {
    Map<String, Object?> label([Map<String, Object?> extra = const {}]) =>
        {'kind': 'label', 'x': 0.5, 'y': 0.5, 'size': 0.06, 'color': 0xFFFFFFFF, 'text': 'hi', ...extra};

    test('a label with an animation carries it into the render JSON', () {
      final m = motionFromParams(label({'anim': 'Spin', 'animTab': 'Out'}))!;
      expect(m.anim, 'spin');
      expect(m.animPhase, 'out');
      final j = m.withTime(0, 3000).toJson();
      expect(j['an'], 'spin');
      expect(j['ap'], 'out');
    });

    test('no animation, None or an unknown name adds nothing to the JSON', () {
      for (final e in [<String, Object?>{}, {'anim': 'None'}, {'anim': 'Zoom'}]) {
        final j = motionFromParams(label(e))!.withTime(0, 3000).toJson();
        expect(j.containsKey('an'), isFalse);
        expect(j.containsKey('ap'), isFalse);
      }
    });

    test('whole-picture looks are never animated', () {
      final m = motionFromParams({'kind': 'tint', 'x': 0.5, 'y': 0.5, 'size': 0.2, 'color': 0xFFFF9800, 'anim': 'Spin'})!;
      expect(m.anim, '');
    });

    test('arrows, pictures and shapes can be animated', () {
      for (final k in ['arrow', 'box', 'circle']) {
        final m = motionFromParams({'kind': k, 'x': 0.5, 'y': 0.5, 'size': 0.1, 'color': 0xFFFF0000, 'anim': 'Drop'})!;
        expect(m.anim, 'drop', reason: k);
      }
      final img = motionFromParams({'kind': 'image', 'x': 0.5, 'y': 0.5, 'size': 0.2, 'color': 0xFFFFFFFF, 'path': '/x.png', 'anim': 'Rise'})!;
      expect(img.anim, 'rise');
    });
  });
}
