import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import 'controls.dart';

enum AppRole { monitor, ventilator, instructor }

class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key, required this.onSelected, this.invitation});
  final String? invitation;
  final ValueChanged<AppRole> onSelected;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: canvasColor,
    child: SafeArea(
      child: LayoutBuilder(
        builder: (_, bounds) {
          final narrow = bounds.maxWidth < 920;
          final pad = bounds.maxWidth < 600 ? 16.0 : 36.0;
          return SingleChildScrollView(
            padding: EdgeInsets.all(pad),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 1240,
                  minHeight: (bounds.maxHeight - 2 * pad).clamp(0.0, double.infinity),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 16,
                      runSpacing: 12,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CustomPaint(size: Size(38, 32), painter: _PulseMark()),
                            const SizedBox(width: 10),
                            Text(
                              strings.brand,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.8),
                            ),
                          ],
                        ),
                        Text(
                          strings.simulationLabel,
                          style: const TextStyle(
                            color: simColor,
                            fontSize: 13,
                            letterSpacing: 1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: (bounds.maxHeight * .09).clamp(28, 96).toDouble()),
                    Text(
                      invitation == null ? strings.roleTitle : '${strings.joinRoom}  $invitation',
                      style: TextStyle(fontSize: narrow ? 30 : 40, fontWeight: FontWeight.w700, letterSpacing: -1),
                    ),
                    const SizedBox(height: 28),
                    if (narrow)
                      for (final role in AppRole.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _RoleCard(role, onSelected, compact: true),
                        )
                    else
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final role in AppRole.values) ...[
                              if (role != AppRole.monitor) const SizedBox(width: 18),
                              Expanded(child: _RoleCard(role, onSelected, compact: false)),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _RoleCard extends StatefulWidget {
  const _RoleCard(this.role, this.select, {required this.compact});
  final AppRole role;
  final ValueChanged<AppRole> select;
  final bool compact;
  @override
  State<_RoleCard> createState() => _RoleCardState();
}

class _RoleCardState extends State<_RoleCard> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final (title, hint, color) = switch (widget.role) {
      AppRole.monitor => (strings.roleMonitor, strings.roleMonitorHint, ecgColor),
      AppRole.ventilator => (strings.roleVentilator, strings.roleVentilatorHint, pressureColor),
      AppRole.instructor => (strings.roleInstructor, strings.roleInstructorHint, accentColor),
    };
    final compact = widget.compact;
    final preview = AspectRatio(aspectRatio: 1.75, child: CustomPaint(painter: _Preview(widget.role, color)));
    final heading = Text(
      title,
      style: TextStyle(fontSize: compact ? 22 : 26, fontWeight: FontWeight.w700, letterSpacing: -.5),
    );
    final detail = Text(hint, style: const TextStyle(fontSize: 16, height: 1.45, color: dimColor));
    final action = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          strings.roleAction,
          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 16),
        ),
        const SizedBox(width: 10),
        CustomPaint(size: const Size(20, 16), painter: _Arrow(color)),
      ],
    );
    return Semantics(
      button: true,
      child: GestureDetector(
        key: Key('role.${widget.role.name}'),
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: () => widget.select(widget.role),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: EdgeInsets.all(compact ? 16 : 22),
          decoration: BoxDecoration(
            color: _pressed ? Color.alphaBlend(color.withValues(alpha: .12), panelColor) : panelColor,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _pressed ? color : borderColor),
          ),
          child: compact
              ? Row(
                  children: [
                    if (MediaQuery.sizeOf(context).width > 540) ...[
                      SizedBox(width: 180, child: preview),
                      const SizedBox(width: 22),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [heading, const SizedBox(height: 6), detail, const SizedBox(height: 12), action],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    preview,
                    const SizedBox(height: 24),
                    heading,
                    const SizedBox(height: 12),
                    detail,
                    const SizedBox(height: 32),
                    const Spacer(),
                    action,
                  ],
                ),
        ),
      ),
    );
  }
}

class _PulseMark extends CustomPainter {
  const _PulseMark();
  @override
  void paint(Canvas c, Size size) {
    c.drawPath(
      Path()
        ..moveTo(1, 17)
        ..lineTo(10, 17)
        ..lineTo(15, 4)
        ..lineTo(22, 28)
        ..lineTo(27, 17)
        ..lineTo(37, 17),
      Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PulseMark old) => false;
}

class _Arrow extends CustomPainter {
  const _Arrow(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    c.drawPath(
      Path()
        ..moveTo(1, 8)
        ..lineTo(18, 8)
        ..moveTo(11, 1)
        ..lineTo(18, 8)
        ..lineTo(11, 15),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Arrow old) => old.color != color;
}

/// Static role previews. No simulation tickers run on the launcher.
class _Preview extends CustomPainter {
  const _Preview(this.role, this.color);
  final AppRole role;
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 280, size.height / 160);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final face = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 280, 160), const Radius.circular(14));
    c.clipRRect(face);
    c.drawRRect(face, Paint()..color = canvasColor);
    final grid = Paint()
      ..color = color.withValues(alpha: .085)
      ..strokeWidth = 1;
    for (double x = 0; x < 280; x += 16) {
      c.drawLine(Offset(x, 0), Offset(x, 160), grid);
    }
    for (double y = 0; y < 160; y += 16) {
      c.drawLine(Offset(0, y), Offset(280, y), grid);
    }
    switch (role) {
      case AppRole.monitor:
        final trace = Path()..moveTo(0, 86);
        for (double x = 0; x < 280; x += 102) {
          trace
            ..lineTo(x + 10, 86)
            ..quadraticBezierTo(x + 17, 74, x + 23, 86)
            ..lineTo(x + 34, 86)
            ..lineTo(x + 39, 94)
            ..lineTo(x + 45, 28)
            ..lineTo(x + 52, 113)
            ..lineTo(x + 58, 86)
            ..lineTo(x + 64, 86)
            ..cubicTo(x + 74, 86, x + 74, 58, x + 89, 80)
            ..quadraticBezierTo(x + 92, 86, x + 102, 86);
        }
        c.drawPath(trace, pen);
      case AppRole.ventilator:
        final pressure = Path()..moveTo(0, 76);
        final flow = Path()..moveTo(0, 115);
        for (double x = 12; x < 280; x += 106) {
          pressure
            ..lineTo(x, 76)
            ..cubicTo(x + 2, 22, x + 8, 32, x + 40, 32)
            ..cubicTo(x + 43, 69, x + 50, 76, x + 70, 76);
          flow
            ..lineTo(x, 115)
            ..lineTo(x, 92)
            ..quadraticBezierTo(x + 28, 104, x + 40, 105)
            ..lineTo(x + 40, 140)
            ..quadraticBezierTo(x + 55, 115, x + 92, 115);
        }
        c.drawPath(pressure, pen);
        c.drawPath(flow, pen..color = flowColor);
      case AppRole.instructor:
        for (final (y, x, tint) in [
          (42.0, 162.0, ecgColor),
          (80.0, 95.0, accentColor),
          (118.0, 203.0, pressureColor),
        ]) {
          c.drawLine(
            Offset(36, y),
            Offset(244, y),
            pen
              ..color = borderColor
              ..strokeWidth = 5,
          );
          c.drawLine(Offset(36, y), Offset(x, y), pen..color = tint);
          c.drawCircle(Offset(x, y), 9, Paint()..color = tint);
          c.drawCircle(Offset(x, y), 4, Paint()..color = canvasColor);
        }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Preview old) => old.role != role || old.color != color;
}
