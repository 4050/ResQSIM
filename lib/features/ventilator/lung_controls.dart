import 'package:flutter/widgets.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

import '../../l10n/strings.dart';
import '../../shared/ui/controls.dart';
import '../../state/ventilator_controller.dart';

/// Hidden instructor panel on the ventilator: lung compliance and
/// resistance, pause and a new session. Lung changes take effect at once.
class LungPanel extends StatelessWidget {
  const LungPanel({
    super.key,
    required this.controller,
    this.onClose,
    this.onChangeRole,
    this.link,
    this.linked = false,
    this.sessionElapsed,
  });

  final VentilatorController controller;

  /// Connect to / linked with the instructor tablet.
  final Widget? link;

  /// The instructor tablet sets the lung, pause and new session; the local
  /// controls are hidden.
  final bool linked;
  final Duration? sessionElapsed;
  final VoidCallback? onClose;
  final VoidCallback? onChangeRole;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Container(
        color: panelColor,
        padding: const EdgeInsets.all(12),
        child: ListView(
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    strings.ventInstructorTitle,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  formatClock(sessionElapsed ?? c.elapsed),
                  key: const Key('vent.clock'),
                  style: TextStyle(fontSize: 20, color: c.paused ? simColor : dimColor),
                ),
                const SizedBox(width: 12),
                const Spacer(),
                if (onClose != null) AppButton(strings.close, onClose, minWidth: 90),
              ],
            ),
            const SizedBox(height: 12),
            if (link != null) ...[link!, const SizedBox(height: 12)],
            if (linked)
              Text(
                strings.lungFromInstructor(
                  c.lung.compliance.round(),
                  c.lung.resistance.round(),
                  c.lung.timeConstant.toStringAsFixed(2),
                ),
                key: const Key('lung.fromInstructor'),
                style: const TextStyle(color: dimColor, fontSize: 14),
              )
            else ...[
              LungControls(lung: c.lung, onChanged: c.setLung, onFault: c.toggleFault),
              const SizedBox(height: 4),
              Text(
                strings.timeConstant(c.lung.timeConstant.toStringAsFixed(2)),
                key: const Key('lung.timeConstant'),
                style: const TextStyle(color: dimColor, fontSize: 14),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      c.paused ? strings.resume : strings.pause,
                      c.togglePause,
                      key: const Key('vent.pause'),
                      selected: c.paused,
                      minWidth: 0,
                    ),
                  ),
                  Expanded(child: AppButton(strings.resetSession, c.reset, key: const Key('vent.reset'), minWidth: 0)),
                ],
              ),
            ],
            if (onChangeRole != null) AppButton(strings.changeRole, onChangeRole, key: const Key('vent.changeRole')),
          ],
        ),
      ),
    );
  }
}

/// Compliance and resistance with - / slider / + each. Used on the
/// ventilator's own panel and, for a linked ventilator, on the instructor
/// tablet.
class LungControls extends StatelessWidget {
  final ValueChanged<VentFault> onFault;
  const LungControls({
    super.key,
    required this.onFault,
    required this.lung,
    required this.onChanged,
    this.compact = false,
  });

  final Lung lung;
  final void Function(LungParam param, double value) onChanged;

  /// One row per parameter with the name in front (instructor tablet).
  final bool compact;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final p in LungParam.values) _row(p),
      AppButton(
        lung.disconnected ? strings.connectCircuit : strings.disconnectCircuit,
        () => onChanged(LungParam.leak, lung.disconnected ? 0 : 100),
        key: const Key('lung.disconnect'),
        selected: lung.disconnected,
      ),
      Wrap(
        children: [
          for (final (fault, label) in [
            (VentFault.obstruction, strings.obstruction),
            (VentFault.bronchospasm, strings.bronchospasm),
            (VentFault.kink, strings.kink),
            (VentFault.asynchrony, strings.asynchrony),
            (VentFault.cough, strings.cough),
          ])
            AppButton(
              label,
              () => onFault(fault),
              key: Key('lung.fault.${fault.name}'),
              selected: lung.fault == fault,
              minWidth: 0,
            ),
        ],
      ),
    ],
  );

  Widget _row(LungParam p) {
    final value = lung[p];
    final controls = Row(
      children: [
        if (compact) SizedBox(width: 140, child: Text(strings.lungParamName(p), style: const TextStyle(fontSize: 14))),
        AppButton('−', () => onChanged(p, value - p.step), key: Key('lung.minus.${p.name}'), minWidth: 44),
        Expanded(
          child: ValueSlider(value: value, min: p.min, max: p.max, onChanged: (x) => onChanged(p, x)),
        ),
        AppButton('+', () => onChanged(p, value + p.step), key: Key('lung.plus.${p.name}'), minWidth: 44),
        SizedBox(
          width: 48,
          child: Text(
            '${value.round()}',
            key: Key('lung.${p.name}'),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
    if (compact) return controls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(strings.lungParamName(p), style: const TextStyle(fontSize: 14)),
        controls,
      ],
    );
  }
}
