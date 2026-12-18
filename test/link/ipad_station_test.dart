import 'package:flutter_test/flutter_test.dart';
import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/platform/station.dart';

void main() {
  test('reject a stale screen and the wrong role, then reconnect without reusing the old channel', () async {
    final station = IPadStation(LinkRole.monitor, (_, _) {}, (_) {});
    addTearDown(station.dispose);
    void event(String name, {String role = 'monitor', int? epoch, String value = ''}) =>
        station.handle({'role': role, 'event': name, 'epoch': epoch ?? station.epoch, 'value': value});
    event('up', role: 'ventilator');
    event('up', epoch: station.epoch - 1);
    expect(station.links, isEmpty);
    event('up');
    final first = station.links[LinkRole.monitor]!;
    final data = first.messages.first;
    event('data', value: 'state');
    expect(await data, 'state');
    event('down');
    expect(first.isConnected, isFalse);
    event('up');
    expect(station.links[LinkRole.monitor], isNot(same(first)));
  });
  test('forgetting the monitor preserves the ventilator transport', () {
    final station = IPadStation(LinkRole.instructor, (_, _) {}, (_) {});
    addTearDown(station.dispose);
    for (final role in ['monitor', 'ventilator']) {
      station.handle({'role': role, 'event': 'up', 'epoch': station.epoch, 'value': 'test'});
    }
    station.handle({'role': 'monitor', 'event': 'unpaired', 'epoch': station.epoch, 'value': ''});
    expect(station.links.keys, [LinkRole.ventilator]);
  });
}
