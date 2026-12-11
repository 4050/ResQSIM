// WebRTC data channel and camera access for pairing devices by QR code.
// No servers: no STUN or TURN, the iPads must share a Wi-Fi network (or one
// iPad's hotspot). Signalling is the QR codes themselves.

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../engine/link_protocol.dart';
import '../link/link_transport.dart';
import '../link/peer_connector.dart';
import '../link/qr_codec.dart';
import '../link/signal_codec.dart';

PeerConnector? createPeerConnector() => _WebPeerConnector();

QrCamera? createQrCamera() => _WebQrCamera();

class _WebPeerConnector implements PeerConnector {
  _WebPeerConnector() {
    // Negotiated channel with a fixed id: both sides open it themselves, so
    // nothing depends on "datachannel" events.
    _channel = _pc.createDataChannel('resqsim', web.RTCDataChannelInit(negotiated: true, id: 0));
    _transport = _DataChannelTransport(_pc, _channel);
  }

  final web.RTCPeerConnection _pc = web.RTCPeerConnection(web.RTCConfiguration(iceServers: <web.RTCIceServer>[].toJS));
  late final web.RTCDataChannel _channel;
  late final _DataChannelTransport _transport;

  @override
  LinkTransport get transport => _transport;

  /// Waits until all local candidates are known (no trickle ICE: they all go
  /// into one QR code). Gives up after a few seconds and uses what it has.
  Future<void> _gathered() {
    if (_pc.iceGatheringState == 'complete') return Future.value();
    final done = Completer<void>();
    _pc.onicegatheringstatechange = ((web.Event _) {
      if (_pc.iceGatheringState == 'complete' && !done.isCompleted) done.complete();
    }).toJS;
    return done.future.timeout(const Duration(seconds: 4), onTimeout: () {});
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
      if (s == 'failed' || s == 'closed' || s == 'disconnected') _set(false);
      if (s == 'connected' && _channel.readyState == 'open') _set(true);
    }).toJS;
  }

  final web.RTCPeerConnection _pc;
  final web.RTCDataChannel _channel;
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

class _WebQrCamera implements QrCamera {
  static const _viewType = 'resqsim-camera';
  static bool _registered = false;
  static final web.HTMLVideoElement _video = web.HTMLVideoElement()
    ..autoplay = true
    ..muted = true
    ..setAttribute('playsinline', 'true')
    ..style.width = '100%'
    ..style.height = '100%'
    ..style.objectFit = 'cover';

  final web.HTMLCanvasElement _canvas = web.HTMLCanvasElement();
  web.MediaStream? _stream;

  @override
  Future<void> start() async {
    if (!_registered) {
      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _video);
      _registered = true;
    }
    final constraints = web.MediaStreamConstraints(video: {'facingMode': 'environment'}.jsify()!, audio: false.toJS);
    _stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;
    _video.srcObject = _stream;
    await _video.play().toDart;
  }

  @override
  (int, int, Int32List)? grabFrame() {
    final vw = _video.videoWidth;
    final vh = _video.videoHeight;
    if (vw == 0 || vh == 0) return null;
    // Smaller frames decode faster; a QR on a nearby screen stays readable.
    final scale = vw > 640 ? 640 / vw : 1.0;
    final w = (vw * scale).round();
    final h = (vh * scale).round();
    _canvas
      ..width = w
      ..height = h;
    final ctx = _canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    ctx.drawImage(_video, 0, 0, w, h);
    final rgba = ctx.getImageData(0, 0, w, h).data.toDart;
    return (w, h, rgbaToArgb(Uint8List.view(rgba.buffer, rgba.offsetInBytes, rgba.lengthInBytes)));
  }

  @override
  Widget preview() => const HtmlElementView(viewType: _viewType);

  @override
  void stop() {
    final tracks = _stream?.getTracks().toDart ?? const <web.MediaStreamTrack>[];
    for (final t in tracks) {
      t.stop();
    }
    _stream = null;
  }
}
