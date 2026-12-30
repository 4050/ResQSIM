import 'package:flutter/widgets.dart';

enum StationIcon { patient, ventilator, events, devices }

/// Line icons drawn on a 24-point grid, without an additional font asset.
class StationIconPainter extends CustomPainter {
  const StationIconPainter(this.icon, this.color);
  final StationIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.6;
    final path = Path();
    switch (icon) {
      case StationIcon.patient:
        canvas.drawCircle(const Offset(12, 7), 4.2, pen);
        path
          ..moveTo(4, 21)
          ..lineTo(4, 19)
          ..cubicTo(4, 12, 20, 12, 20, 19)
          ..lineTo(20, 21)
          ..close();
      case StationIcon.ventilator:
        path
          ..moveTo(12, 2)
          ..lineTo(12, 10)
          ..moveTo(9, 13)
          ..lineTo(12, 10)
          ..lineTo(15, 13);
        for (final side in [-1, 1]) {
          double x(double d) => 12 + side * d;
          path
            ..moveTo(x(3), 7)
            ..cubicTo(x(7), 4, x(13), 22, x(8), 21)
            ..lineTo(x(4), 20)
            ..quadraticBezierTo(x(2), 19, x(3), 7);
        }
      case StationIcon.events:
        path
          ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(3, 5, 18, 16), const Radius.circular(3)))
          ..moveTo(3, 10)
          ..lineTo(21, 10)
          ..moveTo(8, 3)
          ..lineTo(8, 7)
          ..moveTo(16, 3)
          ..lineTo(16, 7);
      case StationIcon.devices:
        path
          ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(2, 4, 20, 16), const Radius.circular(3)))
          ..moveTo(5, 12)
          ..lineTo(9, 12)
          ..lineTo(11, 8)
          ..lineTo(14, 16)
          ..lineTo(16, 12)
          ..lineTo(19, 12);
    }
    canvas.drawPath(path, pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(StationIconPainter old) => icon != old.icon || color != old.color;
}
