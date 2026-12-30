import 'dart:async';

import 'package:resqsim_network/resqsim_network.dart';

abstract interface class DisplayEndpoint implements NetworkEndpoint {
  bool get isConnected;
  bool get versionMismatch;
}

/// An endpoint survives automatic transport replacement. Explicit disconnect
/// disposes it, so the next pairing can select a different instructor.
final class StationBinding {
  String? _id;
  String? get id => _id;
  bool _rejected = false;

  void attach() => _rejected = false;

  bool accept(String? incoming, LinkTransport transport) {
    if (_rejected || !transport.isConnected) return false;
    if (_id != null && incoming != _id) {
      _rejected = true;
      unawaited(transport.close());
      return false;
    }
    _id ??= incoming;
    return true;
  }
}

/// Packet numbers restart after attach. Instructor revisions and time do not.
/// Equal revisions are valid heartbeats and can carry advancing vital signs.
final class SnapshotCursor {
  int? _session;
  int? _revision;
  Duration? _elapsed;

  int? get revision => _revision;
  Duration? get elapsed => _elapsed;

  bool accept(int session, int? revision, Duration? elapsed, {required bool sameStation}) {
    if (sameStation && _session != null) {
      if (session < _session!) return false;
      if (_revision != null && revision == null) return false;
      if (_elapsed != null && elapsed == null) return false;
      if (session == _session) {
        if (_revision != null && revision! < _revision!) return false;
        if (_elapsed != null && elapsed! < _elapsed!) return false;
      }
    }
    _session = session;
    _revision = revision;
    _elapsed = elapsed;
    return true;
  }
}
