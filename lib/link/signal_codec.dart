// Compact WebRTC signalling (first made for QR codes, now sent through the
// pairing relay). Pure Dart.
//
// Two iPads with no server swap connection details by showing and scanning
// QR codes: the instructor shows an "offer", the joining device scans it and
// shows an "answer", the instructor scans that. A full SDP is 1-3 KB, too
// dense for a QR code a camera reads easily, so only the fields a data
// channel needs are kept (about 150 characters) and the SDP is rebuilt on
// the other side.

import 'dart:convert';

import '../engine/link_protocol.dart';

/// Version tag at the start of every code, so an old app can refuse a code
/// it cannot read.
const String signalTag = 'RQS1';

enum SignalType { offer, answer }

class Signal {
  const Signal({
    required this.type,
    required this.role,
    required this.ufrag,
    required this.pwd,
    required this.fingerprint,
    required this.candidates,
  });

  final SignalType type;

  /// In an offer: the device the instructor expects (monitor or ventilator).
  /// In an answer: the device that answers.
  final LinkRole role;
  final String ufrag;
  final String pwd;

  /// SHA-256 DTLS certificate fingerprint, 32 bytes.
  final List<int> fingerprint;

  /// UDP candidates as "address:port" (IPv4, IPv6 or an mDNS .local name),
  /// with "/s" for a server-reflexive (public, via STUN) and "/r" for a
  /// relayed (TURN) address; plain means a local host address.
  final List<String> candidates;

  /// Extracts the fields from a complete SDP (after ICE gathering).
  factory Signal.fromSdp(String sdp, SignalType type, LinkRole role) {
    String? ufrag;
    String? pwd;
    List<int>? fingerprint;
    final candidates = <String>[];
    for (final raw in const LineSplitter().convert(sdp)) {
      final line = raw.trim();
      if (line.startsWith('a=ice-ufrag:')) ufrag ??= line.substring(12);
      if (line.startsWith('a=ice-pwd:')) pwd ??= line.substring(10);
      if (line.toLowerCase().startsWith('a=fingerprint:sha-256 ')) {
        fingerprint ??= [for (final h in line.substring(22).split(':')) int.parse(h, radix: 16)];
      }
      if (line.startsWith('a=candidate:')) {
        // a=candidate:<foundation> <component> <transport> <priority> <address> <port> typ <type> ...
        final f = line.substring(12).split(' ');
        if (f.length >= 8 && f[1] == '1' && f[2].toLowerCase() == 'udp') {
          final suffix = switch (f[7]) {
            'srflx' || 'prflx' => '/s',
            'relay' => '/r',
            _ => '',
          };
          final c = '${f[4]}:${f[5]}$suffix';
          if (!candidates.contains(c)) candidates.add(c);
        }
      }
    }
    if (ufrag == null || pwd == null || fingerprint == null || fingerprint.length != 32) {
      throw const FormatException('SDP lacks ICE credentials or a SHA-256 fingerprint');
    }
    if (candidates.isEmpty) throw const FormatException('SDP has no usable candidates');
    return Signal(type: type, role: role, ufrag: ufrag, pwd: pwd, fingerprint: fingerprint, candidates: candidates);
  }

  /// Text for the QR code: `RQS1|o|monitor|ufrag|pwd|fingerprint|cand,cand`.
  String encode() => [
    signalTag,
    type == SignalType.offer ? 'o' : 'a',
    role.name,
    ufrag,
    pwd,
    base64Url.encode(fingerprint).replaceAll('=', ''),
    candidates.join(','),
  ].join('|');

  factory Signal.decode(String text) {
    final p = text.trim().split('|');
    if (p.length != 7 || p[0] != signalTag) {
      throw const FormatException('Not a ResQSim connection code');
    }
    final type = switch (p[1]) {
      'o' => SignalType.offer,
      'a' => SignalType.answer,
      _ => throw const FormatException('Unknown code type'),
    };
    final role = LinkRole.values.firstWhere(
      (r) => r.name == p[2],
      orElse: () => throw const FormatException('Unknown device role'),
    );
    final List<int> fp;
    try {
      fp = base64Url.decode(base64Url.normalize(p[5]));
    } on FormatException {
      throw const FormatException('Bad fingerprint');
    }
    if (fp.length != 32) throw const FormatException('Bad fingerprint');
    final candidates = p[6].split(',').where((c) => c.isNotEmpty).toList();
    if (p[3].isEmpty || p[4].isEmpty || candidates.isEmpty) {
      throw const FormatException('Incomplete connection code');
    }
    for (final c in candidates) {
      if (_splitCandidate(c) == null) throw FormatException('Bad candidate: $c');
    }
    return Signal(type: type, role: role, ufrag: p[3], pwd: p[4], fingerprint: fp, candidates: candidates);
  }

  /// Minimal SDP for one data channel, accepted by Safari and Chromium.
  String toSdp() {
    final fp = fingerprint.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(':');
    final lines = <String>[
      'v=0',
      'o=- ${ufrag.codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0x7fffffff)} 2 IN IP4 127.0.0.1',
      's=-',
      't=0 0',
      'a=group:BUNDLE 0',
      'a=msid-semantic: WMS',
      'm=application 9 UDP/DTLS/SCTP webrtc-datachannel',
      'c=IN IP4 0.0.0.0',
      for (var i = 0; i < candidates.length; i++) _candidateLine(i, candidates[i]),
      'a=end-of-candidates',
      'a=ice-ufrag:$ufrag',
      'a=ice-pwd:$pwd',
      'a=fingerprint:sha-256 $fp',
      // The instructor always offers; the joining device takes the DTLS client side.
      'a=setup:${type == SignalType.offer ? 'actpass' : 'active'}',
      'a=mid:0',
      'a=sctp-port:5000',
      'a=max-message-size:262144',
    ];
    return '${lines.join('\r\n')}\r\n';
  }

  /// (address, port, ICE type) of an encoded candidate, or null if broken.
  static (String, int, String)? _splitCandidate(String c) {
    var type = 'host';
    var body = c;
    if (c.endsWith('/s')) {
      type = 'srflx';
      body = c.substring(0, c.length - 2);
    } else if (c.endsWith('/r')) {
      type = 'relay';
      body = c.substring(0, c.length - 2);
    }
    final at = body.lastIndexOf(':');
    if (at <= 0) return null;
    final port = int.tryParse(body.substring(at + 1));
    if (port == null || port <= 0 || port > 65535) return null;
    return (body.substring(0, at), port, type);
  }

  static String _candidateLine(int i, String c) {
    final (address, port, type) = _splitCandidate(c)!;
    // UDP, component 1. Type preference as RFC 8445 recommends (host 126,
    // srflx 100, relay 0); within a type the original order is kept.
    final typePref = switch (type) {
      'host' => 126,
      'srflx' => 100,
      _ => 0,
    };
    final priority = (typePref << 24) + ((65535 - i) << 8) + 255;
    final related = type == 'host' ? '' : ' raddr 0.0.0.0 rport 0';
    return 'a=candidate:${i + 1} 1 udp $priority $address $port typ $type$related generation 0';
  }
}
