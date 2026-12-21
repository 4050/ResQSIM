import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final directives = RegExp(r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''', multiLine: true);
  test('shared code stays independent and feature dependencies are acyclic', () {
    final lib = Directory('lib').absolute;
    final graph = <String, Set<String>>{};
    for (final file in lib.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final source = file.uri.path.substring(lib.uri.path.length).split('/');
      for (final match in directives.allMatches(file.readAsStringSync())) {
        final uri = file.uri.resolve(match[1]!);
        final path = uri.toString().replaceFirst('package:resqsim/', lib.uri.toString());
        if (!path.startsWith(lib.uri.toString())) continue;
        final target = path.substring(lib.uri.toString().length).split('/');
        final reason = '${source.join('/')} depends on ${target.join('/')}';
        if (source.first == 'shared' || source.first == 'platform') {
          expect(target.first, isNot(isIn(['features', 'app'])), reason: reason);
        }
        if (source.first != 'features') continue;
        expect(target.first, isNot('app'), reason: reason);
        if (target.first == 'features' && target[1] != source[1]) {
          (graph[source[1]] ??= <String>{}).add(target[1]);
        }
      }
    }

    void visit(String feature, List<String> ancestors) {
      final route = [...ancestors, feature];
      if (ancestors.contains(feature)) fail('Feature cycle: ${route.join(' -> ')}');
      for (final dependency in graph[feature] ?? const <String>{}) {
        visit(dependency, route);
      }
    }

    final features = Directory('lib/features').listSync().whereType<Directory>();
    expect(features, isNotEmpty);
    for (final feature in features) {
      visit(feature.path.split(Platform.pathSeparator).last, const []);
    }
  });

  test('networking is independent and the app uses only its public API', () {
    final network = Directory('packages/resqsim_network/lib').absolute;
    final app = Directory('lib').absolute;
    for (final root in [app, network]) {
      final files = root.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      expect(files, isNotEmpty);
      for (final file in files) {
        for (final directive in directives.allMatches(file.readAsStringSync())) {
          final uri = file.uri.resolve(directive[1]!);
          final target = uri.toString();
          final reason = '${file.path} depends on $uri';
          if (uri.scheme == 'file') {
            expect(target, startsWith(root.uri.toString()), reason: reason);
          } else if (root == network) {
            expect(target, isNot(startsWith('package:resqsim/')), reason: reason);
            expect(target, isNot(matches(r'^package:flutter/(widgets|material|cupertino)\.dart')), reason: reason);
          } else {
            expect(target, isNot(startsWith('package:resqsim_network/src/')), reason: reason);
          }
        }
      }
    }
  });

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
