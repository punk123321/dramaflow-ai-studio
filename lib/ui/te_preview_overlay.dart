import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Normalized transform state for an overlay item (Text, Blur box, Sticker, PiP)
/// on top of the video preview.
/// - [x], [y]: center position in normalized `0.0..1.0` coordinates.
/// - [scale]: scale factor (`0.2..4.0`).
/// - [rotationDeg]: rotation in degrees (`-180..180`).
class OverlayTransform {
  const OverlayTransform({
    required this.x,
    required this.y,
    this.scale = 1.0,
    this.rotationDeg = 0.0,
  });

  final double x;
  final double y;
  final double scale;
  final double rotationDeg;

  OverlayTransform copyWith({
    double? x,
    double? y,
    double? scale,
    double? rotationDeg,
  }) {
    return OverlayTransform(
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
      rotationDeg: rotationDeg ?? this.rotationDeg,
    );
  }
}

/// Concat-inspired direct multi-touch preview overlay:
/// - Drag box anywhere + two-finger pinch scale & rotate
/// - White bounding box + 4 corner scale dots + bottom-right lime rotate knob (↻)
/// - Magnetic center X/Y & cardinal angle snap guides + haptic feedback
/// - Double-tap to reset to center (`0.5, 0.5`, scale `1.0`, `0°`)
class TePreviewOverlay extends StatefulWidget {
  const TePreviewOverlay({
    super.key,
    required this.transform,
    required this.onChanged,
    this.boxWidthFraction = 0.36,
    this.boxHeightFraction = 0.22,
    this.label,
    this.accentColor = const Color(0xFFA3E635),
  });

  final OverlayTransform transform;

  /// Called continuously during gesture (`save: false`) and once on release (`save: true`).
  final void Function(OverlayTransform next, bool save) onChanged;

  final double boxWidthFraction;
  final double boxHeightFraction;
  final String? label;
  final Color accentColor;

  @override
  State<TePreviewOverlay> createState() => _TePreviewOverlayState();
}

class _TePreviewOverlayState extends State<TePreviewOverlay> {
  static const _centerSnapThreshold = 0.028;
  static const _angleSnapThresholdDeg = 4.0;

  late OverlayTransform _current;
  OverlayTransform _startTransform = const OverlayTransform(x: 0.5, y: 0.5);
  Offset _startFocal = Offset.zero;
  double _rotateStartDeg = 0.0;
  double _rotateStartAngleRad = 0.0;

  bool _dragging = false;
  bool _rotating = false;
  bool _snappedX = false;
  bool _snappedY = false;
  bool _snappedAngle = false;

  @override
  void initState() {
    super.initState();
    _current = widget.transform;
  }

  @override
  void didUpdateWidget(TePreviewOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && !_rotating) {
      _current = widget.transform;
    }
  }

  double _normalizeAngle(double deg) {
    var a = deg % 360;
    if (a > 180) a -= 360;
    if (a < -180) a += 360;
    return a;
  }

  double _snapAngle(double rawDeg) {
    var hit = false;
    var out = rawDeg;
    for (final target in const [0.0, 90.0, -90.0, 180.0, -180.0]) {
      if ((out - target).abs() <= _angleSnapThresholdDeg) {
        out = target == -180.0 ? 180.0 : target;
        hit = true;
        break;
      }
    }
    if (hit && !_snappedAngle) HapticFeedback.selectionClick();
    _snappedAngle = hit;
    return out;
  }

  void _resetTransform() {
    HapticFeedback.mediumImpact();
    const reset = OverlayTransform(x: 0.5, y: 0.5, scale: 1.0, rotationDeg: 0.0);
    setState(() {
      _current = reset;
      _snappedX = true;
      _snappedY = true;
      _snappedAngle = true;
    });
    widget.onChanged(reset, true);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final w = constraints.maxWidth;
      final h = constraints.maxHeight;
      if (w <= 0 || h <= 0) return const SizedBox.shrink();

      final bw = (w * widget.boxWidthFraction * _current.scale).clamp(44.0, w * 0.92);
      final bh = (h * widget.boxHeightFraction * _current.scale).clamp(36.0, h * 0.92);
      final cx = _current.x * w;
      final cy = _current.y * h;
      final rad = _current.rotationDeg * math.pi / 180.0;

      // Compute rotated bottom-right corner position for the lime rotate handle
      final localBr = Offset(bw / 2, bh / 2);
      final rotBr = Offset(
        cx + localBr.dx * math.cos(rad) - localBr.dy * math.sin(rad),
        cy + localBr.dx * math.sin(rad) + localBr.dy * math.cos(rad),
      );

      return RepaintBoundary(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onDoubleTap: _resetTransform,
                onScaleStart: (details) {
                  _dragging = true;
                  _startTransform = _current;
                  _startFocal = details.localFocalPoint;
                  HapticFeedback.lightImpact();
                },
                onScaleUpdate: (details) {
                  final dx = (details.localFocalPoint.dx - _startFocal.dx) / w;
                  final dy = (details.localFocalPoint.dy - _startFocal.dy) / h;

                  var nx = (_startTransform.x + dx).clamp(0.06, 0.94);
                  var ny = (_startTransform.y + dy).clamp(0.06, 0.94);
                  final nScale = (_startTransform.scale * details.scale).clamp(0.25, 4.0);
                  final rawRot = _normalizeAngle(_startTransform.rotationDeg + details.rotation * 180 / math.pi);

                  final hitX = (nx - 0.5).abs() <= _centerSnapThreshold;
                  if (hitX) nx = 0.5;
                  if (hitX && !_snappedX) HapticFeedback.selectionClick();

                  final hitY = (ny - 0.5).abs() <= _centerSnapThreshold;
                  if (hitY) ny = 0.5;
                  if (hitY && !_snappedY) HapticFeedback.selectionClick();

                  final nRot = _snapAngle(rawRot);
                  final next = OverlayTransform(
                    x: nx,
                    y: ny,
                    scale: nScale,
                    rotationDeg: nRot,
                  );

                  setState(() {
                    _current = next;
                    _snappedX = hitX;
                    _snappedY = hitY;
                  });
                  widget.onChanged(next, false);
                },
                onScaleEnd: (_) {
                  _dragging = false;
                  setState(() {
                    _snappedX = false;
                    _snappedY = false;
                    _snappedAngle = false;
                  });
                  HapticFeedback.lightImpact();
                  widget.onChanged(_current, true);
                },
                child: CustomPaint(
                  size: Size(w, h),
                  painter: _ConcatOverlayPainter(
                    transform: _current,
                    boxW: bw,
                    boxH: bh,
                    snappedX: _snappedX,
                    snappedY: _snappedY,
                    snappedAngle: _snappedAngle,
                    accentColor: widget.accentColor,
                    label: widget.label,
                  ),
                ),
              ),
            ),

            // Bottom-right lime rotate knob (↻) matching Concat preview UI
            Positioned(
              left: (rotBr.dx - 15).clamp(4.0, w - 34.0),
              top: (rotBr.dy - 15).clamp(4.0, h - 34.0),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (details) {
                  _rotating = true;
                  _rotateStartDeg = _current.rotationDeg;
                  final gPos = details.globalPosition;
                  final box = context.findRenderObject() as RenderBox?;
                  final local = box != null ? box.globalToLocal(gPos) : Offset(rotBr.dx, rotBr.dy);
                  _rotateStartAngleRad = math.atan2(local.dy - cy, local.dx - cx);
                  HapticFeedback.lightImpact();
                },
                onPanUpdate: (details) {
                  final box = context.findRenderObject() as RenderBox?;
                  final local = box != null
                      ? box.globalToLocal(details.globalPosition)
                      : Offset(rotBr.dx + details.delta.dx, rotBr.dy + details.delta.dy);
                  final curRad = math.atan2(local.dy - cy, local.dx - cx);
                  final deltaDeg = (curRad - _rotateStartAngleRad) * 180.0 / math.pi;
                  final snapped = _snapAngle(_normalizeAngle(_rotateStartDeg + deltaDeg));
                  final next = _current.copyWith(rotationDeg: snapped);
                  setState(() => _current = next);
                  widget.onChanged(next, false);
                },
                onPanEnd: (_) {
                  _rotating = false;
                  setState(() => _snappedAngle = false);
                  HapticFeedback.lightImpact();
                  widget.onChanged(_current, true);
                },
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: widget.accentColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.black87, width: 1.5),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6)],
                  ),
                  child: const Icon(Icons.rotate_right_rounded, size: 18, color: Colors.black),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}

class _ConcatOverlayPainter extends CustomPainter {
  _ConcatOverlayPainter({
    required this.transform,
    required this.boxW,
    required this.boxH,
    required this.snappedX,
    required this.snappedY,
    required this.snappedAngle,
    required this.accentColor,
    this.label,
  });

  final OverlayTransform transform;
  final double boxW;
  final double boxH;
  final bool snappedX;
  final bool snappedY;
  final bool snappedAngle;
  final Color accentColor;
  final String? label;

  @override
  void paint(Canvas canvas, Size size) {
    final guidePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.9)
      ..strokeWidth = 1.4;

    if (snappedX) {
      canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), guidePaint);
    }
    if (snappedY) {
      canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), guidePaint);
    }

    final cx = transform.x * size.width;
    final cy = transform.y * size.height;
    final halfW = boxW / 2;
    final halfH = boxH / 2;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(transform.rotationDeg * math.pi / 180.0);

    final rect = Rect.fromLTRB(-halfW, -halfH, halfW, halfH);
    final borderPaint = Paint()
      ..color = snappedAngle ? accentColor : Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawRect(rect, borderPaint);

    // 4 Corner scale dots (matching Concat preview box)
    for (final pt in [rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight]) {
      canvas.drawCircle(pt, 6.0, Paint()..color = Colors.black54);
      canvas.drawCircle(pt, 4.5, Paint()..color = Colors.white);
    }

    if (label != null && label!.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: accentColor,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(60.0, rect.width));
      tp.paint(canvas, Offset(rect.left + 4, rect.top - 18));
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ConcatOverlayPainter old) {
    return old.transform.x != transform.x ||
        old.transform.y != transform.y ||
        old.transform.scale != transform.scale ||
        old.transform.rotationDeg != transform.rotationDeg ||
        old.boxW != boxW ||
        old.boxH != boxH ||
        old.snappedX != snappedX ||
        old.snappedY != snappedY ||
        old.snappedAngle != snappedAngle;
  }
}
