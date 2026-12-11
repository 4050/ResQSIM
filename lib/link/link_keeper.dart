// Reconnecting a paired link by a button: when the direct connection has
// dropped (Wi-Fi hiccup, iPad asleep, browser tab in the background), each
// side can pair again with the code it used the first time, so nobody has
// to type anything. The instructor registers the same code on the relay
// again and waits; the device sends its request to it (and keeps resending
// for a while, so the order in which the buttons are pressed does not
// matter much).

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'code_pairing.dart';
import 'link_transport.dart';

class LinkKeeper extends ChangeNotifier {
  LinkKeeper({required this.code, required this.isInstructor, required this.newPairing, required this.onLinked});

  /// The code both sides paired with.
  final String code;
  final bool isInstructor;

  /// A fresh pairing (new connector and relay) for one attempt; the
  /// instructor's must use [code]. Null when linking is not available.
  final CodePairing? Function() newPairing;

  /// A new connection is open; the caller moves its link onto it.
  final void Function(LinkTransport transport) onLinked;

  CodePairing? _pairing;
  bool _disposed = false;
  CodeProblem? _lastProblem;
  String? _lastDetail;

  /// Pairing again is under way.
  bool get reconnecting => _pairing != null;

  /// Why the last attempt failed, if it did; cleared by the next attempt.
  CodeProblem? get lastProblem => _lastProblem;
  String? get lastDetail => _lastDetail;

  /// The attempt in progress, for its log.
  CodePairing? get pairing => _pairing;

  /// Starts pairing again with [code]. Does nothing while an attempt runs.
  void reconnect() {
    if (_disposed || _pairing != null) return;
    _lastProblem = null;
    _lastDetail = null;
    final p = newPairing();
    if (p == null) {
      _lastProblem = CodeProblem.unsupported;
      notifyListeners();
      return;
    }
    _pairing = p;
    p.addListener(_onPairing);
    notifyListeners();
    unawaited(_run(p));
  }

  /// Stops an attempt in progress.
  void cancel() {
    final p = _pairing;
    if (p == null) return;
    _drop(p, closeConnection: true);
    notifyListeners();
  }

  Future<void> _run(CodePairing p) async {
    await p.start();
    if (!isInstructor && identical(p, _pairing) && p.step == CodeStep.enteringCode) {
      await p.submit(code);
    }
  }

  void _onPairing() {
    final p = _pairing;
    if (p == null || _disposed) return;
    if (p.step == CodeStep.connected) {
      _drop(p, closeConnection: false);
      onLinked(p.transport);
      notifyListeners();
    } else if (p.step == CodeStep.failed) {
      _lastProblem = p.problem;
      _lastDetail = p.detail;
      _drop(p, closeConnection: true);
      notifyListeners();
    }
  }

  void _drop(CodePairing p, {required bool closeConnection}) {
    p.removeListener(_onPairing);
    if (closeConnection) p.connector.close();
    _pairing = null;
    // Deferred: this may run inside p's own notifyListeners.
    scheduleMicrotask(p.dispose);
  }

  @override
  void dispose() {
    _disposed = true;
    final p = _pairing;
    _pairing = null;
    if (p != null) {
      p.removeListener(_onPairing);
      p.connector.close();
      p.dispose();
    }
    super.dispose();
  }
}
