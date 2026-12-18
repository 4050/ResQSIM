import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../engine/link_protocol.dart';
import '../../l10n/strings.dart';
import '../../link/link_transport.dart';
import '../../link/peer_connector.dart';
import '../../link/qr_payload.dart';
import '../../platform/link_platform.dart';
import '../../platform/qr.dart';
import '../core/controls.dart';

/// Render a four-module quiet zone and snap each cell to an integer pixel.
class _QrPainter extends CustomPainter {
  _QrPainter(String data) : rows = data.split('\n');
  final List<String> rows;

  @override
  void paint(Canvas canvas, Size size) {
    final n = rows.length;
    final cell = (size.shortestSide / (n + 8)).floorToDouble();
    final pad = ((size.shortestSide - n * cell) / 2).floorToDouble();
    canvas.drawColor(const Color(0xFFFFFFFF), BlendMode.src);
    final paint = Paint()
      ..color = bgColor
      ..isAntiAlias = false;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (rows[y][x] == '1') canvas.drawRect(Rect.fromLTWH(pad + x * cell, pad + y * cell, cell, cell), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.rows != rows;
}

class QrPanel extends StatelessWidget {
  const QrPanel({
    super.key,
    required this.hint,
    this.closeLabel,
    required this.onClose,
    this.payload,
    this.action,
    this.error,
  });
  final String hint;
  final String? closeLabel;
  final String? payload;
  final Widget? action;
  final String? error;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final matrix = payload == null ? null : qrMatrix(payload!);
    return ColoredBox(
      color: canvasColor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Text(
                strings.simulationLabel,
                style: const TextStyle(color: simColor, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(hint, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21)),
              Expanded(
                child: Center(
                  child: matrix == null
                      ? Text(payload == null ? '' : strings.qrUnavailable)
                      : Padding(
                          padding: const EdgeInsets.all(12),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 560),
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: ClipRect(child: CustomPaint(painter: _QrPainter(matrix))),
                            ),
                          ),
                        ),
                ),
              ),
              if (error != null) Text(error!, style: const TextStyle(color: simColor)),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ?action,
                  AppButton(closeLabel ?? strings.close, onClose, key: const Key('closeQr')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DirectPairing extends StatefulWidget {
  const DirectPairing({
    super.key,
    required this.role,
    required this.instructor,
    required this.onConnected,
    required this.onCancel,
    this.create = createOfflineConnector,
    this.scan = scanQr,
  });
  final LinkRole role;
  final bool instructor;
  final ValueChanged<LinkTransport> onConnected;
  final VoidCallback onCancel;
  final PeerConnector? Function() create;
  final Future<String> Function(String, String) scan;
  @override
  State<DirectPairing> createState() => _DirectPairingState();
}

class _DirectPairingState extends State<DirectPairing> {
  late final PeerConnector? _peer;
  String? _challenge;
  String? _payload;
  String? _error;
  bool _waiting = false;
  bool _scanning = false;
  bool _done = false;
  Timer? _expiry;
  StreamSubscription<bool>? _connection;

  @override
  void initState() {
    super.initState();
    _peer = widget.create();
    if (_peer == null) {
      _error = strings.pairingUnsupported;
      return;
    }
    _expiry = Timer(const Duration(minutes: 2), _fail);
    if (widget.instructor) unawaited(_offer());
  }

  Future<void> _offer() async {
    try {
      final signal = await _peer!.createOffer(widget.role);
      if (!mounted || _done) return;
      _challenge = newChallenge();
      setState(() => _payload = offlinePayload(_challenge!, signal));
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    if (!mounted || _done) return;
    _done = true;
    _expiry?.cancel();
    unawaited(_connection?.cancel());
    if (_scanning) stopScan();
    unawaited(_peer?.close());
    setState(() {
      _payload = null;
      _error = strings.directError;
    });
  }

  void _connected(bool up) {
    if (!up || _done || !mounted) return;
    _done = true;
    _expiry?.cancel();
    unawaited(_connection?.cancel());
    widget.onConnected(_peer!.transport);
  }

  Future<void> _scan() async {
    if (_scanning || _waiting || _done) return;
    _scanning = true;
    try {
      final data = await widget.scan(strings.cancel, strings.scanHint);
      if (!mounted || _done || data.isEmpty) return;
      if (data == '!camera') {
        setState(() => _error = strings.cameraError);
        return;
      }
      final parsed = readOffline(data, widget.role, expectedChallenge: _challenge);
      setState(() {
        _waiting = true;
        _payload = null;
        _error = null;
      });
      final peer = _peer!;
      if (widget.instructor) {
        await peer.acceptAnswer(parsed.signal);
      } else {
        final answer = await peer.answerOffer(parsed.signal, widget.role);
        if (!mounted || _done) return;
        setState(() => _payload = offlinePayload(parsed.challenge, answer));
      }
      if (!mounted || _done) return;
      _connection = peer.transport.connection.listen(_connected);
      _connected(peer.transport.isConnected);
    } on FormatException {
      if (_waiting) {
        _fail();
      } else if (mounted && !_done) {
        setState(() => _error = strings.qrError);
      }
    } catch (_) {
      _fail();
    } finally {
      _scanning = false;
    }
  }

  @override
  void dispose() {
    _expiry?.cancel();
    unawaited(_connection?.cancel());
    if (_scanning) stopScan();
    if (!_done) unawaited(_peer?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = !widget.instructor || _payload != null;
    final hint = _waiting
        ? (_payload == null ? strings.pairingConnecting : strings.replyHint)
        : widget.instructor
        ? (ready ? strings.offerHint : strings.pairingStarting)
        : strings.directHint;
    return QrPanel(
      hint: '${strings.deviceName(widget.role)} · ${_done ? strings.directQr : hint}',
      payload: _payload,
      error: _error,
      onClose: widget.onCancel,
      action: (_peer != null && !_waiting && ready && !_done)
          ? AppButton(
              widget.instructor ? strings.scanReply : strings.scanQr,
              _scan,
              key: const Key('scanDirect'),
              primary: true,
            )
          : null,
    );
  }
}
