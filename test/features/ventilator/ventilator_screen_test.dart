import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/app/resqsim_app.dart';
import 'package:resqsim/engine/vent_alarms.dart';
import 'package:resqsim/engine/vent_audio.dart';
import 'package:resqsim/engine/ventilator.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/state/ventilator_controller.dart';

const _frame = Duration(milliseconds: 16);

var _now = Duration.zero;

Future<void> _wait(WidgetTester tester, Duration d) async {
  _now += d;
  await tester.pump(d);
}

/// Pumps frames for [seconds] of simulated time.
Future<void> _run(WidgetTester tester, double seconds) async {
  final frames = (seconds * 1000 / _frame.inMilliseconds).round();
  for (var i = 0; i < frames; i++) {
    await _wait(tester, _frame);
  }
}

Future<void> _pumpVentilator(WidgetTester tester) async {
  _now = Duration.zero;
  tester.view.physicalSize = const Size(1366, 1024);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ResQSimApp(clock: () => _now));
  await tester.pump(_frame);
  await tester.tap(find.byKey(const Key('role.ventilator')));
  await tester.pump(_frame);
}

Future<void> _openPanel(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.tap(find.byKey(const Key('panelCorner')));
    await _wait(tester, const Duration(milliseconds: 100));
  }
}

String _text(WidgetTester tester, String key) => (tester.widget(find.byKey(Key(key))) as Text).data!;

void main() {
  test('Alarm sequences stop on mute and a higher priority alarm starts immediately', () {
    final audio = VentAudio();
    expect(VentTone.select({}), isNull);
    expect(VentTone.select({VentAlarm.lowMinute}), VentTone.volume);
    expect(VentTone.select({VentAlarm.lowVolume, VentAlarm.disconnect}), VentTone.circuit);
    expect(audio.tick(Duration.zero, VentTone.pressure), 730);
    expect(audio.tick(const Duration(milliseconds: 100), VentTone.pressure), isNull);
    expect(audio.tick(const Duration(milliseconds: 190), VentTone.pressure), 980);
    expect(audio.tick(const Duration(milliseconds: 210), VentTone.circuit), 1050);
    expect(audio.tick(const Duration(milliseconds: 400), null), isNull);
    expect(audio.tick(const Duration(milliseconds: 410), VentTone.circuit), 1050);
  });

  test('Audio flow follows inspiration and expiration', () {
    final c = VentilatorController();
    addTearDown(c.dispose);
    final flow = <double>[];
    for (int i = 0; i < 100; i++) {
      c.advance(const Duration(milliseconds: 50));
      flow.add(c.ventilator.currentFlow);
    }
    expect(flow.any((v) => v > 0), isTrue);
    expect(flow.any((v) => v < 0), isTrue);
  });

  testWidgets('Airflow can be silenced separately from alarms', (tester) async {
    await _pumpVentilator(tester);
    for (final size in [const Size(1024, 768), const Size(768, 1024)]) {
      tester.view.physicalSize = size;
      await tester.pump(_frame);
      await tester.tap(find.byKey(const Key('vent.sound')));
      await tester.pump(_frame);
      await tester.tap(find.byKey(const Key('vent.airflow')));
      await tester.pump(_frame);
      expect(find.text(strings.soundOn), findsOneWidget);
      await tester.tap(find.byKey(const Key('vent.sound')));
      await tester.pump(_frame);
      expect(find.byKey(const Key('vent.airflow')), findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
  });

  group('VentilatorController', () {
    test('draft settings reach the machine only on confirm', () {
      final c = VentilatorController();
      addTearDown(c.dispose);
      c.editSetting(VentSetting.peep, 3);
      expect(c.draft[VentSetting.peep], 8);
      expect(c.active[VentSetting.peep], 5);
      expect(c.hasDraft, isTrue);
      c.confirm();
      expect(c.active[VentSetting.peep], 8);
      expect(c.hasDraft, isFalse);
    });

    test('discarding the draft restores the active settings', () {
      final c = VentilatorController();
      addTearDown(c.dispose);
      c.editMode(VentMode.pcCmv);
      c.editSetting(VentSetting.rate, -2);
      c.discardDraft();
      expect(c.draft, c.active);
      expect(c.active.mode, VentMode.vcCmv);
    });

    test('advance fills the three waveform buffers and stops while paused', () {
      final c = VentilatorController();
      addTearDown(c.dispose);
      c.advance(const Duration(seconds: 1));
      expect(c.pressure.writeIndex, c.sampleRate);
      expect(c.flow.writeIndex, c.sampleRate);
      expect(c.volume.writeIndex, c.sampleRate);
      c.togglePause();
      c.advance(const Duration(seconds: 1));
      expect(c.pressure.writeIndex, c.sampleRate);
    });

    test('instructor lung changes take effect at once; reset restores defaults', () {
      final c = VentilatorController();
      addTearDown(c.dispose);
      c.setLung(LungParam.compliance, 20.4);
      expect(c.lung.compliance, 20);
      c.editSetting(VentSetting.peep, 1);
      c.reset();
      expect(c.lung, Lung.initial());
      expect(c.draft, VentSettings.initial());
    });
  });

  group('ventilator role', () {
    testWidgets('role picker offers the ventilator', (tester) async {
      tester.view.physicalSize = const Size(1366, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ResQSimApp());
      await tester.pump(_frame);
      expect(find.text(strings.roleVentilator), findsOneWidget);
    });

    testWidgets('shows the simulation label, curves and readings, no panel', (tester) async {
      await _pumpVentilator(tester);
      expect(find.text(strings.simulationLabel), findsOneWidget);
      for (final label in [strings.pressureTrace, strings.flowTrace, strings.volumeTrace]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(_text(tester, 'vent.activeMode'), 'VC-CMV');
      expect(_text(tester, 'vent.reading.peakPressure'), strings.noValue);
      expect(find.byKey(const Key('lungPanel')), findsNothing);
    });

    testWidgets('measured values appear after the first breath', (tester) async {
      await _pumpVentilator(tester);
      await _run(tester, 10);
      // Defaults: Vt 500, Ti 1 s, C 50, R 10, PEEP 5 -> Ppeak 20, Pplat 15.
      expect(_text(tester, 'vent.reading.peakPressure'), '20');
      expect(_text(tester, 'vent.reading.plateauPressure'), '15');
      expect(_text(tester, 'vent.reading.exhaledVolume'), '500');
      expect(_text(tester, 'vent.reading.peep'), '5');
      expect(_text(tester, 'vent.reading.fio2'), '40');
    });

    testWidgets('a setting changes only after Confirm', (tester) async {
      await _pumpVentilator(tester);
      await tester.tap(find.byKey(const Key('vent.plus.tidalVolume')));
      await tester.pump(_frame);
      expect(_text(tester, 'vent.setting.tidalVolume'), '510');
      await tester.tap(find.byKey(const Key('vent.cancel')));
      await tester.pump(_frame);
      expect(_text(tester, 'vent.setting.tidalVolume'), '500');

      for (var i = 0; i < 10; i++) {
        await tester.tap(find.byKey(const Key('vent.minus.tidalVolume')));
        await tester.pump(_frame);
      }
      await tester.tap(find.byKey(const Key('vent.confirm')));
      await _run(tester, 10);
      expect(_text(tester, 'vent.reading.exhaledVolume'), '400');
    });

    testWidgets('switching to PC shows Pinsp instead of Vt', (tester) async {
      await _pumpVentilator(tester);
      expect(find.byKey(const Key('vent.setting.inspPressure')), findsNothing);
      await tester.tap(find.byKey(const Key('vent.mode.pcCmv')));
      await tester.pump(_frame);
      expect(find.byKey(const Key('vent.setting.inspPressure')), findsOneWidget);
      expect(find.byKey(const Key('vent.setting.tidalVolume')), findsNothing);
      // Still VC until confirmed.
      expect(_text(tester, 'vent.activeMode'), 'VC-CMV');
      await tester.tap(find.byKey(const Key('vent.confirm')));
      await tester.pump(_frame);
      expect(_text(tester, 'vent.activeMode'), 'PC-CMV');
      await _run(tester, 10);
      // Pinsp 15 above PEEP 5.
      expect(_text(tester, 'vent.reading.peakPressure'), '20');
    });

    testWidgets('hidden panel: triple tap opens it, compliance changes the plateau', (tester) async {
      await _pumpVentilator(tester);
      await _openPanel(tester);
      expect(find.byKey(const Key('lungPanel')), findsOneWidget);
      expect(_text(tester, 'lung.compliance'), '50');
      for (var i = 0; i < 25; i++) {
        await tester.tap(find.byKey(const Key('lung.minus.compliance')));
        await tester.pump(_frame);
      }
      expect(_text(tester, 'lung.compliance'), '25');
      await _run(tester, 10);
      // Pplat = Vt / C + PEEP = 500 / 25 + 5.
      expect(_text(tester, 'vent.reading.plateauPressure'), '25');
      await tester.tap(find.text(strings.close));
      await tester.pump(_frame);
      expect(find.byKey(const Key('lungPanel')), findsNothing);
    });

    testWidgets('pause freezes the ventilator and shows PAUSED', (tester) async {
      await _pumpVentilator(tester);
      await _openPanel(tester);
      await tester.tap(find.byKey(const Key('vent.pause')));
      await tester.pump(_frame);
      expect(find.text(strings.paused), findsOneWidget);
      final clock = _text(tester, 'vent.clock');
      await _run(tester, 2);
      expect(_text(tester, 'vent.clock'), clock);
      await tester.tap(find.byKey(const Key('vent.pause')));
      await tester.pump(_frame);
      expect(find.text(strings.paused), findsNothing);
    });

    testWidgets('Change role returns to the role picker', (tester) async {
      await _pumpVentilator(tester);
      await _openPanel(tester);
      await tester.tap(find.byKey(const Key('vent.changeRole')));
      await tester.pump(_frame);
      expect(find.text(strings.roleTitle), findsOneWidget);
    });
  });
}
