// Timestamped record of a training session, the base for the debrief.
// Pure Dart. Entries hold data only; the UI turns them into text through
// lib/l10n/strings.dart.

import 'patient.dart';

enum LogKind { vitalChange, paused, resumed, note }

class LogEntry {
  const LogEntry._(this.at, this.kind, {this.vital, this.value, this.over, this.text});

  LogEntry.vitalChange(Duration at, Vital vital, double value, Duration over)
    : this._(at, LogKind.vitalChange, vital: vital, value: value, over: over);

  const LogEntry.paused(Duration at) : this._(at, LogKind.paused);

  const LogEntry.resumed(Duration at) : this._(at, LogKind.resumed);

  const LogEntry.note(Duration at, String text) : this._(at, LogKind.note, text: text);

  /// Session time of the entry.
  final Duration at;
  final LogKind kind;

  /// For [LogKind.vitalChange]: which vital sign, its new target and the
  /// transition time.
  final Vital? vital;
  final double? value;
  final Duration? over;

  /// For [LogKind.note]: the instructor's text.
  final String? text;
}

/// Session entries kept in time order.
class SessionLog {
  final List<LogEntry> _entries = [];

  LogEntry? get latest => _entries.lastOrNull;
  List<LogEntry>? _snapshot;
  List<LogEntry> get entries => _snapshot ??= List.unmodifiable(_entries);

  int get length => _entries.length;

  /// Adds [entry] in time order. A note stamped earlier than the latest
  /// entry (typed while other things happened) goes into its place.
  void add(LogEntry entry) {
    var i = _entries.length;
    while (i > 0 && _entries[i - 1].at > entry.at) {
      i--;
    }
    _entries.insert(i, entry);
    _snapshot = null;
  }

  void clear() {
    _entries.clear();
    _snapshot = null;
  }
}
