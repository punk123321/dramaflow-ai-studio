import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/dhamma_offline.dart';

/// Draws the Dhamma picture: a colour background or the chosen photo (cropped to fill, darkened so the writing can be read),
/// the title, a gold line, the preacher's name and a footer. The preview on the screen and the picture that goes into the
/// video are drawn by this same class, so they cannot differ.
class DhammaCardPainter extends CustomPainter {
  DhammaCardPainter(this.spec, this.photo, {this.safeZone = false});

  final DhammaCardSpec spec;
  final ui.Image? photo;

  /// The TikTok / YouTube safe-zone guide (only for the preview, never in the exported picture).
  final bool safeZone;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final s = math.min(w, h);
    final rect = Offset.zero & size;
    final c = spec.colours;
    final p = photo;
    if (p != null) {
      final ia = p.width / p.height;
      final ra = w / h;
      final Rect src;
      if (ia > ra) {
        final sw = p.height * ra;
        src = Rect.fromLTWH((p.width - sw) / 2, 0, sw, p.height.toDouble());
      } else {
        final sh = p.width / ra;
        src = Rect.fromLTWH(0, (p.height - sh) / 2, p.width.toDouble(), sh);
      }
      canvas.drawImageRect(p, src, rect, Paint()..filterQuality = FilterQuality.medium);
      canvas.drawRect(rect, Paint()..color = Colors.black.withAlpha((spec.dim.clamp(0.0, 0.8) * 255).round()));
    } else {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(c.top), Color(c.bottom)]).createShader(rect),
      );
    }
    final accent = Color(c.accent);
    // A thin frame, 4 % in from the edge.
    canvas.drawRect(
      rect.deflate(s * 0.04),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, s * 0.003)
        ..color = accent.withAlpha(110),
    );

    final maxW = w * 0.8;
    final shadow = [Shadow(color: Colors.black.withAlpha(190), blurRadius: s * 0.012, offset: Offset(0, s * 0.004))];
    // The title gets smaller until it fits in four lines.
    var titleSize = s * 0.085;
    TextPainter title;
    do {
      title = TextPainter(
        text: TextSpan(text: spec.title.trim().isEmpty ? ' ' : spec.title.trim(), style: TextStyle(color: Colors.white, fontSize: titleSize, fontWeight: FontWeight.w700, height: 1.55, shadows: shadow)),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 4,
      )..layout(maxWidth: maxW);
      if (!title.didExceedMaxLines) break;
      titleSize *= 0.9;
    } while (titleSize > s * 0.03);

    final speakerText = spec.speaker.trim();
    final speaker = speakerText.isEmpty
        ? null
        : (TextPainter(
            text: TextSpan(text: speakerText, style: TextStyle(color: accent, fontSize: s * 0.05, fontWeight: FontWeight.w600, height: 1.5, shadows: shadow)),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            maxLines: 2,
            ellipsis: '…',
          )..layout(maxWidth: maxW));

    final gap = s * 0.035;
    final lineH = speaker == null ? 0.0 : s * 0.006 + gap * 2;
    final total = title.height + lineH + (speaker?.height ?? 0);
    var y = (h - total) / 2 - h * 0.02;
    title.paint(canvas, Offset((w - title.width) / 2, y));
    y += title.height;
    if (speaker != null) {
      y += gap;
      final half = math.min(w * 0.12, s * 0.2);
      canvas.drawLine(Offset(w / 2 - half, y), Offset(w / 2 + half, y), Paint()..color = accent..strokeWidth = math.max(1.5, s * 0.004)..strokeCap = StrokeCap.round);
      y += gap;
      speaker.paint(canvas, Offset((w - speaker.width) / 2, y));
    }

    final footerText = spec.footer.trim();
    if (footerText.isNotEmpty) {
      final f = TextPainter(
        text: TextSpan(text: footerText, style: TextStyle(color: Colors.white.withAlpha(200), fontSize: s * 0.034, height: 1.4, shadows: shadow)),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: maxW);
      f.paint(canvas, Offset((w - f.width) / 2, h - s * 0.075 - f.height));
    }

    if (safeZone) {
      // Phone apps cover the top ~10 % and the bottom ~20 % (and the right edge) with buttons and captions.
      final guide = Paint()
        ..color = const Color(0xFFFF5252).withAlpha(150)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, s * 0.003);
      canvas.drawRect(Rect.fromLTRB(w * 0.05, h * 0.10, w * 0.88, h * 0.80), guide);
    }
  }

  @override
  bool shouldRepaint(DhammaCardPainter old) => old.spec != spec || old.photo != photo || old.safeZone != safeZone;
}

/// Reads a picture file for [DhammaCardPainter]. Null when it cannot be read.
Future<ui.Image?> loadDhammaPhoto(String path) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 2048);
    final frame = await codec.getNextFrame();
    return frame.image;
  } catch (_) {
    return null;
  }
}

/// The picture as PNG bytes, at the size of the chosen shape.
Future<List<int>> renderDhammaCardPng(DhammaCardSpec spec, ui.Image? photo, {double scale = 1}) async {
  final w = (spec.shape.width * scale).round();
  final h = (spec.shape.height * scale).round();
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  DhammaCardPainter(spec, photo).paint(canvas, Size(w.toDouble(), h.toDouble()));
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  if (data == null) throw StateError('Could not draw the picture');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
