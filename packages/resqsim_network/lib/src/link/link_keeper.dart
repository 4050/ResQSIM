import 'dart:async';

import 'package:flutter/foundation.dart';

import 'code_pairing.dart';
import 'link_transport.dart';
import 'link_watch.dart';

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

  LinkWatch? _watch;
  String? _route;
  Timer? _retry;
  Timer? _deadline;
  int _attempt = 0;

  bool get recovering => _route != null && reconnecting;

  void watch(LinkTransport transport) {
    _watch?.dispose();
    _watch = LinkWatch(transport, isInstructor, (route) {
      if (_disposed || reconnecting) return;
      _route = route;
      unawaited(transport.close());
      reconnect();
    });
  }

  CodePairing? _pairing;
  bool _disposed = false;
  CodeProblem? _lastProblem;
  String? _lastDetail;

  /// Pairing again is under way.
  bool get reconnecting => _pairing != null || _retry != null;

  /// Why the last attempt failed, if it did; cleared by the next attempt.
  CodeProblem? get lastProblem => _lastProblem;
  String? get lastDetail => _lastDetail;

  /// The attempt in progress, for its log.
  CodePairing? get pairing => _pairing;

  /// Starts pairing again with [code]. Does nothing while an attempt runs.
  void reconnect() {
    if (_disposed || reconnecting) return;
    _attempt = 0;
    _start();
  }

  void _start() {
    _attempt++;
    _lastProblem = null;
    _lastDetail = null;
    final p = newPairing();
    if (p == null) {
      _lastProblem = CodeProblem.unsupported;
      notifyListeners();
      return;
    }
    _pairing = p;
    if (_route != null) {
      _deadline = Timer(const Duration(seconds: 25), () {
        if (identical(_pairing, p)) _fail(p, CodeProblem.timeout);
      });
    }
    p.addListener(_onPairing);
    notifyListeners();
    unawaited(_run(p));
  }

  /// Stops an attempt in progress.
  void cancel() {
    _retry?.cancel();
    _retry = null;
    final p = _pairing;
    if (p != null) _drop(p, closeConnection: true);
    notifyListeners();
  }

  Future<void> _run(CodePairing p) async {
    await p.start(recoveryRoute: _route);
    if (!isInstructor && identical(p, _pairing) && p.step == CodeStep.enteringCode) {
      await p.submit(code);
    }
  }

  void _onPairing() {
    final p = _pairing;
    if (p == null || _disposed) return;
    if (p.step == CodeStep.connected) {
      _drop(p, closeConnection: false);
      _route = null;
      watch(p.transport);
      onLinked(p.transport);
      notifyListeners();
    } else if (p.step == CodeStep.failed) {
      _fail(p, p.problem ?? CodeProblem.timeout);
    }
  }

  void _fail(CodePairing p, CodeProblem problem) {
    _drop(p, closeConnection: true);
    if (_route != null && _attempt < 4 && problem != CodeProblem.unsupported) {
      _retry = Timer(Duration(seconds: 1 << (_attempt - 1)), () {
        _retry = null;
        _start();
      });
    } else {
      _lastProblem = problem;
      _lastDetail = p.detail;
    }
    notifyListeners();
  }

  void _drop(CodePairing p, {required bool closeConnection}) {
    _deadline?.cancel();
    p.removeListener(_onPairing);
    if (closeConnection) unawaited(p.connector.close());
    _pairing = null;
    // Deferred: this may run inside p's own notifyListeners.
    scheduleMicrotask(p.dispose);
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _deadline?.cancel();
    _watch?.dispose(leaving: true);
    final p = _pairing;
    _pairing = null;
    if (p != null) {
      p.removeListener(_onPairing);
      unawaited(p.connector.close());
      p.dispose();
    }
    super.dispose();
  }
}
