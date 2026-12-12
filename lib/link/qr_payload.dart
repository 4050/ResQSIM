import 'dart:math';

import '../engine/link_protocol.dart';
import 'signal_codec.dart';

/// Keep the short-lived code out of HTTP request paths and query strings.
String roomInvitation(Uri base, String code) => Uri(
  scheme: base.scheme,
  host: base.host,
  port: base.hasPort ? base.port : null,
  path: base.path,
  fragment: 'room=$code',
).toString();

String? readInvitation(Uri base, String text) {
  if (text.length > 1024 || !base.isScheme('https')) return null;
  final url = Uri.tryParse(text);
  if (url == null ||
      !url.isScheme('https') ||
      url.userInfo.isNotEmpty ||
      url.host.isEmpty ||
      url.host != base.host ||
      url.port != base.port ||
      url.path != base.path ||
      url.hasQuery) {
    return null;
  }
  return RegExp(r'^room=([0-9]{6})$').firstMatch(url.fragment)?.group(1);
}

/// A fresh challenge ties an answer to the precise offer still on screen.
String newChallenge() {
  final random = Random.secure();
  return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

String offlinePayload(String challenge, String signal) => 'RQS-QR1:$challenge:$signal';

({String challenge, Signal signal}) readOffline(String text, LinkRole role, {String? expectedChallenge}) {
  if (text.length > 1200 || text.contains(RegExp(r'[^!-~]'))) throw const FormatException('Invalid QR data');
  final parts = RegExp(r'^RQS-QR1:([0-9a-f]{32}):(.+)$').firstMatch(text);
  if (parts == null || (expectedChallenge != null && parts[1] != expectedChallenge)) {
    throw const FormatException('Wrong invitation');
  }
  final signal = Signal.decode(parts[2]!);
  final expectedType = expectedChallenge == null ? SignalType.offer : SignalType.answer;
  final ice = RegExp(r'^[a-zA-Z0-9+/]{4,256}$');
  if (role == LinkRole.instructor ||
      signal.role != role ||
      signal.type != expectedType ||
      !ice.hasMatch(signal.ufrag) ||
      !ice.hasMatch(signal.pwd) ||
      signal.pwd.length < 22 ||
      signal.candidates.any((c) => !RegExp(r'^[a-zA-Z0-9.:-]+:[0-9]{1,5}$').hasMatch(c))) {
    throw const FormatException('Invalid offline signal');
  }
  return (challenge: parts[1]!, signal: signal);
}

String deviceInvitation(LinkRole role, String code) => 'RQS-DEVICE1:${role.name}:$code';

(LinkRole, String)? readDeviceInvitation(String raw) {
  final match = RegExp(r'^RQS-DEVICE1:(monitor|ventilator):([0-9]{6})$').firstMatch(raw);
  if (match == null || match.end != raw.length) return null;
  return (LinkRole.values.byName(match[1]!), match[2]!);
}
