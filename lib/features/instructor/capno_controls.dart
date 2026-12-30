import 'package:flutter/widgets.dart';
import 'package:resqsim_waveforms/resqsim_waveforms.dart';

import '../../l10n/strings.dart';
import '../../shared/ui/controls.dart';

class CapnoControls extends StatelessWidget {
  const CapnoControls({super.key, required this.profile, required this.onChanged, this.expanded = false});
  final bool expanded;

  final CapnoProfile profile;
  final ValueChanged<CapnoProfile> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(strings.capnoControls, style: const TextStyle(color: co2Color)),
      if (!expanded)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: SizedBox(
            width: double.infinity,
            height: 36,
            child: CustomPaint(painter: _Preview(profile)),
          ),
        ),
      for (var i = 0; i < CapnoProfile.values.length; i += 2)
        Row(
          children: [
            for (final option in CapnoProfile.values.skip(i).take(2))
              Expanded(
                child: expanded
                    ? _tile(option)
                    : AppButton(
                        strings.capnoName(option),
                        () => onChanged(option),
                        key: Key('capno.${option.name}'),
                        selected: option == profile,
                        minWidth: 0,
                      ),
              ),
          ],
        ),
    ],
  );

  Widget _tile(CapnoProfile option) {
    final selected = option == profile;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: Key('capno.${option.name}'),
        onTap: () => onChanged(option),
        child: Container(
          margin: const EdgeInsets.all(5),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF11294B) : panelColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? accentColor : borderColor, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.capnoName(option),
                style: TextStyle(color: selected ? accentColor : respColor, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              SizedBox(height: 44, child: CustomPaint(painter: _Preview(option, cycles: 1))),
            ],
          ),
        ),
      ),
    );
  }
}

/// A normalized shape reference, independent of live sensor availability.
class _Preview extends CustomPainter {
  const _Preview(this.profile, {this.cycles = 2});
  final int cycles;
  final CapnoProfile profile;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i <= 400; i++) {
      final x = size.width * i / 400;
      final y = size.height * (1 - capnoShape(i * cycles / 400, profile));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = co2Color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_Preview oldDelegate) => profile != oldDelegate.profile || cycles != oldDelegate.cycles;
}
