# ResQSim: project rules for AI assistants

Training patient monitor / defibrillator simulator (ventilator later) for iPad. Flutter: native iPad app (iPads linked over local Wi-Fi) plus a web PWA build; works without internet. One developer, zero budget. Talk to the owner in Russian; everything written into the repository is in English (see `CONTRIBUTING.md`).

## Git workflow (mandatory)

- Read and follow `CONTRIBUTING.md`.
- Every new feature on its own branch (`feature/…`, `fix/…`, `docs/…`, `chore/…`) and a pull request.
- **Never push or merge to `main` without explicit approval from the owner (@4050).**
- Commit messages, PR titles and descriptions, code comments and docs in English. UI language is English for now (Ukrainian later): all user-facing strings go through `lib/l10n/strings.dart`, never inline.
- Every change is covered by tests in the same PR. Run `flutter analyze` and `flutter test` before each commit.

## Engineering rules

- **Build size.** Do not add packages without the owner's approval. Material is not included (`uses-material-design: false`); UI uses `package:flutter/widgets.dart`.
- **Offline.** No internet requests at runtime; the only network traffic is the local Wi-Fi link between iPads. Only the bundled Roboto font in `assets/fonts`; do not use characters missing from Roboto (emoji, ♥ etc.), or Flutter will fetch fallback fonts online. Check that the release build still works offline after changes.
- **Engine is separate.** `lib/engine/` is pure Dart, with no imports of Flutter or `package:web`. Physiology, rhythms and scenarios live there and are unit-tested.
- **Platform access (browser, sockets, Bonjour) only through `lib/platform/`.**
- **Waveforms** are drawn with our own `CustomPainter` inside a `RepaintBoundary`, no charting libraries. Target 60 fps on iPad.
- **Trademarks.** No names, logos, colour schemes, screen layouts or sounds of corpuls, Hamilton, SkillQube or other vendors. Own design only.
- **"SIMULATION · TRAINING ONLY" label** (`strings.simulationLabel`) on every screen.
- **Medical values** (waveform shapes, normal ranges, scenarios) are never invented: cite the source (ERC/AHA) or add a TODO for review by a clinician.
- Dependency licences: MIT / BSD / Apache only.

## Commands

- `flutter analyze` and `flutter test` before every commit.
- Offline release build: see README, "Offline build".
