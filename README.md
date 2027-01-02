# ResQSim

Training patient-monitor simulator for iPad. Flutter Web, installed as an offline PWA.

> **Not a medical device.** For training only. Every screen shows the "SIMULATION · TRAINING ONLY" label.

[Project roadmap and sprint status](ROADMAP.md)

## Current state

One-iPad mode with a hidden instructor panel (stage 1 of the instructor tablet, fully manual control):

- monitor: sweeping ECG (sinus rhythm), SpO2 pleth and CO2 capnogram, numbers for HR, SpO2, NIBP, EtCO2 and RR;
- **triple tap in the top-right corner** opens the instructor panel;
- instructor panel: a slider and ± buttons per vital sign, transition time (now, 10 s, 30 s, 1 min, 2 min), Apply;
- Pause (the monitor freezes and shows PAUSED), New session, timestamped notes and a session log;
- beep on every QRS (enabled by a button, Safari requires a tap), keep screen awake, FPS counter and offline status.

Patient state lives in `lib/engine/patient.dart` (pure Dart, unit-tested).

## Linking iPads (instructor tablet + patient monitor + ventilator)

The instructor tablet has two independent WebRTC links, one to the patient monitor and one to the ventilator. Internet is needed for pairing through the PeerJS relay and for restoring a broken direct link. A local direct link can keep working without internet. TURN is disabled, including credential issuance for older clients.

1. On the instructor tablet select **Open room**. Keep the six-digit code visible.
2. On each other iPad choose its role, triple-tap the top-right corner, select **Connect to instructor** and enter the same code. Either device can join first.
3. The room stops accepting devices when all vacant roles have joined. **Stop pairing** closes invitations early and keeps the connected devices. If the relay drops, reopen the room for the remaining device.

Individual **Connect** buttons remain available for single-device pairing. While linked the instructor sets the lung (compliance, resistance), pause and new session; the student still sets the ventilator, and the instructor sees its mode, settings and measured values.

Requirements and limits:

- internet for room pairing, and a direct route between devices (use a hotspot if Wi-Fi isolates clients);
- the app must be served over **HTTPS** (WebRTC needs it), e.g. Netlify;
- the monitor does not keep its own patient: while linked it shows exactly what the instructor sets, waveforms are drawn locally from the numbers;
- paired devices try to reconnect automatically after a drop. If needed, press **Reconnect** on both sides (instructor: in the device row; monitor: in the hidden panel). They pair again with the same code, nothing to type; the monitor keeps the last values on screen meanwhile. The device keeps resending for 15 s, so the order of the presses does not matter much;
- the public PeerJS relay has no uptime guarantee. A self-hosted PeerServer can be used instead: build with `--dart-define=RELAY_URL=wss://host/peerjs?key=...`.

End-to-end check in a real browser (local PeerServer, real WebRTC):

```bash
npx peerjs --port 9000 --host 127.0.0.1 --key peerjs
flutter test --platform chrome --dart-define=E2E_RELAY='ws://127.0.0.1:9000/peerjs?key=peerjs' test/browser/
```

Protocol: `lib/engine/link_protocol.dart` (versioned JSON `hello`/`state`/`lung`/`vent` messages; `lib/link/instructor_link.dart` + `remote_patient.dart` for the monitor, `ventilator_link.dart` + `remote_ventilator.dart` for the ventilator); transport, pairing and reconnection in [resqsim_network](packages/resqsim_network/README.md).

### Changing instructor stations

A paired display remembers its instructor across connection loss. To switch
instructors, disconnect the display explicitly and pair again. Starting a new
patient keeps the station identity. Restarting the instructor app without a
restored snapshot creates a new station and requires fresh pairing.

Use the updated app on every tablet. The station ID prevents accidental
cross-pairing during recovery. It does not authenticate peers. Older versions
without a station ID cannot guarantee this behavior.

### QR pairing

- **Room QR** — select **Open room → Show QR**. On a monitor or ventilator, use **Connect to instructor → Scan QR**. The original six-digit entry remains available. A system camera can also open the link. Choose the device role and confirm the prefilled code. The room code is in the URL fragment and is removed on startup.
- **Offline QR** — load the app on both iPads in advance. On the instructor tablet, select **Offline QR** beside a device. On the other iPad select the matching role and **Connect to instructor → Offline QR → Scan QR**. Scan the instructor's offer. Then tap **Scan reply** on the instructor tablet and scan the device's answer. Repeat for the second device. No pairing relay or STUN server is configured for these direct connections.
- Keep both iPads on the same Wi-Fi with client-to-client traffic allowed. Offline offers expire after two minutes. If a direct connection drops, repeat the exchange. Camera capture requires HTTPS and permission. Browser ICE restrictions and access point isolation can prevent offline pairing. Treat displayed codes as private.
- QR decoding stays on the device. The cached browser bundle adds about 151 KB before compression. Run `node test/web/qr_test.cjs` from the repository root to verify the bundled encoder and decoder. To rebuild it, install jsqr@1.4.0, qrcode-generator@1.4.4 and terser@5.39.0 and run `npx terser node_modules/qrcode-generator/qrcode.js node_modules/jsqr/dist/jsQR.js -c -m -o web/vendor/qr.min.js`. See `web/vendor/QR-LICENSES.txt`.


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

## Landing page

`web/about/` is a static one-page site about ResQSim, without Flutter or a build step. `flutter build web` copies it, so it is published with the app at `/about/` and the root URL keeps opening the simulator. It is not part of the offline cache.

- Preview: `python3 -m http.server 8080 -d web`, then open `http://localhost:8080/about/`.
- Checks: `node --test test/web/landing.test.mjs`.
- The live demo uses `web/about/waveforms.js`, a port of `packages/resqsim_waveforms`. Change both together.
- Screenshots show the Native display style on three linked devices. Retake them when the screens change.
- The ranges under Specifications are tested against the engine limits.
- The page announces the App Store version as coming. On release, replace those texts with the store link and update the test.
- The browser preview buttons link to `../`. Update these links if the page moves to its own domain.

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

## Architecture contract

Start from the repository root with `flutter pub get` and `flutter run -d chrome`.
The app selects the role and constructs its dependencies through RoleDependencies.
Screens own their view models and dispose them when leaving the role.
InstructorSessionViewModel coordinates rooms, direct QR attempts and reconnects.
DevicePairingViewModel provides the two displays with pairing and recovery actions.
NetworkEngine owns the role slots. Replacing a transport retains the endpoint.
Explicit disconnection releases the slot and its endpoint.

Direct dependencies between features are limited to the following.

| Feature | Allowed feature imports |
| --- | --- |
| Monitor | Instructor, pairing |
| Instructor | Pairing, ventilator |
| Ventilator | Pairing |
| Pairing | None |
| Settings | None |

Features cannot depend on app. Shared UI and platform adapters cannot import
features or app. Engine uses pure Dart and the public network protocol. State
may also use engine and Flutter foundation. Import network code through public
entry points only. Keep the network package independent of the application.

Run these checks from the workspace root. The architecture suite is included in
the root tests and can be run separately with `flutter test test/architecture_test.dart`.
When adding a feature, update the table and the tested allowlist together.

```sh
flutter analyze
flutter test
(cd packages/resqsim_network && flutter test)
node test/web/qr_test.cjs
node test/web/qr_camera_test.cjs
```


## Project layout

```
lib/
  engine/     pure Dart, no Flutter: patient state, session log, ECG/pleth/CO2 generators
  engine/link_protocol.dart  messages between iPads (pure Dart)
  app/        application composition and role routing
  features/   instructor, monitor, ventilator, pairing and settings
  shared/     UI primitives and the patient display used by two roles
  state/      patient and ventilator controllers, monitor feed and sweep buffer
  link/       simulation endpoints and delivery tracking
  platform/   browser services, QR camera bridge and test stubs
  l10n/       user-facing strings (English now, Ukrainian later)
  main.dart   Flutter entry point
packages/resqsim_network/  workspace member for transport, pairing and recovery
test/         unit, widget and architecture tests
web/          index.html, loader, PWA manifest, cache headers (`_headers`)
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md): English descriptions, one branch per feature, no merges to `main` without the owner's approval, tests for every change.

### Display styles

Choose the monitor and ventilator layouts independently before selecting a role. Each browser
stores its own choice. Select the corpuls3 style on the instructor tablet as well
to see the matching monitor layout. The transport views take layout cues
from corpuls3 and HAMILTON-T1. They are simulation interfaces with the
same controls and patient model as Classic, intended for training only.

### Pair stationary displays from the instructor tablet

On the web, select Monitor or Ventilator and leave the device QR displayed.
On the instructor tablet, choose **Scan device** for each display. If camera
access is unavailable, enter the six digits under the device name. The
station supplies its role. Both devices need internet for signaling and
should share Wi-Fi. Only share the code with the intended instructor.

**Start standalone** skips pairing. **Show QR** in the device panel opens
a fresh invitation. **Connect to instructor** still supports the original
room code and offline QR exchange.

### Instructor shortcuts

Tap a target number for the keypad or use Presets to stage simulated vital
signs. Review the targets, select a duration and press Apply. Discard clears
unapplied changes. Undo reverses the last applied group while keeping the
clock, notes and earlier transitions running. Starting a new session clears
undo history. Presets change numeric targets only and do not model rhythms.

### Transport ventilator

Drag the circular settings vertically or use the step buttons. Confirm applies
a draft for the next breath. Monitoring expands the readings. Loops shows
pressure–volume and flow–volume from the last complete simulated cycle.
Alarms adjusts visual high peak pressure and low exhaled volume limits.
These teaching thresholds are evaluated at breath completion only.
Standby clears the current breath while preserving settings and lung state.
The instructor's session pause remains independent.

GitHub Actions retains a web build for seven days before attempting deployment.
Serve the extracted files over HTTPS for tablet camera support.

### Transport monitor

Sensors toggles ECG, SpO2 and capnography locally. Choose a 3, 6 or 12 second
sweep window and ECG gain. Start NIBP simulates an eight-second measurement
and holds the last result. Auto repeats one, three or five simulation minutes
after the previous measurement. Instructor pause freezes the measurement.

### Circuit exercises and limb leads

On the transport ventilator, tap an inspiratory or expiratory hold once
to queue a two-second hold at the end of that phase. Tap again to cancel.
The instructor can reduce delivered flow or pressure with the circuit leak
control. This simplified fault scales delivery by the remaining fraction.
A full disconnect stops delivery and clears stale measurements. Restore
starts a fresh cycle. Holds are unavailable during leaks or standby.

In Sensors, choose a simulated limb lead (I, II or III) and adjust the
visual heart rate and SpO2 limits. Lead amplitudes use illustrative
projections of a synthetic sinus beat. No diagnostic interpretation is
intended. Alarm defaults are editable simulation examples.

### Native frame profiling

Run `flutter run --profile -t tool/profile_frames.dart -d <device-id>` on a physical iPad.
The separate entry point records 600 frames per window without changing the production app.
Use the same device, orientation, refresh rate and display preset for both revisions.
For a baseline on an older revision, copy the profiling entry point into that worktree.

1. Select the monitor with three live traces. Skip the first two windows and record the next six.
2. Repeat with active ventilation, then with the instructor mirror. Measure each role separately.
3. Compare FPS, p95 build and raster milliseconds, frames with either stage over 16.67 ms,
   and process resident memory (MiB). Repeat after a long session to check for growth.

Exclude paused, idle and background windows from FPS comparisons. The 60 Hz budget count
is a stage timing diagnostic, not a count of dropped frames. RSS includes native memory.

### Accelerated session check

Run `flutter test tool/session_soak_test.dart -r expanded` to simulate four hours of
monitor and ventilator activity in 20 ms steps. The test verifies buffer reuse,
alarm history bounds, completed sweeps, clock agreement and session log retention.
RSS samples include the entire test process. This run excludes rendering, networking
and physical battery use.

For an iPad energy comparison, keep brightness, network and device settings fixed.
Record active ventilation, pause and standby separately in Instruments. Confirm that
returning from the background resumes live curves without advancing through missed time.
