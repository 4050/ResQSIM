import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import '../link/link_transport.dart';
import '../link/pairing_flow.dart';
import '../link/qr_codec.dart';
import 'controls.dart';

/// Full-screen pairing: shows a QR code or the camera, depending on the step
/// of [flow]. Calls [onConnected] with the open channel.
class PairingScreen extends StatefulWidget {
  const PairingScreen({
    super.key,
    required this.flow,
    required this.onConnected,
    required this.onCancel,
    required this.onRetry,
  });

  final PairingFlow flow;
  final ValueChanged<LinkTransport> onConnected;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  PairingFlow get _f => widget.flow;

  @override
  void initState() {
    super.initState();
    _f.addListener(_changed);
    _f.start();
  }

  @override
  void dispose() {
    _f.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (_f.step == PairingStep.connected) {
      // Hand over after the flow has finished notifying: the parent disposes
      // the flow in onConnected.
      final transport = _f.transport;
      Future.microtask(() {
        if (mounted) widget.onConnected(transport);
      });
    } else if (mounted) {
      setState(() {});
    }
  }

  String _problemText(PairingProblem p) => switch (p) {
    PairingProblem.cameraDenied => strings.pairingCameraDenied,
    PairingProblem.wrongCode => strings.pairingWrongCode,
    PairingProblem.timeout => strings.pairingTimeout,
    PairingProblem.unsupported => strings.pairingUnsupported,
  };

  @override
  Widget build(BuildContext context) {
    final (String message, Widget? picture) = switch (_f.step) {
      PairingStep.starting => (strings.pairingStarting, null),
      PairingStep.showingOffer => (strings.pairingShowOffer(_f.peerRole), QrView(_f.code!)),
      PairingStep.scanning => (
        _f.isInstructor ? strings.pairingScanAnswer(_f.peerRole) : strings.pairingScanOffer,
        _Viewfinder(child: _f.camera.preview()),
      ),
      PairingStep.showingAnswer => (strings.pairingShowAnswer, QrView(_f.code!)),
      PairingStep.connecting => (strings.pairingConnecting, null),
      PairingStep.connected => (strings.pairingConnected, null),
      PairingStep.failed => (_problemText(_f.problem!), null),
    };
    final hint = _f.step == PairingStep.scanning && _f.problem == PairingProblem.wrongCode
        ? strings.pairingWrongCode
        : null;

    return ColoredBox(
      color: bgColor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.simulationLabel,
                style: const TextStyle(color: simColor, fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                key: const Key('pairingMessage'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22),
              ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    hint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: simColor, fontSize: 18),
                  ),
                ),
              const SizedBox(height: 16),
              Expanded(child: Center(child: picture ?? const SizedBox.shrink())),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_f.step == PairingStep.showingOffer)
                    AppButton(
                      strings.pairingScanAnswerButton,
                      _f.scanAnswer,
                      key: const Key('scanAnswer'),
                      selected: true,
                      minWidth: 240,
                    ),
                  if (_f.step == PairingStep.failed)
                    AppButton(strings.retry, widget.onRetry, key: const Key('retryPairing'), minWidth: 160),
                  AppButton(strings.cancel, widget.onCancel, key: const Key('cancelPairing'), minWidth: 160),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Camera picture in a square frame.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: accentColor, width: 3),
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// A QR code drawn on a white card with a quiet zone, as large as fits.
class QrView extends StatelessWidget {
  QrView(this.data, {super.key}) : modules = qrModules(data);

  final String data;
  final List<List<bool>> modules;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        key: const Key('qrCode'),
        color: const Color(0xFFFFFFFF),
        padding: const EdgeInsets.all(24),
        child: CustomPaint(painter: _QrPainter(modules)),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.modules);

  final List<List<bool>> modules;

  @override
  void paint(Canvas canvas, Size size) {
    final n = modules.length;
    final cell = size.shortestSide / n;
    final paint = Paint()..color = const Color(0xFF000000);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (modules[r][c]) {
          // Slight overlap avoids hairline gaps between modules.
          canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell + 0.5, cell + 0.5), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.modules != modules;
}
