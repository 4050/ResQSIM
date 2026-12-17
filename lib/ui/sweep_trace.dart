import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Ring buffer for a sweeping trace: new samples overwrite old ones left to
/// right, with an erase gap ahead of the pen, like a real monitor.
class SweepBuffer extends ChangeNotifier {
  SweepBuffer({required int length, this.min = -1, this.max = 1}) : values = Float32List(length);

  SweepBuffer snapshot() => SweepBuffer(length: length, min: min, max: max)
    ..values.setAll(0, values)
    ..writeIndex = writeIndex
    .._sweep = _sweep;

  int get length => values.length;
  final double min;
  final double max;
  Float32List values;
  void resize(int samples) {
    if (samples < 2 || length == samples) return;
    values = Float32List(samples);
    clear();
  }

  int writeIndex = 0;
  int _sweep = 0;
  int _generation = 0;

  bool get filledOnce => _sweep > 0;

  /// Adds one sample. Values outside [min]..[max] are drawn at the edge.
  void push(double v) {
    values[writeIndex] = v.clamp(min, max);
    writeIndex++;
    if (writeIndex >= length) {
      writeIndex = 0;
      _sweep++;
    }
  }

  void clear() {
    values.fillRange(0, length, 0);
    writeIndex = 0;
    _sweep = 0;
    _generation++;
    notifyListeners();
  }

  /// Tells the painter to repaint (once per frame).
  void commit() => notifyListeners();
}

class SweepPainter extends CustomPainter {
  SweepPainter(this.buffer, {required this.color, this.eraseFraction = 0.04}) : super(repaint: buffer);

  final SweepBuffer buffer;
  final Color color;
  final double eraseFraction;

  final _fresh = Path();
  Size? _size;
  int _sweep = -1;
  int _generation = -1;
  int _end = 0;
  late final _stroke = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final b = buffer;
    final n = b.length;
    final gap = (n * eraseFraction).round();
    final dx = size.width / (n - 1);
    final range = b.max - b.min;
    double y(int i) => size.height - (b.values[i] - b.min) / range * size.height;

    // Only push() advances the sweep. A skipped frame can span a full turn.
    if (_generation != b._generation || _size != size || _sweep != b._sweep || _end > b.writeIndex) {
      _generation = b._generation;
      _fresh.reset();
      _end = 0;
      _size = size;
      _sweep = b._sweep;
    }
    for (var i = _end; i < b.writeIndex; i++) {
      i == 0 ? _fresh.moveTo(0, y(0)) : _fresh.lineTo(i * dx, y(i));
    }
    _end = b.writeIndex;
    if (_end > 1) canvas.drawPath(_fresh, _stroke);

    // Old part: from the end of the erase gap to the right edge.
    if (b.filledOnce) {
      final start = b.writeIndex + gap;
      if (start < n) {
        final old = Path()..moveTo(start * dx, y(start));
        for (var i = start + 1; i < n; i++) {
          old.lineTo(i * dx, y(i));
        }
        canvas.drawPath(old, _stroke);
      }
    }
  }

  @override
  bool shouldRepaint(SweepPainter old) =>
      old.buffer != buffer || old.color != color || old.eraseFraction != eraseFraction;
}

/// Trace widget with a channel label.
class SweepTrace extends StatelessWidget {
  const SweepTrace({super.key, required this.buffer, required this.color, required this.label});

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
