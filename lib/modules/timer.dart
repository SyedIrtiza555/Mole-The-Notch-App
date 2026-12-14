import 'dart:async';

import '../core/bridge.dart';
import '../core/module.dart';
import 'plan_model.dart' show PlanPrefs;

enum _Kind { none, countdown, pomodoro, stopwatch }

/// All times derive from the wall clock, so the display never drifts.
class TimerModule extends NotchModule {
  TimerModule(this._bridge, {DateTime Function()? now, required this.onDone})
      : _now = now ?? DateTime.now;

  static const work = Duration(minutes: 25);
  static const rest = Duration(minutes: 5);

  final Bridge _bridge;
  final DateTime Function() _now;
  final void Function(String message) onDone;

  _Kind _kind = _Kind.none;
  bool _break = false;
  DateTime? _mark; // countdown end, or stopwatch start, while running
  Duration _held = Duration.zero; // remaining or elapsed, while paused
  Duration _total = Duration.zero; // what a countdown started from
  Timer? _ticker;
  bool keepAwake = false;
  Duration _work = work;
  String _title = '', _item = '';
  DateTime? _since; // when the focus or stopwatch on record began
  Duration _paused = Duration.zero;
  DateTime? _pausedAt;

  /// Told about every stretch of focus of a minute or more.
  void Function(DateTime start, int minutes, String title, String item,
      bool watch)? onFocus;

  /// Lengths and what starts by itself.
  PlanPrefs Function()? prefs;

  Duration get breakLength {
    final p = prefs?.call();
    if (p == null) return rest;
    final long = sessionsToday > 0 && sessionsToday % p.rounds == 0;
    return Duration(minutes: long ? p.longRest : p.rest);
  }

  /// The planner item this is for.
  String get item => _item;
  int _sessions = 0, _sessionDay = 0;

  /// Background sounds that are playing, and how loud.
  final Set<String> sounds = {};
  double soundVolume = .3;

  /// Focus periods finished today.
  int get sessionsToday => _sessionDay == _today ? _sessions : 0;
  int get _today => _now().day + _now().month * 32 + _now().year * 400;
  bool get focusing => _kind == _Kind.pomodoro && !_break;
  Duration get remaining =>
      _kind == _Kind.stopwatch || !active ? Duration.zero : _value;

  @override
  String get id => 'timer';

  bool get active => _kind != _Kind.none;
  bool get running => _mark != null;
  String get label => switch (_kind) {
        _Kind.none => 'Timer',
        _Kind.countdown => 'Countdown',
        _Kind.pomodoro =>
          _break ? 'Break' : (_title.isEmpty ? 'Focus' : _title),
        _Kind.stopwatch => _title.isEmpty ? 'Stopwatch' : _title,
      };

  Duration get _value {
    final m = _mark;
    if (m == null) return _held;
    return _kind == _Kind.stopwatch ? _now().difference(m) : m.difference(_now());
  }

  String get display {
    final v = _value;
    // Count down to zero, not past the second that is still running.
    final s = _kind == _Kind.stopwatch
        ? v.inSeconds
        : (v.inMilliseconds / 1000).ceil().clamp(0, 1 << 31);
    final h = s ~/ 3600;
    final ss = (s % 60).toString().padLeft(2, '0');
    return h > 0
        ? '$h:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:$ss'
        : '${s ~/ 60}:$ss';
  }

  /// The share left of a countdown or pomodoro; null for a stopwatch.
  double? get progress => !active || _kind == _Kind.stopwatch || _total <= Duration.zero
      ? null
      : (_value.inMilliseconds / _total.inMilliseconds).clamp(0, 1).toDouble();

  bool get canExtend => active && _kind != _Kind.stopwatch;

  /// Adds time, or takes it away while at least a minute would be left.
  void extend(Duration d) {
    if (!canExtend) return;
    final left = _value + d;
    if (left < const Duration(minutes: 1) && d.isNegative) return;
    if (left > const Duration(hours: 12)) return;
    if (left > _total) _total = left;
    if (running) {
      _mark = _mark!.add(d);
    } else {
      _held += d;
    }
    notifyListeners();
  }

  void startCountdown(Duration d) {
    _log();
    _start(_Kind.countdown, d);
  }

  void startPomodoro() {
    final p = prefs?.call();
    startFocus(p == null ? work : Duration(minutes: p.pomo));
  }

  /// A focus period, then a short break, and so on until it is stopped.
  void startFocus(Duration d, {String title = '', String item = ''}) {
    _log();
    _break = false;
    _work = d;
    _title = title;
    _item = item;
    _start(_Kind.pomodoro, d);
    _begin();
  }

  void startBreak() {
    _log();
    _break = true;
    _start(_Kind.pomodoro, breakLength);
  }

  void toggleSound(String s) {
    if (!sounds.remove(s)) sounds.add(s);
    _playSounds();
  }

  void setSoundVolume(double v) {
    soundVolume = v.clamp(0, 1);
    _playSounds();
  }

  void _playSounds() {
    unawaited(_bridge.call<void>(
        'ambient', {'sounds': sounds.toList(), 'volume': soundVolume}));
    notifyListeners();
  }

  void startStopwatch({String title = '', String item = ''}) {
    _log();
    _title = title;
    _item = item;
    _start(_Kind.stopwatch, Duration.zero);
    _begin();
  }

  void _begin() {
    _since = _now();
    _paused = Duration.zero;
    _pausedAt = null;
  }

  // Puts what was done so far on record.
  void _log({bool full = false}) {
    final since = _since;
    if (since == null) return;
    _since = null;
    final end = _pausedAt ?? _now();
    final done = full ? _total : end.difference(since) - _paused;
    final min = (done.inSeconds / 60).round();
    if (min < 1) return;
    // A bare stopwatch is only a stopwatch.
    if (_kind == _Kind.stopwatch && _item.isEmpty) return;
    onFocus?.call(since, min, _title, _item, _kind == _Kind.stopwatch);
  }

  void pauseResume() {
    if (!active) return;
    if (running) {
      _held = _value;
      _mark = null;
      _pausedAt = _now();
      _ticker?.cancel();
    } else {
      if (_pausedAt case final at?) _paused += _now().difference(at);
      _pausedAt = null;
      _run(_held);
    }
    notifyListeners();
  }

  void stop() {
    _log();
    _kind = _Kind.none;
    _title = _item = '';
    _mark = null;
    _held = Duration.zero;
    _ticker?.cancel();
    notifyListeners();
  }

  void setKeepAwake(bool on) {
    keepAwake = on;
    unawaited(_bridge.call<void>('keepAwake', on));
    notifyListeners();
  }

  void _start(_Kind k, Duration d) {
    _kind = k;
    _total = d;
    _run(d);
    notifyListeners();
  }

  void _run(Duration d) {
    _mark = _kind == _Kind.stopwatch ? _now().subtract(d) : _now().add(d);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (_kind != _Kind.stopwatch && _value <= Duration.zero) {
      if (_kind == _Kind.pomodoro) {
        if (!_break) {
          if (_sessionDay != _today) _sessions = 0;
          _sessionDay = _today;
          _sessions++;
          _log(full: true);
        }
        _break = !_break;
        _total = _break ? breakLength : _work;
        _run(_total);
        if (!_break) _begin();
        final p = prefs?.call();
        if (p != null && !(_break ? p.autoRest : p.autoPomo)) pauseResume();
        onDone(_break ? 'Time for a break' : 'Back to focus');
      } else {
        stop();
        onDone('Timer finished');
        return;
      }
    }
    notifyListeners();
  }

  @override
  Future<void> disable() async {
    stop();
    setKeepAwake(false);
    if (sounds.isNotEmpty) {
      sounds.clear();
      _playSounds();
    }
    await super.disable();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
