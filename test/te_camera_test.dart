import 'package:aistudio/core/concat_export_map.dart';
import 'package:aistudio/core/te_camera.dart';
import 'package:aistudio/core/te_compile.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/core/transformative_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('hash', () {
    test('same number, same answer; always 0 to 1; not all the same', () {
      expect(hash01(5), hash01(5));
      final vals = [for (var i = 0; i < 200; i++) hash01(i)];
      expect(vals.every((v) => v >= 0 && v < 1), isTrue);
      expect(vals.toSet().length, greaterThan(150));
    });
  });

  group('camera effects', () {
    test('every effect moves or zooms the picture at some moment', () {
      for (final fx in cameraFx) {
        var moved = false;
        for (var t = 0; t < 3000; t += 20) {
          if (!cameraPose(fx, 0.8, t, 5000).isRest) moved = true;
        }
        expect(moved, isTrue, reason: fx);
      }
    });

    test('a stronger effect moves further', () {
      for (final fx in ['shake', 'beat', 'impact', 'pulse', 'push']) {
        double reach(double a) {
          var m = 0.0;
          for (var t = 0; t < 4000; t += 10) {
            final p = cameraPose(fx, a, t, 5000);
            final d = p.dx.abs() + p.dy.abs() + (p.scale - 1).abs();
            if (d > m) m = d;
          }
          return m;
        }

        expect(reach(0.9), greaterThan(reach(0.2)), reason: fx);
      }
    });

    test('the picture is never smaller than the frame, so no edge shows', () {
      for (final fx in cameraFx) {
        for (var t = 0; t < 5000; t += 17) {
          final p = cameraPose(fx, 0.95, t, 5000);
          expect(p.scale, greaterThanOrEqualTo(1.0), reason: '$fx at $t');
        }
      }
    });

    test('impact is one hit: strong at the start, quiet after a second', () {
      final start = cameraPose('impact', 0.9, 40, 5000);
      final later = cameraPose('impact', 0.9, 1500, 5000);
      expect(start.scale - 1, greaterThan(0.05));
      expect((later.scale - 1).abs() + later.dx.abs() + later.dy.abs(), lessThan(0.001));
    });

    test('zoom pulse beats twice a second', () {
      final onBeat = cameraPose('pulse', 0.9, 0, 5000).scale;
      final between = cameraPose('pulse', 0.9, 400, 5000).scale;
      final nextBeat = cameraPose('pulse', 0.9, 500, 5000).scale;
      expect(onBeat, closeTo(nextBeat, 1e-9));
      expect(onBeat, greaterThan(between));
    });

    test('glitch is the same on every run and only some moments jump', () {
      var jumps = 0;
      for (var t = 0; t < 6000; t += 80) {
        final a = cameraPose('glitch', 0.9, t, 6000);
        final b = cameraPose('glitch', 0.9, t, 6000);
        expect(a.dx, b.dx);
        if (!a.isRest) jumps++;
      }
      expect(jumps, greaterThan(5));
      expect(jumps, lessThan(60));
    });

    test('nothing happens before the start, after a zero length, or for an unknown name', () {
      expect(cameraPose('shake', 0.9, -5, 5000).isRest, isTrue);
      expect(cameraPose('shake', 0.9, 100, 0).isRest, isTrue);
      expect(cameraPose('wobble', 0.9, 100, 5000).isRest, isTrue);
    });
  });

  group('light effects', () {
    test('every light effect lights up at some moment, never above 1', () {
      for (final fx in lightFx) {
        var maxA = 0.0;
        for (var t = 0; t < 4000; t += 10) {
          final a = lightAlpha(fx, 0.95, t, 5000);
          expect(a, inInclusiveRange(0.0, 1.0), reason: fx);
          if (a > maxA) maxA = a;
        }
        expect(maxA, greaterThan(0.05), reason: fx);
      }
    });

    test('flash is one burst; strobe goes on and off; beat light follows the beat', () {
      expect(lightAlpha('flash', 0.9, 0, 5000), greaterThan(0.5));
      expect(lightAlpha('flash', 0.9, 2000, 5000), lessThan(0.01));
      expect(lightAlpha('strobe', 0.9, 10, 5000), greaterThan(0.3));
      expect(lightAlpha('strobe', 0.9, 90, 5000), 0);
      expect(lightAlpha('beatlight', 0.9, 0, 5000), closeTo(lightAlpha('beatlight', 0.9, 500, 5000), 1e-9));
    });

    test('stronger = brighter; light leak is warm, the rest white', () {
      expect(lightAlpha('flash', 0.9, 100, 5000), greaterThan(lightAlpha('flash', 0.3, 100, 5000)));
      expect(lightColor('leak'), 0xFFFF9800);
      expect(lightColor('flash'), 0xFFFFFFFF);
    });
  });

  group('into the export', () {
    const moving = {
      'concat.shake', 'concat.beat-shake', 'concat.prism-shake', 'concat.impact', 'concat.zoom-pulse', 'concat.zoom-blur', 'concat.glitch',
      'concat.flash', 'concat.flicker', 'concat.strobe', 'concat.beat-pulse', 'concat.rgb-flash', 'concat.bloom-pulse', 'concat.light-leak',
    };

    test('fourteen catalogue effects are now drawn, and their parameters are valid', () {
      for (final id in moving) {
        for (final pct in [-100.0, 40.0, 100.0]) {
          final plan = concatExportPlan(id, 'effect', pct);
          expect(plan, isNotNull, reason: id);
          expect(plan!.tool, TransformTool.motionGraphics, reason: id);
          expect(motionFromParams(plan.params), isNotNull, reason: '$id @ $pct');
        }
      }
    });

    test('they are placed on the timeline and reach the render job with their formula name', () {
      for (final id in moving) {
        final plan = concatExportPlan(id, 'effect', 70)!;
        final op = TransformOp(id: 'x', tool: plan.tool, startMs: 1000, endMs: 4000, params: plan.params, status: OpStatus.approved);
        final r = compileOps(const [VideoPiece(0, 10000)], [op]);
        expect(r.overlays.length, 1, reason: id);
        final j = r.overlays.single.toJson();
        expect(j['k'], anyOf('camera', 'light'), reason: id);
        expect(j['fx'], plan.params['fx'], reason: id);
        expect(j['s'], 1000, reason: id);
      }
    });

    test('an unknown effect name is refused instead of drawing nothing', () {
      expect(motionFromParams({'kind': 'camera', 'fx': 'wobble', 'x': 0.5, 'y': 0.5, 'size': 0.4, 'color': 0xFFFFFFFF}), isNull);
      expect(motionFromParams({'kind': 'light', 'x': 0.5, 'y': 0.5, 'size': 0.4, 'color': 0xFFFFFFFF}), isNull);
    });

    test('catalogue effects with no export tool are still marked preview only', () {
      expect(concatExportable('concat.film-grain', 'effect'), isFalse);
      expect(concatExportable('concat.fisheye', 'effect'), isFalse);
    });
  });
}
