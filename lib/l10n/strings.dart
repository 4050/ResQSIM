// User-facing UI strings.
//
// Every string shown to the user lives here, never inline in widgets.
// English is the only language for now; Ukrainian will be added as another
// implementation of [AppStrings] (no extra packages, to keep the build small).

import '../engine/link_protocol.dart';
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

  // Linking devices.
  String get devicesTitle;
  String deviceName(LinkRole role);
  String get comingLater;
  String get connect;
  String get linkConnected;
  String get linkNotConnected;
  String get linkLost;
  String get connectToInstructor;
  String get disconnect;
  String get controlledByInstructor;
  String get versionMismatch;
  String get pairingStarting;
  String pairingShowOffer(LinkRole device);
  String get pairingScanAnswerButton;
  String get pairingScanOffer;
  String pairingScanAnswer(LinkRole device);
  String get pairingShowAnswer;
  String get pairingConnecting;
  String get pairingConnected;
  String get pairingWrongCode;
  String get pairingCameraDenied;
  String get pairingTimeout;
  String get pairingUnsupported;
  String get retry;
  String thisTablet(String address);
  String get linkWaiting;
  String get linkReconnecting;
  String get wifiServerFailed;
  String get wifiNoAddress;
  String get wifiTabletName;
  String get wifiFoundTitle;
  String get wifiNoneFound;
  String get wifiAddressHint;
  String get wifiBadAddress;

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
    'devicesTitle': devicesTitle,
    for (final r in LinkRole.values) 'deviceName.${r.name}': deviceName(r),
    'comingLater': comingLater,
    'connect': connect,
    'linkConnected': linkConnected,
    'linkNotConnected': linkNotConnected,
    'linkLost': linkLost,
    'connectToInstructor': connectToInstructor,
    'disconnect': disconnect,
    'controlledByInstructor': controlledByInstructor,
    'versionMismatch': versionMismatch,
    'pairingStarting': pairingStarting,
    'pairingShowOffer': pairingShowOffer(LinkRole.monitor),
    'pairingScanAnswerButton': pairingScanAnswerButton,
    'pairingScanOffer': pairingScanOffer,
    'pairingScanAnswer': pairingScanAnswer(LinkRole.monitor),
    'pairingShowAnswer': pairingShowAnswer,
    'pairingConnecting': pairingConnecting,
    'pairingConnected': pairingConnected,
    'pairingWrongCode': pairingWrongCode,
    'pairingCameraDenied': pairingCameraDenied,
    'pairingTimeout': pairingTimeout,
    'pairingUnsupported': pairingUnsupported,
    'retry': retry,
    'thisTablet': thisTablet('192.168.1.20'),
    'linkWaiting': linkWaiting,
    'linkReconnecting': linkReconnecting,
    'wifiServerFailed': wifiServerFailed,
    'wifiNoAddress': wifiNoAddress,
    'wifiTabletName': wifiTabletName,
    'wifiFoundTitle': wifiFoundTitle,
    'wifiNoneFound': wifiNoneFound,
    'wifiAddressHint': wifiAddressHint,
    'wifiBadAddress': wifiBadAddress,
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
  String get devicesTitle => 'Devices';
  @override
  String deviceName(LinkRole role) => switch (role) {
    LinkRole.instructor => 'Instructor tablet',
    LinkRole.monitor => 'Patient monitor',
    LinkRole.ventilator => 'Ventilator',
  };
  @override
  String get comingLater => 'coming later';
  @override
  String get connect => 'Connect';
  @override
  String get linkConnected => 'connected';
  @override
  String get linkNotConnected => 'not connected';
  @override
  String get linkLost => 'link lost';
  @override
  String get connectToInstructor => 'Connect to instructor';
  @override
  String get disconnect => 'Disconnect';
  @override
  String get controlledByInstructor => 'Controlled by the instructor tablet';
  @override
  String get versionMismatch => 'Different app versions: update both iPads.';
  @override
  String get pairingStarting => 'Allow the camera: it reads the code on the other iPad.';
  @override
  String pairingShowOffer(LinkRole device) =>
      'On the ${deviceName(device).toLowerCase()} iPad: open the instructor panel, '
      'tap "$connectToInstructor" and point its camera at this code.';
  @override
  String get pairingScanAnswerButton => 'Next: scan its code';
  @override
  String get pairingScanOffer => 'Point the camera at the code on the instructor tablet.';
  @override
  String pairingScanAnswer(LinkRole device) =>
      'Point the camera at the code on the ${deviceName(device).toLowerCase()} iPad.';
  @override
  String get pairingShowAnswer => 'Show this code to the instructor tablet camera.';
  @override
  String get pairingConnecting => 'Connecting...';
  @override
  String get pairingConnected => 'Connected';
  @override
  String get pairingWrongCode => 'That is not the right code.';
  @override
  String get pairingCameraDenied => 'No camera access. Allow it in Settings, Safari, Camera.';
  @override
  String get pairingTimeout => 'Could not connect. Both iPads must be on the same Wi-Fi.';
  @override
  String get pairingUnsupported => 'This browser cannot link devices.';
  @override
  String get retry => 'Try again';
  @override
  String thisTablet(String address) => 'This tablet: $address';
  @override
  String get linkWaiting => 'Waiting for the device';
  @override
  String get linkReconnecting => 'Reconnecting...';
  @override
  String get wifiServerFailed => 'Could not start the link. Restart the app.';
  @override
  String get wifiNoAddress => 'This tablet: no Wi-Fi';
  @override
  String get wifiTabletName => 'ResQSim instructor';
  @override
  String get wifiFoundTitle => 'Instructor tablets on this Wi-Fi';
  @override
  String get wifiNoneFound =>
      'Looking... Both iPads must be on the same Wi-Fi. '
      'You can also type the address shown on the instructor tablet.';
  @override
  String get wifiAddressHint => 'Instructor address, e.g. 192.168.1.20';
  @override
  String get wifiBadAddress => 'Not a valid address.';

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
  String logVitalChange(Vital vital, String value, Duration over) => over <= Duration.zero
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
