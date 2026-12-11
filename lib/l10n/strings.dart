// User-facing UI strings.
//
// Every string shown to the user lives here, never inline in widgets.
// English is the only language for now; Ukrainian will be added as another
// implementation of [AppStrings] (no extra packages, to keep the build small).

abstract class AppStrings {
  const AppStrings();

  /// Language code, e.g. 'en' or 'uk'.
  String get code;

  String get simulationLabel;
  String get heartRate;
  String get spo2;
  String get ecgLead;
  String get pleth;
  String fps(int value);
  String get offlineReady;
  String get offlineNotReady;
  String get modePwa;
  String get modeBrowser;
  String get hrMinus10;
  String get hrPlus10;
  String get soundOn;
  String get soundOff;
  String get keepScreenOn;
  String get screenKeptOn;

  /// Every plain string, for tests that check completeness.
  Map<String, String> get all => {
        'simulationLabel': simulationLabel,
        'heartRate': heartRate,
        'spo2': spo2,
        'ecgLead': ecgLead,
        'pleth': pleth,
        'fps': fps(60),
        'offlineReady': offlineReady,
        'offlineNotReady': offlineNotReady,
        'modePwa': modePwa,
        'modeBrowser': modeBrowser,
        'hrMinus10': hrMinus10,
        'hrPlus10': hrPlus10,
        'soundOn': soundOn,
        'soundOff': soundOff,
        'keepScreenOn': keepScreenOn,
        'screenKeptOn': screenKeptOn,
      };
}

class EnStrings extends AppStrings {
  const EnStrings();

  @override
  String get code => 'en';
  @override
  String get simulationLabel => 'SIMULATION · TRAINING ONLY';
  @override
  String get heartRate => 'HR';
  @override
  String get spo2 => 'SpO2 %';
  @override
  String get ecgLead => 'II';
  @override
  String get pleth => 'Pleth';
  @override
  String fps(int value) => '$value fps';
  @override
  String get offlineReady => 'offline: ready';
  @override
  String get offlineNotReady => 'offline: not ready';
  @override
  String get modePwa => 'PWA';
  @override
  String get modeBrowser => 'browser';
  @override
  String get hrMinus10 => 'HR −10';
  @override
  String get hrPlus10 => 'HR +10';
  @override
  String get soundOn => 'Sound: on';
  @override
  String get soundOff => 'Sound: off';
  @override
  String get keepScreenOn => 'Keep screen on';
  @override
  String get screenKeptOn => 'Screen stays on';
}

/// Strings for the current UI language.
const AppStrings strings = EnStrings();
