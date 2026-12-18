import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('simulation engine depends only on Dart and other engine files', () {
    final root = Directory('lib/engine').absolute.uri;
    final directives = RegExp(r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''', multiLine: true);
    final sources = Directory.fromUri(root)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    expect(sources, isNotEmpty);
    for (final file in sources) {
      for (final match in directives.allMatches(file.readAsStringSync())) {
        final uri = file.uri.resolve(match[1]!);
        final allowed = uri.scheme == 'dart' && uri.path != 'ui' || uri.toString().startsWith(root.toString());
        expect(allowed, isTrue, reason: '${file.path} depends on $uri');
      }
    }
  });
}
