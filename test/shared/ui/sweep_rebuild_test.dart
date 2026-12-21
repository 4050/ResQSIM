import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/shared/ui/sweep_trace.dart';

void main() {
  testWidgets('keep the path across parent refreshes and detach replaced buffers', (tester) async {
    final live = SweepBuffer(length: 1500);
    final frozen = live.snapshot();
    addTearDown(live.dispose);
    addTearDown(frozen.dispose);
    const green = Color(0xff00ff00);
    const blue = Color(0xff0000ff);
    Future<SweepPainter> showTrace(SweepBuffer buffer, Color color, String label) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SweepTrace(buffer: buffer, color: color, label: label),
        ),
      );
      return tester.widget<CustomPaint>(find.byType(CustomPaint)).painter! as SweepPainter;
    }

    final first = await showTrace(live, green, 'I');
    expect(await showTrace(live, green, 'II'), same(first));
    expect(find.text('II'), findsOneWidget);
    final recolored = await showTrace(live, blue, 'II');
    expect(recolored.color, blue);
    expect(recolored, isNot(same(first)));
    final paused = await showTrace(frozen, blue, 'II');
    expect(paused.buffer, same(frozen));
    live
      ..push(1)
      ..commit();
    expect(tester.binding.hasScheduledFrame, isFalse);
    frozen
      ..push(1)
      ..commit();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump();
  });
}
