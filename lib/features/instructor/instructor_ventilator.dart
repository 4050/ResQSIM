import 'package:flutter/widgets.dart';

import '../../engine/vent_alarms.dart';
import '../../engine/ventilator.dart';
import '../../l10n/strings.dart';
import '../../link/ventilator_link.dart';
import '../../shared/ui/controls.dart';
import '../ventilator/lung_controls.dart' show LungControls;

Widget _alarmControls(VentilatorLink vent) {
  final report = vent.status;
  final ack = report?.manual;
  final standby = report?.standby ?? false;
  final ready = vent.ventilatorConnected && !vent.versionMismatch && ack != null;
  final pending = ack != null && (ack.length != vent.manual.length || !ack.containsAll(vent.manual));
  final status = !vent.ventilatorConnected
      ? strings.linkLost
      : vent.reportStale
      ? strings.ventStale
      : report == null
      ? strings.ventWaiting
      : !ready
      ? strings.versionMismatch
      : standby
      ? strings.standby
      : pending
      ? strings.ventWaiting
      : '';
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(color: panelColor, borderRadius: BorderRadius.circular(12)),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(strings.ventAlarms, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ),
            if (status.isNotEmpty)
              Flexible(
                child: Text(status, style: const TextStyle(color: simColor, fontSize: 12)),
              ),
            AppButton(
              strings.clearEntry,
              vent.manual.isEmpty ? null : vent.clearAlarms,
              key: const Key('alarm.clear'),
              minWidth: 0,
            ),
          ],
        ),
        for (int i = 0; i < VentAlarms.manualChoices.length; i += 2)
          Row(
            children: [
              for (final alarm in VentAlarms.manualChoices.skip(i).take(2))
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final selected = vent.manual.contains(alarm);
                      final confirmed = ack?.contains(alarm) == true && !standby;
                      final name = switch (alarm) {
                        VentAlarm.highPressure => strings.highPeak,
                        VentAlarm.disconnect => strings.openCircuit,
                        VentAlarm.lowVolume => strings.lowVte,
                        VentAlarm.lowMinute => strings.lowMinute,
                        _ => throw StateError('Unsupported manual alarm'),
                      };
                      return AppButton(
                        selected && confirmed
                            ? '!  $name'
                            : selected
                            ? '...  $name'
                            : name,
                        selected || (ready && !standby) ? () => vent.toggleAlarm(alarm) : null,
                        key: Key('alarm.${alarm.name}'),
                        minWidth: 0,
                        selected: selected,
                        primary: selected && confirmed,
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}

/// The linked ventilator: the lung the instructor sets, and what the
/// students set and the machine measures.
Widget instructorVentilator(VentilatorLink vent) => ListenableBuilder(
  listenable: vent,
  builder: (_, _) {
    final st = vent.status;
    return Column(
      key: const Key('ventilatorSection'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _alarmControls(vent),
        LungControls(lung: vent.lung, onChanged: vent.setLung, onFault: vent.toggleFault, compact: true),
        Text(
          vent.reportStale
              ? strings.ventStale
              : st == null
              ? strings.ventWaiting
              : st.standby
              ? strings.standby
              : ventSettingsSummary(st.settings),
          key: const Key('vent.settings'),
          style: const TextStyle(color: dimColor, fontSize: 13),
        ),
        if (st != null && !st.standby)
          Text(
            ventReadingsSummary(st.settings, st.measurements),
            key: const Key('vent.readings'),
            style: const TextStyle(color: dimColor, fontSize: 13),
          ),
      ],
    );
  },
);

/// "VC-CMV · Vt mL 500 · f /min 14 · ..." for the instructor tablet; only the
/// settings the mode uses.
String ventSettingsSummary(VentSettings settings) => [
  strings.ventModeName(settings.mode),
  for (final s in VentSetting.values)
    if (s.usedIn(settings.mode))
      '${strings.ventSettingName(s)} ${settings[s].toStringAsFixed(s == VentSetting.inspTime ? 1 : 0)}',
].join(' · ');

/// Measured values of the last breath, "--" before the first one.
String ventReadingsSummary(VentSettings settings, BreathMeasurements? m) => [
  for (final r in VentReading.values)
    if (r != VentReading.fio2)
      '${strings.ventReadingName(r)} ${switch (r.valueFrom(m, settings)) {
        null => strings.noValue,
        final v => strings.ventReadingValue(r, v.toStringAsFixed(r.decimals)),
      }}',
].join(' · ');
