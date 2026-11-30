import 'package:aistudio/core/transformative_plan.dart';
import 'package:aistudio/ui/te_inline_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

TransformOp _op(OpStatus st) => TransformOp(
      id: 'a',
      tool: TransformTool.mirrorFlip,
      startMs: 6600,
      endMs: 11600,
      params: const {'horizontal': true},
      status: st,
    );

Widget _host(TransformOp op, {required bool compact, List<TransformOp>? log, List<OpStatus>? statuses}) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: TeInlineEditor(
            op: op,
            posMs: 7000,
            compact: compact,
            onChange: (o, save) => log?.add(o),
            onStatus: (s) => statuses?.add(s),
            onDelete: () {},
            onClose: () {},
            onDetails: () {},
          ),
        ),
      ),
    );

void main() {
  testWidgets('compact drawer: no title, status word, explanation or button row; controls still work', (t) async {
    final log = <TransformOp>[];
    await t.pumpWidget(_host(_op(OpStatus.approved), compact: true, log: log));
    expect(find.textContaining('Mirror / Flip'), findsNothing);
    expect(find.text('ခွင့်ပြုပြီး'), findsNothing);
    expect(find.textContaining('လှန်ပြမယ်'), findsNothing);
    expect(find.text('အသေးစိတ်'), findsNothing);
    expect(find.text('ပယ်'), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    expect(find.byType(Card), findsNothing);
    // the controls are still there and still change the effect
    expect(find.text('စချိန် ← ဒီနေရာ'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(2));
    await t.tap(find.text('အပေါ်-အောက်'));
    await t.pump();
    expect(log.last.params['vertical'], true);
    await t.tap(find.text('စချိန် ← ဒီနေရာ'));
    await t.pump();
    expect(log.last.startMs, 7000);
  });

  testWidgets('compact: an effect that still waits for approval keeps one approve button', (t) async {
    final st = <OpStatus>[];
    await t.pumpWidget(_host(_op(OpStatus.proposed), compact: true, statuses: st));
    await t.tap(find.text('ခွင့်ပြု'));
    expect(st, [OpStatus.approved]);
  });

  testWidgets('the normal (non-compact) editor keeps its title, status and buttons', (t) async {
    // A freeze-frame op has no switches (a switch inside the old card trips a Flutter debug assertion in tests only).
    const op = TransformOp(id: 'b', tool: TransformTool.freezeFrame, startMs: 1000, endMs: 1000, status: OpStatus.approved);
    await t.pumpWidget(_host(op, compact: false));
    expect(find.text('ခွင့်ပြုပြီး'), findsOneWidget);
    expect(find.text('အသေးစိတ်'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
  });
}
