# ResQSim

Training patient-monitor simulator for iPad. Flutter Web, installed as an offline PWA.

> **Not a medical device.** For training only. Every screen shows the "SIMULATION · TRAINING ONLY" label.

## Current state

One-iPad mode with a hidden instructor panel (stage 1 of the instructor tablet, fully manual control):

- monitor: sweeping ECG (sinus rhythm), SpO2 pleth and CO2 capnogram, numbers for HR, SpO2, NIBP, EtCO2 and RR;
- **triple tap in the top-right corner** opens the instructor panel;
- instructor panel: a slider and ± buttons per vital sign, transition time (now, 10 s, 30 s, 1 min, 2 min), Apply;
- Pause (the monitor freezes and shows PAUSED), New session, timestamped notes and a session log;
- beep on every QRS (enabled by a button, Safari requires a tap), keep screen awake, FPS counter and offline status.

Patient state lives in `lib/engine/patient.dart` (pure Dart, unit-tested).

## Linking iPads (instructor tablet + patient monitor + ventilator)

Target setup is three iPads: instructor tablet, patient monitor and ventilator. The instructor tablet links to each device separately (a star), each with its own code.

Linking is by a short code. Internet is needed only for the few seconds of pairing: the iPads swap their WebRTC connection details through the free PeerJS cloud relay (`0.peerjs.com`), then the data goes directly between them over Wi-Fi and the relay is closed.

1. Instructor tablet: **Connect** next to "Patient monitor". It shows a 6-digit code.
2. Patient monitor: open the panel (triple tap top-right), **Connect to instructor**, type the code, **Connect**.
3. Both sides show "connected".

The ventilator links the same way: **Connect** next to "Ventilator" on the instructor tablet, then on the ventilator open the lung panel (triple tap top-right), **Connect to instructor**, type the code. While linked the instructor sets the lung (compliance, resistance), pause and new session; the student still sets the ventilator, and the instructor sees its mode, settings and measured values.

Requirements and limits:

- both iPads on the **same Wi-Fi** network, with internet while pairing;
- the app must be served over **HTTPS** (WebRTC needs it), e.g. Netlify;
- the monitor does not keep its own patient: while linked it shows exactly what the instructor sets, waveforms are drawn locally from the numbers;
- if the link drops, press **Reconnect** on both sides (instructor: in the device row; monitor: in the hidden panel). They pair again with the same code, nothing to type; the monitor keeps the last values on screen meanwhile. The device keeps resending for 15 s, so the order of the presses does not matter much;
- the public PeerJS relay has no uptime guarantee. A self-hosted PeerServer can be used instead: build with `--dart-define=RELAY_URL=wss://host/peerjs?key=...`.

End-to-end check in a real browser (local PeerServer, real WebRTC):

```bash
npx peerjs --port 9000 --host 127.0.0.1 --key peerjs
flutter test --platform chrome --dart-define=E2E_RELAY='ws://127.0.0.1:9000/peerjs?key=peerjs' test/browser/
```

Protocol: `lib/engine/link_protocol.dart` (versioned JSON `hello`/`state`/`lung`/`vent` messages; `lib/link/instructor_link.dart` + `remote_patient.dart` for the monitor, `ventilator_link.dart` + `remote_ventilator.dart` for the ventilator); pairing by code in `lib/link/code_pairing.dart`, reconnecting in `lib/link/link_keeper.dart`, relay client in `lib/platform/relay_web.dart`, compact offer/answer format in `lib/link/signal_codec.dart`.

## Running locally

```bash
flutter pub get
flutter run -d chrome              # development with hot reload
flutter test                       # unit tests
flutter analyze
```

To look at it on an iPad on the same Wi-Fi (no offline mode, since service workers need HTTPS):

```bash
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080
# on the iPad open http://<computer IP>:8080
```

## Offline build

```bash
flutter build web --release --no-web-resources-cdn
rm -f build/web/flutter_service_worker.js
npx workbox-cli@7 generateSW workbox-config.cjs
```

- `--no-web-resources-cdn` bundles the CanvasKit engine into the build.
- `web/flutter_bootstrap.js` always selects the full CanvasKit and does not register Flutter's deprecated service worker.
- `workbox-config.cjs` precaches only the files the app needs: about 9 MB uncompressed, about 3.5 MB over the network.
- The Roboto font (Apache 2.0) lives in `assets/fonts` so Flutter never fetches fonts online. Do not use characters missing from Roboto (emoji, ♥) in the UI.

## Deploying to Netlify (free)

GitHub Actions (`.github/workflows/deploy.yml`) runs analyze, tests and the offline build on every push and pull request. `main` is deployed to the production URL; each pull request gets a preview URL (`https://pr-<number>--<site>.netlify.app`, shown in the job summary) so it can be tried on iPads before merging.

Netlify does not build the app itself (its build image has no Flutter): `netlify.toml` skips Netlify's own Git builds.

One-time setup:

1. In Netlify open the site (or Add new site → Deploy manually and drop any placeholder folder). Copy **Site configuration → General → Site details → Project ID**: this is `NETLIFY_SITE_ID`.
2. User settings → Applications → Personal access tokens → **New access token**: this is `NETLIFY_AUTH_TOKEN`.
3. In GitHub: Settings → Secrets and variables → Actions → **New repository secret**, add both.
4. Re-run the workflow (Actions → Build and deploy → Run workflow) or push to `main`.

Without the secrets the build and tests still run; only the deploy step is skipped.

## Installing on an iPad

1. With internet, open the Netlify URL (`https://<site>.netlify.app`) in Safari.
2. Share → Add to Home Screen.
3. Launch from the icon and wait for "offline: ready" in the top-right corner.
4. Turn on Airplane Mode and launch again: it must still work.
5. For classes: enable Guided Access in Accessibility settings.

## Week 1 iPad checklist

- [ ] Time from tapping the icon to moving traces: ___ s
- [ ] Frames per second: ___ (target 60)
- [ ] Launch works in Airplane Mode
- [ ] Beep on every QRS after "Sound: on"
- [ ] "Keep screen on" works in the PWA
- [ ] iPad model and iPadOS version: ___

If the weakest training iPad stutters or does not start offline, we switch to the TypeScript plan.

## Project layout

```
lib/
  engine/     pure Dart, no Flutter: patient state, session log, ECG/pleth/CO2 generators
  engine/link_protocol.dart  messages between iPads (pure Dart)
  link/       pairing by code, compact WebRTC offer/answer, instructor/monitor link
  ui/         monitor screen, instructor panel, code pairing screen, sweeping trace on CustomPainter
  platform/   browser bridge (sound, Wake Lock, offline status, WebRTC, pairing relay) and no-op stubs for tests
  l10n/       user-facing strings (English now, Ukrainian later)
  main.dart   role choice at launch, one-iPad mode, instructor tablet with linked devices
test/         unit and widget tests
web/          index.html, loader, PWA manifest, cache headers (`_headers`)
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md): English descriptions, one branch per feature, no merges to `main` without the owner's approval, tests for every change.
