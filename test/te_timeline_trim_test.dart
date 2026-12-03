import 'package:aistudio/core/timeline.dart';
import 'package:aistudio/core/transformative_plan.dart';
import 'package:aistudio/ui/te_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<List<Object>>> drive(WidgetTester tester, {required bool left, required double dx}) async {
    final calls = <List<Object>>[];
    String? selected;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SizedBox(
            width: 400,
            child: TeTimeline(
              durMs: 20000,
              posMs: 0,
              playing: false,
              ops: const [],
              subs: const [],
              pieces: const [VideoPiece(2000, 12000)],
              selectedId: selected,
              onSeek: (_) {},
              onSelect: (id) => setState(() => selected = id.isEmpty ? null : id),
              onTrim: (i, s, e, save) => calls.add([i, s, e, save]),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    // The video piece is a block labelled "Video 1": tapping it selects it and shows the two edge grips.
    await tester.tap(find.text('Video 1'));
    await tester.pump();
    await tester.drag(find.byKey(ValueKey(left ? 'piece-grip-left' : 'piece-grip-right')), Offset(dx, 0));
    await tester.pump();
    return calls;
  }

  testWidgets('selecting a video piece and dragging its right edge asks for a shorter piece', (tester) async {
    final calls = await drive(tester, left: false, dx: -60); // 60 px = 2 s at 30 px/s
    expect(calls, isNotEmpty);
    expect(calls.last[3], true); // saved when the finger lifts
    expect(calls.last[0], 0);
    expect(calls.last[1], 2000); // the start is not touched
    expect(calls.last[2] as int, lessThan(12000)); // the end moved in
    expect(calls.last[2] as int, greaterThan(2200));
  });

  testWidgets('dragging the left edge outward gives back video before the piece', (tester) async {
    final calls = await drive(tester, left: true, dx: -30);
    expect(calls, isNotEmpty);
    expect(calls.last[1] as int, lessThan(2000));
    expect(calls.last[1] as int, greaterThanOrEqualTo(0));
    expect(calls.last[2], 12000); // the end is not touched
  });

  testWidgets('a selected effect can be dragged to another time and keeps its length', (tester) async {
    final calls = <List<Object>>[];
    String? selected;
    const op = TransformOp(id: 'a', tool: TransformTool.motionGraphics, startMs: 1000, endMs: 4000, params: {'kind': 'box'});
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SizedBox(
            width: 400,
            child: TeTimeline(
              durMs: 20000,
              posMs: 0,
              playing: false,
              ops: const [op],
              subs: const [],
              pieces: const [VideoPiece(0, 20000)],
              selectedId: selected,
              onSeek: (_) {},
              onSelect: (id) => setState(() => selected = id.isEmpty ? null : id),
              onResize: (o, s, e, save) => calls.add([s, e, save]),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('Box'));
    await tester.pump();
    await tester.drag(find.text('Box'), const Offset(90, 0)); // 90 px = 3 s at 30 px/s
    await tester.pump();
    expect(calls, isNotEmpty);
    expect(calls.last[2], true);
    final s = calls.last[0] as int;
    final e = calls.last[1] as int;
    expect(e - s, 3000); // same length
    expect(s, greaterThan(2000)); // moved later
  });

  testWidgets('an effect that covers the whole video is not drawn on the timeline', (tester) async {
    const shown = TransformOp(id: 'a', tool: TransformTool.motionGraphics, startMs: 1000, endMs: 4000, params: {'kind': 'box'});
    const whole = TransformOp(id: 'b', tool: TransformTool.motionGraphics, startMs: 0, endMs: 20000, params: {'kind': 'circle', 'whole': true});
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          child: TeTimeline(
            durMs: 20000,
            posMs: 0,
            playing: false,
            ops: [shown, whole],
            subs: [],
            pieces: [VideoPiece(0, 20000)],
            selectedId: null,
            onSeek: _noSeek,
            onSelect: _noSelect,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Box'), findsOneWidget);
    expect(find.text('Circle'), findsNothing);
  });
}

void _noSeek(int _) {}
void _noSelect(String _) {}
