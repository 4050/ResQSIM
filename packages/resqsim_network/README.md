# resqsim_network

A Flutter library for one instructor and two independent device slots.
Import package:resqsim_network/resqsim_network.dart. Implement NetworkEndpoint
in your application to interpret messages and retain state across reconnections.

Create one NetworkEngine per screen session and listen for endpoint changes.
Call start once. Native sessions require the host's resqsim/station channel
implemented by the iOS Runner (Bonjour, TLS and Keychain). Web sessions use
WebRTC with a configurable relay for signaling. The application renders QR
codes and handles camera access.

For code pairing, call begin and capture completePairing for that attempt.
Cancel invalidates the callback. For a shared invitation call openRoom.
The engine owns accepted transports and recovery timers. Call disconnect
to remove one slot or dispose to release the entire session.

Run flutter test in this directory. Tests use loopback links and a mock
native channel. Real Bonjour discovery requires physical devices.

## Working in ResQSIM

Open the repository root in your editor. Run `flutter pub get` there to
resolve both packages with the root lockfile. Run `flutter test` and
`flutter test packages/resqsim_network/test` from the same directory.

Use `resqsim_network.dart` for sessions and transports, `network_protocol.dart`
for the pure Dart wire contract, and `browser.dart` for browser-only adapters.
Keep implementation details under `lib/src`. The host owns presentation,
including DevicePairingViewModel for the two display roles.
