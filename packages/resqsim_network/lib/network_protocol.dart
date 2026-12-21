import 'dart:convert';

/// Bumped on any incompatible change. Devices with different versions
/// refuse to link and show a message instead of misbehaving.
const int linkProtocolVersion = 1;

/// Which device is on the other end. The instructor tablet keeps one link
/// to each of the other devices (a star), so the monitor and the ventilator
/// never talk to each other directly.
enum LinkRole { instructor, monitor, ventilator }

class ProbeFrame {
  const ProbeFrame(this.kind, this.route, this.seq);
  final String kind;
  final String route;
  final int seq;

  String encode() => jsonEncode(toJson());

  factory ProbeFrame.decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?> || json['type'] != 'probe') {
      throw const FormatException('Expected probe');
    }
    return ProbeFrame.fromJson(json);
  }

  Map<String, Object?> toJson() => {
    'type': 'probe',
    'version': linkProtocolVersion,
    'kind': kind,
    'route': route,
    'seq': seq,
  };

  factory ProbeFrame.fromJson(Map<String, Object?> json) {
    final kind = json['kind'];
    final route = json['route'];
    final seq = json['seq'];
    if (json['version'] != linkProtocolVersion ||
        kind is! String ||
        !const {'ping', 'pong', 'leave'}.contains(kind) ||
        route is! String ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(route) ||
        seq is! int ||
        seq < 0 ||
        seq > 0x7fffffff ||
        (kind == 'leave') != (seq == 0)) {
      throw const FormatException('Invalid link probe');
    }
    return ProbeFrame(kind, route, seq);
  }
}
