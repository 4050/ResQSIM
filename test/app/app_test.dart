import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/app/resqsim_app.dart';
import 'package:resqsim/engine/patient.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/shared/ui/controls.dart';

const _frame = Duration(milliseconds: 16);

/// Fake time for the corner tap detection, advanced together with pumps.
var _now = Duration.zero;

Future<void> _wait(WidgetTester tester, Duration d) async {
  _now += d;
  await tester.pump(d);
}

Future<void> _pumpApp(WidgetTester tester) async {
  _now = Duration.zero;
  tester.view.physicalSize = const Size(1366, 1024);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ResQSimApp(clock: () => _now));
  await tester.pump(_frame);
  await tester.tap(find.byKey(const Key('role.monitor')));
  await tester.pump(_frame);
}

Future<void> _pumpInstructor(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1366, 1024);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ResQSimApp());
  await tester.pump(_frame);
  await tester.tap(find.byKey(const Key('role.instructor')));
  await tester.pump(_frame);
}

Future<void> _openPanel(WidgetTester tester) async {
  final corner = find.byKey(const Key('panelCorner'));
  for (var i = 0; i < 3; i++) {
    await tester.tap(corner);
    await _wait(tester, const Duration(milliseconds: 100));
  }
}

String _text(WidgetTester tester, String key) => (tester.widget(find.byKey(Key(key))) as Text).data!;

void main() {
  testWidgets('landscape trace controls preserve drafts and distinguish local display from student sensors', (
    tester,
  ) async {
    await _pumpInstructor(tester);
    Future<void> tap(String id) async {
      final item = find.byKey(Key(id));
      expect(item.hitTestable(), findsOneWidget, reason: id);
      await tester.tap(item);
      await tester.pump(_frame);
      await tester.pump(_frame);
    }

    for (final size in [const Size(1366, 1024), const Size(1024, 768), const Size(980, 640)]) {
      tester.view.physicalSize = size;
      await tester.pump(_frame);
      await tap('plus.heartRate');
      await tap('trace.etco2');
      await tap('capno.cleft');
      await tap('plus.etco2');
      await tap('trace.spo2');
      await tap('fault.perfusion');
      await tap('trace.heartRate');
      await tap('fault.electrode');
      await tap('trace.close');
      expect(_text(tester, 'current.heartRate'), '75');
      expect(_text(tester, 'pending.heartRate'), '76');
      expect(_text(tester, 'pending.etco2'), '39');
      await tap('sensors');
      await tap('student.capnoOff');
      await tap('student.capnoOff');
      await tap('sensors');
      await tap('discard');
      expect(_text(tester, 'pending.heartRate'), '75');
      expect(_text(tester, 'pending.etco2'), '38');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('vertical scales stage a batch until Apply on a landscape tablet', (tester) async {
    await _pumpInstructor(tester);
    tester.view.physicalSize = const Size(1024, 768);
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('edit.heartRate')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('rate.40')));
    await tester.pump(_frame);
    expect(_text(tester, 'pending.heartRate'), '40');
    expect(_text(tester, 'current.heartRate'), '75');
    final scale = find.byKey(const Key('scale.heartRate'));
    await tester.drag(scale, const Offset(0, -40));
    await tester.pump(_frame);
    final target = _text(tester, 'pending.heartRate');
    expect(int.parse(target), greaterThan(75));
    await tester.tap(find.byKey(const Key('scale.spo2')));
    await tester.pump(_frame);
    expect(_text(tester, 'pending.spo2'), '75');
    expect(_text(tester, 'current.heartRate'), '75');
    expect(_text(tester, 'current.spo2'), '98');
    await tester.tap(find.byKey(const Key('over.0')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('apply')));
    await tester.pump(_frame);
    expect(_text(tester, 'current.heartRate'), target);
    expect(_text(tester, 'current.spo2'), '75');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('instructor toggles student sensors while live targets remain available', (tester) async {
    await _pumpInstructor(tester);
    Future<void> tap(String id) async {
      final button = find.byKey(Key(id));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump(_frame);
      await tester.pump(_frame);
    }

    await tap('inline.heartRate');
    await tap('inline.etco2');
    await tap('inline.respRate');
    expect(find.text(strings.noValue), findsNWidgets(3));
    await tap('nav.patient');
    expect(_text(tester, 'current.heartRate'), '75');
    expect(find.byKey(const Key('nav.scenario')), findsNothing);
    expect(find.text(strings.scenario), findsNothing);
    await tap('presets');
    await tap('capno.sharkFin');
    expect(tester.widget<AppButton>(find.byKey(const Key('capno.sharkFin'))).selected, isTrue);
    expect(tester.widget<AppButton>(find.byKey(const Key('capno.normal'))).selected, isFalse);
    await tap('student.ecgOff');
    await tap('student.capnoOff');
    expect(find.text(strings.noValue), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Focus, mirror and navigation preserve staged changes until Apply', (tester) async {
    await _pumpInstructor(tester);
    Future<void> tap(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pump(_frame);
    }

    await tap('plus.heartRate');
    await tap('nav.devices');
    await tap('mirror');
    await tap('nav.timeline');
    await tap('nav.patient');
    expect(tester.getCenter(find.byKey(const Key('plus.heartRate'))).dx, lessThan(683));
    await tap('edit.heartRate');
    await tap('digit.9');
    await tap('focus');
    await tap('digit.8');
    await tap('stageNumber');
    expect(_text(tester, 'pending.heartRate'), '98');
    await tap('discard');
    await tap('plus.heartRate');
    expect(find.byKey(const Key('nav.devices')), findsNothing);
    expect(_text(tester, 'pending.heartRate'), '76');
    await tap('focus.deterioration');
    expect(_text(tester, 'current.heartRate'), '75');
    await tap('focus');
    expect(_text(tester, 'pending.heartRate'), '130');
    await tap('over.0');
    await tap('apply');
    expect(_text(tester, 'current.heartRate'), '130');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Presets and numeric input stage together, then Undo restores the monitor', (tester) async {
    await _pumpInstructor(tester);
    Future<void> tap(String key) async {
      final item = find.byKey(Key(key));
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pump(_frame);
    }

    expect(find.byKey(const Key('changes.preview')), findsNothing);
    await tap('presets');
    for (final (id, hr) in [('arrest', '0'), ('rosc', '110'), ('deterioration', '130'), ('stable', '75')]) {
      await tap('preset.$id');
      expect(_text(tester, 'pending.heartRate'), hr);
      expect(_text(tester, 'current.heartRate'), '75');
      await tap('presets');
    }
    await tap('preset.lowBp');
    expect(_text(tester, 'changes.systolic'), endsWith('to 80'));
    expect(_text(tester, 'changes.diastolic'), endsWith('to 45'));
    await tap('discard');
    expect(find.byKey(const Key('changes.preview')), findsNothing);
    await tap('presets');
    await tap('preset.desat');
    expect(_text(tester, 'current.spo2'), '98');
    expect(_text(tester, 'pending.spo2'), '82');
    await tap('edit.heartRate');
    for (final d in [1, 3, 5]) {
      await tap('digit.$d');
    }
    await tap('stageNumber');
    await tap('over.5');
    await tap('over.15');
    expect(_text(tester, 'changes.duration'), strings.duration(const Duration(seconds: 15)));
    expect(_text(tester, 'changes.spo2'), endsWith('98 to 82'));
    expect(_text(tester, 'changes.heartRate'), endsWith('75 to 135'));
    expect(find.byKey(const Key('changes.systolic')), findsNothing);
    await tap('over.0');
    await tap('apply');
    expect(find.byKey(const Key('changes.preview')), findsNothing);
    expect(_text(tester, 'current.heartRate'), '135');
    expect(_text(tester, 'current.spo2'), '82');
    await tap('undo');
    expect(_text(tester, 'current.heartRate'), '75');
    expect(_text(tester, 'current.spo2'), '98');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('role picker displays the branded asset on tablet and narrow screens', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final width in [1024.0, 375.0]) {
      tester.view.physicalSize = Size(width, 768);
      await tester.pumpWidget(const ResQSimApp());
      await tester.pump(_frame);
      final logo = find.image(const AssetImage('resqsim.png'));
      expect(logo, findsOneWidget);
      expect(tester.widget<Image>(logo).semanticLabel, strings.brand);
      expect(find.byKey(const Key('role.monitor')), findsOneWidget);
    }
  });

  testWidgets('Discard restores targets without applying a draft', (tester) async {
    await _pumpInstructor(tester);
    await tester.tap(find.byKey(const Key('plus.heartRate')));
    await tester.pump(_frame);
    expect(_text(tester, 'pending.heartRate'), '76');
    await tester.tap(find.byKey(const Key('discard')));
    await tester.pump(_frame);
    expect(_text(tester, 'pending.heartRate'), '75');
    expect(_text(tester, 'current.heartRate'), '75');
    expect(find.text(strings.logEmpty), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Rotation keeps edits and leaves pause and apply within reach', (tester) async {
    tester.view.physicalSize = const Size(768, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ResQSimApp());
    await tester.pump(_frame);
    await tester.ensureVisible(find.byKey(const Key('role.instructor')));
    await tester.tap(find.byKey(const Key('role.instructor')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('plus.heartRate')));
    await tester.pump(_frame);
    tester.view.physicalSize = const Size(1024, 768);
    await tester.pump(_frame);
    expect(_text(tester, 'pending.heartRate'), '76');
    await tester.drag(find.byKey(const Key('instructorScroll')), const Offset(0, -250));
    await tester.pump(_frame);
    expect(find.byKey(const Key('pause')).hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('apply')).hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('monitor shows the simulation label and all five vital signs', (tester) async {
    await _pumpApp(tester);
    expect(find.text(strings.simulationLabel), findsOneWidget);
    for (final label in [strings.heartRate, strings.spo2, strings.nibp, strings.respRate, strings.etco2]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.byKey(const Key('native.monitor')), findsOneWidget);
    expect(find.text(strings.noValue), findsOneWidget);
    await tester.tap(find.byKey(const Key('measureBp')));
    for (var i = 0; i < 82; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('120/80'), findsOneWidget);
    expect(find.text(strings.instructorTitle), findsNothing);
  });

  testWidgets('triple tap in the corner opens the panel, Close hides it', (tester) async {
    await _pumpApp(tester);
    // Two taps, then a pause: not a triple tap.
    await tester.tap(find.byKey(const Key('panelCorner')));
    await _wait(tester, const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('panelCorner')));
    await _wait(tester, const Duration(seconds: 2));
    expect(find.text(strings.instructorTitle), findsNothing);

    await _openPanel(tester);
    expect(find.text(strings.instructorTitle), findsOneWidget);

    await tester.tap(find.text(strings.close));
    await tester.pump(_frame);
    expect(find.text(strings.instructorTitle), findsNothing);
  });

  testWidgets('changing a value and applying it updates the monitor', (tester) async {
    await _pumpApp(tester);
    await _openPanel(tester);

    await tester.tap(find.byKey(const Key('over.0')));
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const Key('plus.heartRate')));
    }
    await tester.pump(_frame);
    expect(_text(tester, 'pending.heartRate'), '80');
    expect(_text(tester, 'current.heartRate'), '75');

    await tester.tap(find.byKey(const Key('apply')));
    await tester.pump(_frame);
    expect(_text(tester, 'current.heartRate'), '80');
    expect(find.text('80'), findsWidgets); // big number on the monitor too
    expect(find.textContaining(strings.vitalName(Vital.heartRate)), findsWidgets);
  });

  testWidgets('pause shows PAUSED on the monitor and stops the clock', (tester) async {
    await _pumpApp(tester);
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('pause')));
    await tester.pump(_frame);
    // On the students' monitor and on the instructor's mirror.
    expect(find.text(strings.paused), findsNWidgets(2));
    final clock = _text(tester, 'clock');
    await tester.pump(const Duration(seconds: 3));
    expect(_text(tester, 'clock'), clock);

    await tester.tap(find.byKey(const Key('pause')));
    await tester.pump(_frame);
    expect(find.text(strings.paused), findsNothing);
  });

  testWidgets('a note is saved to the log with the time Note was pressed', (tester) async {
    await _pumpApp(tester);
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('note')));
    await tester.pump(_frame);
    await tester.enterText(find.byKey(const Key('noteField')), 'Started compressions');
    await tester.tap(find.byKey(const Key('saveNote')));
    await tester.pump(_frame);
    expect(find.textContaining(strings.logNote('Started compressions')), findsOneWidget);
  });

  testWidgets('new session clears the log', (tester) async {
    await _pumpApp(tester);
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('pause')));
    await tester.pump(_frame);
    expect(find.text(strings.logEmpty), findsNothing);
    await tester.tap(find.byKey(const Key('reset')));
    await tester.pump(_frame);
    expect(find.text(strings.logEmpty), findsOneWidget);
    expect(find.text(strings.paused), findsNothing);
  });

  testWidgets('the instructor panel mirrors the monitor', (tester) async {
    await _pumpApp(tester);
    await _openPanel(tester);
    expect(find.byKey(const Key('miniMonitor')), findsOneWidget);
    expect(_text(tester, 'mini.hr'), '75');
    expect(_text(tester, 'mini.nibp'), '120/80');

    await tester.tap(find.byKey(const Key('over.0')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('minus.spo2')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('apply')));
    await tester.pump(_frame);
    expect(_text(tester, 'mini.spo2'), '97');
  });

  testWidgets('launch screen offers both roles', (tester) async {
    tester.view.physicalSize = const Size(1366, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ResQSimApp());
    await tester.pump(_frame);
    expect(find.text(strings.simulationLabel), findsOneWidget);
    expect(find.text(strings.roleMonitor), findsOneWidget);
    expect(find.text(strings.roleInstructor), findsOneWidget);
    expect(find.text(strings.heartRate), findsNothing);
  });

  testWidgets('instructor tablet shows the monitor and the panel side by side', (tester) async {
    await _pumpInstructor(tester);
    expect(find.byKey(const Key('instructorPanel')), findsOneWidget);
    expect(find.byKey(const Key('panelCorner')), findsNothing);
    expect(find.byKey(const Key('miniMonitor')), findsNothing);
    expect(find.text(strings.close), findsNothing);
    expect(find.text(strings.simulationLabel), findsOneWidget);

    await tester.tap(find.byKey(const Key('over.0')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('plus.respRate')));
    await tester.pump(_frame);
    await tester.tap(find.byKey(const Key('apply')));
    await tester.pump(_frame);
    expect(_text(tester, 'current.respRate'), '15');
    expect(find.text('15'), findsWidgets); // monitor number
  });

  testWidgets('Change role returns to the launch screen', (tester) async {
    await _pumpInstructor(tester);
    await tester.tap(find.byKey(const Key('changeRole')));
    await tester.pump(_frame);
    expect(find.text(strings.roleTitle), findsOneWidget);

    await tester.tap(find.byKey(const Key('role.monitor')));
    await tester.pump(_frame);
    await _openPanel(tester);
    await tester.tap(find.byKey(const Key('changeRole')));
    await tester.pump(_frame);
    expect(find.text(strings.roleTitle), findsOneWidget);
  });
}
