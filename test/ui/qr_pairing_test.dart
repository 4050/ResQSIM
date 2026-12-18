import 'package:flutter/widgets.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:resqsim/engine/link_protocol.dart';
import 'package:resqsim/l10n/strings.dart';
import 'package:resqsim/link/link_transport.dart';
import 'package:resqsim/link/qr_payload.dart';
import 'package:resqsim/link/signal_codec.dart';
import 'package:resqsim/ui/pairing/qr_pairing.dart';

import '../link/fakes.dart';

void main() {
  testWidgets('Camera refusal and wrong role allow retry, then transfer the channel once', (tester) async {
    final peer = FakeConnector(LoopbackTransport.pair().$1);
    final results = [
      '!camera',
      offlinePayload(newChallenge(), fakeCode(SignalType.offer, LinkRole.ventilator)),
      offlinePayload(newChallenge(), fakeCode(SignalType.offer, LinkRole.monitor)),
    ];
    final linked = <LinkTransport>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DirectPairing(
          role: LinkRole.monitor,
          instructor: false,
          create: () => peer,
          scan: (_, _) async => results.removeAt(0),
          onCancel: () {},
          onConnected: linked.add,
        ),
      ),
    );
    for (final error in [strings.cameraError, strings.qrError]) {
      await tester.tap(find.byKey(const Key('scanDirect')));
      await tester.pump();
      expect(find.text(error), findsOneWidget);
      expect(peer.calls, isEmpty);
    }
    await tester.tap(find.byKey(const Key('scanDirect')));
    await tester.pump();
    expect(peer.calls, ['answer:monitor']);
    expect(linked, isEmpty);
    peer.linkUp();
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    expect(linked, [peer.transport]);
    expect(peer.calls, isNot(contains('close')));
  });

  testWidgets('Instructor accepts a matching answer and expires pending connections', (tester) async {
    final peer = FakeConnector(LoopbackTransport.pair().$1);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DirectPairing(
          role: LinkRole.ventilator,
          instructor: true,
          create: () => peer,
          scan: (_, _) async {
            final data = tester.widget<QrPanel>(find.byType(QrPanel)).payload!;
            final challenge = readOffline(data, LinkRole.ventilator).challenge;
            return offlinePayload(challenge, fakeCode(SignalType.answer, LinkRole.ventilator));
          },
          onCancel: () {},
          onConnected: (_) => fail('No channel opened'),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('scanDirect')));
    await tester.pump();
    expect(peer.calls, ['offer:ventilator', 'accept:ventilator']);
    await tester.pump(const Duration(minutes: 2));
    expect(peer.calls.last, 'close');
    expect(find.text(strings.directError), findsOneWidget);
  });
}
