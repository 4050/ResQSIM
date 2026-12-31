import 'ventilator.dart';

enum VentAlarm { disconnect, leak, apnea, highPressure, lowPressure, lowVolume, highVolume, lowMinute, highMinute }

/// Training thresholds. A missing breath means no positive inspiratory flow.
class VentAlarms {
  static const manualChoices = [VentAlarm.highPressure, VentAlarm.disconnect, VentAlarm.lowVolume, VentAlarm.lowMinute];
  Set<VentAlarm> manual = const {};
  final limits = <VentAlarm, int>{
    VentAlarm.highPressure: 40,
    VentAlarm.lowPressure: 8,
    VentAlarm.lowVolume: 200,
    VentAlarm.highVolume: 800,
    VentAlarm.lowMinute: 3,
    VentAlarm.highMinute: 15,
    VentAlarm.apnea: 20,
  };
  final history = <({Duration at, VentAlarm alarm, bool active})>[];
  Set<VentAlarm> active = const {};
  Duration lastFlow = Duration.zero;
  Duration mutedUntil = Duration.zero;

  void adjust(VentAlarm alarm, int delta) {
    final (min, max, step) = switch (alarm) {
      VentAlarm.highPressure => (limits[VentAlarm.lowPressure]! + 1, 100, 1),
      VentAlarm.lowPressure => (0, limits[VentAlarm.highPressure]! - 1, 1),
      VentAlarm.lowVolume => (0, limits[VentAlarm.highVolume]! - 10, 10),
      VentAlarm.highVolume => (limits[VentAlarm.lowVolume]! + 10, 2000, 10),
      VentAlarm.lowMinute => (0, limits[VentAlarm.highMinute]! - 1, 1),
      VentAlarm.highMinute => (limits[VentAlarm.lowMinute]! + 1, 60, 1),
      VentAlarm.apnea => (5, 60, 5),
      _ => throw ArgumentError.value(alarm),
    };
    limits[alarm] = (limits[alarm]! + delta * step).clamp(min, max).toInt();
  }

  void update(Ventilator vent, bool standby) {
    final now = vent.elapsed;
    final m = vent.measurements;
    if (standby) lastFlow = now;
    final next = <VentAlarm>{
      if (!standby) ...[
        ...manual,
        if (vent.lung.disconnected) VentAlarm.disconnect else if (vent.lung.leak > 0) VentAlarm.leak,
        if ((now - lastFlow).inSeconds >= limits[VentAlarm.apnea]!) VentAlarm.apnea,
        if (vent.currentPeak > limits[VentAlarm.highPressure]! ||
            (m?.peakPressure ?? 0) > limits[VentAlarm.highPressure]!)
          VentAlarm.highPressure,
        if (m != null) ...[
          if (m.peakPressure < limits[VentAlarm.lowPressure]! && vent.currentPeak < limits[VentAlarm.lowPressure]!)
            VentAlarm.lowPressure,
          if (m.exhaledVolume < limits[VentAlarm.lowVolume]!) VentAlarm.lowVolume,
          if (m.exhaledVolume > limits[VentAlarm.highVolume]!) VentAlarm.highVolume,
          if (m.minuteVolume < limits[VentAlarm.lowMinute]!) VentAlarm.lowMinute,
          if (m.minuteVolume > limits[VentAlarm.highMinute]!) VentAlarm.highMinute,
        ],
      ],
    };
    for (final alarm in VentAlarm.values) {
      if (active.contains(alarm) == next.contains(alarm)) continue;
      history.insert(0, (at: now, alarm: alarm, active: next.contains(alarm)));
      if (history.length > 100) history.removeLast();
    }
    active = next;
  }
}
