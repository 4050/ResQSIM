import '../engine/link_protocol.dart';
import 'link_transport.dart';
import 'signal_codec.dart';

/// One direct connection between the instructor tablet and another device,
/// set up by swapping an offer and an answer (through the relay, see
/// code_pairing.dart). Implemented with WebRTC in lib/platform/; unavailable
/// (null) outside the browser.
abstract class PeerConnector {
  /// Device: starts a connection as [role] and returns its offer.
  Future<String> createOffer(LinkRole role);

  /// Device: finishes the connection with the instructor's answer.
  Future<void> acceptAnswer(Signal answer);

  /// Instructor: answers a device's offer.
  Future<String> answerOffer(Signal offer, LinkRole myRole);

  /// Opens once both sides are done.
  LinkTransport get transport;

  /// Receives technical events (ICE and connection states) for the
  /// on-screen pairing log. Set by the pairing; may be left unused.
  set onLog(void Function(String message)? log);

  Future<void> close();
}
