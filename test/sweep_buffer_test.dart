import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/state/sweep_buffer.dart';

void main() {
  test('empty frames stay quiet and full wraps, clears and resizes publish once', () {
    final buffer = SweepBuffer(length: 2);
    addTearDown(buffer.dispose);
    var calls = 0;
    buffer.addListener(() => calls++);
    buffer.commit();
    expect(calls, 0);
    buffer
      ..push(1)
      ..push(0)
      ..commit()
      ..commit();
    expect(calls, 1);
    buffer
      ..push(1)
      ..clear()
      ..commit();
    expect(calls, 2);
    buffer
      ..resize(4)
      ..commit();
    expect(calls, 3);
  });

  test('writes samples left to right and wraps around', () {
    final b = SweepBuffer(length: 4);
    for (final v in [0.1, 0.2, 0.3]) {
      b.push(v);
    }
    expect(b.writeIndex, 3);
    expect(b.filledOnce, isFalse);

    b.push(0.4);
    expect(b.writeIndex, 0);
    expect(b.filledOnce, isTrue);

    b.push(0.5);
    expect(b.values[0], closeTo(0.5, 1e-6));
    expect(b.values[1], closeTo(0.2, 1e-6));
  });

  test('commit notifies listeners once', () {
    final b = SweepBuffer(length: 4);
    var calls = 0;
    b.addListener(() => calls++);
    b.push(1);
    b.push(2);
    expect(calls, 0);
    b.commit();
    expect(calls, 1);
  });

  test('values outside min..max are clamped to the edge', () {
    final b = SweepBuffer(length: 4, min: 0, max: 60);
    b.push(100);
    b.push(-5);
    expect(b.values[0], 60);
    expect(b.values[1], 0);
  });
}
