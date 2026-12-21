import 'package:flutter/widgets.dart';

import '../../state/sweep_buffer.dart';

export '../../state/sweep_buffer.dart';

class SweepPainter extends CustomPainter {
  SweepPainter(this.buffer, {required this.color, this.eraseFraction = 0.04}) : super(repaint: buffer);

  final SweepBuffer buffer;
  final Color color;
  final double eraseFraction;

  final _fresh = Path();
  final _old = Path();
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
    if (_generation != b.generation || _size != size || _sweep != b.sweep || _end > b.writeIndex) {
      _generation = b.generation;
      _fresh.reset();
      _end = 0;
      _size = size;
      _sweep = b.sweep;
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
        _old
          ..reset()
          ..moveTo(start * dx, y(start));
        for (var i = start + 1; i < n; i++) {
          _old.lineTo(i * dx, y(i));
        }
        canvas.drawPath(_old, _stroke);
      }
    }
  }

  @override
  bool shouldRepaint(SweepPainter old) =>
      old.buffer != buffer || old.color != color || old.eraseFraction != eraseFraction;
}

/// Trace widget with a channel label.
class SweepTrace extends StatefulWidget {
  const SweepTrace({super.key, required this.buffer, required this.color, required this.label});

  final SweepBuffer buffer;
  final Color color;
  final String label;

  @override
  State<SweepTrace> createState() => _SweepTraceState();
}

class _SweepTraceState extends State<SweepTrace> {
  // Keep the incremental path when the parent refreshes numbers or labels.
  late SweepPainter _painter = SweepPainter(widget.buffer, color: widget.color);

  @override
  void didUpdateWidget(SweepTrace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buffer != widget.buffer || oldWidget.color != widget.color) {
      _painter = SweepPainter(widget.buffer, color: widget.color);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _painter),
          ),
        ),
        Positioned(
          left: 8,
          top: 4,
          child: Text(widget.label, style: TextStyle(color: widget.color, fontSize: 14)),
        ),
      ],
    );
  }
}
