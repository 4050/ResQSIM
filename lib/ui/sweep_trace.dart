import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Ring buffer for a sweeping trace: new samples overwrite old ones left to
/// right, with an erase gap ahead of the pen, like a real monitor.
class SweepBuffer extends ChangeNotifier {
  SweepBuffer({required this.length, this.min = -1, this.max = 1})
      : values = Float32List(length);

  final int length;
  final double min;
  final double max;
  final Float32List values;
  int writeIndex = 0;
  bool _filledOnce = false;

  bool get filledOnce => _filledOnce;

  /// Adds one sample. Values outside [min]..[max] are drawn at the edge.
  void push(double v) {
    values[writeIndex] = v.clamp(min, max);
    writeIndex++;
    if (writeIndex >= length) {
      writeIndex = 0;
      _filledOnce = true;
    }
  }

  /// Tells the painter to repaint (once per frame).
  void commit() => notifyListeners();
}

class SweepPainter extends CustomPainter {
  SweepPainter(this.buffer, {required this.color, this.eraseFraction = 0.04})
      : super(repaint: buffer);

  final SweepBuffer buffer;
  final Color color;
  final double eraseFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final b = buffer;
    final n = b.length;
    final gap = (n * eraseFraction).round();
    final dx = size.width / (n - 1);
    final range = b.max - b.min;
    double y(int i) => size.height - (b.values[i] - b.min) / range * size.height;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;

    // Fresh part: from 0 to the pen.
    final fresh = Path();
    for (var i = 0; i < b.writeIndex; i++) {
      i == 0 ? fresh.moveTo(0, y(0)) : fresh.lineTo(i * dx, y(i));
    }
    canvas.drawPath(fresh, paint);

    // Old part: from the end of the erase gap to the right edge.
    if (b.filledOnce) {
      final start = b.writeIndex + gap;
      if (start < n) {
        final old = Path()..moveTo(start * dx, y(start));
        for (var i = start + 1; i < n; i++) {
          old.lineTo(i * dx, y(i));
        }
        canvas.drawPath(old, paint);
      }
    }
  }

  @override
  bool shouldRepaint(SweepPainter old) =>
      old.buffer != buffer || old.color != color;
}

/// Trace widget with a channel label.
class SweepTrace extends StatelessWidget {
  const SweepTrace({
    super.key,
    required this.buffer,
    required this.color,
    required this.label,
  });

  final SweepBuffer buffer;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: SweepPainter(buffer, color: color)),
          ),
        ),
        Positioned(
          left: 8,
          top: 4,
          child: Text(label, style: TextStyle(color: color, fontSize: 14)),
        ),
      ],
    );
  }
}
