import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/dhamma_v14.dart';

/// The pictures the composition uses (decoded). Each can be missing.
class V14Pics {
  ui.Image? bg;
  ui.Image? blend;
  ui.Image? monk;
  ui.Image? logo;
}

/// Port of v14's `renderComposition` (tools/dhamma_hub/index.html): the same coordinates (a 1280 x 720 grid scaled to the
/// canvas), the same 20 layouts, themes, stickers and text rules. The preview and the exported picture use this one class.
class V14Painter extends CustomPainter {
  V14Painter(this.s, this.pics, {this.t = 0, this.guides = false, this.snap = false, this.skipBackground = false, this.skipDynamic = false});

  final V14State s;
  final V14Pics pics;
  final double t;
  final bool guides;
  final bool snap;
  final bool skipBackground;
  final bool skipDynamic;

  @override
  bool shouldRepaint(V14Painter old) => true;

  static Paint _fill(Color c) => Paint()..color = c;
  static Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    final sx = w / 1280, sy = h / 720, sz = s.tplSize;
    final th = v14Theme(s.theme);
    final primary = Color(th.primary), glow = Color(th.glow), card = Color(th.card);
    c.save();
    c.clipRect(Offset.zero & size);

    if (!skipBackground) {
      final z = s.coverZoom ? (1.0 + 0.045 * (0.5 - 0.5 * math.cos(t * 0.45))) : 1.0;
      final bg = pics.bg;
      if (bg != null) {
        _cover(c, bg, w, h, z);
      } else {
        c.drawRect(Offset.zero & size, _fill(const Color(0xFF2D1709)));
      }
      c.drawRect(Offset.zero & size, _fill(Color(th.tint)));
    }

    final vig = ui.Gradient.linear(
      Offset(0, h * 0.22),
      Offset(0, h),
      const [Color.fromRGBO(0, 0, 0, 0.02), Color.fromRGBO(0, 0, 0, 0.28), Color.fromRGBO(0, 0, 0, 0.72)],
      const [0.0, 0.55, 1.0],
    );
    c.drawRect(Offset.zero & size, Paint()..shader = vig);

    _blendLayer(c, w, h);

    _template(c, w, h, sx, sy, primary, glow, card);

    _monk(c, w, h, sx, sz, glow);
    _logo(c, w, h, sx);
    if (s.effectsOn && !skipDynamic) _effects(c, w, h, sx, sy, glow);
    if (s.stickersOn) _stickers(c, w, h, sx, sy, glow);

    if (guides && s.showSafeZone) _safeZone(c, w, h);
    if (guides && snap) {
      _dashLine(c, Offset(w / 2, 0), Offset(w / 2, h), const Color(0xBFF0B350), 1.5 * sx, 8 * sx, 6 * sx);
    }

    _texts(c, w, h, sx, sy, sz);
    c.restore();
  }

  // ---- helpers ----

  void _cover(Canvas c, ui.Image img, double w, double h, double zoom) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    if (iw <= 0 || ih <= 0) return;
    final scale = math.max(w / iw, h / ih) * zoom;
    final dw = iw * scale, dh = ih * scale;
    c.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), Rect.fromLTWH((w - dw) / 2, (h - dh) / 2, dw, dh), Paint()..filterQuality = FilterQuality.medium);
  }

  void _coverAt(Canvas c, ui.Image img, double x, double y, double w, double h) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final scale = math.max(w / iw, h / ih);
    final dw = iw * scale, dh = ih * scale;
    c.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), Rect.fromLTWH(x + (w - dw) / 2, y + (h - dh) / 2, dw, dh), Paint()..filterQuality = FilterQuality.medium);
  }

  void _diamond(Canvas c, double cx, double cy, double d, Color col) {
    final p = Path()
      ..moveTo(cx, cy - d)
      ..lineTo(cx + d, cy)
      ..lineTo(cx, cy + d)
      ..lineTo(cx - d, cy)
      ..close();
    c.drawPath(p, _fill(col));
  }

  void _kanote(Canvas c, double x, double y, double bw, double bh, double sx, Color primary, Color glow, Color fill) {
    final r = 22 * sx;
    final rr = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, bw, bh), Radius.circular(r));
    c.drawRRect(rr, _fill(fill));
    c.drawRRect(rr, _line(primary, 2.6 * sx));
    final ins = 8 * sx;
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x + ins, y + ins, bw - ins * 2, bh - ins * 2), Radius.circular(math.max(6, r - ins))),
      _line(glow.withAlpha(0x77), 1.2 * sx),
    );
    final d = 6 * sx;
    for (final p in [(x + ins, y + ins), (x + bw - ins, y + ins), (x + ins, y + bh - ins), (x + bw - ins, y + bh - ins)]) {
      _diamond(c, p.$1, p.$2, d, glow);
    }
  }

  void _lotus(Canvas c, double cx, double cy, double halfW, double sx, Color glow) {
    final shader = ui.Gradient.linear(
      Offset(cx - halfW, cy),
      Offset(cx + halfW, cy),
      [const Color(0x00FFD484), glow, glow, const Color(0x00FFD484)],
      const [0.0, 0.35, 0.65, 1.0],
    );
    final gap = 16 * sx;
    final p = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * sx;
    c.drawLine(Offset(cx - halfW, cy), Offset(cx - gap, cy), p);
    c.drawLine(Offset(cx + gap, cy), Offset(cx + halfW, cy), p);
    _diamond(c, cx, cy, 6 * sx, glow);
  }

  void _dashLine(Canvas c, Offset a, Offset b, Color col, double width, double dash, double gap) {
    final total = (b - a).distance;
    if (total <= 0) return;
    final dir = (b - a) / total;
    final p = _line(col, width);
    var d = 0.0;
    while (d < total) {
      final e = math.min(d + dash, total);
      c.drawLine(a + dir * d, a + dir * e, p);
      d += dash + gap;
    }
  }

  void _dashRect(Canvas c, Rect r, Color col, double width, double dash, double gap) {
    _dashLine(c, r.topLeft, r.topRight, col, width, dash, gap);
    _dashLine(c, r.topRight, r.bottomRight, col, width, dash, gap);
    _dashLine(c, r.bottomRight, r.bottomLeft, col, width, dash, gap);
    _dashLine(c, r.bottomLeft, r.topLeft, col, width, dash, gap);
  }

  // ---- layers ----

  /// Soft Blended Backdrop (Buddha / Sayadaw double exposure) with a feathered edge.
  void _blendLayer(Canvas c, double w, double h) {
    final img = pics.blend;
    if (!s.blendOn || img == null) return;
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    double dw, dh, dx, dy;
    if (s.blendPos == 'full') {
      final sc = math.max(w / iw, h / ih) * s.blendScale;
      dw = iw * sc;
      dh = ih * sc;
      dx = (w - dw) / 2;
      dy = (h - dh) / 2;
    } else {
      dh = h * 0.88 * s.blendScale;
      dw = dh * (iw / math.max(1, ih));
      dy = (h - dh) / 2;
      dx = s.blendPos == 'left' ? w * 0.04 : (s.blendPos == 'right' ? w - dw - w * 0.04 : (w - dw) / 2);
    }
    final mode = switch (s.blendMode) {
      'soft-light' => BlendMode.softLight,
      'source-over' => BlendMode.srcOver,
      _ => BlendMode.screen,
    };
    final dest = Rect.fromLTWH(dx, dy, dw, dh);
    c.saveLayer(Offset.zero & Size(w, h), Paint()
      ..color = Color.fromRGBO(255, 255, 255, s.blendOpacity)
      ..blendMode = mode);
    c.saveLayer(dest, Paint());
    c.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), dest, Paint()..filterQuality = FilterQuality.medium);
    if (s.blendPos != 'full') {
      // Feathered edge: fully shown inside 35 % of the radius, fading to nothing at the edge.
      final rad = math.min(dw, dh) * 0.5;
      c.drawRect(
        dest,
        Paint()
          ..shader = ui.Gradient.radial(dest.center, rad, const [Color(0xFF000000), Color(0xFF000000), Color(0xA6000000), Color(0x00000000)], const [0.0, 0.35, 0.75, 1.0])
          ..blendMode = BlendMode.dstIn,
      );
    }
    c.restore();
    c.restore();
  }

  void _template(Canvas c, double w, double h, double sx, double sy, Color primary, Color glow, Color card) {
    final f = _fill;
    switch (s.template) {
      case 'classic':
        _kanote(c, 64 * sx, 315 * sy, 1152 * sx, 275 * sy, sx, primary, glow, card);
        _lotus(c, w / 2, 496 * sy, 260 * sx, sx, glow);
      case 'center':
        _lotus(c, w / 2, 315 * sy, 200 * sx, sx, glow);
        _lotus(c, w / 2, 496 * sy, 240 * sx, sx, glow);
      case 'lower':
        final topY = h * 0.65;
        c.drawRect(Rect.fromLTWH(0, topY, w, h - topY), f(card));
        c.drawRect(Rect.fromLTWH(0, topY, w, 4.5 * sy), f(primary));
        c.drawRect(Rect.fromLTWH(62 * sx, topY + 26 * sy, 7 * sx, h - topY - 52 * sy), f(glow));
      case 'quote':
        _kanote(c, 150 * sx, 245 * sy, 980 * sx, 340 * sy, sx, primary, glow, card);
        _lotus(c, w / 2, 496 * sy, 210 * sx, sx, glow);
      case 'split':
        final splitX = w * 0.50;
        c.drawRect(Rect.fromLTWH(0, 0, splitX, h), f(card));
        c.drawLine(Offset(splitX, 0), Offset(splitX, h), _line(primary, 3 * sx));
      case 'royal_arch':
        final p = Path()
          ..moveTo(90 * sx, 620 * sy)
          ..lineTo(90 * sx, 280 * sy)
          ..quadraticBezierTo(w / 2, 160 * sy, 1190 * sx, 280 * sy)
          ..lineTo(1190 * sx, 620 * sy)
          ..close();
        c.drawPath(p, f(card));
        c.drawPath(p, _line(primary, 3 * sx));
      case 'minimal_line':
        c.drawLine(Offset(96 * sx, 434 * sy), Offset(680 * sx, 434 * sy), _line(glow, 2.5 * sx));
      case 'glass_card':
        final rr = RRect.fromRectAndRadius(Rect.fromLTWH(80 * sx, 310 * sy, 1120 * sx, 275 * sy), Radius.circular(28 * sx));
        c.drawRRect(rr, f(const Color.fromRGBO(255, 255, 255, 0.10)));
        c.drawRRect(rr, _line(const Color.fromRGBO(255, 255, 255, 0.34), 2 * sx));
      case 'corner_l':
        final p = 44 * sx, l = 76 * sx;
        final path = Path()
          ..moveTo(p, p + l)
          ..lineTo(p, p)
          ..lineTo(p + l, p)
          ..moveTo(w - p - l, p)
          ..lineTo(w - p, p)
          ..lineTo(w - p, p + l)
          ..moveTo(p, h - p - l)
          ..lineTo(p, h - p)
          ..lineTo(p + l, h - p)
          ..moveTo(w - p - l, h - p)
          ..lineTo(w - p, h - p)
          ..lineTo(w - p, h - p - l);
        c.drawPath(path, _line(glow, 4 * sx));
      case 'cinema_bar':
        c.drawRect(Rect.fromLTWH(0, 0, w, 68 * sy), f(Colors.black));
        c.drawRect(Rect.fromLTWH(0, h - 68 * sy, w, 68 * sy), f(Colors.black));
        c.drawRect(Rect.fromLTWH(0, 68 * sy, w, 2 * sy), f(primary));
        c.drawRect(Rect.fromLTWH(0, h - 70 * sy, w, 2 * sy), f(primary));
      case 'side_accent':
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(78 * sx, 345 * sy, 8 * sx, 165 * sy), Radius.circular(4 * sx)), f(glow));
      case 'top_banner':
        c.drawRect(Rect.fromLTWH(0, 0, w, 210 * sy), f(card));
        c.drawRect(Rect.fromLTWH(0, 210 * sy, w, 4 * sy), f(primary));
      case 'float_pill':
        final rr = RRect.fromRectAndRadius(Rect.fromLTWH(90 * sx, 330 * sy, 1100 * sx, 240 * sy), Radius.circular(120 * sx));
        c.drawRRect(rr, f(card));
        c.drawRRect(rr, _line(glow, 2.2 * sx));
      case 'double_ring':
        c.drawRect(Rect.fromLTWH(32 * sx, 32 * sy, w - 64 * sx, h - 64 * sy), _line(primary, 3 * sx));
        c.drawRect(Rect.fromLTWH(46 * sx, 46 * sy, w - 92 * sx, h - 92 * sy), _line(glow, 1.2 * sx));
      case 'right_panel':
        final splitX = w * 0.50;
        c.drawRect(Rect.fromLTWH(splitX, 0, w - splitX, h), f(card));
        c.drawLine(Offset(splitX, 0), Offset(splitX, h), _line(primary, 3 * sx));
      case 'lotus_crest':
        _lotus(c, w / 2, 290 * sy, 280 * sx, sx, glow);
        c.drawCircle(Offset(w / 2, 260 * sy), 10 * sx, f(glow));
      case 'editorial':
        final rr = RRect.fromRectAndRadius(Rect.fromLTWH(64 * sx, 335 * sy, 760 * sx, 230 * sy), Radius.circular(14 * sx));
        c.drawRRect(rr, f(card));
        c.drawRRect(rr, _line(primary, 2 * sx));
      case 'golden_glow':
        final g = ui.Gradient.radial(Offset(w / 2, h * 0.60), w * 0.45, [primary.withAlpha(0x55), const Color(0x00000000)], [math.min(0.9, 20 / (w * 0.45)), 1.0]);
        c.drawRect(Offset.zero & Size(w, h), Paint()..shader = g);
      case 'pagoda_base':
        final p = Path()
          ..moveTo(60 * sx, 620 * sy)
          ..lineTo(130 * sx, 330 * sy)
          ..lineTo(1150 * sx, 330 * sy)
          ..lineTo(1220 * sx, 620 * sy)
          ..close();
        c.drawPath(p, f(card));
        c.drawPath(p, _line(glow, 2.2 * sx));
      default:
        break; // clean_pure: no frame at all
    }
  }

  void _monk(Canvas c, double w, double h, double sx, double sz, Color glow) {
    final img = pics.monk;
    if (!s.monkOn || img == null) return;
    final r = 112 * sx * sz * s.monkSize, cx = (s.monkX / 100) * w, cy = h * 0.48;
    if (s.monkStyle == 'circle') {
      _scoped(c, () {
        c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r)));
        _coverAt(c, img, cx - r, cy - r, r * 2, r * 2);
      });
      c.drawCircle(Offset(cx, cy), r, _line(glow, 4.5 * sx));
    } else if (s.monkStyle == 'portrait') {
      final pw = r * 1.75, ph = r * 2.15;
      final rr = RRect.fromRectAndRadius(Rect.fromLTWH(cx - pw / 2, cy - ph / 2, pw, ph), Radius.circular(20 * sx));
      _scoped(c, () {
        c.clipRRect(rr);
        _coverAt(c, img, cx - pw / 2, cy - ph / 2, pw, ph);
      });
      c.drawRRect(rr, _line(glow, 3.5 * sx));
    } else {
      final aspect = img.width / math.max(1, img.height);
      final ph = r * 2.4, pw = ph * aspect;
      c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(cx - pw / 2, cy - ph / 2, pw, ph), Paint()..filterQuality = FilterQuality.medium);
    }
  }

  static void _scoped(Canvas c, void Function() body) {
    c.save();
    body();
    c.restore();
  }

  void _logo(Canvas c, double w, double h, double sx) {
    final img = pics.logo;
    if (!s.logoOn || img == null) return;
    final lw = 104 * sx * s.logoSize;
    final lh = lw * (img.height / math.max(1, img.width));
    final pad = 38 * sx;
    var lx = pad, ly = pad;
    if (s.logoPos == 'tr') {
      lx = w - lw - pad;
    } else if (s.logoPos == 'bl') {
      ly = h - lh - pad;
    } else if (s.logoPos == 'br') {
      lx = w - lw - pad;
      ly = h - lh - pad;
    }
    c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(lx, ly, lw, lh), Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, s.logoOpacity));
  }

  void _effects(Canvas c, double w, double h, double sx, double sy, Color glow) {
    if (s.effectType == 'rays') {
      final g = ui.Gradient.radial(Offset(w * 0.72, h * 0.25), w * 0.65, const [Color.fromRGBO(255, 224, 150, 0.28), Color.fromRGBO(255, 224, 150, 0)], [math.min(0.9, 10 / (w * 0.65)), 1.0]);
      c.drawRect(Offset.zero & Size(w, h), Paint()..shader = g);
      return;
    }
    final bokeh = s.effectType == 'bokeh';
    for (var i = 0; i < s.effectDensity; i++) {
      final px = ((i * 113 + t * (18 + (i % 5) * 6)) % 1280) * sx;
      final py = (720 - ((i * 73 + t * (22 + (i % 4) * 8)) % 720)) * sy;
      final rad = (bokeh ? (6 + (i % 5) * 3.5) : (2 + (i % 3) * 1.4)) * sx;
      final a = ((bokeh ? 0.22 : 0.45) + 0.3 * math.sin(t * 2 + i)).clamp(0.0, 1.0);
      c.drawCircle(Offset(px, py), rad, _fill(glow.withAlpha((a * 255).round())));
    }
  }

  void _stickers(Canvas c, double w, double h, double sx, double sy, Color glow) {
    if (s.waveform && !skipDynamic) {
      final p = _fill(glow.withAlpha((0.85 * 255).round()));
      for (var i = 0; i < 34; i++) {
        final bh = (10 + math.sin(t * 5 + i * 0.55).abs() * 34) * sy;
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH((74 + i * 13) * sx, 668 * sy - bh, 6.5 * sx, bh), Radius.circular(3 * sx)), p);
      }
    }
    if (s.subscribe) {
      final bx = w - 285 * sx, by = h - 74 * sy, bw = 235 * sx, bh = 42 * sy;
      final rr = RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, bw, bh), Radius.circular(21 * sx));
      c.drawRRect(rr, _fill(const Color.fromRGBO(18, 12, 6, 0.78 * 0.92)));
      c.drawRRect(rr, _line(glow.withAlpha((0.92 * 255).round()), 1.6 * sx));
      final tp = TextPainter(
        text: TextSpan(text: '🔔 Like & Subscribe', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: (16 * sx).roundToDouble(), fontFamily: s.font)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, Offset(bx + bw / 2 - tp.width / 2, by + bh / 2 + 1 * sy - tp.height / 2));
    }
    if (s.wheel) {
      final tp = TextPainter(text: TextSpan(text: '☸️', style: TextStyle(fontSize: (44 * sx).roundToDouble(), color: glow)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(w - 68 * sx - tp.width / 2, 68 * sy - tp.height / 2));
    }
  }

  void _safeZone(Canvas c, double w, double h) {
    const red = Color.fromRGBO(239, 68, 68, 0.72);
    if (s.aspect == V14Aspect.tall) {
      const f = Color.fromRGBO(239, 68, 68, 0.14);
      c.drawRect(Rect.fromLTWH(w * 0.80, h * 0.42, w * 0.20, h * 0.38), _fill(f));
      c.drawRect(Rect.fromLTWH(0, h * 0.80, w, h * 0.20), _fill(f));
      _dashRect(c, Rect.fromLTWH(w * 0.06, h * 0.12, w * 0.74, h * 0.68), red, 2, 8, 6);
    } else {
      _dashRect(c, Rect.fromLTWH(w * 0.05, h * 0.05, w * 0.90, h * 0.90), red, 2, 8, 6);
    }
  }

  // ---- text ----

  void _texts(Canvas c, double w, double h, double sx, double sy, double sz) {
    final centeredTpl = s.centeredTemplate;
    for (final key in const ['title', 'speaker', 'footer']) {
      final cfg = s.texts[key]!;
      if (cfg.val.isEmpty) continue;
      final fontSize = (cfg.size * sz * sx).roundToDouble();
      if (fontSize <= 0) continue;
      final weight = key == 'title' ? FontWeight.w700 : (key == 'speaker' ? FontWeight.w600 : FontWeight.w500);
      final base = TextStyle(fontFamily: s.font, fontFamilyFallback: const ['Noto Sans Myanmar'], fontSize: fontSize, fontWeight: weight);
      var drawX = cfg.x * sx;
      final drawY = cfg.y * sy;
      bool center;
      if (key == 'footer') {
        center = true;
      } else if (centeredTpl && !s.customPosUsed) {
        center = true;
        drawX = w / 2;
      } else {
        center = false;
      }
      final maxW = center ? w * 0.86 : math.max(w * 0.45, w - drawX - 48 * sx);
      double measure(String x) => (TextPainter(text: TextSpan(text: x, style: base), textDirection: TextDirection.ltr)..layout()).width;
      final lines = <String>[];
      for (final rl in cfg.val.split('\n')) {
        if (measure(rl) <= maxW) {
          lines.add(rl);
          continue;
        }
        final spaced = rl.contains(' ');
        final tokens = spaced ? rl.split(' ') : rl.runes.map(String.fromCharCode).toList();
        final joiner = spaced ? ' ' : '';
        var cur = '';
        for (final tk in tokens) {
          final test = cur.isNotEmpty ? '$cur$joiner$tk' : tk;
          if (measure(test) > maxW && cur.isNotEmpty) {
            lines.add(cur);
            cur = tk;
          } else {
            cur = test;
          }
        }
        if (cur.isNotEmpty) lines.add(cur);
      }
      final lineH = fontSize * 1.28;
      final startY = drawY - ((lines.length - 1) * lineH) / 2;
      final shadows = [Shadow(color: const Color(0xE6000000), blurRadius: cfg.glow * sx, offset: Offset(0, 2.5 * sy))];
      for (var li = 0; li < lines.length; li++) {
        final ly = startY + li * lineH;
        TextPainter mk(TextStyle st) => TextPainter(text: TextSpan(text: lines[li], style: st), textDirection: TextDirection.ltr)..layout();
        if (cfg.stroke > 0) {
          final sp = mk(base.copyWith(
            shadows: shadows,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = cfg.stroke * 2 * sx
              ..color = const Color(0xD9000000),
          ));
          sp.paint(c, Offset(center ? drawX - sp.width / 2 : drawX, ly - sp.height / 2));
        }
        final TextStyle fillStyle;
        if (key == 'title' && s.goldTitle) {
          fillStyle = base.copyWith(
            shadows: shadows,
            foreground: Paint()
              ..shader = ui.Gradient.linear(
                Offset(0, ly - fontSize * 0.55),
                Offset(0, ly + fontSize * 0.55),
                const [Color(0xFFFFF7CC), Color(0xFFF5C24C), Color(0xFFB87212), Color(0xFFFFE89C)],
                const [0.0, 0.35, 0.68, 1.0],
              ),
          );
        } else {
          fillStyle = base.copyWith(color: Color(cfg.color), shadows: shadows);
        }
        final tp = mk(fillStyle);
        tp.paint(c, Offset(center ? drawX - tp.width / 2 : drawX, ly - tp.height / 2));
      }
    }
  }
}

/// The picture as PNG bytes at [w] x [h] (what the exported video holds).
Future<List<int>> renderV14Png(V14State s, V14Pics pics, int w, int h, {double t = 1.0}) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  V14Painter(s, pics, t: t).paint(canvas, Size(w.toDouble(), h.toDouble()));
  final img = await rec.endRecording().toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  if (data == null) throw StateError('Could not draw the picture');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// Draws the tiny SVG picture of a template card (v14's own SVG: rect, line, path, circle, ellipse, polygon).
class V14ThumbPainter extends CustomPainter {
  const V14ThumbPainter(this.svg);
  final String svg;

  static final _el = RegExp(r'<(rect|line|path|circle|ellipse|polygon)\s([^>]*?)/?>');
  static final _at = RegExp(r'([\w-]+)="([^"]*)"');

  static Color? _color(String? v, double opacity) {
    if (v == null || v == 'none') return null;
    int r, g, b;
    double a = 1;
    if (v.startsWith('#')) {
      var h = v.substring(1);
      if (h.length == 3) h = h.split('').map((e) => '$e$e').join();
      final n = int.parse(h, radix: 16);
      r = (n >> 16) & 255;
      g = (n >> 8) & 255;
      b = n & 255;
    } else if (v.startsWith('rgba')) {
      final p = v.substring(v.indexOf('(') + 1, v.indexOf(')')).split(',').map((e) => double.parse(e.trim())).toList();
      r = p[0].round();
      g = p[1].round();
      b = p[2].round();
      a = p[3];
    } else {
      return null;
    }
    return Color.fromARGB((a * opacity * 255).round(), r, g, b);
  }

  @override
  void paint(Canvas c, Size size) {
    final k = math.min(size.width / 100, size.height / 52);
    c.save();
    c.translate((size.width - 100 * k) / 2, (size.height - 52 * k) / 2);
    c.scale(k);
    for (final m in _el.allMatches(svg)) {
      final a = {for (final x in _at.allMatches(m.group(2)!)) x.group(1)!: x.group(2)!};
      double n(String key, [double d = 0]) => double.tryParse(a[key] ?? '') ?? d;
      final op = n('opacity', 1);
      final fill = _color(a['fill'], op);
      final stroke = _color(a['stroke'], op);
      final sw = n('stroke-width', 1);
      void draw(void Function(Paint) f) {
        if (fill != null) f(Paint()..color = fill);
        if (stroke != null) {
          f(Paint()
            ..color = stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = sw);
        }
      }

      switch (m.group(1)) {
        case 'rect':
          final r = Rect.fromLTWH(n('x'), n('y'), n('width'), n('height'));
          final rx = n('rx');
          draw((p) {
            if (rx > 0) {
              c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(rx)), p);
            } else {
              c.drawRect(r, p);
            }
          });
        case 'line':
          final st = stroke;
          if (st != null) {
            c.drawLine(
                Offset(n('x1'), n('y1')),
                Offset(n('x2'), n('y2')),
                Paint()
                  ..color = st
                  ..strokeWidth = sw);
          }
        case 'circle':
          draw((p) => c.drawCircle(Offset(n('cx'), n('cy')), n('r'), p));
        case 'ellipse':
          draw((p) => c.drawOval(Rect.fromCenter(center: Offset(n('cx'), n('cy')), width: n('rx') * 2, height: n('ry') * 2), p));
        case 'polygon':
          final nums = RegExp(r'-?\d*\.?\d+').allMatches(a['points'] ?? '').map((e) => double.parse(e.group(0)!)).toList();
          final path = Path();
          for (var i = 0; i + 1 < nums.length; i += 2) {
            if (i == 0) {
              path.moveTo(nums[i], nums[i + 1]);
            } else {
              path.lineTo(nums[i], nums[i + 1]);
            }
          }
          path.close();
          draw((p) => c.drawPath(path, p));
        case 'path':
          final path = _path(a['d'] ?? '');
          draw((p) => c.drawPath(path, p));
      }
    }
    c.restore();
  }

  static Path _path(String d) {
    final path = Path();
    final tok = RegExp(r'([MLQZ])|(-?\d*\.?\d+)').allMatches(d).map((m) => m.group(1) ?? m.group(2)!).toList();
    var i = 0;
    String cmd = '';
    double nx() => double.parse(tok[i++]);
    bool isNum() => i < tok.length && !RegExp(r'^[MLQZ]$').hasMatch(tok[i]);
    while (i < tok.length) {
      if (!isNum()) cmd = tok[i++];
      switch (cmd) {
        case 'M':
          path.moveTo(nx(), nx());
          cmd = 'L';
        case 'L':
          while (isNum()) {
            path.lineTo(nx(), nx());
          }
        case 'Q':
          while (isNum()) {
            path.quadraticBezierTo(nx(), nx(), nx(), nx());
          }
        case 'Z':
          path.close();
        default:
          i++;
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(V14ThumbPainter old) => old.svg != svg;
}
