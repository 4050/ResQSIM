// Messages between the instructor tablet and the other devices (patient
// monitor and ventilator).
// Pure Dart, transport-independent: the same JSON goes over WebRTC or an
// in-process loopback.
//
// The instructor tablet is the source of truth: it runs the patient model
// and sends its state. The monitor only draws (it generates waveforms
// locally from the received numbers). The ventilator runs its lung model
// itself: the instructor sends the lung parameters, pause and new session,
// and the ventilator reports what the students set and what it measures.

import 'dart:convert';

import 'package:resqsim_network/network_protocol.dart';
import 'package:resqsim_ventilation/resqsim_ventilation.dart';

import 'patient.dart';

export 'package:resqsim_network/network_protocol.dart' show LinkRole, linkProtocolVersion;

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
      'applied' => AppliedMessage._fromJson(json),
      'probe' => ProbeMessage._fromJson(json),
      'hello' => HelloMessage._fromJson(json),
      'state' => StateMessage._fromJson(json),
      'lung' => LungMessage._fromJson(json),
      'vent' => VentStatusMessage._fromJson(json),
      final t => throw FormatException('Unknown link message type: $t'),
    };
  }
}

/// First message from each side after connecting.
class HelloMessage extends LinkMessage {
  final String? station;
  const HelloMessage({this.station, required this.role, this.version = linkProtocolVersion});

  final LinkRole role;
  final int version;

  bool get isCompatible => version == linkProtocolVersion;

  @override
  Map<String, Object?> toJson() => {
    'type': 'hello',
    if (station != null) 'station': station,
    'version': version,
    'role': role.name,
  };

  factory HelloMessage._fromJson(Map<String, Object?> j) => HelloMessage(
    station: _station(j),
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
  final String? station;
  final int? revision;
  const StateMessage({
    this.station,
    this.revision,
    required this.seq,
    required this.vitals,
    required this.paused,
    required this.elapsed,
    this.session = 0,
    this.capnoProfile = CapnoProfile.normal,
    this.faults = const {},
  });
  final int session;
  final CapnoProfile capnoProfile;
  final Set<SignalFault> faults;

  /// Increases with every state message; the monitor ignores older ones.
  final int seq;
  final VitalSigns vitals;
  final bool paused;

  /// Session time on the instructor tablet.
  final Duration elapsed;

  @override
  Map<String, Object?> toJson() => {
    'type': 'state',
    if (station != null) 'station': station,
    'seq': seq,
    if (revision != null) 'revision': revision,
    'vitals': {for (final v in Vital.values) v.name: vitals[v]},
    'paused': paused,
    'elapsedMs': elapsed.inMilliseconds,
    'session': session,
    if (capnoProfile != CapnoProfile.normal) 'capnoProfile': capnoProfile.name,
    'faults': [for (final f in faults) f.name],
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
      station: _station(j),
      revision: j.containsKey('revision') ? _counter(j, 'revision') : null,
      session: j.containsKey("session") ? _counter(j, 'session') : 0,
      capnoProfile: CapnoProfile.values.where((p) => p.name == j['capnoProfile']).firstOrNull ?? CapnoProfile.normal,
      faults: {
        for (final fault in SignalFault.values)
          if (j["faults"] case List items when items.contains(fault.name)) fault,
      },
      seq: _counter(j, 'seq'),
      vitals: VitalSigns(values),
      paused: paused,
      elapsed: Duration(milliseconds: _counter(j, 'elapsedMs')),
    );
  }
}

/// Instructor -> ventilator: the simulated lung and the session, sent on
/// every change and as a heartbeat (like [StateMessage]).
class LungMessage extends LinkMessage {
  final Set<VentAlarm> manual;
  final String? station;
  final int? revision;
  const LungMessage({
    this.station,
    this.elapsed,
    this.revision,
    required this.seq,
    this.manual = const {},
    required this.lung,
    required this.paused,
    required this.session,
  });

  final int seq;
  final Lung lung;
  final Duration? elapsed;

  /// The instructor paused the session; the ventilator stops too.
  final bool paused;

  /// Counts the instructor's "new session" presses; when it changes the
  /// ventilator starts over.
  final int session;

  @override
  Map<String, Object?> toJson() => {
    'type': 'lung',
    if (station != null) 'station': station,
    if (manual.isNotEmpty) 'manual': manual.map((a) => a.name).toList(),
    'seq': seq,
    if (elapsed != null) 'elapsedMs': elapsed!.inMilliseconds,
    if (revision != null) 'revision': revision,
    'compliance': lung.compliance,
    'resistance': lung.resistance,
    if (lung.leak > 0) 'leak': lung.leak,
    if (lung.fault != null) 'fault': lung.fault!.name,
    'paused': paused,
    'session': session,
  };

  factory LungMessage._fromJson(Map<String, Object?> j) {
    final paused = j['paused'];
    if (paused is! bool) throw const FormatException('lung.paused missing');
    return LungMessage(
      station: _station(j),
      elapsed: j.containsKey('elapsedMs') ? Duration(milliseconds: _counter(j, 'elapsedMs')) : null,
      revision: j.containsKey('revision') ? _counter(j, 'revision') : null,
      manual: _manual(j),
      seq: _counter(j, 'seq'),
      // Kept within the panel limits, like the vitals.
      lung: Lung(
        fault: VentFault.values.where((f) => f.name == j["fault"]).firstOrNull,
        compliance: LungParam.compliance.clamp(_num(j, 'compliance')),
        resistance: LungParam.resistance.clamp(_num(j, 'resistance')),
        leak: j.containsKey('leak') ? LungParam.leak.clamp(_num(j, 'leak')) : 0,
      ),
      paused: paused,
      session: _counter(j, 'session'),
    );
  }
}

/// Ventilator -> instructor: the settings in use and the last breath's
/// measurements (null before the first complete breath).
class VentStatusMessage extends LinkMessage {
  final Set<VentAlarm>? manual;
  // Older ventilators and the first greeting can omit the generation.
  final int? session;
  final String? station;
  const VentStatusMessage({
    this.station,
    this.session,
    this.manual,
    required this.seq,
    required this.settings,
    this.standby = false,
    this.measurements,
  });

  final int seq;
  final bool standby;
  final VentSettings settings;
  final BreathMeasurements? measurements;

  @override
  Map<String, Object?> toJson() {
    final m = measurements;
    return {
      'type': 'vent',
      if (station != null) 'station': station,
      if (session != null) 'session': session,
      if (manual != null) 'manual': manual!.map((a) => a.name).toList(),
      if (standby) 'standby': true,
      'seq': seq,
      'mode': settings.mode.name,
      'settings': {for (final s in VentSetting.values) s.name: settings[s]},
      'measured': m == null
          ? null
          : {
              'peak': m.peakPressure,
              'plateau': m.plateauPressure,
              'mean': m.meanPressure,
              'peep': m.peep,
              'totalPeep': m.totalPeep,
              'vte': m.exhaledVolume,
              'mv': m.minuteVolume,
              'rate': m.rate,
            },
    };
  }

  factory VentStatusMessage._fromJson(Map<String, Object?> j) {
    final mode = VentMode.values.firstWhere(
      (m) => m.name == j['mode'],
      orElse: () => throw FormatException('Unknown ventilation mode: ${j['mode']}'),
    );
    final raw = j['settings'];
    if (raw is! Map<String, Object?>) throw const FormatException('vent.settings missing');
    var settings = VentSettings.initial().withMode(mode);
    for (final s in VentSetting.values) {
      settings = settings.withValue(s, _num(raw, s.name));
    }
    final m = j['measured'];
    BreathMeasurements? measured;
    if (m is Map<String, Object?>) {
      measured = BreathMeasurements(
        peakPressure: _num(m, 'peak'),
        plateauPressure: _num(m, 'plateau'),
        meanPressure: _num(m, 'mean'),
        peep: _num(m, 'peep'),
        totalPeep: _num(m, 'totalPeep'),
        exhaledVolume: _num(m, 'vte'),
        minuteVolume: _num(m, 'mv'),
        rate: _num(m, 'rate'),
      );
    } else if (m != null) {
      throw const FormatException('vent.measured is not an object');
    }
    return VentStatusMessage(
      station: _station(j),
      session: j.containsKey('session') ? _counter(j, 'session') : null,
      manual: j.containsKey("manual") ? _manual(j) : null,
      seq: _counter(j, 'seq'),
      standby: j['standby'] == true,
      settings: settings,
      measurements: measured,
    );
  }
}

Set<VentAlarm> _manual(Map<String, Object?> j) {
  final raw = j['manual'];
  if (raw == null) return const {};
  if (raw is! List) throw const FormatException('Invalid alarm list');
  return Set.unmodifiable(VentAlarms.manualChoices.where((a) => raw.contains(a.name)));
}

double _num(Map<String, Object?> j, String key) {
  final x = j[key];
  if (x is! num || !x.isFinite) throw FormatException('$key missing');
  return x.toDouble();
}

String? _station(Map<String, Object?> json) {
  if (!json.containsKey('station')) return null;
  final id = json['station'];
  if (id is! String || id.length != 32 || !RegExp(r'^[0-9a-f]+$').hasMatch(id)) {
    throw const FormatException('Invalid station identifier');
  }
  return id;
}

int _counter(Map<String, Object?> j, String key) {
  final value = _int(j, key);
  if (value < 0) throw FormatException('Negative $key');
  return value;
}

int _int(Map<String, Object?> j, String key) {
  final x = j[key];
  if (x is! int) throw FormatException('$key missing');
  return x;
}

/// Optional acknowledgement of an applied snapshot. Older peers ignore it.
class AppliedMessage extends LinkMessage {
  const AppliedMessage(this.role, this.session, this.seq);

  final LinkRole role;
  final int session;
  final int seq;

  @override
  Map<String, Object?> toJson() => {'type': 'applied', 'role': role.name, 'session': session, 'seq': seq};

  factory AppliedMessage._fromJson(Map<String, Object?> json) {
    final role = switch (json['role']) {
      'monitor' => LinkRole.monitor,
      'ventilator' => LinkRole.ventilator,
      _ => throw const FormatException('Invalid acknowledgement role'),
    };
    final session = _int(json, 'session');
    final seq = _int(json, 'seq');
    if (session < 0 || seq < 0) throw const FormatException('Invalid acknowledgement counter');
    return AppliedMessage(role, session, seq);
  }
}

/// Optional direct-channel liveness extension. The route is scoped to one pairing.
class ProbeMessage extends LinkMessage {
  const ProbeMessage(this.kind, this.route, this.seq);
  final String kind;
  final String route;
  final int seq;

  @override
  Map<String, Object?> toJson() => ProbeFrame(kind, route, seq).toJson();

  factory ProbeMessage._fromJson(Map<String, Object?> json) {
    final frame = ProbeFrame.fromJson(json);
    return ProbeMessage(frame.kind, frame.route, frame.seq);
  }
}
