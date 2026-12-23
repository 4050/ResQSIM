import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'link/code_pairing.dart';
import 'link/link_keeper.dart';
import 'link/link_transport.dart';
import 'link/pairing_room.dart';
import 'link_factories.dart';
import '../network_protocol.dart';
import 'platform/station.dart';

/// Application state that survives a transport change.
abstract interface class NetworkEndpoint {
  LinkTransport get transport;
  void attach(LinkTransport transport);
  void dispose();
}

/// Owns one session per device role. The device role identifies a slot
/// on both sides of the connection, including the instructor.
class NetworkEngine<T extends NetworkEndpoint> extends ChangeNotifier {
  NetworkEngine({required this.role, required this.createEndpoint, this.factories = const LinkFactories()});

  final LinkRole role;
  final T Function(LinkRole, LinkTransport) createEndpoint;
  final LinkFactories factories;
  final _links = <LinkRole, T>{};
  final _keepers = <LinkRole, LinkKeeper>{};
  late final links = UnmodifiableMapView(_links);
  late final keepers = UnmodifiableMapView(_keepers);
  IPadStation? _station;
  IPadStation? get station => _station;
  PairingRoom? _room;
  PairingRoom? get room => _room;
  CodePairing? _pairing;
  CodePairing? get pairing => _pairing;
  bool _disposed = false;
  bool _started = false;

  bool get host => role == LinkRole.instructor;
  Set<LinkRole> get vacant => {LinkRole.monitor, LinkRole.ventilator}..removeAll(_links.keys);

  void start({required bool native, bool invitation = false}) {
    if (_started || _disposed) return;
    _started = true;
    if (native) {
      _station = IPadStation(role, (id, channel) => connect(id, channel), disconnect);
      _station!.start();
    } else if (!host && (invitation || factories.stationOnLaunch)) {
      begin(role, reverse: !invitation);
    }
  }

  bool openRoom() {
    if (_disposed || !host || station != null || vacant.isEmpty) return false;
    closeRoom();
    cancel();
    final relay = factories.relay();
    if (relay == null) return false;
    late final PairingRoom active;
    active = PairingRoom(relay: relay, connector: factories.connector, onJoined: (id, channel, code) {
      if (_room != active || _links.containsKey(id)) {
        _reject(channel);
        return;
      }
      connect(id, channel, code: code);
    });
    _room = active;
    unawaited(active.open(vacant));
    return true;
  }

  void closeRoom() {
    final old = _room;
    _room = null;
    old?.dispose();
  }

  bool begin(LinkRole id, {bool reverse = false}) {
    if (_disposed || station != null || (!host && id != role)) return false;
    closeRoom();
    cancel();
    if (host) {
      _pairing = id == LinkRole.instructor
          ? factories.deviceFlow(id, vacant: vacant)
          : factories.instructorFlow(id);
    } else {
      _pairing = reverse ? factories.instructorFlow(role, reverse: true) : factories.deviceFlow(role);
    }
    return _pairing != null;
  }

  void cancel() {
    final old = _pairing;
    _pairing = null;
    if (old == null) return;
    unawaited(old.connector.close());
    old.dispose();
  }

  void Function(LinkTransport) get completePairing {
    final flow = _pairing;
    return (channel) {
      if (flow == null || !identical(_pairing, flow)) {
        _reject(channel);
        return;
      }
      final id = host ? flow.matchedRole ?? flow.peerRole : role;
      final code = flow.step == CodeStep.connected ? flow.code : null;
      _pairing = null;
      flow.dispose();
      connect(id, channel, code: code);
    };
  }

  void _reject(LinkTransport channel) {
    if (!_links.values.any((link) => identical(link.transport, channel))) {
      unawaited(channel.close());
    }
  }

  void connect(LinkRole id, LinkTransport channel, {String? code}) {
    if (_disposed || id == LinkRole.instructor || (!host && role != id)) {
      _reject(channel);
      return;
    }
    if (_links.values.any((link) => identical(link.transport, channel))) return;
    final current = _links[id];
    // Pairing a lost device again keeps its endpoint and the state it holds,
    // such as the lung the instructor has set.
    _keepers.remove(id)?.dispose();
    if (current != null) _replace(current, channel);
    final endpoint = current ?? (_links[id] = createEndpoint(id, channel));
    if (code != null) {
      _keepers[id] = LinkKeeper(
        code: code,
        isInstructor: host,
        newPairing: () => host ? factories.instructorFlow(id, code: code) : factories.deviceFlow(id),
        onLinked: (next) {
          if (identical(_links[id], endpoint)) {
            _replace(endpoint, next);
          } else {
            _reject(next);
          }
        },
      )..watch(channel);
    }
    notifyListeners();
  }

  void _replace(T endpoint, LinkTransport next) {
    final old = endpoint.transport;
    if (identical(old, next)) return;
    endpoint.attach(next);
    unawaited(old.close());
  }

  void _release(LinkRole id) {
    _keepers.remove(id)?.dispose();
    final endpoint = _links.remove(id);
    if (endpoint == null) return;
    unawaited(endpoint.transport.close());
    endpoint.dispose();
  }

  void disconnect(LinkRole id) {
    if (!_links.containsKey(id)) return;
    _release(id);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    closeRoom();
    cancel();
    _station?.dispose();
    for (final id in _links.keys.toList()) {
      _release(id);
    }
    super.dispose();
  }
}
