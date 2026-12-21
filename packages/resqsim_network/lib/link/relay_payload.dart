// The public PeerJS cloud server checks that OFFER and ANSWER messages look
// like the ones the PeerJS library sends (an SDP plus connection fields) and
// drops the sender's connection otherwise. So our compact connection code
// travels inside a PeerJS-shaped payload: a full SDP rebuilt from the code
// (Signal.toSdp) and the code itself in `metadata.signal`.

import 'signal_codec.dart';

/// Wraps a ResQSim connection [code] for the relay. [connectionId] only
/// needs to be unique per pairing. Throws [FormatException] for a code that
/// is not ours.
Map<String, Object?> wrapRelayPayload(String code, String connectionId) {
  final signal = Signal.decode(code);
  final offer = signal.type == SignalType.offer;
  return {
    'sdp': {'type': offer ? 'offer' : 'answer', 'sdp': signal.toSdp()},
    'type': 'data',
    'connectionId': connectionId,
    if (offer) ...{'label': 'resqsim', 'reliable': true, 'serialization': 'raw'},
    'browser': 'resqsim',
    'metadata': {'signal': code},
  };
}

/// The ResQSim connection code inside a relay payload, or null for anything
/// else (a plain string is accepted too, e.g. from a self-hosted relay).
String? unwrapRelayPayload(Object? payload) {
  if (payload is String) return payload;
  if (payload is Map) {
    final meta = payload['metadata'];
    if (meta is Map && meta['signal'] is String) return meta['signal'] as String;
  }
  return null;
}
