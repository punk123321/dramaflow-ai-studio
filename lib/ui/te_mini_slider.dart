import 'package:flutter/material.dart';

import '../core/te_motion_sliders.dart';
import '../core/transformative_plan.dart';

const _lime = Color(0xFFA3E635);

/// A thin one-line slider: label, slider, value. [onChanged] gets every move with `save: false` and the release with
/// `save: true`, so the effect follows the finger and is stored once.
class TeMiniSlider extends StatefulWidget {
  const TeMiniSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.whole = false,
    this.percent = true,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool whole;

  /// Show the value as a percent of the range (true) or as the number itself.
  final bool percent;
  final void Function(double value, bool save) onChanged;

  @override
  State<TeMiniSlider> createState() => _TeMiniSliderState();
}

class _TeMiniSliderState extends State<TeMiniSlider> {
  late double _v = widget.value.clamp(widget.min, widget.max).toDouble();
  bool _dragging = false;

  @override
  void didUpdateWidget(TeMiniSlider old) {
    super.didUpdateWidget(old);
    if (!_dragging) _v = widget.value.clamp(widget.min, widget.max).toDouble();
  }

  String get _text {
    if (widget.whole) return _v.round().toString();
    if (widget.percent) return '${(((_v - widget.min) / (widget.max - widget.min)) * 100).round()}%';
    return _v.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Row(children: [
        SizedBox(width: 78, child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11.5))),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: _lime,
              inactiveTrackColor: Colors.white12,
              thumbColor: Colors.white,
              overlayColor: _lime.withValues(alpha: 0.18),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: _v,
              min: widget.min,
              max: widget.max,
              onChangeStart: (_) => _dragging = true,
              onChanged: (x) {
                setState(() => _v = x);
                widget.onChanged(x, false);
              },
              onChangeEnd: (x) {
                _dragging = false;
                widget.onChanged(x, true);
              },
            ),
          ),
        ),
        SizedBox(width: 40, child: Text(_text, textAlign: TextAlign.end, style: const TextStyle(color: _lime, fontSize: 11.5, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// The small sliders of a selected motion-graphics effect (position, size, turn, blur). Nothing is drawn on the picture:
/// the effect is moved with these sliders and its time with the block in the timeline.
class TeMotionSliders extends StatelessWidget {
  const TeMotionSliders({super.key, required this.op, required this.onChange});

  final TransformOp op;
  final void Function(TransformOp op, bool save) onChange;

  @override
  Widget build(BuildContext context) {
    final specs = motionSlidersFor(op.params);
    if (specs.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final s in specs)
        TeMiniSlider(
          key: ValueKey('${op.id}/${s.key}'),
          label: s.label,
          value: s.read(op.params),
          min: s.min,
          max: s.max,
          whole: s.whole,
          percent: !s.whole,
          onChanged: (v, save) => onChange(op.copyWith(params: s.write(op.params, v)), save),
        ),
    ]);
  }
}
