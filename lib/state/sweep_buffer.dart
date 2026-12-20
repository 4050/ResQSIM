import 'package:flutter/foundation.dart';

/// Ring buffer for a sweeping trace: new samples overwrite old ones left to
/// right, with an erase gap ahead of the pen, like a real monitor.
class SweepBuffer extends ChangeNotifier {
  SweepBuffer({required int length, this.min = -1, this.max = 1}) : values = Float32List(length);

  SweepBuffer snapshot() => SweepBuffer(length: length, min: min, max: max)
    ..values.setAll(0, values)
    ..writeIndex = writeIndex
    .._sweep = _sweep;

  int get length => values.length;
  final double min;
  final double max;
  Float32List values;
  void resize(int samples) {
    if (samples < 2 || length == samples) return;
    values = Float32List(samples);
    clear();
  }

  int writeIndex = 0;
  int _sweep = 0;
  int _generation = 0;
  bool _dirty = false;

  int get generation => _generation;
  int get sweep => _sweep;
  bool get filledOnce => _sweep > 0;

  /// Adds one sample. Values outside [min]..[max] are drawn at the edge.
  void push(double v) {
    _dirty = true;
    values[writeIndex] = v.clamp(min, max);
    writeIndex++;
    if (writeIndex >= length) {
      writeIndex = 0;
      _sweep++;
    }
  }

  void clear() {
    values.fillRange(0, length, 0);
    writeIndex = 0;
    _sweep = 0;
    _generation++;
    _dirty = false;
    notifyListeners();
  }

  /// Publish once per batch, even when a full sweep ends at the same index.
  void commit() {
    if (!_dirty) return;
    _dirty = false;
    notifyListeners();
  }
}
