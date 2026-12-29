import 'dart:async';

import 'package:flutter/foundation.dart';

import '../engine/link_protocol.dart';

/// Transport-local receipts for complete state snapshots, not a command queue.
/// A later snapshot supersedes all earlier snapshots from this instructor.
class DeliveryTracker extends ChangeNotifier {
  DeliveryTracker(this.role);

  final LinkRole role;
  final _clock = Stopwatch()..start();
  final _pending = <int, Duration>{};
  Timer? _deadline;
  int? _session;
  int? _confirmed;
  Duration? _roundTrip;
  bool _stalled = false;

  int? get confirmed => _confirmed;
  Duration? get roundTrip => _roundTrip;
  bool get stalled => _stalled;

  void sent(int session, int seq) {
    if (_session != session) {
      reset();
      _session = session;
    }
    _pending[seq] = _clock.elapsed;
    if (_pending.length > 64) _pending.remove(_pending.keys.first);
    // No first receipt means delivery is unverified, including on legacy peers.
    _arm();
  }

  void _arm() {
    _deadline ??= Timer(const Duration(seconds: 3), () {
      _stalled = true;
      notifyListeners();
    });
  }

  void accept(AppliedMessage message) {
    if (message.role != role || message.session != _session) return;
    final sentAt = _pending[message.seq];
    if (sentAt == null) return;
    _pending.removeWhere((seq, _) => seq <= message.seq);
    _deadline?.cancel();
    _deadline = null;
    if (_pending.isNotEmpty) _arm();
    _confirmed = message.seq;
    final previous = _roundTrip?.inMilliseconds;
    _roundTrip = _clock.elapsed - sentAt;
    final changed = _stalled || previous != _roundTrip!.inMilliseconds;
    _stalled = false;
    if (changed) notifyListeners();
  }

  void reset() {
    _deadline?.cancel();
    _deadline = null;
    _session = null;
    _pending.clear();
    _confirmed = null;
    final changed = _stalled || _roundTrip != null;
    _stalled = false;
    _roundTrip = null;
    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    _deadline?.cancel();
    super.dispose();
  }
}
