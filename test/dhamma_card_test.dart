import 'package:aistudio/core/dhamma_offline.dart';
import 'package:aistudio/ui/dhamma_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the preview draws without a photo and with the safe-zone guide', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 320,
          height: 180,
          child: CustomPaint(painter: DhammaCardPainter(const DhammaCardSpec(title: 'Metta Sutta', speaker: 'Sayadaw', footer: 'Channel'), null, safeZone: true)),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the picture becomes a PNG of the chosen size', (tester) async {
    final bytes = await tester.runAsync(() => renderDhammaCardPng(const DhammaCardSpec(title: 'A very long title ' * 12, speaker: 'S', shape: DhammaShape.tall), null));
    expect(bytes, isNotNull);
    // PNG signature.
    expect(bytes!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
    // IHDR width / height (big endian) at bytes 16..23.
    int be(int i) => (bytes[i] << 24) | (bytes[i + 1] << 16) | (bytes[i + 2] << 8) | bytes[i + 3];
    expect(be(16), 720);
    expect(be(20), 1280);
  });
}
