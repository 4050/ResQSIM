# ResQSim roadmap

Updated 2026-12-26. The current milestone is **4.6 Architecture Foundation**.
Finish the workspace migration and role boundaries before introducing the
simulation core. Keep instructor control, responsive displays and reliable
iPad pairing ahead of physiology work.

## Delivery status

| Sprint | Focus | Status | Exit criterion |
| --- | --- | --- | --- |
| 4.5 | Network engine | Merged in [#48](https://github.com/4050/ResQSIM/pull/48) | Physical iPad verification remains open |
| 4.6 | Architecture foundation | In progress | All three roles use explicit dependencies and tested boundaries |
| 4.7 | Simulation core | Planned | A command sequence produces reproducible state on pause, resume and reset |
| 4.8 | Network recovery | Planned | A returning display synchronizes only with its own station |
| 4.9 | Waveform engine | Planned | Identical inputs preserve timing and extrema across display refresh rates |
| 5.0 | Scenarios | Planned | An instructor can run, override and restore an offline scenario |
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
- [ ] Provision TURN before claiming shared Wi-Fi relay support. Keep
  credentials out of source control. Retain a hotspot as a field fallback.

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
| 4.6.7 | Extend existing import tests to enforce feature boundaries and detect cycles | Implemented locally, pending merge |
| 4.6.8 | Document module ownership, allowed imports, startup and test commands | Implemented locally, pending merge |

PR #49 merged 4.6.1–4.6.5 into main. RoleDependencies constructs role-specific
sessions and supplies the tap clock. Screens dispose their view models.
In 4.6.6, InstructorSessionViewModel coordinates rooms, pairing, QR attempts
and reconnects. DevicePairingViewModel shares connection status and recovery
actions across both displays. Widgets retain presentation and localization.
PR #51 fixed waveform recovery, T-wave continuity, pressure ordering and
lung state retention on re-pairing. A separate local fix stops the capnogram
immediately at zero RR and starts a fresh breath on recovery.

Review the [module boundaries and verification commands](README.md#architecture-contract).
After the apnoea fix and 4.6.7–4.6.8 land, proceed to 4.7. Keep the physical
device checks above open until verified on hardware.

## 4.7 · Simulation core

- Introduce SimulationSession as the instructor's authority for shared state.
  Define immutable SimulationState, an injectable SimulationClock and
  versioned SimulationSnapshot. Preserve local ventilator controls.
- Route changes through typed SimulationCommand values. Emit SimulationEvent
  records with session ID, sequence and simulation time.
- Cover vital changes, sensor disconnects, alarm triggers, pause, resume and
  reset. Verify a reset rejects late events from the previous session.
- Keep calculations independent of rendering. Test with a fake clock.

## 4.8 · Network recovery and synchronization

Build on existing protocol versions, acknowledgements and recovery logic.
Track applied commands, reject duplicates and stale sessions, restore a
snapshot after reconnect and synchronize simulation time. Expose delivery
delay, connection route and stale data to the instructor. Repeat the physical
iPad checks above with two adjacent stations and after screen lock.

## 4.9 · Waveform engine

Generate ECG, pleth, capnography, airway pressure, flow and volume locally.
Transmit parameters and timestamps. Test artifacts, detached sensors, pause,
wraparound, erase gaps, scale and extrema. Define an input interface for
future physiology. Extract audio only if its lifecycle warrants a package.

## 5.0 · Scenarios

Add presets, timed phases, gradual transitions and conditional events.
Support instructor override, offline editing, saving and loading. A manual
override must persist until the defined handoff back to the scenario.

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
