import 'package:aistudio/core/concat_export_map.dart';
import 'package:aistudio/core/te_camera.dart';
import 'package:aistudio/core/te_compile.dart';
import 'package:aistudio/core/te_preview.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/core/transformative_plan.dart';
import 'package:flutter_test/flutter_test.dart';

TransformOp _op(ConcatExportPlan plan) =>
    TransformOp(id: 'x', tool: plan.tool, startMs: 1000, endMs: 4000, params: plan.params, status: OpStatus.approved);

void main() {
  const textures = {
    'concat.film-grain': 'grain',
    'concat.old-film': 'oldfilm',
    'concat.vhs-tracking': 'vhs',
    'concat.halftone': 'halftone',
    'concat.lens-flare': 'flare',
  };
  const veils = {'concat.glow': 'glow', 'concat.halation': 'halation', 'concat.corona': 'corona'};

  group('texture effects', () {
    test('five catalogue effects have a plan with a valid texture item', () {
      textures.forEach((id, fx) {
        for (final pct in [-100.0, 50.0, 100.0]) {
          final plan = concatExportPlan(id, 'effect', pct)!;
          expect(plan.params['kind'], 'texture', reason: id);
          expect(plan.params['fx'], fx, reason: id);
          expect(motionFromParams(plan.params), isNotNull, reason: '$id @ $pct');
        }
      });
      expect(concatExportPlan('concat.film-grain', 'effect', 50)!.partial, isFalse);
      expect(concatExportPlan('concat.halftone', 'effect', 50)!.partial, isTrue);
    });

    test('they reach the render job as a texture with their name, over the covered time', () {
      textures.forEach((id, fx) {
        final r = compileOps(const [VideoPiece(0, 10000)], [_op(concatExportPlan(id, 'effect', 60)!)]);
        expect(r.overlays.length, 1, reason: id);
        final j = r.overlays.single.toJson();
        expect(j['k'], 'texture', reason: id);
        expect(j['fx'], fx, reason: id);
        expect(j['s'], 1000, reason: id);
        expect(j['e'], 4000, reason: id);
      });
    });

    test('an unknown texture name is refused', () {
      expect(motionFromParams({'kind': 'texture', 'fx': 'sparkle', 'x': 0.5, 'y': 0.5, 'size': 0.4, 'color': 0xFFFFFFFF}), isNull);
      expect(motionFromParams({'kind': 'texture', 'x': 0.5, 'y': 0.5, 'size': 0.4, 'color': 0xFFFFFFFF}), isNull);
    });

    test('the preview does not break on them', () {
      final plan = concatExportPlan('concat.film-grain', 'effect', 60)!;
      expect(previewMotions([_op(plan)], 2000).length, 1);
    });
  });

  group('glow / halation / corona', () {
    test('they are light effects with a steady strength and their own colour', () {
      veils.forEach((id, fx) {
        final plan = concatExportPlan(id, 'effect', 80)!;
        expect(plan.params['kind'], 'light', reason: id);
        expect(plan.params['fx'], fx, reason: id);
        expect(plan.params['color'], lightColor(fx), reason: id);
        expect(plan.partial, isTrue, reason: id);
        expect(lightAlpha(fx, 0.8, 500, 5000), greaterThan(0.05), reason: id);
        expect(lightAlpha(fx, 0.8, 500, 5000), lessThan(0.3), reason: id);
      });
      expect(lightColor('halation'), isNot(lightColor('glow')));
      expect(lightAlpha('glow', 0.8, 0, 5000), lightAlpha('glow', 0.8, 3000, 5000));
    });
  });

  group('blur and colour look-alikes', () {
    test('Blur Frame and Motion Blur are a blur of the whole picture', () {
      for (final id in ['concat.blur-frame', 'concat.motion-blur']) {
        final plan = concatExportPlan(id, 'effect', 60)!;
        expect(plan.tool, TransformTool.blur, reason: id);
        expect(plan.partial, isTrue, reason: id);
        final r = compileOps(const [VideoPiece(0, 10000)], [_op(plan)]);
        expect(r.pieces.any((p) => p.blur != null), isTrue, reason: id);
      }
      expect(concatExportPlan('concat.blur-frame', 'effect', 100)!.params['strength'], 30.0);
    });

    test('Duotone, Color Wheels and Curves become a colour look on the piece', () {
      for (final id in ['concat.duotone', 'concat.color-wheels', 'concat.curves']) {
        final plan = concatExportPlan(id, 'effect', 70)!;
        expect(plan.tool, TransformTool.colorGrade, reason: id);
        expect(plan.partial, isTrue, reason: id);
        final r = compileOps(const [VideoPiece(0, 10000)], [_op(plan)]);
        expect(r.pieces.any((p) => p.look != null), isTrue, reason: id);
      }
      final duo = concatExportPlan('concat.duotone', 'effect', 100)!.params;
      expect(duo['saturation'], lessThan(-0.8));
    });

    test('the effects that need a shader are still marked preview only', () {
      for (final id in ['concat.fisheye', 'concat.pixelate', 'concat.kaleidoscope', 'concat.chroma-key', 'concat.chromatic-aberration', 'concat.posterize', 'concat.sharpen', 'concat.luma-key', 'concat.remove-black']) {
        expect(concatExportable(id, 'effect'), isFalse, reason: id);
      }
    });
  });
}
