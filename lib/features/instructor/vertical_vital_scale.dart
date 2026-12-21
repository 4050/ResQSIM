import 'package:flutter/widgets.dart';

import '../../engine/patient.dart';
import '../../l10n/strings.dart';
import '../../shared/ui/controls.dart';

class VerticalVitalScale extends StatelessWidget {
  const VerticalVitalScale({
    super.key,
    required this.vital,
    required this.value,
    required this.color,
    required this.onChanged,
  });
  final Vital vital;
  final double value;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final span = vital.max - vital.min;
      final height = box.maxHeight - 28;
      if (height <= 0) return const SizedBox.shrink();
      final y = height * (vital.max - value) / span;
      final divisions = height >= 130 ? 5 : 2;
      void move(double dy) => onChanged(vital.clamp(vital.max - (dy - 14) * span / height).roundToDouble());
      return Semantics(
        label: strings.vitalName(vital),
        value: '${value.round()}',
        increasedValue: '${vital.clamp(value + vital.step).round()}',
        decreasedValue: '${vital.clamp(value - vital.step).round()}',
        onIncrease: () => onChanged(vital.clamp(value + vital.step)),
        onDecrease: () => onChanged(vital.clamp(value - vital.step)),
        child: GestureDetector(
          key: Key('scale.${vital.name}'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => move(d.localPosition.dy),
          onVerticalDragStart: (d) => move(d.localPosition.dy),
          onVerticalDragUpdate: (d) => move(d.localPosition.dy),
          child: Center(
            child: SizedBox(
              width: 72,
              height: box.maxHeight,
              child: Stack(
                children: [
                  Positioned(left: 14, top: 14, bottom: 14, width: 6, child: ColoredBox(color: borderColor)),
                  Positioned(
                    left: 14,
                    top: y + 14,
                    bottom: 14,
                    width: 6,
                    child: ColoredBox(color: color),
                  ),
                  for (int i = 0; i <= divisions; i++)
                    Positioned(
                      left: 32,
                      top: height * i / divisions,
                      height: 28,
                      right: 0,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '– ${(vital.max - span * i / divisions).round()}',
                          style: const TextStyle(color: dimColor, fontSize: 12),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 4,
                    top: y,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: respColor,
                        border: Border.all(color: color, width: 3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
