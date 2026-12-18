/// Detects a quick series of taps (e.g. a triple tap that opens the hidden
/// instructor panel). Time is passed in, so the logic is easy to test.
class TapCounter {
  TapCounter({this.taps = 3, this.window = const Duration(milliseconds: 900)});

  /// Taps needed to trigger.
  final int taps;

  /// All taps must fall within this time from the first one.
  final Duration window;

  final List<Duration> _times = [];

  /// Registers a tap at [now]. Returns true when it completes the series;
  /// the counter then starts over.
  bool tap(Duration now) {
    _times
      ..add(now)
      ..removeWhere((t) => now - t > window);
    if (_times.length >= taps) {
      _times.clear();
      return true;
    }
    return false;
  }
}
