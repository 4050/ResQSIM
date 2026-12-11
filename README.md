# ResQSim

Training patient-monitor simulator for iPad. Flutter: a native iPad app (iPads linked over Wi-Fi) and a web build installed as an offline PWA (one-iPad mode, QR linking).

> **Not a medical device.** For training only. Every screen shows the "SIMULATION · TRAINING ONLY" label.

## Current state

One-iPad mode with a hidden instructor panel (stage 1 of the instructor tablet, fully manual control):

- monitor: sweeping ECG (sinus rhythm), SpO2 pleth and CO2 capnogram, numbers for HR, SpO2, NIBP, EtCO2 and RR;
- **triple tap in the top-right corner** opens the instructor panel;
- instructor panel: a slider and ± buttons per vital sign, transition time (now, 10 s, 30 s, 1 min, 2 min), Apply;
- Pause (the monitor freezes and shows PAUSED), New session, timestamped notes and a session log;
- beep on every QRS (enabled by a button, Safari requires a tap), keep screen awake, FPS counter and offline status.

Patient state lives in `lib/engine/patient.dart` (pure Dart, unit-tested).

## Linking iPads (instructor tablet + patient monitor)

Target setup is three iPads: instructor tablet, patient monitor and ventilator (later). The instructor tablet links to each device separately (a star); the ventilator row is a placeholder for now.

### Native app: Wi-Fi (main way)

The instructor tablet runs a WebSocket server (port 47800) and announces itself by Bonjour (`_resqsim._tcp`). No internet and no QR codes:

1. Instructor tablet: choose **Instructor tablet**. The panel shows "This tablet: <address>" and "Patient monitor: Waiting for the device".
2. Patient monitor: open the panel (triple tap top-right), **Connect to instructor**, tap the tablet in the list. If it is not listed, type the address shown on the instructor tablet.
3. Done. If Wi-Fi drops or the instructor app restarts, the monitor reconnects by itself.

On first launch iOS asks to allow **Local Network** access: allow it on every iPad.

### Web build: QR codes over WebRTC

Safari cannot run a server, so the web build pairs by QR codes:

1. Instructor tablet: **Connect** next to "Patient monitor". It shows a QR code.
2. Patient monitor: open the panel (triple tap top-right), **Connect to instructor**, point the camera at the instructor's QR. The monitor now shows its own QR.
3. Instructor tablet: **Next: scan its code**, point the camera at the monitor's QR. Both sides show "connected".

The web build must be served over HTTPS (Netlify) and paired again after the link drops.

Both ways need the iPads on the **same Wi-Fi** network; while linked the monitor shows exactly what the instructor sets, waveforms are drawn locally from the numbers.

Protocol: `lib/engine/link_protocol.dart` (versioned JSON `hello`/`state` messages); Wi-Fi link in `lib/link/wifi.dart` and `lib/platform/wifi_io.dart`; the compact QR code format is `lib/link/signal_codec.dart`.

## Native iPad build

GitHub Actions compiles the iOS app on macOS (`flutter build ios --no-codesign`) on every push. Installing it on an iPad needs signing:

- with a Mac: open `ios/Runner.xcworkspace` in Xcode, choose your Apple ID team, run on the iPad (a free Apple ID works, the app then expires after 7 days);
- or an Apple Developer account ($99/year) for TestFlight.

Not in the native app yet: QRS beep and keep-screen-on (they use browser APIs; native versions need a package).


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
  link/       pairing flow, QR encode/decode, compact WebRTC codes, instructor/monitor link
  ui/         monitor screen, instructor panel, pairing screen, sweeping trace on CustomPainter
  platform/   browser bridge (sound, Wake Lock, WebRTC, camera), native sockets and Bonjour, no-op stubs
  l10n/       user-facing strings (English now, Ukrainian later)
  main.dart   role choice at launch, one-iPad mode, instructor tablet with linked devices
test/         unit and widget tests
ios/          native iPad project (Xcode)
web/          index.html, loader, PWA manifest, cache headers (`_headers`)
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md): English descriptions, one branch per feature, no merges to `main` without the owner's approval, tests for every change.
