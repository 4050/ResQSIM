import 'package:flutter/widgets.dart';

/// A local preference, independent of patient state and pairing.
class DisplayStyle extends InheritedWidget {
  const DisplayStyle({
    super.key,
    required this.monitorMode,
    required this.select,
    required this.ventTransport,
    required this.selectVent,
    required super.child,
  });
  final String monitorMode;
  bool get transport => monitorMode == 'transport';
  bool get pulse => monitorMode == 'pulse';
  final bool ventTransport;
  final ValueChanged<bool> selectVent;
  final ValueChanged<String> select;

  static DisplayStyle? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DisplayStyle>();

  @override
  bool updateShouldNotify(DisplayStyle oldWidget) =>
      oldWidget.monitorMode != monitorMode || oldWidget.ventTransport != ventTransport;
}

/// Draw scales in a separate layer so the sweep can repaint independently.
class ChartGrid extends CustomPainter {
  const ChartGrid(this.low, this.high, this.interval);
  final double low, high, interval;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..color = const Color(0xFF273D4D);
    for (double x = 0; x < size.width; x += size.width / 10) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (double v = (low / interval).ceil() * interval; v <= high; v += interval) {
      final y = size.height * (high - v) / (high - low);
      line.color = v == 0 ? const Color(0xFF708A98) : const Color(0xFF273D4D);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      final text = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: v.round().toString(),
          style: const TextStyle(fontFamily: 'Roboto', fontSize: 11, color: Color(0xFFAAC2D1)),
        ),
      )..layout();
      text.paint(canvas, Offset(-text.width - 5, y - text.height / 2));
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(ChartGrid old) => old.low != low || old.high != high || old.interval != interval;
}
