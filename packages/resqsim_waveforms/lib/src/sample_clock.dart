/// Converts elapsed time to whole samples without rounding each frame.
/// Each independent signal source owns its own clock.
final class SampleClock {
  SampleClock(this.rateHz) : assert(rateHz > 0);

  final int rateHz;
  int _remainder = 0;

  int advance(Duration delta) {
    if (delta <= Duration.zero) return 0;
    const scale = Duration.microsecondsPerSecond;
    final ticks = _remainder + delta.inMicroseconds * rateHz;
    _remainder = ticks % scale;
    return ticks ~/ scale;
  }

  void reset() => _remainder = 0;
}
