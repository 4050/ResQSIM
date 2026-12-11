import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/l10n/strings.dart';

void main() {
  const en = EnStrings();

  test('every English string is non-empty', () {
    for (final e in en.all.entries) {
      expect(e.value.trim(), isNotEmpty, reason: e.key);
    }
  });

  test('English strings contain no Cyrillic', () {
    final cyrillic = RegExp('[Ѐ-ӿ]');
    for (final e in en.all.entries) {
      expect(cyrillic.hasMatch(e.value), isFalse, reason: e.key);
    }
  });

  test('simulation label says it is a simulation', () {
    expect(en.simulationLabel, contains('SIMULATION'));
  });

  test('current language is English', () {
    expect(strings.code, 'en');
  });
}
