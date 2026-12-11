import 'dart:async';

import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/link/code_pairing.dart';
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

  void Function(String message)? log;

  @override
  set onLog(void Function(String message)? log) => this.log = log;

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

/// In-memory PeerJS-like relay: ids register on the hub, messages to an id
/// that is not there come back as EXPIRE.
class FakeRelayHub {
  final Map<String, FakeRelay> _peers = {};
  bool reachable = true;

  FakeRelay channel() => FakeRelay(this);
}

class FakeRelay implements RelayChannel {
  FakeRelay(this.hub);

  final FakeRelayHub hub;
  final _messages = StreamController<RelayMessage>.broadcast();
  String? id;
  bool closed = false;
  final List<(String, String, String)> sent = [];

  @override
  Stream<RelayMessage> get messages => _messages.stream;

  @override
  Future<void> open(String id) async {
    if (!hub.reachable) throw StateError('no internet');
    if (hub._peers.containsKey(id)) throw RelayIdTaken();
    this.id = id;
    hub._peers[id] = this;
  }

  @override
  void send(String dst, String type, String payload) {
    sent.add((dst, type, payload));
    final target = hub._peers[dst];
    scheduleMicrotask(() {
      if (target != null) {
        target._messages.add(RelayMessage(type, src: id, payload: payload));
      } else {
        _messages.add(RelayMessage('EXPIRE', src: dst));
      }
    });
  }

  /// The relay connection drops on its own (screen lock, Wi-Fi switch).
  void drop() {
    hub._peers.remove(id);
    _messages.add(const RelayMessage(RelayMessage.closed));
  }

  @override
  Future<void> close() async {
    closed = true;
    hub._peers.remove(id);
  }
}
