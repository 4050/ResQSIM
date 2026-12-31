import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

import '../../l10n/strings.dart';
import '../../shared/ui/controls.dart';

/// Render a single complete breath. Use raw samples rather than clipped sweep values.
class VentLoops extends StatelessWidget {
  const VentLoops(this.samples, {super.key, this.reference = const []});
  final List<VentSample> samples, reference;

  @override
  Widget build(BuildContext context) {
    if (samples.isEmpty) return Center(child: Text(strings.awaitBreath));
    return LayoutBuilder(
      builder: (_, bounds) => Flex(
        direction: bounds.maxWidth > bounds.maxHeight ? Axis.horizontal : Axis.vertical,
        children: [
          for (final flow in [false, true])
            Expanded(
              child: Column(
                children: [
                  Text(
                    flow ? strings.fvLoop : strings.pvLoop,
                    style: TextStyle(color: flow ? flowColor : pressureColor),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(46, 16, 28, 28),
                      child: RepaintBoundary(
                        child: CustomPaint(size: Size.infinite, painter: _LoopPainter(samples, flow, reference)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LoopPainter extends CustomPainter {
  const _LoopPainter(this.samples, this.flow, this.reference);
  final List<VentSample> samples, reference;
  final bool flow;
  @override
  void paint(Canvas canvas, Size size) {
    double pressure = 40, volume = 600, rate = 60;
    for (final s in samples.followedBy(reference)) {
      pressure = math.max(pressure, (s.pressure / 10).ceil() * 10.0);
      volume = math.max(volume, (s.volume / 100).ceil() * 100.0);
      rate = math.max(rate, (s.flow.abs() / 20).ceil() * 20.0);
    }
    final xmax = flow ? volume : pressure;
    final ymax = flow ? rate : volume;
    final ymin = flow ? -rate : 0.0;
    Offset pos(double x, double y) => Offset(size.width * x / xmax, size.height * (ymax - y) / (ymax - ymin));
    final grid = Paint()..color = borderColor;
    void label(double v, Offset at, bool left) {
      final t = TextPainter(
        text: TextSpan(
          text: v.round().toString(),
          style: const TextStyle(color: dimColor, fontSize: 12, fontFamily: 'Roboto'),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, at + (left ? Offset(-t.width - 6, -t.height / 2) : Offset(-t.width / 2, 5)));
      t.dispose();
    }

    for (int i = 0; i <= 4; i++) {
      final x = xmax * i / 4;
      final y = ymin + (ymax - ymin) * i / 4;
      canvas.drawLine(pos(x, ymin), pos(x, ymax), grid);
      canvas.drawLine(pos(0, y), pos(xmax, y), grid);
      label(x, pos(x, ymin), false);
      label(y, pos(0, y), true);
    }
    canvas.drawLine(pos(0, 0), pos(xmax, 0), Paint()..color = dimColor);
    void draw(List<VentSample> points, Color color) {
      final path = Path();
      for (final (i, s) in points.indexed) {
        final p = flow ? pos(s.volume, s.flow) : pos(s.pressure, s.volume);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = color,
      );
    }

    if (reference.isNotEmpty) draw(reference, dimColor);
    draw(samples, flow ? flowColor : pressureColor);
  }

  @override
  bool shouldRepaint(_LoopPainter old) => old.reference != reference || old.samples != samples || old.flow != flow;
}
