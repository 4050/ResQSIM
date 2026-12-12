// WebRTC data channel between iPads. No TURN: the iPads must share a Wi-Fi
// network (or one iPad's hotspot); STUN only helps them find each other. The offer and answer travel once
// through the pairing relay (relay_web.dart).

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../engine/link_protocol.dart';
import '../link/link_transport.dart';
import '../link/peer_connector.dart';
import '../link/signal_codec.dart';

export 'relay_web.dart' show createRelay;

PeerConnector? createPeerConnector() => _WebPeerConnector();

PeerConnector? createOfflineConnector() => _WebPeerConnector(offline: true);

/// Public STUN server, used only while pairing (internet is there anyway).
/// Safari without camera permission hides local addresses; the address seen
/// from outside still lets two iPads behind the same router find each other.
const _stun = 'stun:stun.l.google.com:19302';

class _WebPeerConnector implements PeerConnector {
  _WebPeerConnector({bool offline = false})
    : _pc = web.RTCPeerConnection(
        web.RTCConfiguration(iceServers: <web.RTCIceServer>[if (!offline) web.RTCIceServer(urls: _stun.toJS)].toJS),
      ) {
    // Negotiated channel with a fixed id: both sides open it themselves, so
    // nothing depends on "datachannel" events.
    _channel = _pc.createDataChannel('resqsim', web.RTCDataChannelInit(negotiated: true, id: 0));
    _transport = _DataChannelTransport(_pc, _channel);
    _pc.oniceconnectionstatechange = ((web.Event _) => _log?.call('ice ${_pc.iceConnectionState}')).toJS;
    _transport.onState = (s) => _log?.call('connection $s');
  }

  void Function(String message)? _log;

  @override
  set onLog(void Function(String message)? log) => _log = log;

  final web.RTCPeerConnection _pc;
  late final web.RTCDataChannel _channel;
  late final _DataChannelTransport _transport;

  @override
  LinkTransport get transport => _transport;

  /// Waits until all local candidates are known (no trickle ICE: they all go
  /// into one relay message). Gives up after a few seconds and uses what it has.
  Future<void> _gathered() {
    if (_pc.iceGatheringState == 'complete') return Future.value();
    final done = Completer<void>();
    _pc.onicegatheringstatechange = ((web.Event _) {
      if (_pc.iceGatheringState == 'complete' && !done.isCompleted) done.complete();
    }).toJS;
    return done.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => _log?.call('candidate gathering not complete after 4 s, using what we have'),
    );
  }

  Future<String> _localSdp() async {
    await _gathered();
    return _pc.localDescription!.sdp;
  }

  @override
  Future<String> createOffer(LinkRole role) async {
    final offer = (await _pc.createOffer().toDart)!;
    await _pc.setLocalDescription(web.RTCLocalSessionDescriptionInit(type: offer.type, sdp: offer.sdp)).toDart;
    return Signal.fromSdp(await _localSdp(), SignalType.offer, role).encode();
  }

  @override
  Future<void> acceptAnswer(Signal answer) async {
    await _pc.setRemoteDescription(web.RTCSessionDescriptionInit(type: 'answer', sdp: answer.toSdp())).toDart;
  }

  @override
  Future<String> answerOffer(Signal offer, LinkRole myRole) async {
    await _pc.setRemoteDescription(web.RTCSessionDescriptionInit(type: 'offer', sdp: offer.toSdp())).toDart;
    final answer = (await _pc.createAnswer().toDart)!;
    await _pc.setLocalDescription(web.RTCLocalSessionDescriptionInit(type: answer.type, sdp: answer.sdp)).toDart;
    return Signal.fromSdp(await _localSdp(), SignalType.answer, myRole).encode();
  }

  @override
  Future<void> close() => _transport.close();
}

class _DataChannelTransport implements LinkTransport {
  _DataChannelTransport(this._pc, this._channel) {
    _channel.onopen = ((web.Event _) => _set(true)).toJS;
    _channel.onclose = ((web.Event _) => _set(false)).toJS;
    _channel.onmessage = ((web.MessageEvent e) {
      final data = e.data;
      if (data != null && data.isA<JSString>()) _messages.add((data as JSString).toDart);
    }).toJS;
    _pc.onconnectionstatechange = ((web.Event _) {
      final s = _pc.connectionState;
      onState?.call(s);
      if (s == 'failed' || s == 'closed' || s == 'disconnected') _set(false);
      if (s == 'connected' && _channel.readyState == 'open') _set(true);
    }).toJS;
  }

  final web.RTCPeerConnection _pc;
  final web.RTCDataChannel _channel;

  /// Reports peer connection state changes to the pairing log.
  void Function(String state)? onState;
  final _messages = StreamController<String>.broadcast();
  final _connection = StreamController<bool>.broadcast();
  bool _connected = false;

  void _set(bool up) {
    if (_connected == up) return;
    _connected = up;
    _connection.add(up);
  }

  @override
  Stream<String> get messages => _messages.stream;
  @override
  Stream<bool> get connection => _connection.stream;
  @override
  bool get isConnected => _connected;

  @override
  void send(String message) {
    if (_channel.readyState == 'open') _channel.send(message.toJS);
  }

  @override
  Future<void> close() async {
    _channel.close();
    _pc.close();
    _set(false);
  }
}
