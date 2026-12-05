import 'package:aistudio/core/editor_canvas.dart';
import 'package:aistudio/core/render_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EditorCanvas', () {
    test('saves and reads back the choice', () {
      const c = EditorCanvas(ratio: OutRatio.r3x4, fill: FillMode.blur);
      final back = EditorCanvas.decode(c.encode());
      expect(back.ratio, OutRatio.r3x4);
      expect(back.fill, FillMode.blur);
    });

    test('missing, empty or damaged data means the defaults and never throws', () {
      for (final raw in [null, '', '   ', 'not json', '[1,2]', '{"ratio":"nope","fill":5}']) {
        final c = EditorCanvas.decode(raw);
        expect(c.ratio, OutRatio.original, reason: '$raw');
        expect(c.fill, FillMode.bars, reason: '$raw');
      }
    });

    test('one good field survives when the other is unknown', () {
      final c = EditorCanvas.decode('{"ratio":"r9x16","fill":"zzz"}');
      expect(c.ratio, OutRatio.r9x16);
      expect(c.fill, FillMode.bars);
    });

    test('export settings start from the choice and keep size, fps and quality', () {
      const base = RenderSettings(height: 1080, fps: 60, videoKbps: 4000);
      final s = const EditorCanvas(ratio: OutRatio.r9x16, fill: FillMode.crop).applyTo(base);
      expect(s.ratio, OutRatio.r9x16);
      expect(s.fill, FillMode.crop);
      expect(s.height, 1080);
      expect(s.fps, 60);
      expect(s.videoKbps, 4000);
    });

    test('every Aspect chip is a different render shape and every Background chip a different fill', () {
      expect({for (final a in canvasAspects) a.$2}.length, canvasAspects.length);
      expect({for (final f in canvasFills) f.$2}.length, canvasFills.length);
      expect({for (final a in canvasAspects) a.$2}, OutRatio.values.toSet());
      expect({for (final f in canvasFills) f.$2}, FillMode.values.toSet());
    });

    test('3:4 gives a real, even output size', () {
      final s = outputSize(const RenderSettings(height: 1080, ratio: OutRatio.r3x4), 16 / 9);
      expect(s, (w: 1080, h: 1440));
    });
  });
}
