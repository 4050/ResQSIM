import 'vent_alarms.dart';

/// Training sounds, in descending playback priority. Play only one pattern
/// at a time even if multiple conditions are active.
enum VentTone {
  circuit([1050, 780, 1050], 1500),
  apnea([880, 880, 880], 1600),
  pressure([730, 980, 1230], 1800),
  volume([880, 640], 2200),
  warning([690, 690], 2800);

  const VentTone(this.notes, this.periodMs);
  final List<double> notes;
  final int periodMs;

  static VentTone? select(Set<VentAlarm> alarms) {
    if (alarms.contains(VentAlarm.disconnect)) return circuit;
    if (alarms.contains(VentAlarm.apnea)) return apnea;
    if (alarms.contains(VentAlarm.highPressure)) return pressure;
    if (alarms.contains(VentAlarm.lowVolume) || alarms.contains(VentAlarm.lowMinute)) return volume;
    return alarms.isEmpty ? null : warning;
  }
}

/// Clocked by the screen, with no queued notes after mute or pause.
class VentAudio {
  VentTone? _tone;
  Duration _due = Duration.zero;
  int _index = 0;

  double? tick(Duration now, VentTone? tone) {
    if (tone != _tone) {
      _tone = tone;
      _due = now;
      _index = 0;
    }
    if (tone == null || now < _due) return null;
    final note = tone.notes[_index++];
    const gap = 190;
    if (_index == tone.notes.length) {
      _due = now + Duration(milliseconds: tone.periodMs - gap * (_index - 1));
      _index = 0;
    } else {
      _due = now + const Duration(milliseconds: gap);
    }
    return note;
  }
}
