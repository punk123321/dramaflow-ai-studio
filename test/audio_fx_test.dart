import 'package:aistudio/core/audio_fx.dart';
import 'package:aistudio/core/concat_export_map.dart';
import 'package:aistudio/core/te_compile.dart';
import 'package:aistudio/core/te_preview.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/core/transformative_plan.dart';
import 'package:aistudio/ui/te_concat_effects.dart';
import 'package:flutter_test/flutter_test.dart';

TransformOp _op(String id, Map<String, Object?> p, {int s = 2000, int e = 6000}) =>
    TransformOp(id: id, tool: TransformTool.motionGraphics, startMs: s, endMs: e, params: p, status: OpStatus.approved);

void main() {
  group('audio effect model', () {
    test('json round trip, and bad input is rejected without throwing', () {
      const a = AudioFx('echo', 0.5);
      expect(a.toJson(), ['echo', 0.5]);
      expect(AudioFx.fromJson(a.toJson()), a);
      expect(AudioFx.fromJson(['nope', 0.5]), isNull);
      expect(AudioFx.fromJson(['echo']), isNull);
      expect(AudioFx.fromJson(['echo', 'x']), isNull);
      expect(AudioFx.fromJson(['echo', double.nan]), isNull);
      expect(AudioFx.fromJson('echo'), isNull);
      expect(AudioFx.fromJson(['echo', 9]), const AudioFx('echo', 1.0));
    });

    test('the piece keeps it through json, copies and equality', () {
      const p = VideoPiece(0, 1000, ZoomMode.none, null, false, null, 1.0, null, false, false, AudioFx('bass', 0.4));
      expect(VideoPiece.fromJson(p.toJson()), p);
      expect(p.withRange(0, 500).audioFx, const AudioFx('bass', 0.4));
      expect(p.withLook(const LookAdjust(0.1, 0)).audioFx, const AudioFx('bass', 0.4));
      expect(p.withAudioFx(null).audioFx, isNull);
      expect(const VideoPiece(0, 1000), isNot(p));
      expect(const VideoPiece(0, 1000).toJson().containsKey('af'), isFalse);
    });
  });

  group('catalogue mapping', () {
    test('every audio item but Normalize Loudness has an export plan', () {
      for (final a in ConcatEffectsCatalogue.audio) {
        final plan = concatExportPlan(a.id, a.kind, 50);
        if (a.id == 'concat.loudness') {
          expect(plan, isNull);
        } else {
          expect(plan, isNotNull, reason: a.id);
          expect(plan!.params['audioFx'], a.id.substring(7));
          expect(plan.params['amount'], 0.5);
          expect(audioFxIdFor(a.id), isNotNull);
        }
      }
      expect(audioFxIds.length, 24);
    });

    test('the strength slider gives a signed amount, and some presets are marked partial', () {
      expect(concatExportPlan('concat.bass', 'audio', -100)!.params['amount'], -1.0);
      expect(concatExportPlan('concat.vinyl', 'audio', 50)!.partial, isTrue);
      expect(concatExportPlan('concat.echo', 'audio', 50)!.partial, isFalse);
    });

    test('an audio operation is not a preview-only placeholder', () {
      final op = _op('a', concatExportPlan('concat.echo', 'audio', 60)!.params);
      expect(isAudioFxOp(op), isTrue);
      expect(isPreviewOnlyOp(op), isFalse);
    });
  });

  group('export', () {
    test('the covered part of the video gets the effect; the rest is untouched', () {
      final op = _op('a', concatExportPlan('concat.echo', 'audio', 60)!.params);
      final r = compileOps(const [VideoPiece(0, 10000)], [op]);
      expect(r.pieces.length, 3);
      expect(r.pieces[0].audioFx, isNull);
      expect(r.pieces[1].audioFx, const AudioFx('echo', 0.6));
      expect(r.pieces[1].startMs, 2000);
      expect(r.pieces[1].endMs, 6000);
      expect(r.pieces[2].audioFx, isNull);
      expect(r.overlays, isEmpty); // nothing is drawn on the picture
      expect(r.applied, contains(op));
    });

    test('speed on the same range keeps the effect', () {
      final fx = _op('a', concatExportPlan('concat.deep', 'audio', 50)!.params);
      final sp = TransformOp(id: 's', tool: TransformTool.speedChange, startMs: 2000, endMs: 6000, params: const {'speed': 2.0}, status: OpStatus.approved);
      final r = compileOps(const [VideoPiece(0, 10000)], [fx, sp]);
      expect(r.pieces.where((p) => p.audioFx != null && p.speed == 2.0), isNotEmpty);
    });

    test('a broken amount is skipped with a note', () {
      final op = _op('a', {...concatExportPlan('concat.echo', 'audio', 60)!.params, 'amount': 'x'});
      final r = compileOps(const [VideoPiece(0, 10000)], [op]);
      expect(r.pieces.every((p) => p.audioFx == null), isTrue);
      expect(r.notes, isNotEmpty);
    });

    test('the render job carries it for the native side', () {
      final op = _op('a', concatExportPlan('concat.bass', 'audio', 80)!.params);
      final r = compileOps(const [VideoPiece(0, 10000)], [op]);
      final json = r.pieces.firstWhere((p) => p.audioFx != null).toJson();
      expect(json['af'], ['bass', 0.8]);
    });

    test('the picture preview draws nothing for it', () {
      final op = _op('a', concatExportPlan('concat.bass', 'audio', 80)!.params);
      expect(previewMotions([op], 3000), isEmpty);
    });
  });
}
