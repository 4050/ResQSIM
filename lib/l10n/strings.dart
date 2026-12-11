// User-facing UI strings.
//
// Every string shown to the user lives here, never inline in widgets.
// English is the only language for now; Ukrainian will be added as another
// implementation of [AppStrings] (no extra packages, to keep the build small).

import '../engine/patient.dart';

abstract class AppStrings {
  const AppStrings();

  /// Language code, e.g. 'en' or 'uk'.
  String get code;

  String get simulationLabel;

  // Monitor.
  String get heartRate;
  String get spo2;
  String get nibp;
  String get respRate;
  String get etco2;
  String get ecgLead;
  String get pleth;
  String get co2Trace;
  String get paused;
  String fps(int value);
  String get offlineReady;
  String get offlineNotReady;
  String get modePwa;
  String get modeBrowser;
  String get soundOn;
  String get soundOff;
  String get keepScreenOn;
  String get screenKeptOn;

  // Role choice at launch.
  String get roleTitle;
  String get roleMonitor;
  String get roleMonitorHint;
  String get roleInstructor;
  String get roleInstructorHint;
  String get changeRole;

  // Instructor panel.
  String get instructorTitle;
  String get close;
  String get apply;
  String get pause;
  String get resume;
  String get resetSession;
  String get note;
  String get saveNote;
  String get cancel;
  String get notePlaceholder;
  String get transition;
  String get sessionLog;
  String get logEmpty;

  /// Short name of a vital sign on the instructor panel, with its unit.
  String vitalName(Vital vital);

  /// Transition time, e.g. "now", "10 s", "2 min".
  String duration(Duration d);

  /// Log line for a vital sign change.
  String logVitalChange(Vital vital, String value, Duration over);
  String get logPaused;
  String get logResumed;
  String logNote(String text);

  /// Every plain string, for tests that check completeness.
  Map<String, String> get all => {
        'simulationLabel': simulationLabel,
        'heartRate': heartRate,
        'spo2': spo2,
        'nibp': nibp,
        'respRate': respRate,
        'etco2': etco2,
        'ecgLead': ecgLead,
        'pleth': pleth,
        'co2Trace': co2Trace,
        'paused': paused,
        'fps': fps(60),
        'offlineReady': offlineReady,
        'offlineNotReady': offlineNotReady,
        'modePwa': modePwa,
        'modeBrowser': modeBrowser,
        'soundOn': soundOn,
        'soundOff': soundOff,
        'keepScreenOn': keepScreenOn,
        'screenKeptOn': screenKeptOn,
        'roleTitle': roleTitle,
        'roleMonitor': roleMonitor,
        'roleMonitorHint': roleMonitorHint,
        'roleInstructor': roleInstructor,
        'roleInstructorHint': roleInstructorHint,
        'changeRole': changeRole,
        'instructorTitle': instructorTitle,
        'close': close,
        'apply': apply,
        'pause': pause,
        'resume': resume,
        'resetSession': resetSession,
        'note': note,
        'saveNote': saveNote,
        'cancel': cancel,
        'notePlaceholder': notePlaceholder,
        'transition': transition,
        'sessionLog': sessionLog,
        'logEmpty': logEmpty,
        for (final v in Vital.values) 'vitalName.${v.name}': vitalName(v),
        'duration.zero': duration(Duration.zero),
        'duration.30s': duration(const Duration(seconds: 30)),
        'duration.2min': duration(const Duration(minutes: 2)),
        'logVitalChange': logVitalChange(Vital.heartRate, '120', const Duration(seconds: 30)),
        'logVitalChange.now': logVitalChange(Vital.spo2, '90', Duration.zero),
        'logPaused': logPaused,
        'logResumed': logResumed,
        'logNote': logNote('text'),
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
  String get nibp => 'NIBP mmHg';
  @override
  String get respRate => 'RR';
  @override
  String get etco2 => 'EtCO2 mmHg';
  @override
  String get ecgLead => 'II';
  @override
  String get pleth => 'Pleth';
  @override
  String get co2Trace => 'CO2';
  @override
  String get paused => 'PAUSED';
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
  String get soundOn => 'Sound: on';
  @override
  String get soundOff => 'Sound: off';
  @override
  String get keepScreenOn => 'Keep screen on';
  @override
  String get screenKeptOn => 'Screen stays on';

  @override
  String get roleTitle => 'What is this iPad?';
  @override
  String get roleMonitor => 'Patient monitor';
  @override
  String get roleMonitorHint =>
      'Shown to the students. The instructor panel is hidden: triple-tap the top-right corner to open it.';
  @override
  String get roleInstructor => 'Instructor tablet';
  @override
  String get roleInstructorHint =>
      'Controls the patient. Linking to a separate monitor iPad comes later; for now the monitor runs on this tablet.';
  @override
  String get changeRole => 'Change role';

  @override
  String get instructorTitle => 'Instructor';
  @override
  String get close => 'Close';
  @override
  String get apply => 'Apply';
  @override
  String get pause => 'Pause';
  @override
  String get resume => 'Resume';
  @override
  String get resetSession => 'New session';
  @override
  String get note => 'Note';
  @override
  String get saveNote => 'Save';
  @override
  String get cancel => 'Cancel';
  @override
  String get notePlaceholder => 'Type a note';
  @override
  String get transition => 'Transition';
  @override
  String get sessionLog => 'Session log';
  @override
  String get logEmpty => 'Nothing yet';

  @override
  String vitalName(Vital vital) => switch (vital) {
        Vital.heartRate => 'HR /min',
        Vital.spo2 => 'SpO2 %',
        Vital.systolic => 'NIBP sys',
        Vital.diastolic => 'NIBP dia',
        Vital.respRate => 'RR /min',
        Vital.etco2 => 'EtCO2 mmHg',
      };

  @override
  String duration(Duration d) {
    if (d <= Duration.zero) return 'now';
    if (d.inSeconds < 60) return '${d.inSeconds} s';
    if (d.inSeconds % 60 == 0) return '${d.inMinutes} min';
    return '${d.inMinutes} min ${d.inSeconds % 60} s';
  }

  @override
  String logVitalChange(Vital vital, String value, Duration over) =>
      over <= Duration.zero
          ? '${vitalName(vital)} set to $value'
          : '${vitalName(vital)} to $value over ${duration(over)}';
  @override
  String get logPaused => 'Paused';
  @override
  String get logResumed => 'Resumed';
  @override
  String logNote(String text) => 'Note: $text';
}

/// Strings for the current UI language.
const AppStrings strings = EnStrings();
