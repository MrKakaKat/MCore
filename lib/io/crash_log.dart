import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'freeze_watch.dart';

/// What the app was doing, kept in a small file every couple of seconds,
/// and the last errors: when the app closes unexpectedly, the next start
/// tells where it was (the project, the frame, playing or not) and what
/// went wrong - to be sent on.
class CrashLog with WidgetsBindingObserver {
  CrashLog._(this._file);

  static CrashLog? instance;

  final File _file;
  Timer? _beat;

  /// What the open project is doing now (set by the editor; null: the
  /// project list).
  Map<String, Object?> Function()? status;

  final List<String> _errors = [];
  String _state = 'running';

  /// The last session, as read at start, when it ended while working
  /// (null: it closed normally, or there is none).
  Map<String, dynamic>? lastCrash;

  static Future<CrashLog> start(Directory dir) async {
    final log = CrashLog._(File('${dir.path}/mcore_session.json'));
    instance = log;
    try {
      if (await log._file.exists()) {
        final last = jsonDecode(await log._file.readAsString());
        if (last is Map<String, dynamic> && last['state'] == 'running' && last['project'] != null) log.lastCrash = last;
        // errors from a session that went on afterwards still count.
        // (notes - memory let go, the system short of it - are no errors:
        // a session closed normally with only those is no report.)
        if (last is Map<String, dynamic> && last['state'] != 'running' && (last['errors'] as List?)?.isNotEmpty == true) {
          log.lastCrash = last;
        }
      }
    } catch (_) {}
    // freezes the watch wrote down last time.
    final freezes = FreezeWatch.takeRecorded(File('${dir.path}/mcore_freezes.jsonl'));
    if (freezes.isNotEmpty) {
      final c = log.lastCrash ?? <String, dynamic>{'state': 'froze', 'time': DateTime.now().toIso8601String()};
      c['errors'] = [...freezes, ...((c['errors'] as List?) ?? const [])];
      log.lastCrash = c;
    }
    try {
      await FreezeWatch.start(File('${dir.path}/mcore_freezes.jsonl'));
    } catch (_) {}
    // the screen's drawing (on its own thread) taking long.
    SchedulerBinding.instance.addPersistentFrameCallback((_) => log._lastBuilt = DateTime.now());
    SchedulerBinding.instance.addTimingsCallback((timings) {
      log._lastDrawn = DateTime.now();
      log._drawStuckSaid = false;
      for (final t in timings) {
        final ms = t.rasterDuration.inMilliseconds;
        if (ms > 1500) log.error('drawing the screen took $ms ms (pictures too heavy for the phone)');
      }
    });
    final prevFlutter = FlutterError.onError;
    FlutterError.onError = (d) {
      log.error('${d.exceptionAsString()}\n${d.stack ?? ''}');
      prevFlutter?.call(d);
    };
    PlatformDispatcher.instance.onError = (e, st) {
      log.error('$e\n$st');
      return true;
    };
    WidgetsBinding.instance.addObserver(log);
    log._beat = Timer.periodic(const Duration(seconds: 2), (_) {
      log._checkDrawing();
      log._write();
    });
    log._write();
    return log;
  }

  final List<String> _notes = [];

  // the screen's drawing thread: frames built but none drawn for long -
  // the app answers, yet the screen is frozen (the freeze watch only sees
  // the app's own thread).
  DateTime? _lastBuilt, _lastDrawn;
  bool _drawStuckSaid = false;

  void _checkDrawing() {
    final built = _lastBuilt, drawn = _lastDrawn;
    if (built == null || drawn == null || _drawStuckSaid || _state != 'running') return;
    final behind = built.difference(drawn);
    if (behind.inSeconds >= 5) {
      _drawStuckSaid = true;
      error('the screen stopped drawing: frames made but none shown for ${behind.inSeconds} s '
          '(last drawn ${drawn.toIso8601String()}); doing: ${FreezeWatch.doing}');
    }
  }

  /// Something worth knowing if it goes wrong later (memory let go, the
  /// system short of it, a frame over its time) - not an error: alone it
  /// never makes a report.
  void note(String text) {
    _notes.add('${DateTime.now().toIso8601String()} ${text.length > 1000 ? text.substring(0, 1000) : text}');
    while (_notes.length > 5) {
      _notes.removeAt(0);
    }
    _write();
  }

  void error(String text) {
    _errors.add('${DateTime.now().toIso8601String()} ${text.length > 4000 ? text.substring(0, 4000) : text}');
    while (_errors.length > 5) {
      _errors.removeAt(0);
    }
    _write();
  }

  /// The system says memory is short: what can be made again goes.
  void Function()? onMemoryPressure;

  @override
  void didHaveMemoryPressure() {
    note('the system said memory is short');
    onMemoryPressure?.call();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // put away by the user (or the system): not a crash if it ends there.
    // Only really put away counts - "inactive" is just the window losing
    // focus (a system dialog over it, "the app isn't responding" too): a
    // close from there is a crash all the same.
    if (state == AppLifecycleState.inactive) return;
    final away = state != AppLifecycleState.resumed;
    _state = away ? 'background' : 'running';
    // put away, the app's thread is held still: no freeze to see then.
    away ? FreezeWatch.pause() : FreezeWatch.resume();
    _write();
  }

  void _write() {
    Map<String, Object?> s = const {};
    try {
      s = status?.call() ?? const {};
    } catch (_) {}
    if (s.isNotEmpty) FreezeWatch.context(s.entries.map((e) => '${e.key}: ${e.value}').join(', '));
    final data = {
      'state': _state,
      'time': DateTime.now().toIso8601String(),
      ...s,
      if (_errors.isNotEmpty) 'errors': _errors,
      if (_notes.isNotEmpty) 'notes': _notes,
    };
    try {
      _file.writeAsStringSync(jsonEncode(data), flush: false);
    } catch (_) {}
  }

  /// The last session's report, readable.
  String describe(Map<String, dynamic> c) {
    final b = StringBuffer();
    b.writeln(c['state'] == 'froze'
        ? 'MCore froze (${c['time']})'
        : 'MCore closed ${c['state'] == 'running' ? 'unexpectedly' : 'after errors'} at ${c['time']}');
    if (c['project'] != null) b.writeln('project: ${c['project']}');
    for (final k in ['frame', 'playing', 'layers', 'refs', 'memory MB', 'version']) {
      if (c[k] != null) b.writeln('$k: ${c[k]}');
    }
    for (final e in (c['errors'] as List? ?? const [])) {
      b.writeln('---');
      b.writeln(e);
    }
    for (final e in (c['notes'] as List? ?? const [])) {
      b.writeln('---');
      b.writeln('(note) $e');
    }
    return b.toString();
  }

  void dispose() {
    _beat?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
