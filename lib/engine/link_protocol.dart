// Messages between the instructor tablet and the other devices (patient
// monitor now, ventilator later).
// Pure Dart, transport-independent: the same JSON goes over WebRTC or an
// in-process loopback.
//
// The instructor tablet is the source of truth: it runs the patient model
// and sends its state. The monitor only draws (it generates waveforms
// locally from the received numbers) and, later, sends student actions.

import 'dart:convert';

import 'patient.dart';

/// Bumped on any incompatible change. Devices with different versions
/// refuse to link and show a message instead of misbehaving.
const int linkProtocolVersion = 1;

/// Which device is on the other end. The instructor tablet keeps one link
/// to each of the other devices (a star), so the monitor and the ventilator
/// never talk to each other directly.
enum LinkRole { instructor, monitor, ventilator }

sealed class LinkMessage {
  const LinkMessage();

  Map<String, Object?> toJson();

  String encode() => jsonEncode(toJson());

  /// Parses one message. Throws [FormatException] on anything malformed or
  /// unknown, so a bad packet never reaches the UI.
  static LinkMessage decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Link message is not JSON');
    }
    if (json is! Map<String, Object?>) {
      throw const FormatException('Link message is not an object');
    }
    return switch (json['type']) {
      'hello' => HelloMessage._fromJson(json),
      'state' => StateMessage._fromJson(json),
      final t => throw FormatException('Unknown link message type: $t'),
    };
  }
}

/// First message from each side after connecting.
class HelloMessage extends LinkMessage {
  const HelloMessage({required this.role, this.version = linkProtocolVersion});

  final LinkRole role;
  final int version;

  bool get isCompatible => version == linkProtocolVersion;

  @override
  Map<String, Object?> toJson() => {'type': 'hello', 'version': version, 'role': role.name};

  factory HelloMessage._fromJson(Map<String, Object?> j) => HelloMessage(
    version: _int(j, 'version'),
    role: LinkRole.values.firstWhere(
      (r) => r.name == j['role'],
      orElse: () => throw FormatException('Unknown role: ${j['role']}'),
    ),
  );
}

/// Full patient state as the monitor should show it now. Sent on every
/// change and a few times a second as a heartbeat, so a monitor that
/// (re)connects catches up with one message and a lost packet does no harm.
class StateMessage extends LinkMessage {
  const StateMessage({required this.seq, required this.vitals, required this.paused, required this.elapsed});

  /// Increases with every state message; the monitor ignores older ones.
  final int seq;
  final VitalSigns vitals;
  final bool paused;

  /// Session time on the instructor tablet.
  final Duration elapsed;

  @override
  Map<String, Object?> toJson() => {
    'type': 'state',
    'seq': seq,
    'vitals': {for (final v in Vital.values) v.name: vitals[v]},
    'paused': paused,
    'elapsedMs': elapsed.inMilliseconds,
  };

  factory StateMessage._fromJson(Map<String, Object?> j) {
    final raw = j['vitals'];
    if (raw is! Map<String, Object?>) throw const FormatException('state.vitals missing');
    final values = <Vital, double>{};
    for (final v in Vital.values) {
      final x = raw[v.name];
      if (x is! num || !x.isFinite) throw FormatException('state.vitals.${v.name} missing');
      // A remote device never pushes the monitor outside the slider limits.
      values[v] = v.clamp(x.toDouble());
    }
    final paused = j['paused'];
    if (paused is! bool) throw const FormatException('state.paused missing');
    return StateMessage(
      seq: _int(j, 'seq'),
      vitals: VitalSigns(values),
      paused: paused,
      elapsed: Duration(milliseconds: _int(j, 'elapsedMs')),
    );
  }
}

int _int(Map<String, Object?> j, String key) {
  final x = j[key];
  if (x is! int) throw FormatException('$key missing');
  return x;
}
