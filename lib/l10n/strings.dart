// User-facing UI strings.
//
// Every string shown to the user lives here, never inline in widgets.
// English is the only language for now; Ukrainian will be added as another
// implementation of [AppStrings] (no extra packages, to keep the build small).

import 'package:resqsim_ventilation/resqsim_ventilation.dart';

import '../engine/link_protocol.dart';
import '../engine/patient.dart';

abstract class AppStrings {
  const AppStrings();

  /// Language code, e.g. 'en' or 'uk'.
  String get code;

  String get scanDevice;
  String get stationHint;
  String get manualDevice;
  String get standalone;
  String get busyDevice;
  String get showQr;
  String get scanQr;
  String get directQr;
  String get qrError;
  String get cameraError;
  String get qrUnavailable;
  String get scanHint;
  String get directHint;
  String get offerHint;
  String get replyHint;
  String get scanReply;
  String get qrRoomHint;
  String get directError;
  String get joinRoom;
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
  String get muteAlarms;
  String get resumeAlarms;
  String get freeze;
  String get unfreeze;
  String get frozen;
  String get trends;
  String get motion;
  String get electrode;
  String get perfusion;
  String get signalPoor;
  String get signalGood;
  String get noReadings;
  String get historyBp;
  String get capnoControls;
  String capnoName(CapnoProfile profile);
  String get signalControls;
  String get studentSensors;
  String get probeMissing;
  String get soundOn;
  String get soundOff;
  String get keepScreenOn;
  String get screenKeptOn;

  // Role choice at launch.
  String get displayStyle;
  String get classic;
  String get transport;
  String get monitorStyle;
  String get ventControls;
  String get ventModes;
  String get ventAlarms;
  String get ventMonitoring;
  String get ventLoops;
  String get standby;
  String get startVent;
  String get stopVent;
  String get lowPeak;
  String get highVte;
  String get lowMinute;
  String get highMinute;
  String get ventApnea;
  String get ventManual;
  String get ventBoost;
  String get ventHistory;
  String get ventSave;
  String get ventClear;
  String get obstruction;
  String get bronchospasm;
  String get kink;
  String get asynchrony;
  String get cough;
  String get highPeak;
  String get lowVte;
  String get pvLoop;
  String get fvLoop;
  String get awaitBreath;
  String get ventActive;
  String get ventDraft;
  String get noAlarms;
  String get measureBp;
  String get measuring;
  String get manualBp;
  String get transitionTo;
  String get patientControls;
  String get localDisplay;
  String shortVital(Vital vital);
  String get sensors;
  String get sweep;
  String get gain;
  String get sensorOff;
  String get ecgSensor;
  String get nibpAuto;
  String get disconnectCircuit;
  String get connectCircuit;
  String get openCircuit;
  String get circuitLeak;
  String get inspHold;
  String get expHold;
  String get holdPending;
  String get holdActive;
  String get leadSelect;
  String get lowSat;
  String get lowHr;
  String get highHr;
  String get ventStyle;
  String get brand;
  String get currentValue;
  String get targetValue;
  String get quickPresets;
  String get undoTargets;
  String get undoLog;
  String get stable;
  String get deterioration;
  String get arrest;
  String get rosc;
  String get patient;
  String get timeline;
  String get scenario;
  String get focus;
  String get exitFocus;
  String get mirror;
  String get monitorShort;
  String get brady;
  String get tachy;
  String get desat;
  String get lowBp;
  String get noResp;
  String get baseline;
  String get clearEntry;
  String get stageHint;
  String get discardChanges;
  String get vitalsLabel;
  String get roleAction;
  String get roleTitle;
  String get roleMonitor;
  String get roleMonitorHint;
  String get roleInstructor;
  String get roleInstructorHint;
  String get roleVentilator;
  String get roleVentilatorHint;
  String get changeRole;

  // Linking devices.
  String get devicesTitle;
  String get openRoom;
  String get closeRoom;
  String get roomWaiting;
  String roomCode(String code);
  String deviceName(LinkRole role);
  String get comingLater;
  String get connect;
  String get ackDelayed;
  String get ackMissing;
  String get ventStale;
  String ackLatency(int milliseconds);
  String get linkConnected;
  String get linkNotConnected;
  String get linkLost;
  String get reconnect;
  String get reconnecting;
  String reconnectWaiting(String code);
  String reconnectFailed(String problem);
  String get connectToInstructor;
  String get disconnect;
  String get controlledByInstructor;
  String get versionMismatch;
  String get pairingStarting;
  String pairingShowCode(LinkRole device);
  String get pairingEnterCode;
  String get pairingCodeHint;
  String get pairingCodeInvalid;
  String get pairingConnecting;
  String get pairingConnected;
  String get pairingNoInternet;
  String get pairingCodeNotFound;
  String get pairingReconnecting;
  String get pairingLogTitle;
  String get pairingTimeout;
  String errorDetail(String detail);
  String get pairingUnsupported;
  String get retry;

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

  // Ventilator.
  String ventModeName(VentMode mode);

  /// Setting name with its unit, e.g. "Vt mL".
  String ventSettingName(VentSetting setting);

  /// Monitoring value name with its unit, e.g. "Ppeak cmH2O".
  String ventReadingName(VentReading reading);

  /// Displayed reading value; [value] is already rounded to text.
  String ventReadingValue(VentReading reading, String value);
  String lungParamName(LungParam param);
  String timeConstant(String seconds);
  String get pressureTrace;
  String get flowTrace;
  String get volumeTrace;
  String get noValue;
  String get confirm;
  String get ventInstructorTitle;
  String lungFromInstructor(int compliance, int resistance, String timeConstant);
  String get ventWaiting;

  /// Every plain string, for tests that check completeness.
  Map<String, String> get all => {
    'scanDevice': scanDevice,
    'stationHint': stationHint,
    'manualDevice': manualDevice,
    'standalone': standalone,
    'busyDevice': busyDevice,
    'showQr': showQr,
    'scanQr': scanQr,
    'directQr': directQr,
    'qrError': qrError,
    'cameraError': cameraError,
    'qrUnavailable': qrUnavailable,
    'scanHint': scanHint,
    'directHint': directHint,
    'offerHint': offerHint,
    'replyHint': replyHint,
    'scanReply': scanReply,
    'qrRoomHint': qrRoomHint,
    'directError': directError,
    'joinRoom': joinRoom,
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
    'muteAlarms': muteAlarms,
    'resumeAlarms': resumeAlarms,
    'freeze': freeze,
    'unfreeze': unfreeze,
    'frozen': frozen,
    'trends': trends,
    'motion': motion,
    'electrode': electrode,
    'perfusion': perfusion,
    'signalPoor': signalPoor,
    'signalGood': signalGood,
    'noReadings': noReadings,
    'historyBp': historyBp,
    'capnoControls': capnoControls,
    for (final p in CapnoProfile.values) 'capno.${p.name}': capnoName(p),
    'signalControls': signalControls,
    'studentSensors': studentSensors,
    'probeMissing': probeMissing,
    'soundOn': soundOn,
    'soundOff': soundOff,
    'keepScreenOn': keepScreenOn,
    'screenKeptOn': screenKeptOn,
    'displayStyle': displayStyle,
    'classic': classic,
    'transport': transport,
    'monitorStyle': monitorStyle,
    'ventControls': ventControls,
    'ventModes': ventModes,
    'ventAlarms': ventAlarms,
    'ventMonitoring': ventMonitoring,
    'ventLoops': ventLoops,
    'standby': standby,
    'startVent': startVent,
    'stopVent': stopVent,
    'lowPeak': lowPeak,
    'highVte': highVte,
    'lowMinute': lowMinute,
    'highMinute': highMinute,
    'ventApnea': ventApnea,
    'ventManual': ventManual,
    'ventBoost': ventBoost,
    'ventHistory': ventHistory,
    'ventSave': ventSave,
    'ventClear': ventClear,
    'obstruction': obstruction,
    'bronchospasm': bronchospasm,
    'kink': kink,
    'asynchrony': asynchrony,
    'cough': cough,
    'highPeak': highPeak,
    'lowVte': lowVte,
    'pvLoop': pvLoop,
    'fvLoop': fvLoop,
    'awaitBreath': awaitBreath,
    'ventActive': ventActive,
    'ventDraft': ventDraft,
    'noAlarms': noAlarms,
    'measureBp': measureBp,
    'measuring': measuring,
    'manualBp': manualBp,
    'transitionTo': transitionTo,
    'patientControls': patientControls,
    'localDisplay': localDisplay,
    for (final v in Vital.values) 'shortVital.${v.name}': shortVital(v),
    'sensors': sensors,
    'sweep': sweep,
    'gain': gain,
    'sensorOff': sensorOff,
    'ecgSensor': ecgSensor,
    'nibpAuto': nibpAuto,
    'disconnectCircuit': disconnectCircuit,
    'connectCircuit': connectCircuit,
    'openCircuit': openCircuit,
    'circuitLeak': circuitLeak,
    'inspHold': inspHold,
    'expHold': expHold,
    'holdPending': holdPending,
    'holdActive': holdActive,
    'leadSelect': leadSelect,
    'lowSat': lowSat,
    'lowHr': lowHr,
    'highHr': highHr,
    'ventStyle': ventStyle,
    'brand': brand,
    'currentValue': currentValue,
    'targetValue': targetValue,
    'quickPresets': quickPresets,
    'undoTargets': undoTargets,
    'undoLog': undoLog,
    'stable': stable,
    'deterioration': deterioration,
    'arrest': arrest,
    'rosc': rosc,
    'patient': patient,
    'timeline': timeline,
    'scenario': scenario,
    'focus': focus,
    'exitFocus': exitFocus,
    'mirror': mirror,
    'monitorShort': monitorShort,
    'brady': brady,
    'tachy': tachy,
    'desat': desat,
    'lowBp': lowBp,
    'noResp': noResp,
    'baseline': baseline,
    'clearEntry': clearEntry,
    'stageHint': stageHint,
    'discardChanges': discardChanges,
    'vitalsLabel': vitalsLabel,
    'roleAction': roleAction,
    'roleTitle': roleTitle,
    'roleMonitor': roleMonitor,
    'roleMonitorHint': roleMonitorHint,
    'roleInstructor': roleInstructor,
    'roleInstructorHint': roleInstructorHint,
    'roleVentilator': roleVentilator,
    'roleVentilatorHint': roleVentilatorHint,
    'changeRole': changeRole,
    'devicesTitle': devicesTitle,
    'openRoom': openRoom,
    'closeRoom': closeRoom,
    'roomWaiting': roomWaiting,
    'roomCode': roomCode('482 913'),
    for (final r in LinkRole.values) 'deviceName.${r.name}': deviceName(r),
    'comingLater': comingLater,
    'connect': connect,
    'linkConnected': linkConnected,
    'linkNotConnected': linkNotConnected,
    'linkLost': linkLost,
    'reconnect': reconnect,
    'lungFromInstructor': lungFromInstructor(50, 10, '0.50'),
    'ventWaiting': ventWaiting,
    'ackMissing': ackMissing,
    'ventStale': ventStale,
    'reconnecting': reconnecting,
    'reconnectWaiting': reconnectWaiting('482 913'),
    'reconnectFailed': reconnectFailed('Could not connect.'),
    'connectToInstructor': connectToInstructor,
    'disconnect': disconnect,
    'controlledByInstructor': controlledByInstructor,
    'versionMismatch': versionMismatch,
    'pairingStarting': pairingStarting,
    'pairingShowCode': pairingShowCode(LinkRole.monitor),
    'pairingEnterCode': pairingEnterCode,
    'pairingCodeHint': pairingCodeHint,
    'pairingCodeInvalid': pairingCodeInvalid,
    'pairingConnecting': pairingConnecting,
    'pairingConnected': pairingConnected,
    'pairingNoInternet': pairingNoInternet,
    'pairingCodeNotFound': pairingCodeNotFound,
    'pairingReconnecting': pairingReconnecting,
    'pairingLogTitle': pairingLogTitle,
    'pairingTimeout': pairingTimeout,
    'pairingUnsupported': pairingUnsupported,
    'errorDetail': errorDetail('StateError'),
    'retry': retry,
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
    for (final m in VentMode.values) 'ventModeName.${m.name}': ventModeName(m),
    for (final x in VentSetting.values) 'ventSettingName.${x.name}': ventSettingName(x),
    for (final r in VentReading.values) 'ventReadingName.${r.name}': ventReadingName(r),
    for (final r in VentReading.values) 'ventReadingValue.${r.name}': ventReadingValue(r, '2.0'),
    for (final p in LungParam.values) 'lungParamName.${p.name}': lungParamName(p),
    'timeConstant': timeConstant('0.50'),
    'pressureTrace': pressureTrace,
    'flowTrace': flowTrace,
    'volumeTrace': volumeTrace,
    'noValue': noValue,
    'confirm': confirm,
    'ventInstructorTitle': ventInstructorTitle,
  };
}

class EnStrings extends AppStrings {
  const EnStrings();

  @override
  String get code => 'en';
  @override
  String get scanDevice => 'Scan device';
  @override
  String get stationHint => 'Scan with the instructor tablet or enter this code there';
  @override
  String get manualDevice => 'Enter the code shown on the monitor or ventilator';
  @override
  String get standalone => 'Start standalone';
  @override
  String get busyDevice => 'This type of device is already connected';
  @override
  String get showQr => 'Show QR';
  @override
  String get scanQr => 'Scan QR';
  @override
  String get directQr => 'Offline QR';
  @override
  String get qrError => 'Wrong or expired QR. Check the role and try again.';
  @override
  String get cameraError => 'Camera unavailable. Check permission or enter the room code.';
  @override
  String get qrUnavailable => 'QR unavailable. Use the six-digit code.';
  @override
  String get scanHint => 'Center the ResQSim QR in the camera view';
  @override
  String get directHint => 'Same Wi-Fi required. Scan the instructor QR, then show your reply.';
  @override
  String get offerHint => 'Scan this on the other iPad, then scan its reply here.';
  @override
  String get replyHint => 'Show this reply to the instructor. Keep this screen open.';
  @override
  String get scanReply => 'Scan reply';
  @override
  String get qrRoomHint => 'Choose a device role on the other iPad to join this room.';
  @override
  String get directError => 'Could not connect directly. Check Wi-Fi and start a new QR exchange.';
  @override
  String get joinRoom => 'Join room';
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
  String get muteAlarms => 'Mute 2 min';
  @override
  String get resumeAlarms => 'Unmute';
  @override
  String get freeze => 'Freeze';
  @override
  String get unfreeze => 'Resume traces';
  @override
  String get frozen => 'Frozen traces · values live';
  @override
  String get trends => 'Trends';
  @override
  String get motion => 'Motion';
  @override
  String get electrode => 'Loose ECG lead';
  @override
  String get perfusion => 'Low perfusion';
  @override
  String get signalPoor => 'Poor signal';
  @override
  String get signalGood => 'Signal OK';
  @override
  String get noReadings => 'No measurements yet';
  @override
  String get historyBp => 'NIBP history';
  @override
  String get capnoControls => 'Capnogram · immediate';
  @override
  String capnoName(CapnoProfile profile) => switch (profile) {
    CapnoProfile.normal => 'Normal',
    CapnoProfile.sharkFin => 'Shark fin',
    CapnoProfile.rebreathing => 'Rebreathing',
    CapnoProfile.cleft => 'Curare cleft',
  };
  @override
  String get signalControls => 'Signal effects · immediate';
  @override
  String get studentSensors => 'Student sensors · selected = connected';
  @override
  String get probeMissing => 'Sensor disconnected';
  @override
  String get soundOn => 'Sound: on';
  @override
  String get soundOff => 'Sound: off';
  @override
  String get keepScreenOn => 'Keep screen on';
  @override
  String get screenKeptOn => 'Screen stays on';

  @override
  String get displayStyle => 'Interface';
  @override
  String get classic => 'Classic';
  @override
  String get transport => 'Transport';
  @override
  String get monitorStyle => 'corpuls3 style';
  @override
  String get ventControls => 'Controls';
  @override
  String get ventModes => 'Modes';
  @override
  String get ventAlarms => 'Alarms';
  @override
  String get ventMonitoring => 'Monitoring';
  @override
  String get ventLoops => 'Loops';
  @override
  String get standby => 'Standby';
  @override
  String get startVent => 'Start ventilation';
  @override
  String get stopVent => 'Stop ventilation?';
  @override
  String get lowPeak => 'Low Ppeak · cmH2O';
  @override
  String get highVte => 'High Vte · mL';
  @override
  String get lowMinute => 'Low MV · L/min';
  @override
  String get highMinute => 'High MV · L/min';
  @override
  String get ventApnea => 'Apnea · s';
  @override
  String get ventManual => 'Manual breath';
  @override
  String get ventBoost => 'O2 100%';
  @override
  String get ventHistory => 'Alarm history';
  @override
  String get ventSave => 'Save loop';
  @override
  String get ventClear => 'Clear reference';
  @override
  String get obstruction => 'Tube obstruction';
  @override
  String get bronchospasm => 'Bronchospasm';
  @override
  String get kink => 'Kink';
  @override
  String get asynchrony => 'Asynchrony';
  @override
  String get cough => 'Cough';
  @override
  String get highPeak => 'High Ppeak · cmH2O';
  @override
  String get lowVte => 'Low Vte · mL';
  @override
  String get pvLoop => 'Pressure (cmH2O) / Volume (mL)';
  @override
  String get fvLoop => 'Volume (mL) / Flow (L/min)';
  @override
  String get awaitBreath => 'Waiting for a complete breath';
  @override
  String get ventActive => 'Active';
  @override
  String get ventDraft => 'Pending';
  @override
  String get noAlarms => 'No active alarms';
  @override
  String get measureBp => 'Start NIBP';
  @override
  String get measuring => 'Measuring…';
  @override
  String get manualBp => 'Manual';
  @override
  String get transitionTo => 'to';
  @override
  String get patientControls => 'Patient controls';
  @override
  String get localDisplay => 'Display';
  @override
  String shortVital(Vital vital) => switch (vital) {
    Vital.heartRate => heartRate,
    Vital.spo2 => 'SpO2',
    Vital.systolic => 'SYS',
    Vital.diastolic => 'DIA',
    Vital.etco2 => 'EtCO2',
    Vital.respRate => respRate,
  };
  @override
  String get sensors => 'Sensors';
  @override
  String get sweep => 'Sweep';
  @override
  String get gain => 'ECG gain';
  @override
  String get sensorOff => 'Sensor off';
  @override
  String get ecgSensor => 'ECG';
  @override
  String get nibpAuto => 'Auto NIBP';
  @override
  String get disconnectCircuit => 'Disconnect circuit';
  @override
  String get connectCircuit => 'Restore circuit';
  @override
  String get openCircuit => 'Circuit disconnected';
  @override
  String get circuitLeak => 'Circuit leak';
  @override
  String get inspHold => 'Insp. hold';
  @override
  String get expHold => 'Exp. hold';
  @override
  String get holdPending => 'Queued';
  @override
  String get holdActive => 'Hold';
  @override
  String get leadSelect => 'ECG lead';
  @override
  String get lowSat => 'Low SpO2';
  @override
  String get lowHr => 'Low HR';
  @override
  String get highHr => 'High HR';
  @override
  String get ventStyle => 'HAMILTON-T1 style';
  @override
  String get brand => 'ResQSim';
  @override
  String get currentValue => 'Live';
  @override
  String get targetValue => 'Target';
  @override
  String get quickPresets => 'Presets';
  @override
  String get undoTargets => 'Undo';
  @override
  String get undoLog => 'Last vital sign changes undone';
  @override
  String get stable => 'Stable';
  @override
  String get deterioration => 'Deterioration';
  @override
  String get arrest => 'Arrest';
  @override
  String get rosc => 'ROSC';
  @override
  String get patient => 'Patient';
  @override
  String get timeline => 'Timeline';
  @override
  String get scenario => 'Scenario';
  @override
  String get focus => 'Focus';
  @override
  String get exitFocus => 'Exit Focus';
  @override
  String get mirror => 'Left hand';
  @override
  String get monitorShort => 'Monitor';
  @override
  String get brady => 'Bradycardia';
  @override
  String get tachy => 'Tachycardia';
  @override
  String get desat => 'Desaturation';
  @override
  String get lowBp => 'Hypotension';
  @override
  String get noResp => 'Apnea';
  @override
  String get baseline => 'Baseline';
  @override
  String get clearEntry => 'Clear';
  @override
  String get stageHint => 'Select a preset, review targets, then tap Apply.';
  @override
  String get discardChanges => 'Discard';
  @override
  String get vitalsLabel => 'Vitals';
  @override
  String get roleAction => 'Select';
  @override
  String get roleTitle => 'Choose a role for this iPad';
  @override
  String get roleMonitor => 'Patient monitor';
  @override
  String get roleMonitorHint => 'Display vital signs and waveforms. Triple-tap the top right for controls.';
  @override
  String get roleInstructor => 'Instructor tablet';
  @override
  String get roleInstructorHint => 'Open a room, connect devices and control the session.';
  @override
  String get roleVentilator => 'Ventilator';
  @override
  String get roleVentilatorHint => 'Adjust ventilation and view lung mechanics. Triple-tap the top right for controls.';
  @override
  String get changeRole => 'Change role';

  @override
  String get devicesTitle => 'Devices';
  @override
  String get openRoom => 'Open room';
  @override
  String get closeRoom => 'Stop pairing';
  @override
  String get roomWaiting => 'Waiting for device';
  @override
  String roomCode(String code) => 'Room  $code';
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
  String get ackDelayed => 'ACK delayed';
  @override
  String get ackMissing => 'No ACK';
  @override
  String get ventStale => 'Data stale';
  @override
  String ackLatency(int milliseconds) => 'ACK $milliseconds ms';
  @override
  String get linkConnected => 'connected';
  @override
  String get linkNotConnected => 'not connected';
  @override
  String get linkLost => 'link lost';
  @override
  String get reconnect => 'Reconnect';
  @override
  String get reconnecting => 'reconnecting...';
  @override
  String reconnectWaiting(String code) => 'waiting, code $code';
  @override
  String reconnectFailed(String problem) => 'reconnect failed: $problem';
  @override
  String get connectToInstructor => 'Connect to instructor';
  @override
  String get disconnect => 'Disconnect';
  @override
  String get controlledByInstructor => 'Controlled by the instructor tablet';
  @override
  String get versionMismatch => 'Different app versions: update both iPads.';
  @override
  String get pairingStarting => 'Preparing the link...';
  @override
  String pairingShowCode(LinkRole device) =>
      'On the ${deviceName(device).toLowerCase()} iPad open the panel (triple tap top-right), '
      'tap "$connectToInstructor" and type this code.';
  @override
  String get pairingEnterCode => 'Type the code shown on the instructor tablet.';
  @override
  String get pairingCodeHint => '6-digit code';
  @override
  String get pairingCodeInvalid => 'The code has 6 digits.';
  @override
  String get pairingConnecting => 'Connecting...';
  @override
  String get pairingConnected => 'Connected';
  @override
  String get pairingNoInternet => 'No internet. Linking needs it for a moment; after that the iPads talk over Wi-Fi.';
  @override
  String get pairingCodeNotFound => 'Nobody answered this code. Check the code on the other tablet.';
  @override
  String get pairingReconnecting => 'Connection to the pairing service lost, reconnecting...';
  @override
  String get pairingLogTitle => 'Link log (send a screenshot if linking fails):';
  @override
  String get pairingTimeout =>
      'Connection timed out. Check internet access and use Wi-Fi that allows direct connections or a hotspot.';
  @override
  String get pairingUnsupported => 'This browser cannot link devices.';
  @override
  String errorDetail(String detail) => 'Details: $detail';
  @override
  String get retry => 'Try again';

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

  @override
  String ventModeName(VentMode mode) => switch (mode) {
    VentMode.vcCmv => 'VC-CMV',
    VentMode.pcCmv => 'PC-CMV',
  };
  @override
  String ventSettingName(VentSetting setting) => switch (setting) {
    VentSetting.tidalVolume => 'Vt mL',
    VentSetting.inspPressure => 'Pinsp cmH2O',
    VentSetting.rate => 'f /min',
    VentSetting.peep => 'PEEP cmH2O',
    VentSetting.inspTime => 'Ti s',
    VentSetting.fio2 => 'FiO2 %',
  };
  @override
  String ventReadingName(VentReading reading) => switch (reading) {
    VentReading.peakPressure => 'Ppeak cmH2O',
    VentReading.plateauPressure => 'Pplat cmH2O',
    VentReading.meanPressure => 'Pmean cmH2O',
    VentReading.peep => 'PEEP cmH2O',
    VentReading.exhaledVolume => 'Vte mL',
    VentReading.minuteVolume => 'MV L/min',
    VentReading.rate => 'f /min',
    VentReading.ieRatio => 'I:E',
    VentReading.fio2 => 'FiO2 %',
  };
  @override
  String ventReadingValue(VentReading reading, String value) => reading == VentReading.ieRatio ? '1:$value' : value;
  @override
  String lungParamName(LungParam param) => switch (param) {
    LungParam.compliance => 'Compliance mL/cmH2O',
    LungParam.resistance => 'Resistance cmH2O/(L/s)',
    LungParam.leak => 'Circuit leak %',
  };
  @override
  String timeConstant(String seconds) => 'Time constant R x C = $seconds s';
  @override
  String get pressureTrace => 'Paw cmH2O';
  @override
  String get flowTrace => 'Flow L/min';
  @override
  String get volumeTrace => 'Volume mL';
  @override
  String get noValue => '--';
  @override
  String get confirm => 'Confirm';
  @override
  String get ventInstructorTitle => 'Instructor: lung';
  @override
  String lungFromInstructor(int compliance, int resistance, String timeConstant) =>
      'Lung set by the instructor: C $compliance mL/cmH2O, R $resistance cmH2O/(L/s), R x C = $timeConstant s';
  @override
  String get ventWaiting => 'no data from the ventilator yet';
}

/// Strings for the current UI language.
const AppStrings strings = EnStrings();
