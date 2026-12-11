/// Build identifier: the short git commit, set by CI with
/// `--dart-define=APP_VERSION=...`; "dev" for local builds. Shown in the
/// pairing log so a screenshot tells which build the iPad is running (the
/// offline cache can keep an old one until the page is reloaded twice).
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: 'dev');
