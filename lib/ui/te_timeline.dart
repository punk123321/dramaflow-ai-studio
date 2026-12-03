import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/srt.dart';
import '../core/te_frames.dart';
import '../core/te_preview.dart';
import '../core/theme.dart';
import '../core/timeline.dart';
import '../core/timeline_window.dart';
import '../core/transformative_plan.dart';

/// Multi-track timeline on the ORIGINAL video's time with Concat-inspired
/// smoothness:
/// - Inertial fling horizontal scrolling
/// - Two-finger pinch-to-zoom anchored at focal point
/// - Magnetic snapping (playhead, clip/piece edges, subtitle edges, effect edges)
/// - Visual snap guide line + Haptic feedback on snap/select/trim
class TeTimeline extends StatefulWidget {
  const TeTimeline({
    super.key,
    required this.durMs,
    required this.posMs,
    required this.playing,
    required this.ops,
    required this.subs,
    required this.pieces,
    required this.selectedId,
    required this.onSeek,
    required this.onSelect,
    this.onResize,
    this.onTrim,
  });

  final int durMs;
  final int posMs;
  final bool playing;
  final List<TransformOp> ops;
  final List<SrtEntry> subs;
  final List<VideoPiece> pieces;
  final String? selectedId;
  final ValueChanged<int> onSeek;
  final ValueChanged<String> onSelect;

  /// Called while an edge of the selected effect is dragged (`save` false) and
  /// once when the finger lifts (`save` true).
  final void Function(TransformOp op, int startMs, int endMs, bool save)? onResize;

  /// While an edge of the selected video piece [index] is dragged (`save` false), and once when the finger lifts (`save`
  /// true): the piece should now run [startMs]..[endMs] of the original video.
  final void Function(int index, int startMs, int endMs, bool save)? onTrim;

  @override
  State<TeTimeline> createState() => _TeTimelineState();
}

class _TeTimelineState extends State<TeTimeline> {
  final _sc = ScrollController();
  double _pps = 30; // pixels per second
  static const _minPps = 8.0;
  static const _maxPps = 180.0;

  double _viewW = 360;
  double _winOffset = 0;

  static const _ruler = 26.0;
  static const _minLenMs = 200;
  static const _handle = 28.0;
  static const _row = 40.0;
  static const _snapThresholdPx = 10.0;

  // State of an edge drag.
  /// Effects that cover the whole video (picked from the Effects / Filters / Audio tabs) are not drawn on the timeline.
  List<TransformOp> get _shownOps => [for (final o in widget.ops) if (o.params['whole'] != true) o];

  int _dragS = 0;
  int _dragE = 0;
  double _acc = 0;
  int? _activeSnapMs;
  int? _lastHapticSnapMs;

  // The selected video piece (by position in the list) and the piece as it was when its edge drag started.
  int? _selPiece;
  VideoPiece? _trimP;

  // State of pinch-to-zoom.
  double _pinchBasePps = 30;
  double _pinchAnchorTimeSec = 0;
  double _pinchFocalLocalX = 0;

  /// Collect all magnetic snap targets (ms), excluding the currently dragged op's own moving edge.
  List<int> _snapTargets({String? excludeOpId, bool skipPieces = false}) {
    final targets = <int>{0, widget.durMs, widget.posMs};
    for (final p in skipPieces ? const <VideoPiece>[] : widget.pieces) {
      targets.add(p.startMs);
      targets.add(p.endMs);
    }
    for (final o in _shownOps) {
      if (o.id == excludeOpId) continue;
      targets.add(o.startMs);
      targets.add(o.endMs);
    }
    // Include visible subtitles as snap targets
    final subFrom = ((_winOffset - _viewW) / _pps * 1000).floor();
    final subTo = ((_winOffset + 2 * _viewW) / _pps * 1000).ceil();
    for (final s in subsInWindow(widget.subs, subFrom, subTo)) {
      targets.add(s.startMs);
      targets.add(s.endMs);
    }
    return targets.toList();
  }

  /// Snap `rawMs` to the nearest target if within `_snapThresholdPx`.
  int _applySnap(int rawMs, {String? excludeOpId, bool skipPieces = false}) {
    final thresholdMs = (_snapThresholdPx / _pps * 1000).round();
    int? best;
    int bestDist = thresholdMs + 1;
    for (final t in _snapTargets(excludeOpId: excludeOpId, skipPieces: skipPieces)) {
      final d = (rawMs - t).abs();
      if (d <= thresholdMs && d < bestDist) {
        bestDist = d;
        best = t;
      }
    }
    if (best != null) {
      if (_lastHapticSnapMs != best) {
        HapticFeedback.selectionClick();
        _lastHapticSnapMs = best;
      }
      if (_activeSnapMs != best) {
        setState(() => _activeSnapMs = best);
      }
      return best;
    } else {
      _lastHapticSnapMs = null;
      if (_activeSnapMs != null) {
        setState(() => _activeSnapMs = null);
      }
      return rawMs;
    }
  }

  void _clearSnap() {
    _lastHapticSnapMs = null;
    if (_activeSnapMs != null) {
      setState(() => _activeSnapMs = null);
    }
  }

  void _edge(TransformOp o, bool left, double dx, bool save) {
    final cb = widget.onResize;
    if (cb == null) return;
    final dur = widget.durMs > 0 ? widget.durMs : o.endMs;
    _acc += dx;
    final dMs = (_acc / _pps * 1000).round();
    var s = _dragS;
    var e = _dragE;
    if (left) {
      final rawS = (_dragS + dMs).clamp(0, _dragE - _minLenMs);
      s = save ? rawS : _applySnap(rawS, excludeOpId: o.id).clamp(0, _dragE - _minLenMs);
    } else {
      final maxEnd = math.max(dur, _dragS + _minLenMs);
      final rawE = (_dragE + dMs).clamp(_dragS + _minLenMs, maxEnd);
      e = save ? rawE : _applySnap(rawE, excludeOpId: o.id).clamp(_dragS + _minLenMs, maxEnd);
    }
    if (save) {
      _clearSnap();
      HapticFeedback.lightImpact();
    }
    cb(o, s, e, save);
  }

  /// Drag the whole selected effect to another time (keeps its length); its edges snap to the neighbours' edges so one
  /// effect can be put right after another. The same callback as the edge grips carries the new range.
  void _move(TransformOp o, double dx, bool save) {
    final cb = widget.onResize;
    if (cb == null) return;
    final len = _dragE - _dragS;
    final maxStart = math.max(0, math.max(widget.durMs, len) - len);
    int fit(int v) => math.min(math.max(v, 0), maxStart);
    _acc += dx;
    final dMs = (_acc / _pps * 1000).round();
    int s = fit(_dragS + dMs);
    if (!save) {
      final snapped = _applySnap(s, excludeOpId: o.id);
      if (snapped != s) {
        s = fit(snapped);
      } else {
        final end = _applySnap(s + len, excludeOpId: o.id);
        if (end != s + len) s = fit(end - len);
      }
    } else {
      _clearSnap();
      HapticFeedback.lightImpact();
    }
    cb(o, s, s + len, save);
  }

  void _pieceEdge(bool left, double dx, bool save) {
    final cb = widget.onTrim;
    final p = _trimP;
    final i = _selPiece;
    if (cb == null || p == null || i == null) return;
    _acc += dx;
    final dMs = (_acc / _pps * 1000).round();
    final dur = math.max(widget.durMs, p.endMs);
    var s = p.startMs;
    var e = p.endMs;
    if (left) {
      final raw = (p.startMs + dMs).clamp(0, p.endMs - _minLenMs);
      s = save ? raw : _applySnap(raw, skipPieces: true).clamp(0, p.endMs - _minLenMs);
    } else {
      final raw = (p.endMs + dMs).clamp(p.startMs + _minLenMs, dur);
      e = save ? raw : _applySnap(raw, skipPieces: true).clamp(p.startMs + _minLenMs, dur);
    }
    if (save) {
      _clearSnap();
      HapticFeedback.lightImpact();
    }
    cb(i, s, e, save);
  }

  /// Two grips on the edges of the selected video piece; drag to cut it shorter or to give back what was cut.
  List<Widget> _pieceGrips(VideoPiece p, double top) {
    if (widget.onTrim == null) return const [];
    final l = p.startMs / 1000 * _pps;
    final r = math.max(l + 30, p.endMs / 1000 * _pps);
    Widget grip(bool left) => Positioned(
          key: ValueKey(left ? 'piece-grip-left' : 'piece-grip-right'),
          left: (left ? l : r) - _handle / 2,
          top: top,
          width: _handle,
          height: _row - 4,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {
              _trimP = p;
              _acc = 0;
              HapticFeedback.lightImpact();
            },
            onHorizontalDragUpdate: (d) => _pieceEdge(left, d.delta.dx, false),
            onHorizontalDragEnd: (_) => _pieceEdge(left, 0, true),
            onHorizontalDragCancel: _clearSnap,
            child: Center(
              child: Container(
                width: 7,
                height: _row - 8,
                decoration: BoxDecoration(
                  color: const Color(0xFFA3E635),
                  borderRadius: BorderRadius.circular(3.5),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                ),
              ),
            ),
          ),
        );
    return [grip(true), grip(false)];
  }

  /// Two grips on the edges of the selected effect; drag to make it shorter or longer.
  List<Widget> _grips(TransformOp o, double top) {
    if (widget.onResize == null || o.endMs - o.startMs < _minLenMs) return const [];
    final l = o.startMs / 1000 * _pps;
    final r = math.max(l + 30, o.endMs / 1000 * _pps);
    Widget grip(bool left) => Positioned(
          left: (left ? l : r) - _handle / 2,
          top: top,
          width: _handle,
          height: _row - 4,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {
              _dragS = o.startMs;
              _dragE = o.endMs;
              _acc = 0;
              HapticFeedback.lightImpact();
            },
            onHorizontalDragUpdate: (d) => _edge(o, left, d.delta.dx, false),
            onHorizontalDragEnd: (_) => _edge(o, left, 0, true),
            onHorizontalDragCancel: _clearSnap,
            child: Center(
              child: Container(
                width: 7,
                height: _row - 8,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(3.5),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                ),
              ),
            ),
          ),
        );
    return [grip(true), grip(false)];
  }

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
  }

  void _onScroll() {
    if (!mounted || !_sc.hasClients) return;
    if ((_sc.offset - _winOffset).abs() > _viewW * 0.5) setState(() {});
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TeTimeline old) {
    super.didUpdateWidget(old);
    if (widget.playing && widget.posMs != old.posMs) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    }
  }

  void _follow() {
    if (!mounted || !_sc.hasClients) return;
    final x = widget.posMs / 1000 * _pps;
    final vp = _sc.position.viewportDimension;
    if (x < _sc.offset || x > _sc.offset + vp - 30) {
      final target = (x - 40).clamp(0.0, _sc.position.maxScrollExtent).toDouble();
      _sc.animateTo(
        target,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _seekX(double x, {bool snap = false}) {
    var ms = (x / _pps * 1000).round().clamp(0, widget.durMs).toInt();
    if (snap) {
      ms = _applySnap(ms).clamp(0, widget.durMs).toInt();
    }
    widget.onSeek(ms);
  }

  void _zoomByFactor(double factor, {double? focalViewportX}) {
    final oldPps = _pps;
    final newPps = (oldPps * factor).clamp(_minPps, _maxPps);
    if ((newPps - oldPps).abs() < 0.01) return;

    final anchorVpX = focalViewportX ?? (_viewW * 0.5);
    final oldOffset = _sc.hasClients ? _sc.offset : 0.0;
    final anchorTimeSec = (oldOffset + anchorVpX) / oldPps;

    setState(() => _pps = newPps);

    if (_sc.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_sc.hasClients) return;
        final newOffset = (anchorTimeSec * newPps - anchorVpX)
            .clamp(0.0, _sc.position.maxScrollExtent)
            .toDouble();
        _sc.jumpTo(newOffset);
      });
    }
  }

  static Color _color(TransformTool t) => switch (t) {
        TransformTool.motionGraphics => const Color(0xFFFF9F43),
        TransformTool.cropReframe => const Color(0xFF14B8A6),
        TransformTool.colorGrade => const Color(0xFFE0B400),
        TransformTool.freezeFrame => const Color(0xFF5B8CFF),
        TransformTool.smartCut => const Color(0xFFE5484D),
        TransformTool.speedChange => const Color(0xFFB36BFF),
        TransformTool.blur => const Color(0xFF7C8DB5),
        TransformTool.mirrorFlip => const Color(0xFF9B7EDE),
        TransformTool.pictureInPicture => const Color(0xFFFF6B9D),
        TransformTool.soundDesign => const Color(0xFF3DDC84),
        TransformTool.splitScreen => const Color(0xFF22B8CF),
        _ => const Color(0xFF8E9AAF),
      };

  static String _short(TransformOp o) {
    switch (o.tool) {
      case TransformTool.motionGraphics:
        final t = o.params['text'];
        return switch (o.params['kind']) {
          'arrow' => '➜',
          'box' => 'Box',
          'circle' => 'Circle',
          'spot' => 'Spot',
          'frame' => (o.params['tpl'] is int ? frameTemplateById(o.params['tpl'] as int)?.name : null) ?? 'Border',
          'fade' => o.params['dir'] == 'in' ? 'Fade in' : (o.params['dir'] == 'out' ? 'Fade out' : 'Flash/Dip'),
          'vignette' => 'Vignette',
          'tint' => 'Tint',
          'bars' => 'Bars',
          'shade' => 'Shade',
          'blurBox' => 'Censor',
          _ => (t is String && t.isNotEmpty ? t : 'စာသား'),
        };
      case TransformTool.cropReframe:
        final z = o.params['zoom'];
        return z is num ? 'Zoom ×${z.toStringAsFixed(1)}' : 'Zoom';
      case TransformTool.colorGrade:
        return 'Filter';
      case TransformTool.speedChange:
        final sp = o.params['speed'];
        return sp is num ? 'Speed ×${sp.toStringAsFixed(sp == sp.roundToDouble() ? 0 : 2)}' : 'Speed';
      case TransformTool.blur:
        final bs = o.params['strength'];
        return bs is num ? 'Blur ${bs.toStringAsFixed(0)}' : 'Blur';
      case TransformTool.mirrorFlip:
        final h = o.params['horizontal'] == true;
        final v = o.params['vertical'] == true;
        return h && v ? 'Flip ↔↕' : (v ? 'Flip ↕' : 'Flip ↔');
      case TransformTool.freezeFrame:
        return 'Freeze';
      case TransformTool.smartCut:
        return 'Cut';
      case TransformTool.pictureInPicture:
        return 'Picture';
      case TransformTool.soundDesign:
        final n = o.params['name'];
        return n is String && n.isNotEmpty ? n : 'Sound';
      case TransformTool.splitScreen:
        return 'Split';
      default:
        return o.tool.title;
    }
  }

  int _tickStep() {
    for (final s in const [1, 2, 5, 10, 15, 30, 60, 120, 300]) {
      if (s * _pps >= 56) return s;
    }
    return 600;
  }

  Widget _block({
    required double left,
    required double width,
    required double top,
    required Color color,
    required String label,
    VoidCallback? onTap,
    GestureDragStartCallback? onDragStart,
    GestureDragUpdateCallback? onDragUpdate,
    GestureDragEndCallback? onDragEnd,
    bool selected = false,
    double opacity = 1,
    Color textColor = Colors.white,
  }) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: _row - 4,
      child: IgnorePointer(
        ignoring: onTap == null,
        child: GestureDetector(
          onTap: onTap,
          onHorizontalDragStart: onDragStart,
          onHorizontalDragUpdate: onDragUpdate,
          onHorizontalDragEnd: onDragEnd,
          child: Opacity(
            opacity: opacity,
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
                border: selected ? Border.all(color: Colors.white, width: 2) : null,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: TextStyle(fontSize: 12.5, color: textColor, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dur = widget.durMs > 0 ? widget.durMs : 1000;
    final lanes = assignLanes(_shownOps);
    final base = _ruler + _row + _row;
    final height = base + lanes.count * _row + 6;
    final step = _tickStep();
    final secs = dur / 1000;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1012),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 0),
          child: Row(children: [
            const Text('Timeline', style: TextStyle(fontWeight: FontWeight.w600, color: DfColors.accent)),
            const Spacer(),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'ချုံ့',
              icon: const Icon(Icons.zoom_out, size: 20),
              onPressed: () {
                HapticFeedback.selectionClick();
                _zoomByFactor(1 / 1.5);
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'ချဲ့',
              icon: const Icon(Icons.zoom_in, size: 20),
              onPressed: () {
                HapticFeedback.selectionClick();
                _zoomByFactor(1.5);
              },
            ),
          ]),
        ),
        LayoutBuilder(builder: (ctx, bc) {
          final width = math.max(secs * _pps + 40, bc.maxWidth);
          _viewW = bc.maxWidth;
          _winOffset = _sc.hasClients ? _sc.offset : 0;
          final subFrom = ((_winOffset - _viewW) / _pps * 1000).floor();
          final subTo = ((_winOffset + 2 * _viewW) / _pps * 1000).ceil();

          return GestureDetector(
            // Two-finger pinch-to-zoom anchored at finger midpoint
            onScaleStart: (d) {
              if (d.pointerCount >= 2) {
                _pinchBasePps = _pps;
                _pinchFocalLocalX = d.localFocalPoint.dx;
                final curOff = _sc.hasClients ? _sc.offset : 0.0;
                _pinchAnchorTimeSec = (curOff + _pinchFocalLocalX) / _pps;
              }
            },
            onScaleUpdate: (d) {
              if (d.pointerCount >= 2 && (d.scale - 1.0).abs() > 0.01) {
                final newPps = (_pinchBasePps * d.scale).clamp(_minPps, _maxPps);
                if ((newPps - _pps).abs() > 0.2) {
                  setState(() => _pps = newPps);
                  if (_sc.hasClients) {
                    final targetOff = (_pinchAnchorTimeSec * newPps - _pinchFocalLocalX)
                        .clamp(0.0, _sc.position.maxScrollExtent)
                        .toDouble();
                    _sc.jumpTo(targetOff);
                  }
                }
              }
            },
            child: SizedBox(
              height: height,
              child: SingleChildScrollView(
                controller: _sc,
                scrollDirection: Axis.horizontal,
                // Smooth inertial fling scroll physics
                physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: Stack(children: [
                    // Tap on an empty place moves the playhead.
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          HapticFeedback.selectionClick();
                          _seekX(d.localPosition.dx);
                        },
                      ),
                    ),
                    // Ruler: tap or drag with magnetic snapping.
                    Positioned(
                      left: 0,
                      top: 0,
                      width: width,
                      height: _ruler,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (d) {
                          HapticFeedback.selectionClick();
                          _seekX(d.localPosition.dx, snap: true);
                        },
                        onHorizontalDragUpdate: (d) => _seekX(d.localPosition.dx, snap: true),
                        onHorizontalDragEnd: (_) => _clearSnap(),
                        onHorizontalDragCancel: _clearSnap,
                        child: Stack(children: [
                          for (var s = 0; s <= secs; s += step)
                            Positioned(
                              left: s * _pps + 3,
                              top: 3,
                              child: Text(
                                '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                                style: const TextStyle(fontSize: 11, color: DfColors.muted),
                              ),
                            ),
                          for (var s = 0; s <= secs; s += step)
                            Positioned(left: s * _pps, top: 14, width: 1, height: 8, child: const ColoredBox(color: DfColors.line)),
                        ]),
                      ),
                    ),
                    // Video track: the pieces that are kept.
                    Positioned(
                      left: 0,
                      top: _ruler + 2,
                      width: secs * _pps,
                      height: _row - 4,
                      child: DecoratedBox(decoration: BoxDecoration(color: DfColors.raise, borderRadius: BorderRadius.circular(6))),
                    ),
                    if (widget.pieces.isEmpty)
                      _block(left: 0, width: secs * _pps, top: _ruler + 2, color: const Color(0xFF2E6F8E), label: 'Video')
                    else
                      for (var i = 0; i < widget.pieces.length; i++)
                        if (!widget.pieces[i].freeze)
                          _block(
                            left: widget.pieces[i].startMs / 1000 * _pps,
                            width: math.max(4, (widget.pieces[i].endMs - widget.pieces[i].startMs) / 1000 * _pps),
                            top: _ruler + 2,
                            color: const Color(0xFF2E6F8E),
                            label: 'Video ${i + 1}',
                            selected: _selPiece == i && widget.selectedId == null,
                            onTap: widget.onTrim == null
                                ? null
                                : () {
                                    HapticFeedback.lightImpact();
                                    setState(() => _selPiece = i);
                                    widget.onSelect('');
                                    widget.onSeek(widget.pieces[i].startMs);
                                  },
                          ),
                    // Edge grips of the selected video piece.
                    if (_selPiece case final i? when widget.selectedId == null && i < widget.pieces.length && !widget.pieces[i].freeze)
                      ..._pieceGrips(widget.pieces[i], _ruler + 2),
                    // Subtitle track.
                    for (final e in subsInWindow(widget.subs, subFrom, subTo))
                      _block(
                        left: e.startMs / 1000 * _pps,
                        width: math.max(4, (e.endMs - e.startMs) / 1000 * _pps),
                        top: _ruler + _row + 2,
                        color: const Color(0xFF5B3BE0),
                        label: e.text.replaceAll('\n', ' '),
                      ),
                    // Effect rows.
                    for (final o in _shownOps)
                      _block(
                        left: o.startMs / 1000 * _pps,
                        width: math.max(30, (o.endMs - o.startMs) / 1000 * _pps),
                        top: base + (lanes.lane[o.id] ?? 0) * _row + 2,
                        color: _color(o.tool),
                        label: _short(o),
                        selected: widget.selectedId == o.id,
                        opacity: o.status == OpStatus.approved ? 1 : (o.status == OpStatus.proposed ? 0.6 : 0.3),
                        textColor: o.tool == TransformTool.colorGrade ? Colors.black : Colors.white,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onSelect(o.id);
                          widget.onSeek(o.startMs);
                        },
                        // Only the selected effect can be dragged (a drag on the others scrolls the timeline).
                        onDragStart: widget.selectedId == o.id && widget.onResize != null
                            ? (_) {
                                _dragS = o.startMs;
                                _dragE = o.endMs;
                                _acc = 0;
                                HapticFeedback.lightImpact();
                              }
                            : null,
                        onDragUpdate: widget.selectedId == o.id && widget.onResize != null ? (d) => _move(o, d.delta.dx, false) : null,
                        onDragEnd: widget.selectedId == o.id && widget.onResize != null ? (_) => _move(o, 0, true) : null,
                      ),
                    // Edge grips of the selected effect.
                    for (final o in _shownOps)
                      if (widget.selectedId == o.id) ..._grips(o, base + (lanes.lane[o.id] ?? 0) * _row + 2),
                    // Active magnetic snap guide line.
                    if (_activeSnapMs != null)
                      Positioned(
                        left: _activeSnapMs! / 1000 * _pps - 1,
                        top: 0,
                        bottom: 0,
                        width: 2,
                        child: IgnorePointer(
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Color(0xFF00E5FF),
                              boxShadow: [BoxShadow(color: Color(0x8800E5FF), blurRadius: 6)],
                            ),
                          ),
                        ),
                      ),
                    // Playhead (Concat lime-green needle with top circle).
                    Positioned(
                      left: widget.posMs / 1000 * _pps - 6,
                      top: 0,
                      bottom: 0,
                      width: 12,
                      child: IgnorePointer(
                        child: Column(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0B0C0E),
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFFA3E635), width: 2.2),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                width: 2,
                                color: const Color(0xFFA3E635),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
        }),
      ]),
    );
  }
}
