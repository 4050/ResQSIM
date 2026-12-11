import 'package:flutter/widgets.dart';

// Shared colours and plain controls. No Material: own design, smaller build.

const bgColor = Color(0xFF000000);
const panelColor = Color(0xF2202428);
const ecgColor = Color(0xFF3DDC84);
const plethColor = Color(0xFF4FC3F7);
const co2Color = Color(0xFFFFEB3B);
const nibpColor = Color(0xFFEF9A9A);
const respColor = Color(0xFFFFFFFF);
const simColor = Color(0xFFFFA726);
const dimColor = Color(0xFF9E9E9E);
const borderColor = Color(0xFF616161);
const accentColor = Color(0xFF4FC3F7);
const pressureColor = Color(0xFFFFCA28);
const flowColor = Color(0xFF26C6DA);
const volumeColor = Color(0xFFCE93D8);

/// Plain button with a large touch target for iPad.
class AppButton extends StatelessWidget {
  const AppButton(this.label, this.onTap, {super.key, this.selected = false, this.minWidth = 120});

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: 48, minWidth: minWidth),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? accentColor.withValues(alpha: 0.25) : null,
            border: Border.all(color: selected ? accentColor : borderColor),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(label,
              style: TextStyle(fontSize: 16, color: enabled ? null : dimColor)),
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
    return LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth;
      void update(double dx) {
        final f = (dx / width).clamp(0.0, 1.0);
        onChanged((min + f * (max - min)).roundToDouble());
      }

      final f = ((value - min) / (max - min)).clamp(0.0, 1.0);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => update(d.localPosition.dx),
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
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

/// "mm:ss" session clock.
String formatClock(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
