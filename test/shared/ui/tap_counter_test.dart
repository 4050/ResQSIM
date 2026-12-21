import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/shared/ui/tap_counter.dart';

Duration ms(int v) => Duration(milliseconds: v);

void main() {
  test('three quick taps trigger', () {
    final c = TapCounter();
    expect(c.tap(ms(0)), isFalse);
    expect(c.tap(ms(200)), isFalse);
    expect(c.tap(ms(400)), isTrue);
  });

  test('slow taps do not trigger', () {
    final c = TapCounter();
    expect(c.tap(ms(0)), isFalse);
    expect(c.tap(ms(600)), isFalse);
    expect(c.tap(ms(1200)), isFalse); // first tap is outside the window
    expect(c.tap(ms(1300)), isTrue);
  });

  test('counter starts over after triggering', () {
    final c = TapCounter();
    c.tap(ms(0));
    c.tap(ms(100));
    expect(c.tap(ms(200)), isTrue);
    expect(c.tap(ms(300)), isFalse);
  });
}
