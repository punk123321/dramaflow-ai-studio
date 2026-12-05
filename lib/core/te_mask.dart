/// Mask tab: the picture is shown only inside a shape and the rest goes black.
///
/// A mask is a "spot" effect (te_compile.dart) made fully dark outside the window, with one of seven window shapes. This
/// file holds the names, the parameters each one writes, and the outline of the heart and the star. The renderer
/// (RenderEngine.kt `spotBitmap`) samples the same outlines, so the preview and the export show the same shape. Plain Dart.
library;

import 'dart:math' as math;

/// Names as the Mask tab shows them ("None" removes the mask).
const maskNames = ['None', 'Line', 'Band', 'Circle', 'Box', 'Heart', 'Star'];

/// How dark the outside of a mask is (1 = fully black). A plain spot is lighter (0.59).
const maskDim = 1.0;

/// The window shapes a spot can have besides the oval and the rounded box.
const spotShapes = {'band', 'line', 'heart', 'star'};

/// The parameters to merge into a spot effect for mask [name]; null for "None" or an unknown name.
Map<String, Object?>? maskParams(String name) {
  final base = <String, Object?>{'mask': name, 'dim': maskDim};
  switch (name) {
    case 'Circle':
      return {...base, 'round': true, 'shape': ''};
    case 'Box':
      return {...base, 'round': false, 'shape': ''};
    case 'Band':
      return {...base, 'shape': 'band'};
    case 'Line':
      return {...base, 'shape': 'line'};
    case 'Heart':
      return {...base, 'shape': 'heart'};
    case 'Star':
      return {...base, 'shape': 'star'};
  }
  return null;
}

/// Outline of [shape] ('heart' or 'star') as points in -1..1 (x right, y DOWN), to be scaled by half the window size.
/// Empty for any other shape.
List<(double, double)> maskOutline(String shape) {
  switch (shape) {
    case 'star':
      return [
        for (var i = 0; i < 10; i++)
          (
            (i.isEven ? 1.0 : 0.4) * math.cos(-math.pi / 2 + i * math.pi / 5),
            (i.isEven ? 1.0 : 0.4) * math.sin(-math.pi / 2 + i * math.pi / 5),
          ),
      ];
    case 'heart':
      const n = 72;
      final pts = <(double, double)>[];
      for (var i = 0; i < n; i++) {
        final t = 2 * math.pi * i / n;
        final x = 16 * math.pow(math.sin(t), 3).toDouble();
        final y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t);
        pts.add((x / 17.0, -y / 17.0)); // flip y: the curve is drawn y-up
      }
      return pts;
  }
  return const [];
}

/// The visible window of a mask in pixels: left, top, right, bottom. [hw] and [hh] are the window width and height
/// ([cx], [cy] its centre) for the shapes that use them; a band spans the whole width, a line everything below [cy].
({double l, double t, double r, double b}) maskWindow(String shape, double cx, double cy, double hw, double hh, double w, double h) {
  switch (shape) {
    case 'band':
      return (l: 0, t: cy - hh / 2, r: w, b: cy + hh / 2);
    case 'line':
      return (l: 0, t: cy, r: w, b: h);
  }
  return (l: cx - hw / 2, t: cy - hh / 2, r: cx + hw / 2, b: cy + hh / 2);
}
