import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../network_protocol.dart';
import 'link/code_pairing.dart';
import 'link/peer_connector.dart';
import 'platform/link_platform.dart' as link_platform;

/// Makes the pieces of a pairing; tests pass fakes.
class LinkFactories {
  const LinkFactories({
    this.stationOnLaunch = kIsWeb,
    this.connector = link_platform.createPeerConnector,
    this.relay = link_platform.createRelay,
  });

  final bool stationOnLaunch;
  final PeerConnector? Function() connector;
  final RelayChannel? Function() relay;

  /// Instructor pairing for [device], or null when linking is not available.
  /// [code] reuses the code of an earlier pairing (reconnecting).
  CodePairing? instructorFlow(LinkRole device, {String? code, bool reverse = false}) {
    final c = connector();
    if (c == null) return null;
    final r = relay();
    if (r == null) {
      unawaited(c.close());
      return null;
    }
    return CodePairing.instructor(connector: c, relay: r, device: device, fixedCode: code, reverse: reverse);
  }

  CodePairing? deviceFlow(LinkRole myRole, {Set<LinkRole>? vacant}) {
    final c = connector();
    if (c == null) return null;
    final r = relay();
    if (r == null) {
      unawaited(c.close());
      return null;
    }
    return CodePairing.device(
      connector: c,
      relay: r,
      myRole: myRole,
      reverse: vacant != null,
      allowedDevices: vacant ?? const {},
    );
  }
}
