import 'package:aistudio/core/editor_canvas.dart';
import 'package:aistudio/core/render_plan.dart';
import 'package:aistudio/core/timeline.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _job(RenderSettings s, {double aspect = 16 / 9, List<VideoPiece>? pieces}) => buildRenderJob(
      name: 'n',
      videoUri: 'u',
      timeline: Timeline(pieces: pieces ?? const [VideoPiece(0, 10000)]),
      sourceSubtitles: const [],
      settings: s,
      aspect: aspect,
    );

void main() {
  group('fittedRect', () {
    test('a wide picture in a tall frame has bars above and below, centred', () {
      final r = fittedRect(720, 1280, 16 / 9);
      expect(r.l, 0);
      expect(r.r, 720);
      expect(r.b - r.t, closeTo(405, 1e-9));
      expect(r.t, closeTo((1280 - 405) / 2, 1e-9));
    });

    test('a tall picture in a wide frame has bars at the sides', () {
      final r = fittedRect(1280, 720, 9 / 16);
      expect(r.t, 0);
      expect(r.b, 720);
      expect(r.r - r.l, closeTo(405, 1e-9));
      expect(r.l, closeTo((1280 - 405) / 2, 1e-9));
    });

    test('a picture of the same shape fills the frame; a bad aspect is treated as the frame shape', () {
      final r = fittedRect(720, 1280, 720 / 1280);
      expect((r.l, r.t, r.r, r.b), (0.0, 0.0, 720.0, 1280.0));
      final bad = fittedRect(720, 1280, 0);
      expect((bad.l, bad.t, bad.r, bad.b), (0.0, 0.0, 720.0, 1280.0));
    });
  });

  group('render job', () {
    test('black bars add nothing to the job (nothing changes for the normal case)', () {
      final j = _job(const RenderSettings(ratio: OutRatio.r9x16, fill: FillMode.bars));
      expect(j.containsKey('bg'), isFalse);
      expect(j.containsKey('bgRect'), isFalse);
    });

    test('a coloured background adds the colour and the rectangle the picture keeps', () {
      final j = _job(const RenderSettings(height: 720, ratio: OutRatio.r9x16, fill: FillMode.bars, bgColor: 0xFF1E3A8A));
      expect(j['bg'], 0xFF1E3A8A);
      final rect = (j['bgRect']! as List).cast<double>();
      expect(rect[0], 0);
      expect(rect[2], 720);
      expect(rect[3] - rect[1], closeTo(405, 1e-9));
    });

    test('the colour is only used with the bars fill and a chosen shape', () {
      expect(_job(const RenderSettings(ratio: OutRatio.r9x16, fill: FillMode.blur, bgColor: 0xFFFFFFFF)).containsKey('bg'), isFalse);
      expect(_job(const RenderSettings(ratio: OutRatio.r9x16, fill: FillMode.crop, bgColor: 0xFFFFFFFF)).containsKey('bg'), isFalse);
      expect(_job(const RenderSettings(ratio: OutRatio.original, bgColor: 0xFFFFFFFF)).containsKey('bg'), isFalse);
    });

    test('blur falling back to plain bars (freeze frame) never gets the colour the user did not ask for', () {
      final j = _job(const RenderSettings(ratio: OutRatio.r9x16, fill: FillMode.blur, bgColor: 0xFFFFFFFF),
          pieces: const [VideoPiece(0, 5000), VideoPiece.freezeAt(5000, 2000)]);
      expect(j['fit'], 'bars');
      expect(j.containsKey('bg'), isFalse);
    });
  });

  group('editor choice', () {
    test('colour is saved and read back; an unknown colour becomes black', () {
      const c = EditorCanvas(ratio: OutRatio.r9x16, bgColor: 0xFF581C87);
      expect(EditorCanvas.decode(c.encode()).bgColor, 0xFF581C87);
      expect(EditorCanvas.decode('{"ratio":"r9x16","bg":12345}').bgColor, 0xFF000000);
      expect(EditorCanvas.decode('{"ratio":"r9x16"}').bgColor, 0xFF000000);
    });

    test('the Export page starts with the chosen colour; copyWith keeps it', () {
      const c = EditorCanvas(ratio: OutRatio.r1x1, fill: FillMode.bars, bgColor: 0xFF14532D);
      expect(c.applyTo(const RenderSettings()).bgColor, 0xFF14532D);
      expect(const RenderSettings(bgColor: 0xFFFFFFFF).copyWith(fps: 60).bgColor, 0xFFFFFFFF);
      expect(c.copyWith(fill: FillMode.crop).bgColor, 0xFF14532D);
    });
  });
}
