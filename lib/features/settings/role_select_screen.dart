import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../../l10n/strings.dart';
import '../../platform/platform.dart';
import '../../shared/ui/controls.dart';
import '../../shared/ui/display_style.dart';
import 'role_view_model.dart';

export 'role_view_model.dart' show AppRole;

class RoleSelectScreen extends StatelessWidget {
  const RoleSelectScreen({super.key, required this.onSelected, this.invitation});
  final String? invitation;
  final ValueChanged<AppRole> onSelected;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF021024),
    child: SafeArea(
      child: LayoutBuilder(
        builder: (_, bounds) {
          final style = DisplayStyle.of(context);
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
                        // Keep the original artwork and crop its outer padding in the viewport.
                        SizedBox(
                          width: narrow ? 168 : 208,
                          height: narrow ? 44 : 54,
                          child: ClipRect(
                            child: OverflowBox(
                              minWidth: 0,
                              maxWidth: double.infinity,
                              minHeight: 0,
                              maxHeight: double.infinity,
                              child: Image.asset(
                                'resqsim.png',
                                width: narrow ? 244 : 304,
                                height: narrow ? 122 : 152,
                                fit: BoxFit.cover,
                                alignment: Alignment.center,
                                semanticLabel: strings.brand,
                              ),
                            ),
                          ),
                        ),
                        if (kIsWeb) const AppButton('TURN', configureRelay, key: Key('relay.setup'), minWidth: 72),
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
                    const SizedBox(height: 20),
                    if (style != null)
                      Wrap(
                        spacing: 22,
                        runSpacing: 6,
                        children: [
                          for (final vent in [false, true])
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${vent ? strings.roleVentilator : strings.roleMonitor} · ${strings.displayStyle}',
                                  style: const TextStyle(color: dimColor, fontSize: 14),
                                ),
                                Wrap(
                                  children: [
                                    for (final (mode, label, width) in [
                                      ('native', 'Native', 96.0),
                                      ('classic', strings.classic, 96.0),
                                      ('transport', vent ? strings.ventStyle : strings.monitorStyle, 164.0),
                                      if (!vent) ('pulse', 'Pulse', 90.0),
                                    ])
                                      SizedBox(
                                        width: width,
                                        child: AppButton(
                                          label,
                                          () => vent ? style.selectVent(mode) : style.select(mode),
                                          key: Key('style.${vent ? "vent." : ""}$mode'),
                                          minWidth: 0,
                                          primary: vent ? style.ventMode == mode : style.monitorMode == mode,
                                          selected: vent ? style.ventMode == mode : style.monitorMode == mode,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                        ],
                      ),
                    const SizedBox(height: 18),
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
    final style = DisplayStyle.of(context);
    final transport = (widget.role == AppRole.ventilator ? style?.ventTransport : style?.transport) ?? false;
    final pulse = widget.role == AppRole.monitor && style?.pulse == true;
    final native = widget.role == AppRole.monitor
        ? style?.monitorMode == 'native'
        : widget.role == AppRole.ventilator && style?.ventMode == 'native';
    final caption = native
        ? 'ResQSim Native'
        : pulse
        ? 'ResQSim Pulse'
        : transport
        ? switch (widget.role) {
            AppRole.monitor => strings.monitorStyle,
            AppRole.ventilator => strings.ventStyle,
            AppRole.instructor => hint,
          }
        : hint;
    final preview = AspectRatio(
      aspectRatio: 1.75,
      child: CustomPaint(
        painter: _Preview(widget.role, color, transport, pulse || (native && widget.role == AppRole.monitor)),
      ),
    );
    final heading = Text(
      title,
      style: TextStyle(fontSize: compact ? 22 : 26, fontWeight: FontWeight.w700, letterSpacing: -.5),
    );
    final detail = Text(caption, style: const TextStyle(fontSize: 16, height: 1.45, color: dimColor));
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
  const _Preview(this.role, this.color, this.transport, this.pulse);
  final bool pulse;
  final bool transport;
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
        if (pulse) {
          for (final (i, t) in [ecgColor, plethColor, co2Color].indexed) {
            final y = i * 43.0;
            c.drawRect(Rect.fromLTWH(210, y + 2, 68, 39), Paint()..color = panelColor);
            c.drawRect(Rect.fromLTWH(210, y + 2, 3, 39), Paint()..color = t);
            c.drawRect(Rect.fromLTWH(235, y + 14, 31, 14), Paint()..color = t);
          }
          c.drawRect(const Rect.fromLTWH(0, 132, 280, 28), Paint()..color = surfaceColor);
          for (var x = 0.0; x < 200; x += 50) {
            c.drawPath(
              Path()
                ..moveTo(x, 79)
                ..quadraticBezierTo(x + 8, 33, x + 19, 62)
                ..quadraticBezierTo(x + 24, 59, x + 30, 69)
                ..lineTo(x + 50, 79),
              Paint()
                ..color = plethColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2,
            );
            c.drawPath(
              Path()
                ..moveTo(x, 121)
                ..lineTo(x + 6, 99)
                ..lineTo(x + 31, 96)
                ..lineTo(x + 32, 121)
                ..lineTo(x + 50, 121),
              Paint()
                ..color = co2Color
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2,
            );
          }
          c.scale(.70, .30);
        }
        if (transport) {
          for (final (i, t) in [ecgColor, plethColor, nibpColor, co2Color, respColor].indexed) {
            final x = i * 56.0 + 4;
            c.drawRect(Rect.fromLTWH(x, 6, 48, 30), Paint()..color = surfaceColor);
            c.drawRect(Rect.fromLTWH(x, 6, 48, 3), Paint()..color = t);
            c.drawRect(Rect.fromLTWH(x + 7, 18, 28, 9), Paint()..color = t);
          }
          c.translate(0, 36);
          c.scale(1, .78);
        }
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
        if (transport) {
          for (double y = 12; y < 116; y += 21) {
            c.drawRect(Rect.fromLTWH(5, y, 46, 17), Paint()..color = surfaceColor);
            c.drawRect(Rect.fromLTWH(20, y + 5, 25, 7), Paint()..color = accentColor);
          }
          for (double x = 34; x < 275; x += 53) {
            c.drawCircle(Offset(x, 139), 14, pen..color = accentColor);
          }
          pen.color = color;
          c.translate(60, 0);
          c.scale(.78, .77);
        }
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
  bool shouldRepaint(_Preview old) =>
      old.pulse != pulse || old.transport != transport || old.role != role || old.color != color;
}
