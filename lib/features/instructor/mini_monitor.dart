import 'package:flutter/widgets.dart';

import '../../engine/patient.dart';
import '../../l10n/strings.dart';
import '../../shared/ui/controls.dart';
import '../../shared/ui/sweep_trace.dart';
import '../../state/monitor_feed.dart';
import '../../state/patient_controller.dart';

/// Small copy of the students' monitor for the instructor: the same traces
/// and numbers, so the instructor sees what the students see while the
/// panel covers part of the screen.
class MiniMonitor extends StatelessWidget {
  const MiniMonitor({super.key, required this.controller, required this.feed});

  final PatientController controller;
  final MonitorFeed feed;

  @override
  Widget build(BuildContext context) {
    final v = controller.vitals;
    String r(Vital x) => v[x].round().toString();
    Widget number(String label, String value, Color color, String key) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: color, fontSize: 12)),
          Text(
            value,
            key: Key(key),
            style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    return Container(
      key: const Key('miniMonitor'),
      height: 150,
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: SweepTrace(buffer: feed.ecg, color: ecgColor, label: strings.ecgLead),
                    ),
                    Expanded(
                      child: SweepTrace(buffer: feed.pleth, color: plethColor, label: strings.pleth),
                    ),
                    Expanded(
                      child: SweepTrace(buffer: feed.co2, color: co2Color, label: strings.co2Trace),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 190,
                child: Wrap(
                  children: [
                    number(strings.heartRate, r(Vital.heartRate), ecgColor, 'mini.hr'),
                    number(strings.spo2, r(Vital.spo2), plethColor, 'mini.spo2'),
                    number(strings.nibp, '${r(Vital.systolic)}/${r(Vital.diastolic)}', nibpColor, 'mini.nibp'),
                    number(strings.etco2, r(Vital.etco2), co2Color, 'mini.etco2'),
                    number(strings.respRate, r(Vital.respRate), respColor, 'mini.rr'),
                  ],
                ),
              ),
            ],
          ),
          if (controller.paused)
            Center(
              child: Text(
                strings.paused,
                style: const TextStyle(color: simColor, fontSize: 24, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}
