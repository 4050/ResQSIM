import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final directives = RegExp(r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''', multiLine: true);
  for (final layer in ['engine', 'state']) {
    test('$layer is independent of widgets, platform adapters and networking', () {
      final root = Directory('lib').absolute.uri;
      final sources = Directory.fromUri(root.resolve('$layer/'))
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      expect(sources, isNotEmpty);
      for (final file in sources) {
        for (final match in directives.allMatches(file.readAsStringSync())) {
          final uri = file.uri.resolve(match[1]!);
          final allowed =
              uri.toString() == 'package:resqsim_network/network_protocol.dart' ||
              uri.scheme == 'dart' && uri.path != 'ui' ||
              uri.toString().startsWith(root.resolve('engine/').toString()) ||
              layer == 'state' &&
                  (uri.toString() == 'package:flutter/foundation.dart' ||
                      uri.toString().startsWith(root.resolve('state/').toString()));
          expect(allowed, isTrue, reason: '${file.path} depends on $uri');
        }
      }
    });
  }
}
