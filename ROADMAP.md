# ResQSim roadmap

Updated 2026-12-30. Current development: **4.8 Network recovery**.
Manual training checks in 4.7.4 remain open.
The instructor owns every patient target. Time can advance waveforms and
instructor-requested transitions, but cannot select a new patient target.
Keep local ventilator operation available to trainees. Prioritize usable
controls, reliable device links and practical training tests over automation.

## Delivery status

| Sprint | Focus | Status | Exit criterion |
| --- | --- | --- | --- |
| 4.5 | Network engine | Merged in [#48](https://github.com/4050/ResQSIM/pull/48) | Physical iPad verification remains open |
| 4.6 | Architecture foundation | Implemented | All three roles use explicit dependencies and tested boundaries |
| 4.7 | Manual simulation core | In progress | A command sequence produces reproducible state on pause, resume and reset |
| 4.8 | Network recovery | In progress | A returning display synchronizes only with its own station |
| 4.9 | Waveform engine | In progress | Identical inputs preserve timing and extrema across display refresh rates |
| 5.0 | Scenarios | Deferred until practical sign-off | An instructor can run, override and restore an offline scenario |
| 5.1 | Debriefing | Planned | Replay and export match the recorded timeline |
| 5.2 | Physiology | Deferred | Models and age profiles pass clinical review for training use |

## Current baseline and open checks

The simulator supports a single iPad with a hidden instructor panel and a
three-device setup with an instructor, patient monitor and ventilator.
Preserve manual controls, sensor visibility, transitions, alarms, sounds,
display presets, session notes and the training label throughout migration.

The [network package](packages/resqsim_network/README.md) owns device slots,
pairing, transport and recovery. The iOS host supplies Bonjour, TLS, camera
access and Keychain storage. Web uses WebRTC. Offline PWA startup and native
local pairing are separate capabilities.

- [ ] Verify first pairing on three physical iPads on Wi-Fi without internet.
  The instructor scans the stationary displays. Keep code entry available
  for supported web flows.
- [ ] Verify automatic return after sleep and loss of Wi-Fi. Disconnecting
  one display must leave the other active. Repeat near another station.
- [ ] Verify installed PWA startup offline. Test web signaling separately.
- TURN is disabled. Use a direct network or hotspot. The instructor retains manual presets without a scenario tab.

## 4.6 · Architecture foundation

Use a modular monolith in one Flutter repository. Keep the app entry point
small. Organize screens by feature and keep transport details behind public
interfaces. Extract further packages only when independent testing or reuse
justifies the boundary.

| Item | Work | Status |
| --- | --- | --- |
| 4.6.1 | Share dependency resolution and a root lockfile through Dart Workspaces | Merged in #49 |
| 4.6.2 | Move network internals into lib/src and publish explicit library entry points | Merged in #49 |
| 4.6.3 | Share DevicePairingViewModel between monitor and ventilator | Merged in #49 |
| 4.6.4 | Group instructor, monitor, ventilator, pairing and settings by feature. Keep shared controls and themes separate | Merged in #49 |
| 4.6.5 | Construct dependencies at the app boundary. Inject transport factories, clocks and random sources where needed | Merged in #49 |
| 4.6.6 | Move remaining session and connection decisions out of widgets into testable view models | Merged in #50 |
| 4.6.7 | Extend existing import tests to enforce feature boundaries and detect cycles | Implemented |
| 4.6.8 | Document module ownership, allowed imports, startup and test commands | Implemented |

PR #49 merged 4.6.1–4.6.5 into main. RoleDependencies constructs role-specific
sessions and supplies the tap clock. Screens dispose their view models.
In 4.6.6, InstructorSessionViewModel coordinates rooms, pairing, QR attempts
and reconnects. DevicePairingViewModel shares connection status and recovery
actions across both displays. Widgets retain presentation and localization.
PR #51 fixed waveform recovery, T-wave continuity, pressure ordering and
lung state retention on re-pairing. The apnoea fix stops the capnogram
immediately at zero RR and starts a fresh breath on recovery.

Review the [module boundaries and verification commands](README.md#architecture-contract).
Keep physical checks open until verified on hardware.

## 4.7 · Manual simulation core

- 4.7.1 (implemented): SimulationSession accepts typed manual commands
  for vital targets, signal faults, pause/resume, undo, notes and reset.
  Each accepted action returns a local event with generation, sequence and
  simulation time. New sessions reject commands tagged with an old generation.
  PatientController adapts the existing panel and supplies elapsed time.
- 4.7.2 (implemented): immutable monitor state, injectable simulation
  clock and in-memory v1 snapshots. Restore patient trajectories and advance
  to instructor time only within the same generation and command sequence.
  Tested at 30, 60 and 120 fps. Ventilator snapshots include instructor lung
  settings and manual alarms.
  Logs, undo history and bedside settings stay local. Snapshot transport
  and automatic recovery are deferred to 4.8. No wire format change.
- 4.7.3 (implemented): the instructor session owns compliance,
  resistance, leak, airway faults and forced alarms. A restored controller
  publishes these controls and pause together. Loopback tests cover paused
  edits, reconnection and snapshot restore with both confirmed and pending
  bedside settings intact. New session resets both sides. Physical device
  verification is pending. No automatic scenario logic or wire changes.
- 4.7.4: run practical checks in single-device and three-device configurations.
  Test immediate and gradual changes, mid-transition override, undo, sensor
  loss, alarm activation and clearance, pause, reset and reconnection.
  Record observed results, device versions and unresolved issues.

## 4.8 · Network recovery and synchronization

- 4.8.1 (implemented): reject duplicate and stale updates within
  one transport. Reject clock rollback within a generation. Tag ventilator
  reports with the session and clear stale reports on reset. Legacy reports
  remain supported until the first tagged report on each transport.
- 4.8.2 (implemented): displays retain the instructor station ID
  across transport replacement. A new patient keeps the ID, as does a restored
  snapshot. Loopback tests cover crossed stations, delayed updates and explicit
  re-pairing. Legacy instructors without IDs cannot provide station isolation.
- 4.8.3 (implemented in branch): send the latest role-specific state, instructor
  command revision and session time on reconnect. Reject older revisions and
  clock rollback. The instructor retains ownership of all ongoing transitions.
  The ventilator panel uses instructor time while breathing, alarms and drafts
  stay local. Legacy peers may omit revision and ventilator time. Hardware
  verification is pending.
- 4.8.4 (implemented locally): show route and ACK latency. Warn after 3 s without a receipt, including the first. Hide stale ventilator readings after 3 s until a fresh report arrives.
- 4.8.5: verify recovery after sleep and Wi-Fi loss on adjacent physical stations.

## 4.9 · Waveform engine

- 4.9.1 (branch): isolate ECG, pleth and capnography generators in the
  dependency-free Dart workspace package `resqsim_waveforms`. MonitorFeed
  applies gain and artifacts at 250 Hz. SweepBuffer clips samples before
  rendering, so values beyond the scale cannot be recovered from the buffer.
  The monitor test compares retained samples after 10 s at 30/60/120 Hz
  against 1 s batches. This checks generation, not display performance.
- 4.9.2 (branch): use SampleClock with integer microseconds for both rates.
  Compare all six channels under irregular frames and test ventilator pause and reset.
  Ventilator pressure, flow and volume come from one 125 Hz mechanics model.
  Keep that model authoritative and share timing without duplicating physics.

- 4.9.3 (branch): manual capnogram selection in instructor quick controls.
  Normal, shark fin, rebreathing and curare cleft are illustrative shapes
  pending instructor review. Profile changes apply immediately, independently
  of numeric targets and sensors. Older displays fall back to normal.

- 4.9.4 (branch): extract ventilation mechanics and alarms into
  `resqsim_ventilation`. Mix offline blower and valve samples from the same
  flow that drives the traces. Verify sound balance on physical tablets.
  Existing mechanics and alarm patterns are unchanged.

Generate ECG, pleth, capnography, airway pressure, flow and volume locally.
Transmit parameters and timestamps. Test artifacts, detached sensors, pause,
wraparound, erase gaps, scale and extrema. Define an input interface for
future physiology. Extract audio only if its lifecycle warrants a package.

## 5.0 · Scenarios

Do not start scenario development until successful hands-on training tests
of the manual simulator have been recorded and accepted by the instructor.
Future scenarios belong in a separate optional module using the command
interface. Manual operation must work independently. Instructor overrides
remain in force until the instructor explicitly hands control back.

## 5.1 · Debriefing

Record changes, instructor annotations and observable trainee actions.
Provide a timeline, trends, replay from snapshots and report export.
Distinguish recorded actions from instructor observations.

## 5.2 · Physiology

After the earlier milestones, model cardiovascular and respiratory
interactions, ventilator effects, interventions and age profiles. Validate
each model against reviewed training cases and document its limitations.

## Delivery rules

- Keep iPad first and web compatible. Android is optional and unscheduled.
- Use pure Dart for computational logic where practical. Keep platform
  adapters separate. Maintain English developer documentation and AppStrings.
- Use focused branches and PRs. Follow [CONTRIBUTING.md](CONTRIBUTING.md)
  for local analysis, testing, CI and owner approval before merging.
- Run application and network package tests independently. Include targeted
  device checks for networking and rendering. Load testing is out of scope.
- Record evidence and update status after each merge. Keep unverified device
  behavior visible even after automated checks pass.
