import 'engine/link_protocol.dart';
import 'link/code_pairing.dart';
import 'link/peer_connector.dart';
import 'platform/link_platform.dart' as link_platform;

/// Makes the pieces of a pairing; tests pass fakes.
class LinkFactories {
  const LinkFactories({this.connector = link_platform.createPeerConnector, this.relay = link_platform.createRelay});

  final PeerConnector? Function() connector;
  final RelayChannel? Function() relay;

  /// Instructor pairing for [device], or null when linking is not available.
  /// [code] reuses the code of an earlier pairing (reconnecting).
  CodePairing? instructorFlow(LinkRole device, {String? code}) {
    final c = connector();
    final r = relay();
    if (c == null || r == null) return null;
    return CodePairing.instructor(connector: c, relay: r, device: device, fixedCode: code);
  }

  CodePairing? deviceFlow(LinkRole myRole) {
    final c = connector();
    final r = relay();
    if (c == null || r == null) return null;
    return CodePairing.device(connector: c, relay: r, myRole: myRole);
  }
}
