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
