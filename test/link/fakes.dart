import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/peer_connector.dart';
import 'package:resqsim/link/signal_codec.dart';

/// A valid-looking code for [type] and [role].
String fakeCode(SignalType type, LinkRole role) => Signal(
  type: type,
  role: role,
  ufrag: 'abcd',
  pwd: 'p' * 22,
  fingerprint: List.filled(32, 7),
  candidates: const ['192.168.0.10:5000'],
).encode();

/// Two fake connectors joined by a loopback: whichever side calls
/// acceptAnswer/answerOffer "opens" the channel when [linkUp] is called.
class FakeConnector implements PeerConnector {
  FakeConnector(this._transport) {
    _transport.setLinkUp(false);
  }

  final LoopbackTransport _transport;
  final List<String> calls = [];
  bool failOffer = false;

  @override
  LinkTransport get transport => _transport;

  void linkUp() => _transport.setLinkUp(true);

  @override
  Future<String> createOffer(LinkRole role) async {
    calls.add('offer:${role.name}');
    if (failOffer) throw StateError('no WebRTC');
    return fakeCode(SignalType.offer, role);
  }

  @override
  Future<void> acceptAnswer(Signal answer) async => calls.add('accept:${answer.role.name}');

  @override
  Future<String> answerOffer(Signal offer, LinkRole myRole) async {
    calls.add('answer:${myRole.name}');
    return fakeCode(SignalType.answer, myRole);
  }

  @override
  Future<void> close() async => calls.add('close');
}

/// Camera that returns a dummy frame; tests choose what the decoder "sees".
class FakeCamera implements QrCamera {
  bool started = false;
  bool stopped = false;
  bool deny = false;

  @override
  Future<void> start() async {
    if (deny) throw StateError('denied');
    started = true;
  }

  @override
  (int, int, Int32List)? grabFrame() => started ? (1, 1, Int32List(1)) : null;

  @override
  Widget preview() => const SizedBox(key: Key('fakeCameraPreview'));

  @override
  void stop() => stopped = true;
}
