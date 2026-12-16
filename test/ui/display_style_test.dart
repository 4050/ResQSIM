import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/main.dart';
import 'package:resqsim/platform/platform.dart';
import 'package:resqsim/ui/sweep_trace.dart';

void main() {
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
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(ResQSimApp(browser: browser));
      await tap('role.$role');
      expect(find.byType(SweepTrace), findsNWidgets(3));
      if (role == 'ventilator') {
        expect(find.byKey(const Key('transport.charts')), findsOneWidget);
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
