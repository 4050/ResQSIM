import '../link/peer_connector.dart';

/// No WebRTC outside the browser.
PeerConnector? createPeerConnector() => null;

/// No camera outside the browser.
QrCamera? createQrCamera() => null;
