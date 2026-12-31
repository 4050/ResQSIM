import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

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

  test('strings only use characters available in the bundled Roboto font', () {
    // Printable ASCII plus the few symbols checked against Roboto's cmap.
    final allowed = RegExp(r'^[\x20-\x7E·−…]*$');
    for (final e in en.all.entries) {
      expect(allowed.hasMatch(e.value), isTrue, reason: '${e.key}: ${e.value}');
    }
  });

  test('durations are formatted for the transition picker', () {
    expect(en.duration(Duration.zero), 'now');
    expect(en.duration(const Duration(seconds: 10)), '10 s');
    expect(en.duration(const Duration(minutes: 1)), '1 min');
    expect(en.duration(const Duration(seconds: 90)), '1 min 30 s');
  });

  test('every vital has a distinct name', () {
    final names = Vital.values.map(en.vitalName).toSet();
    expect(names.length, Vital.values.length);
  });

  test('ventilator settings and readings have distinct names', () {
    expect(VentSetting.values.map(en.ventSettingName).toSet().length, VentSetting.values.length);
    expect(VentReading.values.map(en.ventReadingName).toSet().length, VentReading.values.length);
    expect(en.ventReadingValue(VentReading.ieRatio, '2.0'), '1:2.0');
    expect(en.ventReadingValue(VentReading.peakPressure, '20'), '20');
  });
}
