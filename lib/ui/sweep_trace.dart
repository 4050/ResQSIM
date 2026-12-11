import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Кольцевой буфер «бегущей» кривой: новые отсчёты пишутся поверх старых
/// слева направо, перед пером идёт стирающая полоса — как на мониторе.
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

  void push(double v) {
    values[writeIndex] = v;
    writeIndex++;
    if (writeIndex >= length) {
      writeIndex = 0;
      _filledOnce = true;
    }
  }

  /// Сообщить художнику, что пора перерисовать (раз за кадр).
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

    // Свежая часть: от 0 до пера.
    final fresh = Path();
    for (var i = 0; i < b.writeIndex; i++) {
      i == 0 ? fresh.moveTo(0, y(0)) : fresh.lineTo(i * dx, y(i));
    }
    canvas.drawPath(fresh, paint);

    // Старая часть: от конца стирающей полосы до правого края.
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

/// Готовый виджет кривой с подписью канала.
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
