import 'package:aistudio/core/concat_export_map.dart';
import 'package:aistudio/core/te_compile.dart';
import 'package:aistudio/core/te_preview.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/core/transformative_plan.dart';
import 'package:aistudio/ui/te_concat_effects.dart';
import 'package:flutter_test/flutter_test.dart';

TransformOp _op(String id, TransformTool t, Map<String, Object?> p, {int s = 1000, int e = 4000}) =>
    TransformOp(id: id, tool: t, startMs: s, endMs: e, params: p, status: OpStatus.approved);

void main() {
  group('colour cast in the look', () {
    test('json keeps 2 / 3 / 6 numbers and reads them back', () {
      expect(const LookAdjust(0.1, 0.2).toJson(), [0.1, 0.2]);
      expect(const LookAdjust(0.1, 0.2, -1).toJson(), [0.1, 0.2, -1]);
      const c = LookAdjust(0.1, 0.2, 0.3, 0.12, 0, -0.12);
      expect(c.toJson(), [0.1, 0.2, 0.3, 0.12, 0, -0.12]);
      expect(LookAdjust.fromJson(c.toJson()), c);
      expect(LookAdjust.fromJson([0, 0, 0, 0, 0, 0]), isNull);
      expect(LookAdjust.fromJson([0, 0, 0, 9, 0, -9]), const LookAdjust(0, 0, 0, 0.5, 0, -0.5));
      expect(LookAdjust.fromJson([0, 0, 0, 0]), isNull); // 4 numbers is not a valid look
    });

    test('params with a cast reach the export piece; out of range is rejected', () {
      expect(lookFromParams({'brightness': 0.0, 'contrast': 0.0, 'red': 0.12, 'blue': -0.12}), const LookAdjust(0, 0, 0, 0.12, 0, -0.12));
      expect(lookFromParams({'brightness': 0.0, 'contrast': 0.0, 'red': 0.9}), isNull);
      expect(lookFromParams({'brightness': 0.1, 'contrast': 0.0, 'red': 'x'}), isNull);
    });

    test('a warm cast makes red stronger and blue weaker in the preview matrix', () {
      final m = lookMatrix(const LookAdjust(0, 0, 0, 0.2, 0, -0.2));
      expect(m[0], closeTo(1.2, 1e-9)); // red from red
      expect(m[12], closeTo(0.8, 1e-9)); // blue from blue
      expect(m[6], closeTo(1.0, 1e-9)); // green unchanged
      expect(lookMatrix(const LookAdjust(0.2, 0)).length, 20);
    });
  });

  group('concatExportPlan', () {
    final all = ConcatEffectsCatalogue.byTab('All');

    test('every Filter in the catalogue has an export look (none is silently dropped)', () {
      for (final f in ConcatEffectsCatalogue.filters) {
        final plan = concatExportPlan(f.id, f.kind, 60);
        expect(plan, isNotNull, reason: f.id);
        expect(plan!.tool, TransformTool.colorGrade, reason: f.id);
        expect(lookFromParams(plan.params), isNotNull, reason: '${f.id} must be a valid, non-neutral look');
      }
    });

    test('filter values stay inside the export limits at the extremes', () {
      for (final f in ConcatEffectsCatalogue.filters) {
        for (final pct in [-100.0, -50.0, 50.0, 100.0]) {
          final plan = concatExportPlan(f.id, f.kind, pct)!;
          expect(lookFromParams(plan.params), isNotNull, reason: '${f.id} @ $pct');
        }
      }
    });

    test('strength 0 is neutral and is not exported', () {
      final plan = concatExportPlan('concat.vivid', 'filter', 0)!;
      expect(lookFromParams(plan.params), isNull);
    });

    test('stronger slider = stronger look; negative = the opposite', () {
      final a = lookFromParams(concatExportPlan('concat.warm', 'filter', 40)!.params)!;
      final b = lookFromParams(concatExportPlan('concat.warm', 'filter', 100)!.params)!;
      final n = lookFromParams(concatExportPlan('concat.warm', 'filter', -100)!.params)!;
      expect(b.red, greaterThan(a.red));
      expect(b.blue, lessThan(a.blue));
      expect(n.red, lessThan(0));
      expect(n.blue, greaterThan(0));
    });

    test('mono family is black and white', () {
      expect(lookFromParams(concatExportPlan('concat.mono', 'filter', 100)!.params)!.saturation, -1);
    });

    test('the effects the export can draw map to a real tool whose values compile', () {
      final tools = {
        'concat.mirror': TransformTool.mirrorFlip,
        'concat.gaussian-blur': TransformTool.blur,
        'concat.contrast': TransformTool.colorGrade,
        'concat.exposure': TransformTool.colorGrade,
        'concat.saturation': TransformTool.colorGrade,
        'concat.white-balance': TransformTool.colorGrade,
        'concat.vignette': TransformTool.motionGraphics,
      };
      tools.forEach((id, tool) {
        for (final pct in [-100.0, 30.0, 100.0]) {
          final plan = concatExportPlan(id, 'effect', pct);
          expect(plan, isNotNull, reason: id);
          expect(plan!.tool, tool, reason: id);
          switch (tool) {
            case TransformTool.colorGrade:
              expect(lookFromParams(plan.params), isNotNull, reason: '$id @ $pct');
            case TransformTool.blur:
              expect(blurFromParams(plan.params), isNotNull, reason: '$id @ $pct');
            case TransformTool.mirrorFlip:
              expect(flipFromParams(plan.params), isNotNull, reason: '$id @ $pct');
            default:
              expect(motionFromParams(plan.params), isNotNull, reason: '$id @ $pct');
          }
        }
      });
    });

    test('mirror at a negative strength also flips top-bottom', () {
      expect(concatExportPlan('concat.mirror', 'effect', 50)!.params['vertical'], false);
      expect(concatExportPlan('concat.mirror', 'effect', -50)!.params['vertical'], true);
    });

    test('shake, glitch, transitions and audio effects have no export tool yet', () {
      for (final id in ['concat.fisheye', 'concat.chroma-key', 'concat.pixelate', 'concat.kaleidoscope', 'concat.chromatic-aberration', 'concat.posterize', 'concat.sharpen']) {
        expect(concatExportPlan(id, 'effect', 50), isNull, reason: id);
      }
      for (final t in ConcatEffectsCatalogue.transitions.where((t) => !const {
            'concat.fade-black',
            'concat.fade-white',
            'concat.flash-transition',
            'concat.film-burn',
            'concat.light-leak-flash',
            'concat.light-leak-transition',
          }.contains(t.id))) {
        expect(concatExportPlan(t.id, t.kind, 50), isNull, reason: t.id);
      }
      // Audio FX are mapped now (see audio_fx_test.dart); only Normalize Loudness is not.
      for (final a in ConcatEffectsCatalogue.audio) {
        expect(concatExportPlan(a.id, a.kind, 50) == null, a.id == 'concat.loudness', reason: a.id);
      }
    });

    test('the catalogue has both kinds, so the eye marker is meaningful', () {
      expect(all.where((i) => concatExportable(i.id, i.kind)).length, greaterThan(50));
      expect(all.where((i) => !concatExportable(i.id, i.kind)).length, greaterThan(25));
    });
  });

  group('preview-only placeholders', () {
    test('the export skips them and says so; nothing is drawn', () {
      final op = _op('p', TransformTool.motionGraphics, concatPreviewOnlyParams('concat.film-grain', 'effect', 50));
      expect(isPreviewOnlyOp(op), isTrue);
      final r = compileOps(const [VideoPiece(0, 10000)], [op]);
      expect(r.overlays, isEmpty);
      expect(r.notes.join(' '), contains('concat.film-grain'));
    });

    test('the normal motion preview does not draw them either', () {
      final op = _op('p', TransformTool.motionGraphics, concatPreviewOnlyParams('concat.film-grain', 'effect', 50));
      expect(previewMotions([op], 2000), isEmpty);
    });

    test('a mapped filter really lands on the video piece in the export', () {
      final plan = concatExportPlan('concat.warm', 'filter', 100)!;
      final r = compileOps(const [VideoPiece(0, 10000)], [_op('w', plan.tool, plan.params)]);
      expect(r.pieces.any((p) => p.look != null && p.look!.red > 0 && p.look!.blue < 0), isTrue);
      expect(r.pieces.firstWhere((p) => p.look != null).toJson()['l'], hasLength(6));
    });

    test('a mapped blur / mirror lands on the piece too', () {
      final b = concatExportPlan('concat.gaussian-blur', 'effect', 60)!;
      final m = concatExportPlan('concat.mirror', 'effect', 60)!;
      final r = compileOps(const [VideoPiece(0, 10000)], [_op('b', b.tool, b.params, s: 0, e: 3000), _op('m', m.tool, m.params, s: 5000, e: 8000)]);
      expect(r.pieces.any((p) => p.blur != null), isTrue);
      expect(r.pieces.any((p) => p.flipH), isTrue);
    });

    test('a mapped vignette becomes a motion overlay in the export', () {
      final v = concatExportPlan('concat.vignette', 'effect', 80)!;
      final r = compileOps(const [VideoPiece(0, 10000)], [_op('v', v.tool, v.params)]);
      expect(r.overlays.length, 1);
    });
  });

  group('transitions', () {
    test('six transitions are a dip to a colour; the rest need two pictures and stay preview only', () {
      final ids = [for (final t in ConcatEffectsCatalogue.transitions) if (concatExportable(t.id, t.kind)) t.id];
      expect(ids.toSet(), {
        'concat.fade-black',
        'concat.fade-white',
        'concat.flash-transition',
        'concat.film-burn',
        'concat.light-leak-flash',
        'concat.light-leak-transition',
      });
      expect(concatExportable('concat.dissolve', 'transition'), isFalse);
      expect(concatExportable('concat.push', 'transition'), isFalse);
    });

    test('fade to black dips to black, fade to white to white', () {
      final b = concatExportPlan('concat.fade-black', 'transition', 50)!;
      final w = concatExportPlan('concat.fade-white', 'transition', 50)!;
      expect(b.params['color'], 0xFF000000);
      expect(w.params['color'], 0xFFFFFFFF);
      expect(b.params['dir'], 'dip');
      expect(b.tool, TransformTool.motionGraphics);
    });

    test('the strength slider sets the length, inside 0.4 to 2 seconds', () {
      expect(concatExportPlan('concat.fade-black', 'transition', 0)!.spanMs, minTransitionMs);
      expect(concatExportPlan('concat.fade-black', 'transition', 100)!.spanMs, maxTransitionMs);
      expect(concatExportPlan('concat.fade-black', 'transition', -100)!.spanMs, maxTransitionMs);
      final a = concatExportPlan('concat.fade-black', 'transition', 30)!.spanMs!;
      final b = concatExportPlan('concat.fade-black', 'transition', 70)!.spanMs!;
      expect(b, greaterThan(a));
    });

    test('light leak and film burn only get the colour, and say so', () {
      expect(concatExportPlan('concat.film-burn', 'transition', 50)!.partial, isTrue);
      expect(concatExportPlan('concat.fade-black', 'transition', 50)!.partial, isFalse);
    });

    test('every transition plan compiles into a fade overlay at the cut', () {
      for (final id in ['concat.fade-black', 'concat.fade-white', 'concat.flash-transition', 'concat.film-burn', 'concat.light-leak-flash', 'concat.light-leak-transition']) {
        final plan = concatExportPlan(id, 'transition', 60)!;
        final r = compileOps(const [VideoPiece(0, 10000)], [_op('t', plan.tool, plan.params, s: 4000, e: 4000 + plan.spanMs!)]);
        expect(r.overlays.length, 1, reason: id);
        expect(r.overlays.single.toJson()['dir'], 'dip', reason: id);
      }
    });
  });
}
