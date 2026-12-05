import 'dart:convert';

import 'package:aistudio/core/dhamma_v14.dart';
import 'package:aistudio/ui/dhamma_v14_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('v14 has 20 themes, 20 templates and 20 backgrounds with different keys', () {
    expect(v14Themes.length, 20);
    expect(v14Templates.length, 20);
    expect(v14Backgrounds.length, 20);
    expect(v14Themes.map((t) => t.key).toSet().length, 20);
    expect(v14Templates.map((t) => t.key).toSet().length, 20);
    expect(v14Backgrounds.map((b) => b.key).toSet().length, 20);
    expect(v14Theme('gold').primary, 0xFFD99329);
  });

  test('a draft is saved and read back, and a damaged one keeps the defaults', () {
    final a = V14State()
      ..theme = 'forest'
      ..template = 'quote'
      ..goldTitle = true
      ..effectsOn = true
      ..effectType = 'bokeh';
    a.title.val = 'Metta';
    final b = V14State()..load(jsonDecode(a.encode()));
    expect(b.theme, 'forest');
    expect(b.template, 'quote');
    expect(b.goldTitle, isTrue);
    expect(b.effectsOn, isTrue);
    expect(b.effectType, 'bokeh');
    expect(b.title.val, 'Metta');

    final c = V14State()..load('not a map');
    expect(c.theme, 'gold');
    final d = V14State()..load({'theme': 'nope', 'template': 5, 'tplSize': 99});
    expect(d.theme, 'gold');
    expect(d.template, 'classic');
    expect(d.tplSize, 1.35);
  });

  test('dragging a text: nearest within reach, centred layouts start from the left, footer snaps to the middle', () {
    final s = V14State()..template = 'center';
    expect(v14BeginDrag(s, 640, 10), isNull);
    final d = v14BeginDrag(s, 600, 405)!;
    expect(d.key, 'title');
    expect(s.customPosUsed, isTrue);
    expect(s.title.x, 420);
    v14MoveDrag(s, d, 700, 300);
    expect(s.title.y, closeTo(295, 0.001));

    final s2 = V14State();
    final f = v14BeginDrag(s2, 640, 540)!;
    expect(f.key, 'footer');
    expect(v14MoveDrag(s2, f, 650, 540), isTrue);
    expect(s2.footer.x, 640);
    expect(v14MoveDrag(s2, f, 900, 540), isFalse);
    v14MoveDrag(s2, f, 5000, -5000);
    expect(s2.footer.x, 1250);
    expect(s2.footer.y, 45);
    s2.resetTextPos();
    expect(s2.customPosUsed, isFalse);
    expect(s2.footer.x, 640);
  });

  test('the estimate follows the size and the mode', () {
    expect(v14Estimate(mbPerHour: 380, hours: 1, mode: 'static', videoCover: false).mb, 380);
    expect(v14Estimate(mbPerHour: 380, hours: 1, mode: 'animated', videoCover: false).mb, 912);
    expect(v14Estimate(mbPerHour: 380, hours: 0.001, mode: 'static', videoCover: false).mb, 5);
  });

  testWidgets('every template is drawn to a PNG of the right size', (tester) async {
    final pics = V14Pics();
    for (final t in v14Templates) {
      final s = V14State()
        ..template = t.key
        ..effectsOn = true
        ..stickersOn = true;
      s.title.val = 'သတိပဋ္ဌာန် တရားတော် ' * 4;
      final bytes = await tester.runAsync(() => renderV14Png(s, pics, 640, 360));
      expect(bytes, isNotNull, reason: t.key);
      expect(bytes!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10], reason: t.key);
    }
  });

  testWidgets('the small template pictures and the preview paint without an error', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: Column(children: [
          for (final t in v14Templates) SizedBox(width: 100, height: 52, child: CustomPaint(painter: V14ThumbPainter(t.svg))),
          SizedBox(width: 320, height: 180, child: CustomPaint(painter: V14Painter(V14State()..showSafeZone = true, V14Pics(), guides: true, snap: true))),
        ])),
      ),
    ));
    expect(tester.takeException(), isNull);
  });
}
