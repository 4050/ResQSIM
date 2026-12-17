import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/monitor_audio.dart';

void main() {
  test('pulse pitch tracks saturation and falls back when the probe is off', () {
    expect(MonitorAudio.pitch(98), greaterThan(MonitorAudio.pitch(85)));
    expect(MonitorAudio.pitch(50), MonitorAudio.pitch(70));
    expect(MonitorAudio.pitch(null), 880);
  });
  test('alarm pair stops on pause and restarts after silence', () {
    final audio = MonitorAudio();
    const start = Duration.zero;
    const second = Duration(seconds: 1);
    expect(audio.tick(start, start, audible: true), 1320);
    expect(audio.tick(start, const Duration(milliseconds: 200), audible: true), isNull);
    expect(audio.tick(start, const Duration(milliseconds: 240), audible: true), 1560);
    expect(audio.tick(start, second * 4, audible: false), isNull);
    audio.toggle(start);
    expect(audio.tick(second * 119, second * 150, audible: true), isNull);
    expect(audio.remaining(second * 119), 1);
    expect(audio.tick(second * 120, second * 151, audible: true), 1320);
    audio.toggle(second * 121);
    audio.toggle(second * 122);
    expect(audio.remaining(second * 122), 0);
    audio.toggle(second * 123);
    expect(audio.tick(start, second * 155, audible: true), 1320);
  });
}
