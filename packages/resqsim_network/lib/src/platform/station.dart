import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../network_protocol.dart';
import '../link/link_transport.dart';
import '../link/link_watch.dart';

bool get onIPad => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
const stationChannel = MethodChannel('resqsim/station');

class StationTransport implements LinkTransport {
  StationTransport(this._send);
  final void Function(String) _send;
  final _messages = StreamController<String>.broadcast();
  final _connection = StreamController<bool>.broadcast();
  bool _up = true;
  @override
  bool get isConnected => _up;
  @override
  Stream<String> get messages => _messages.stream;
  @override
  Stream<bool> get connection => _connection.stream;
  @override
  void send(String message) {
    if (_up) _send(message);
  }

  @override
  Future<void> close() async {
    if (!_up) return;
    _up = false;
    _connection.add(false);
    await Future.wait([_connection.close(), _messages.close()]);
  }
}

/// A new role starts a new generation. Late events from the previous screen
/// must not attach its transport to the current simulation.
class IPadStation extends ChangeNotifier {
  IPadStation(this.role, this.onLink, this.onForget);
  final LinkRole role;
  final void Function(LinkRole, LinkTransport) onLink;
  final void Function(LinkRole) onForget;
  static int _generation = 0;
  final epoch = ++_generation;
  final _watches = <LinkRole, LinkWatch>{};
  final links = <LinkRole, StationTransport>{};
  final states = <LinkRole, String>{};
  final info = <LinkRole, String>{};
  final errors = <LinkRole, String>{};
  Uint8List? qr;
  bool _closed = false;
  bool _started = false;
  bool get host => role == LinkRole.instructor;
  Future<void> start() async {
    _started = true;
    stationChannel.setMethodCallHandler((call) async {
      if (call.method == 'event') handle(Map.of(call.arguments as Map));
    });
    await action('start', role);
  }

  void handle(Map<dynamic, dynamic> data) {
    if (_closed || data['epoch'] != epoch) return;
    final id = LinkRole.values.where((r) => r.name == data['role']).firstOrNull;
    if (id == null || id == LinkRole.instructor || (!host && role != id)) return;
    final event = data['event'] as String;
    final value = data['value'] as String;
    if (event == 'data') {
      links[id]?._messages.add(value);
      return;
    }
    errors.remove(id);
    states[id] = event;
    if (event != 'down') info[id] = value;
    if (event != 'pairing') qr = null;
    _watches.remove(id)?.dispose();
    final old = links.remove(id);
    if (old != null) unawaited(old.close());
    if (event == 'up') {
      final link = StationTransport((text) {
        unawaited(action('send', id, text));
      });
      links[id] = link;
      onLink(id, link);
      if (_started) {
        _watches[id] = LinkWatch(link, host, (_) {
          if (!_closed && identical(links[id], link)) unawaited(action('recover', id));
        });
      }
    } else if (event == 'unpaired') {
      onForget(id);
    }
    notifyListeners();
  }

  Future<void> action(String method, LinkRole id, [String? text]) async {
    if (_closed) return;
    try {
      final result = await stationChannel.invokeMethod<Object?>(method, {
        'epoch': epoch,
        'role': id.name,
        'text': ?text,
      });
      if (!_closed && method == 'show' && states[id] == 'pairing' && result is Uint8List) {
        qr = result;
        notifyListeners();
      }
    } on PlatformException catch (e) {
      if (!_closed) {
        errors[id] = e.message ?? 'Station unavailable';
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    if (_started && epoch == _generation) {
      stationChannel.setMethodCallHandler(null);
      unawaited(stationChannel.invokeMethod<void>('stop', {'epoch': epoch}));
    }
    for (final watch in _watches.values) {
      watch.dispose();
    }
    for (final link in links.values) {
      unawaited(link.close());
    }
    super.dispose();
  }
}
