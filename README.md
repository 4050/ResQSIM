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

## Deploying to Cloudflare Pages (free)

GitHub Actions (`.github/workflows/deploy.yml`) runs analyze, tests and the build on every push and pull request, and deploys `main`.

One-time setup:

1. Sign up at [dash.cloudflare.com](https://dash.cloudflare.com) (free plan).
2. Workers & Pages → Create → Pages → **Direct Upload**, project name `resqsim`. Upload any placeholder file; Actions deploys from then on.
3. My Profile → API Tokens → Create Token → **Edit Cloudflare Workers** template (or a custom token with *Cloudflare Pages: Edit*).
4. In GitHub: Settings → Secrets and variables → Actions → add `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` (the account ID is shown on the Cloudflare dashboard).

Without the secrets the build and tests still run; only the deploy step is skipped.

## Installing on an iPad

1. With internet, open `https://resqsim.pages.dev` in Safari.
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
  ui/         monitor screen, instructor panel, sweeping trace on CustomPainter
  platform/   browser bridge (sound, Wake Lock, offline status) and a no-op stub for tests
  l10n/       user-facing strings (English now, Ukrainian later)
  main.dart   one-iPad mode: monitor with the hidden instructor panel
test/         unit and widget tests
web/          index.html, loader, PWA manifest, Cloudflare headers
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md): English descriptions, one branch per feature, no merges to `main` without the owner's approval, tests for every change.
