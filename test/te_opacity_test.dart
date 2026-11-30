import 'package:aistudio/core/te_compile.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> p(String kind, [Object? opacity]) => {
      'kind': kind,
      'x': 0.5,
      'y': 0.5,
      'size': 0.2,
      'color': 0xFFFFFFFF,
      'text': 'hi',
      if (opacity != null) 'opacity': opacity,
    };

void main() {
  test('no opacity means normal and nothing extra goes to the render', () {
    final m = motionFromParams(p('label'))!;
    expect(m.opacity, 1.0);
    expect(m.toJson().containsKey('a'), isFalse);
  });

  test('opacity below 1 goes to the render as "a"', () {
    final m = motionFromParams(p('box', 0.4))!;
    expect(m.opacity, 0.4);
    expect(m.toJson()['a'], 0.4);
  });

  test('opacity 0 is kept (invisible), out of range is clamped, odd values mean normal', () {
    expect(motionFromParams(p('label', 0))!.opacity, 0.0);
    expect(motionFromParams(p('label', 5))!.opacity, 1.0);
    expect(motionFromParams(p('label', -2))!.opacity, 0.0);
    expect(motionFromParams(p('label', 'x'))!.opacity, 1.0);
    expect(motionFromParams(p('label', double.nan))!.opacity, 1.0);
  });

  test('opacity survives withTime and is rounded in the render JSON', () {
    final m = motionFromParams(p('arrow', 0.3333))!.withTime(100, 900);
    expect(m.opacity, closeTo(0.3333, 1e-9));
    expect(m.toJson()['a'], 0.33);
  });
}
