import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/app/resqsim_app.dart';
import 'package:resqsim/platform/platform.dart';
import 'package:resqsim/shared/ui/sweep_trace.dart';

void main() {
  for (final role in ['monitor', 'ventilator']) {
    testWidgets('Native $role keeps three curves after rotation and Classic stays selectable', (tester) async {
      final browser = Browser();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 768);
      addTearDown(tester.view.reset);
      for (final classic in [false, true]) {
        await tester.pumpWidget(ResQSimApp(browser: browser));
        if (classic) {
          final button = find.byKey(Key(role == 'monitor' ? 'style.classic' : 'style.vent.classic'));
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pump();
        }
        final tile = find.byKey(Key('role.$role'));
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pump();
        for (final size in [const Size(1024, 768), const Size(768, 1024)]) {
          tester.view.physicalSize = size;
          await tester.pump();
          expect(find.byKey(Key('native.$role')), classic ? findsNothing : findsOneWidget);
          expect(find.byType(SweepTrace), findsNWidgets(3));
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('Pulse remembers monitor choice and follows CO2 disconnection after rotation', (tester) async {
    final browser = Browser();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 768);
    addTearDown(tester.view.reset);
    Future<void> tap(String key) async {
      final target = find.byKey(Key(key));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.pumpWidget(ResQSimApp(browser: browser));
    await tap('style.pulse');
    expect(browser.ventTransport, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(ResQSimApp(browser: browser));
    await tap('role.monitor');
    expect(find.byKey(const Key('pulse.display')), findsOneWidget);
    expect(find.byType(SweepTrace), findsNWidgets(3));
    await tap('freeze');
    final frozen = tester.widget<SweepTrace>(find.byType(SweepTrace).first).buffer;
    final index = frozen.writeIndex;
    await tester.pump(const Duration(milliseconds: 100));
    expect(frozen.writeIndex, index);
    await tap('freeze');
    expect(tester.widget<SweepTrace>(find.byType(SweepTrace).first).buffer, isNot(same(frozen)));
    await tap('trends');
    expect(find.text('NIBP history'), findsOneWidget);
    await tap('trends');
    await tap('measureBp');
    tester.view.physicalSize = const Size(768, 1024);
    await tester.pump();
    await tap('sensors');
    await tap('sensor.EtCO2 mmHg');
    await tap('sensors');
    expect(find.byType(SweepTrace), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
  });

  for (final role in ['monitor', 'ventilator', 'instructor']) {
    testWidgets('Transport layout for $role survives restart and rotation', (tester) async {
      final browser = Browser();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 768);
      addTearDown(tester.view.reset);
      Future<void> tap(String key) async {
        final target = find.byKey(Key(key));
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.pumpWidget(ResQSimApp(browser: browser));
      expect(browser.transportStyle, isFalse);
      await tap('style.transport');
      expect(browser.transportStyle, isTrue);
      expect(browser.ventTransport, isFalse);
      if (role == 'ventilator') {
        await tap('style.vent.transport');
        await tap('style.classic');
        expect(browser.ventTransport, isTrue);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(ResQSimApp(browser: browser));
      await tap('role.$role');
      expect(find.byType(SweepTrace), findsNWidgets(3));
      if (role == 'ventilator') {
        expect(find.byKey(const Key('transport.charts')), findsOneWidget);
        await tap('hold.inspiration');
        await tap('hold.inspiration');
        await tap('vent.page.alarms');
        await tap('limit.minus.true');
        expect(find.text('39'), findsOneWidget);
        await tap('vent.page.monitoring');
        expect(find.byKey(const Key('vent.reading.peakPressure')), findsOneWidget);
        await tap('vent.page.loops');
        await tap('vent.page.modes');
        await tap('mode.pick.pcCmv');
        await tap('vent.cancel');
        await tap('vent.standby');
        await tap('vent.stopConfirm');
        await tap('vent.start');
        await tester.drag(find.byKey(const Key('dial.tidalVolume')), const Offset(0, -60));
        await tester.pump();
        expect(find.text('500'), findsNothing);
        await tap('vent.cancel');
        await tap('vent.plus.tidalVolume');
        expect(find.text('510'), findsOneWidget);
        await tap('vent.cancel');
        expect(find.text('500'), findsWidgets);
        await tap('vent.mode.pcCmv');
        await tap('vent.confirm');
        expect(find.byKey(const Key('vent.setting.inspPressure')), findsOneWidget);
      } else {
        expect(find.byKey(const Key('transport.vitals')), findsOneWidget);
      }
      if (role == 'monitor') {
        await tap('measureBp');
        await tap('sensors');
        await tap('lead.iii');
        await tap('sensor.ECG');
        await tap('sweep.3');
        await tap('sensors');
        expect(find.byType(SweepTrace), findsNWidgets(2));
        await tap('sensors');
        await tap('sensor.ECG');
        await tap('sensors');
        expect(find.byType(SweepTrace), findsNWidgets(3));
      }
      tester.view.physicalSize = const Size(768, 1024);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(ResQSimApp(browser: browser));
      await tap('style.classic');
      expect(browser.transportStyle, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
