/// The picture shape and the way the empty space is filled, as chosen in the editor's Aspect and Background tabs.
/// It is saved with the project and the Export page starts from it, so what was picked in the editor is what
/// the render uses (the Export page can still change it). Plain Dart, tested without a phone.
library;

import 'dart:convert';

import 'render_plan.dart';

/// Project document that holds the choice.
const editorCanvasKind = 'editor_canvas';

/// The Aspect tab's chips, in order: the label shown and the render shape behind it.
const canvasAspects = <(String, OutRatio)>[
  ('မူရင်း', OutRatio.original),
  ('9:16', OutRatio.r9x16),
  ('16:9', OutRatio.r16x9),
  ('1:1', OutRatio.r1x1),
  ('4:5', OutRatio.r4x5),
  ('3:4', OutRatio.r3x4),
];

/// The Background tab's choices: what fills the space the picture does not cover.
/// These are exactly the three fills the renderer can do (a plain colour is not one of them).
const canvasFills = <(String, FillMode)>[
  ('အနက်ရောင်', FillMode.bars),
  ('ဖြတ်ပြီး ပြည့်', FillMode.crop),
  ('Blur နောက်ခံ', FillMode.blur),
];

class EditorCanvas {
  const EditorCanvas({this.ratio = OutRatio.original, this.fill = FillMode.bars});

  final OutRatio ratio;
  final FillMode fill;

  EditorCanvas copyWith({OutRatio? ratio, FillMode? fill}) => EditorCanvas(ratio: ratio ?? this.ratio, fill: fill ?? this.fill);

  String encode() => jsonEncode({'ratio': ratio.name, 'fill': fill.name});

  /// Never throws: a missing or damaged document means "no choice made", i.e. the defaults.
  static EditorCanvas decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const EditorCanvas();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const EditorCanvas();
      final r = OutRatio.values.where((e) => e.name == m['ratio']);
      final f = FillMode.values.where((e) => e.name == m['fill']);
      return EditorCanvas(ratio: r.isEmpty ? OutRatio.original : r.first, fill: f.isEmpty ? FillMode.bars : f.first);
    } catch (_) {
      return const EditorCanvas();
    }
  }

  /// Export settings that start from this choice; size, frame rate and quality are kept.
  RenderSettings applyTo(RenderSettings s) => s.copyWith(ratio: ratio, fill: fill);
}
