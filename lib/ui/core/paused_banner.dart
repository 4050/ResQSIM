import 'package:flutter/widgets.dart';

import '../../l10n/strings.dart';
import 'controls.dart';

class PausedBanner extends StatelessWidget {
  const PausedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xCC000000),
          border: Border.all(color: simColor, width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          strings.paused,
          style: const TextStyle(color: simColor, fontSize: 48, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
