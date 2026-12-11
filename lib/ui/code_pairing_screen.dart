import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import '../link/code_pairing.dart';
import '../link/link_transport.dart';
import 'controls.dart';

/// Full-screen pairing by code: the instructor sees the code, the device
/// types it. Calls [onConnected] with the open channel.
/// "482913" shown as "482 913", easier to read across a room.
String spacedCode(String code) =>
    code.length == CodePairing.codeLength ? '${code.substring(0, 3)} ${code.substring(3)}' : code;

/// What went wrong with a pairing, for the user.
String pairingProblemText(CodeProblem p) => switch (p) {
  CodeProblem.noInternet => strings.pairingNoInternet,
  CodeProblem.codeNotFound => strings.pairingCodeNotFound,
  CodeProblem.timeout => strings.pairingTimeout,
  CodeProblem.unsupported => strings.pairingUnsupported,
};

class CodePairingScreen extends StatefulWidget {
  const CodePairingScreen({
    super.key,
    required this.pairing,
    required this.onConnected,
    required this.onCancel,
    required this.onRetry,
  });

  final CodePairing pairing;
  final ValueChanged<LinkTransport> onConnected;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  @override
  State<CodePairingScreen> createState() => _CodePairingScreenState();
}

class _CodePairingScreenState extends State<CodePairingScreen> {
  CodePairing get _p => widget.pairing;
  final _code = TextEditingController();
  final _focus = FocusNode();
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _p.addListener(_changed);
    _p.start();
  }

  @override
  void dispose() {
    _p.removeListener(_changed);
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (_p.step == CodeStep.connected) {
      // Hand over after the pairing has finished notifying: the parent
      // disposes it in onConnected.
      final transport = _p.transport;
      Future.microtask(() {
        if (mounted) widget.onConnected(transport);
      });
    } else if (mounted) {
      setState(() {});
      if (_p.step == CodeStep.enteringCode) _focus.requestFocus();
    }
  }

  Future<void> _submit() async {
    if (_p.step != CodeStep.enteringCode) return;
    final ok = await _p.submit(_code.text);
    if (mounted) setState(() => _invalid = !ok);
  }

  /// Technical pairing log, small, for screenshots of failures on iPads.
  Widget _logView() => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(
      [strings.pairingLogTitle, ..._p.log].join('\n'),
      key: const Key('pairingLog'),
      style: const TextStyle(color: dimColor, fontSize: 12, height: 1.3),
    ),
  );

  Widget _codeField() => Column(
    children: [
      Container(
        width: 320,
        height: 72,
        alignment: Alignment.center,
        color: panelColor,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ListenableBuilder(
              listenable: _code,
              builder: (_, _) => _code.text.isEmpty
                  ? Text(strings.pairingCodeHint, style: const TextStyle(color: dimColor, fontSize: 28))
                  : const SizedBox.shrink(),
            ),
            EditableText(
              key: const Key('codeField'),
              controller: _code,
              focusNode: _focus,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 40, letterSpacing: 8, color: Color(0xFFFFFFFF)),
              cursorColor: const Color(0xFFFFFFFF),
              backgroundCursorColor: dimColor,
              keyboardType: TextInputType.number,
              onChanged: (text) {
                if (_invalid) setState(() => _invalid = false);
                // The iPad number pad has no Done key and can cover the
                // Connect button: go as soon as the code is complete.
                if (CodePairing.normalize(text) != null) _submit();
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      if (_invalid)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(strings.pairingCodeInvalid, style: const TextStyle(color: simColor, fontSize: 18)),
        ),
      const SizedBox(height: 16),
      AppButton(strings.connect, _submit, key: const Key('submitCode'), selected: true, minWidth: 240),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final (String message, Widget? body) = switch (_p.step) {
      CodeStep.starting => (strings.pairingStarting, null),
      CodeStep.showingCode => (
        strings.pairingShowCode(_p.peerRole),
        Text(
          spacedCode(_p.code!),
          key: const Key('pairingCode'),
          style: const TextStyle(fontSize: 96, fontWeight: FontWeight.w700, letterSpacing: 12),
        ),
      ),
      CodeStep.enteringCode => (strings.pairingEnterCode, _codeField()),
      CodeStep.connecting => (strings.pairingConnecting, null),
      CodeStep.connected => (strings.pairingConnected, null),
      CodeStep.failed => (pairingProblemText(_p.problem!), null),
    };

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
              if (_p.step == CodeStep.showingCode && _p.reconnecting)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    strings.pairingReconnecting,
                    key: const Key('pairingReconnecting'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: dimColor, fontSize: 14),
                  ),
                ),
              if (_p.step == CodeStep.failed && _p.detail != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    strings.errorDetail(_p.detail!),
                    key: const Key('pairingDetail'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: dimColor, fontSize: 14),
                  ),
                ),
              const SizedBox(height: 16),
              // The code field stays near the top, above the on-screen keyboard.
              if (_p.step == CodeStep.enteringCode)
                Align(alignment: Alignment.topCenter, child: body)
              else
                Expanded(child: Center(child: body ?? const SizedBox.shrink())),
              if (_p.step == CodeStep.enteringCode) const Spacer(),
              if (_p.log.isNotEmpty) _logView(),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_p.step == CodeStep.failed)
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
