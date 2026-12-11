import 'dart:async';

import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import '../link/wifi.dart';
import 'controls.dart';

/// Device side of the Wi-Fi link: lists instructor tablets found on the
/// network and lets the user type the address as a fallback.
class WifiConnectScreen extends StatefulWidget {
  const WifiConnectScreen({super.key, this.discovery, required this.onConnect, required this.onCancel});

  /// Null when Bonjour is not available; only typing works then.
  final Discovery? discovery;
  final ValueChanged<Endpoint> onConnect;
  final VoidCallback onCancel;

  @override
  State<WifiConnectScreen> createState() => _WifiConnectScreenState();
}

class _WifiConnectScreenState extends State<WifiConnectScreen> {
  final _address = TextEditingController();
  final _focus = FocusNode();
  StreamSubscription<List<Endpoint>>? _sub;
  List<Endpoint> _found = const [];
  bool _badAddress = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.discovery?.browse().listen((list) {
      if (mounted) setState(() => _found = list);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    widget.discovery?.stop();
    _address.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _connectTyped() {
    final e = Endpoint.parse(_address.text);
    if (e == null) {
      setState(() => _badAddress = true);
      return;
    }
    widget.onConnect(e);
  }

  @override
  Widget build(BuildContext context) {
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
              Text(strings.wifiFoundTitle, style: const TextStyle(fontSize: 22)),
              const SizedBox(height: 12),
              if (_found.isEmpty)
                Text(
                  strings.wifiNoneFound,
                  key: const Key('wifiNoneFound'),
                  style: const TextStyle(color: dimColor),
                )
              else
                for (final (i, e) in _found.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppButton(
                      '${e.name ?? strings.wifiTabletName}  ·  ${e.address}',
                      () => widget.onConnect(e),
                      key: Key('found.$i'),
                      selected: true,
                    ),
                  ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.centerLeft,
                      color: panelColor,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          ListenableBuilder(
                            listenable: _address,
                            builder: (_, _) => _address.text.isEmpty
                                ? Text(strings.wifiAddressHint, style: const TextStyle(color: dimColor, fontSize: 18))
                                : const SizedBox.shrink(),
                          ),
                          EditableText(
                            key: const Key('wifiAddress'),
                            controller: _address,
                            focusNode: _focus,
                            style: const TextStyle(fontSize: 18, color: Color(0xFFFFFFFF)),
                            cursorColor: const Color(0xFFFFFFFF),
                            backgroundCursorColor: dimColor,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) {
                              if (_badAddress) setState(() => _badAddress = false);
                            },
                            onSubmitted: (_) => _connectTyped(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  AppButton(strings.connect, _connectTyped, key: const Key('wifiConnect'), minWidth: 120),
                ],
              ),
              if (_badAddress)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(strings.wifiBadAddress, style: const TextStyle(color: simColor)),
                ),
              const Spacer(),
              Center(child: AppButton(strings.cancel, widget.onCancel, key: const Key('cancelWifi'), minWidth: 160)),
            ],
          ),
        ),
      ),
    );
  }
}
