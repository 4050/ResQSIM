import 'package:flutter/widgets.dart';

// Shared colours and plain controls. No Material: own design, smaller build.

const bgColor = Color(0xFF000000);
const canvasColor = Color(0xFF09101A);
const panelColor = Color(0xFF111D2B);
const surfaceColor = Color(0xFF1C2C3E);
const ecgColor = Color(0xFF3DDC84);
const plethColor = Color(0xFF4FC3F7);
const co2Color = Color(0xFFFFEB3B);
const nibpColor = Color(0xFFEF9A9A);
const respColor = Color(0xFFFFFFFF);
const simColor = Color(0xFFFFA726);
const dimColor = Color(0xFFA9BBD0);
const borderColor = Color(0xFF34475C);
const accentColor = Color(0xFF6BD8FF);
const pressureColor = Color(0xFFFFCA28);
const flowColor = Color(0xFF26C6DA);
const volumeColor = Color(0xFFCE93D8);

/// Plain button with a large touch target for iPad.
class AppButton extends StatefulWidget {
  const AppButton(
    this.label,
    this.onTap, {
    super.key,
    this.selected = false,
    this.minWidth = 120,
    this.primary = false,
    this.fillColor,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final bool primary;
  final Color? fillColor;
  final double minWidth;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final filled = enabled && widget.primary;
    final selected = widget.selected;
    final base = filled
        ? widget.fillColor ?? accentColor
        : selected
        ? const Color(0xFF143E56)
        : surfaceColor;
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 85),
            constraints: BoxConstraints(minHeight: 46, minWidth: widget.minWidth),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: _pressed && enabled ? Color.lerp(base, const Color(0xFFFFFFFF), .22) : base,
              border: Border.all(
                color: filled
                    ? base
                    : selected
                    ? accentColor
                    : borderColor,
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: filled ? FontWeight.w700 : FontWeight.normal,
                color: !enabled
                    ? dimColor
                    : filled
                    ? (widget.fillColor == null ? canvasColor : respColor)
                    : selected
                    ? accentColor
                    : const Color(0xFFF1F6FD),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal slider without Material: drag or tap anywhere on the track.
class ValueSlider extends StatelessWidget {
  const ValueSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.color = accentColor,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth;
        void update(double dx) {
          final f = (dx / width).clamp(0.0, 1.0);
          onChanged((min + f * (max - min)).roundToDouble());
        }

        final f = ((value - min) / (max - min)).clamp(0.0, 1.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => update(d.localPosition.dx),
          onHorizontalDragStart: (d) => update(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => update(d.localPosition.dx),
          child: SizedBox(
            height: 44,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(height: 4, color: borderColor),
                Container(height: 4, width: width * f, color: color),
                Positioned(
                  left: (width - 24) * f,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: panelColor, width: 3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// "mm:ss" session clock.
String formatClock(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
