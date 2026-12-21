import 'package:flutter/widgets.dart';
import 'package:resqsim_network/resqsim_network.dart';

import '../ui/core/controls.dart';

export 'package:resqsim_network/platform/station.dart';

class StationPanel extends StatefulWidget {
  const StationPanel(this.station, {super.key});
  final IPadStation station;
  @override
  State<StationPanel> createState() => _StationPanelState();
}

class _StationPanelState extends State<StationPanel> {
  LinkRole? _confirm;
  @override
  Widget build(BuildContext context) {
    final station = widget.station;
    return ListenableBuilder(
      listenable: station,
      builder: (_, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Station · Offline', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          for (final role in station.host ? [LinkRole.monitor, LinkRole.ventilator] : [station.role])
            _row(station, role),
          if (station.qr != null)
            Center(
              child: Container(
                color: respColor,
                padding: const EdgeInsets.all(18),
                child: Image.memory(station.qr!, width: 210, height: 210, filterQuality: FilterQuality.none),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(IPadStation station, LinkRole role) {
    final state = station.states[role];
    final id = station.info[role] ?? '';
    final title = role == LinkRole.monitor ? 'Monitor' : 'Ventilator';
    final status = switch (state) {
      'up' => 'Connected · $id',
      'down' => 'Reconnecting · $id',
      'waiting' => 'Waiting · $id',
      'pairing' => station.host ? 'Pairing…' : 'Scan with instructor iPad · 2 min',
      'error' => id,
      'unpaired' => id.isEmpty ? 'Not paired' : id,
      _ => 'Starting…',
    };
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: canvasColor, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(station.errors[role] ?? status, style: TextStyle(color: state == 'up' ? ecgColor : simColor)),
          if (_confirm == role) ...[
            const Text('Forget this pairing on this iPad? Reset the other iPad separately.'),
            Wrap(
              children: [
                AppButton('Cancel', () => setState(() => _confirm = null)),
                AppButton('Forget', () {
                  setState(() => _confirm = null);
                  station.action('forget', role);
                }),
              ],
            ),
          ] else if (state == 'unpaired')
            AppButton(
              station.host ? 'Scan $title' : 'Show QR',
              () => station.action(station.host ? 'scan' : 'show', role),
              key: Key('station.${role.name}'),
              primary: true,
            )
          else if (state != null && state != 'error')
            AppButton(state == 'pairing' ? 'Cancel pairing' : 'Forget device', () => setState(() => _confirm = role)),
        ],
      ),
    );
  }
}

class StationWelcome extends StatelessWidget {
  const StationWelcome(this.station, this.dismiss, {super.key});
  final IPadStation station;
  final VoidCallback dismiss;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: station,
    builder: (_, _) {
      if (station.states[station.role] == 'up') return const SizedBox.shrink();
      return ColoredBox(
        color: canvasColor,
        child: Center(
          child: SingleChildScrollView(
            child: SizedBox(
              width: 390,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('ResQSim', style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 18),
                  StationPanel(station),
                  AppButton('Continue to display', dismiss),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
