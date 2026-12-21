# Contributing to ResQSim

These rules apply to everyone, human or AI assistant.

## Language

- **Everything developer-facing is in English:** commit messages, branch names, pull request titles and descriptions, code comments, documentation, test names.
- **UI text is English for now; Ukrainian will be added later.** Every user-facing string lives in `lib/l10n/strings.dart` (`AppStrings`), never inline in widgets or in engine code, so a new language is one more `AppStrings` implementation.

## Branches

- `main` is always releasable and is deployed automatically.
- **Every new feature or fix gets its own branch** from the latest `main`:
  - `feature/<short-name>` for new functionality (e.g. `feature/vf-rhythm`)
  - `fix/<short-name>` for bug fixes
  - `docs/<short-name>` for documentation only
  - `chore/<short-name>` for tooling, CI, dependencies
- One branch = one feature. Keep pull requests small and focused.

## Merging into `main`

- **Nothing is pushed or merged to `main` without the owner's (@4050) explicit approval.**
- All changes go through a pull request. CI (analyze + tests + build) must be green before merge.
- Squash merge is preferred so `main` reads as one commit per feature.

## Tests

- **Every change is covered by tests.** A pull request that adds or changes behaviour adds or updates tests in the same PR.
- `lib/engine/` (pure Dart: waveforms, patient state, scenarios) needs unit tests for every public function and every scenario transition.
- `lib/features/` and `lib/shared/` widgets and painter logic get unit or widget tests (`flutter test`).
- Code under `lib/platform/` uses browser APIs; test it with `flutter test --platform chrome` or keep it a thin wrapper with the logic moved into testable code.
- Never skip, disable or delete a failing test to make CI pass. Fix the cause.
- Before every commit: `flutter analyze` and `flutter test` must pass locally.

## Commit messages

- English, imperative mood, short subject line (≤ 72 chars): `Add ventricular fibrillation rhythm`.
- Optional body explains *why*, not *what*.

## Pull requests

- Title in English, imperative: `Add instructor panel with heart rate slider`.
- Description: what changed, why, how it was tested (including on a real iPad when the change is visual or performance-related), and screenshots for UI changes.
- Link the plan item or issue it implements.
