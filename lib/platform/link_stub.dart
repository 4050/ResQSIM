import '../link/code_pairing.dart';
import '../link/peer_connector.dart';

/// No WebRTC outside the browser.
PeerConnector? createPeerConnector() => null;

PeerConnector? createOfflineConnector() => null;

/// No pairing relay outside the browser.
RelayChannel? createRelay() => null;
