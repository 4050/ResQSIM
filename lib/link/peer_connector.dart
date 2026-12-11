import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../engine/link_protocol.dart';
import 'link_transport.dart';
import 'signal_codec.dart';

/// One direct connection between the instructor tablet and another device,
/// set up by swapping two QR codes. Implemented with WebRTC in
/// lib/platform/; unavailable (null) outside the browser.
abstract class PeerConnector {
  /// Instructor: starts a connection for a device of [role] and returns the
  /// code to show as a QR.
  Future<String> createOffer(LinkRole role);

  /// Instructor: finishes the connection with the device's answer.
  Future<void> acceptAnswer(Signal answer);

  /// Device: answers the instructor's offer and returns the code to show.
  Future<String> answerOffer(Signal offer, LinkRole myRole);

  /// Opens once both sides are done.
  LinkTransport get transport;

  Future<void> close();
}

/// The back camera, for reading the other device's QR code.
abstract class QrCamera {
  /// Asks for camera permission and starts the video. On iPad this also
  /// lets Safari share local network addresses with WebRTC, so call it
  /// before [PeerConnector.createOffer].
  Future<void> start();

  /// Current frame as (width, height, ARGB pixels), or null if not ready.
  (int, int, Int32List)? grabFrame();

  /// Live camera picture.
  Widget preview();

  void stop();
}
