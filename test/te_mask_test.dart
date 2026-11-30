import 'package:aistudio/core/te_compile.dart';
import 'package:aistudio/core/te_mask.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/core/transformative_plan.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _spot([Map<String, Object?> extra = const {}]) =>
    {'kind': 'spot', 'x': 0.5, 'y': 0.5, 'size': 0.6, 'ar': 0.6, 'color': 0xFF000000, ...extra};

void main() {
  test('every mask name but None writes parameters; None and unknown write nothing', () {
    for (final n in maskNames.where((n) => n != 'None')) {
      final p = maskParams(n);
      expect(p, isNotNull, reason: n);
      expect(p!['mask'], n);
      expect(p['dim'], maskDim);
    }
    expect(maskParams('None'), isNull);
    expect(maskParams('Triangle'), isNull);
  });

  test('a mask turns a spot fully dark outside; a plain spot keeps the old, lighter dimming', () {
    final plain = motionFromParams(_spot())!;
    expect(plain.dim, spotDimDefault);
    expect(plain.withTime(0, 3000).toJson().containsKey('dm'), isFalse);
    expect(plain.withTime(0, 3000).toJson().containsKey('sh'), isFalse);

    final mask = motionFromParams(_spot(maskParams('Heart')!))!;
    expect(mask.dim, 1.0);
    expect(mask.shape, 'heart');
    final j = mask.withTime(0, 3000).toJson();
    expect(j['dm'], 1.0);
    expect(j['sh'], 'heart');
  });

  test('circle keeps the oval, box the rounded box, and neither carries a special shape', () {
    final c = motionFromParams(_spot(maskParams('Circle')!))!;
    final b = motionFromParams(_spot(maskParams('Box')!))!;
    expect(c.round, isTrue);
    expect(b.round, isFalse);
    expect(c.shape, '');
    expect(b.shape, '');
    expect(c.dim, 1.0);
  });

  test('band, line, heart and star are accepted; an unknown shape is ignored', () {
    for (final s in ['band', 'line', 'heart', 'star']) {
      expect(motionFromParams(_spot({'shape': s}))!.shape, s);
    }
    expect(motionFromParams(_spot({'shape': 'triangle'}))!.shape, '');
  });

  test('only a spot can be a mask: other effects ignore shape and dim', () {
    final m = motionFromParams({'kind': 'box', 'x': 0.5, 'y': 0.5, 'size': 0.3, 'color': 0xFFFF0000, 'shape': 'heart', 'dim': 1.0})!;
    expect(m.shape, '');
    expect(m.withTime(0, 3000).toJson().containsKey('sh'), isFalse);
  });

  test('dim is kept inside 0.1 to 1', () {
    expect(motionFromParams(_spot({'dim': 5}))!.dim, 1.0);
    expect(motionFromParams(_spot({'dim': -3}))!.dim, 0.1);
    expect(motionFromParams(_spot({'dim': 'x'}))!.dim, spotDimDefault);
  });

  test('a mask on the timeline compiles into the export as an overlay with its shape', () {
    final op = TransformOp(
      id: 'm',
      tool: TransformTool.motionGraphics,
      startMs: 1000,
      endMs: 4000,
      params: _spot(maskParams('Star')!),
      status: OpStatus.approved,
    );
    final r = compileOps(const [VideoPiece(0, 10000)], [op]);
    expect(r.overlays.length, 1);
    expect(r.overlays.single.toJson()['sh'], 'star');
    expect(r.overlays.single.toJson()['dm'], 1.0);
  });

  test('outlines: star has 10 points, heart 72; both stay inside -1..1 and are not empty', () {
    final star = maskOutline('star');
    final heart = maskOutline('heart');
    expect(star.length, 10);
    expect(heart.length, 72);
    for (final p in [...star, ...heart]) {
      expect(p.$1.abs(), lessThanOrEqualTo(1.0));
      expect(p.$2.abs(), lessThanOrEqualTo(1.0));
    }
    expect(maskOutline('circle'), isEmpty);
  });

  test('the star points up (first point is at the top) and the heart is wider at the top than at its tip', () {
    final star = maskOutline('star');
    expect(star.first.$2, closeTo(-1.0, 1e-9));
    final heart = maskOutline('heart');
    final topY = heart.map((p) => p.$2).reduce((a, b) => a < b ? a : b);
    final bottomY = heart.map((p) => p.$2).reduce((a, b) => a > b ? a : b);
    final tip = heart.firstWhere((p) => p.$2 == bottomY);
    expect(tip.$1.abs(), lessThan(0.1)); // the tip is in the middle
    expect(topY, lessThan(0));
    final wide = heart.where((p) => p.$2 < 0).map((p) => p.$1.abs()).reduce((a, b) => a > b ? a : b);
    expect(wide, greaterThan(0.8));
  });

  test('windows: band spans the width, line everything below the centre, others are centred', () {
    final b = maskWindow('band', 100, 50, 40, 20, 200, 100);
    expect((b.l, b.r, b.t, b.b), (0.0, 200.0, 40.0, 60.0));
    final l = maskWindow('line', 100, 50, 40, 20, 200, 100);
    expect((l.l, l.r, l.t, l.b), (0.0, 200.0, 50.0, 100.0));
    final c = maskWindow('', 100, 50, 40, 20, 200, 100);
    expect((c.l, c.r, c.t, c.b), (80.0, 120.0, 40.0, 60.0));
  });
}
