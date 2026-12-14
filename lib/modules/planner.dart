import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../core/bridge.dart';
import '../core/module.dart';
import '../core/store.dart';
import 'planner_doc.dart';

/// Owns the plan, its reminders and the Planner window's copy.
class PlannerModule extends NotchModule {
  PlannerModule(this._bridge, this._store,
      {required this.onBell, this.look, DateTime Function()? now})
      : _now = now ?? DateTime.now {
    _save = DebouncedSave(_store, () => doc.toJson());
  }

  final Bridge _bridge;
  final JsonStore _store;
  final void Function(Upcoming u) onBell;
  final Map<String, Object?> Function()? look;
  final DateTime Function() _now;
  late final DebouncedSave _save;
  PlannerDoc doc = PlannerDoc();
  Timer? _bell;
  DateTime? _rangUntil;
  final _open = <String>{};

  /// A window asked for something other than a change to the plan.
  void Function(String window, Map<dynamic, dynamic> m)? onCommand;

  @override
  String get id => 'planner';

  DateTime get now => _now();

  @override
  Future<void> enable() async {
    await super.enable();
    doc = PlannerDoc.fromJson(await _store.load());
    ready(now);
  }

  /// Starts reminders; nothing before [from] is announced.
  @visibleForTesting
  void ready(DateTime from) {
    _rangUntil = from;
    // Thrown away for a month is gone.
    doc.apply({
      'op': 'emptyBin',
      'before': now
          .subtract(const Duration(days: 30))
          .millisecondsSinceEpoch,
    });
    _arm();
    _newDay();
    notifyListeners();
  }

  @override
  Future<void> disable() async {
    await super.disable();
    _bell?.cancel();
    _daily?.cancel();
    if (_save.pending) await _save.flush();
    if (_open.contains('planner')) {
      unawaited(_bridge.call<void>('closeWindow', 'planner'));
    }
    _open.clear();
    doc = PlannerDoc();
    notifyListeners();
  }

  // One timer for the next reminder. It also wakes hourly, because a timer
  // does not run while the PC sleeps and the clock can be changed.
  void _arm() {
    _bell?.cancel();
    if (!enabled || _rangUntil == null) return;
    final next = doc.nextBell(_rangUntil!);
    if (next == null) return;
    final wait = next.at.difference(now);
    _bell = Timer(
        wait > const Duration(hours: 1)
            ? const Duration(hours: 1)
            : (wait.isNegative ? Duration.zero : wait),
        _ring);
  }

  void _ring() {
    final t = now;
    for (final u in doc.bellsIn(_rangUntil!, t)) {
      // Waking hours later must not announce what is already over.
      final i = u.item;
      final start = u.at.add(Duration(minutes: u.bell));
      final ends = i.timed
          ? start.add(Duration(minutes: i.len))
          : PlannerDoc.momentOf(u.day + i.days, 0);
      if (ends.isAfter(t)) onBell(u);
    }
    if (_rangUntil!.isBefore(t)) _rangUntil = t;
    _arm();
  }

  // The day's summary, and moving what was left undone.
  void _newDay() {
    _daily?.cancel();
    if (!enabled) return;
    final t = now, today = dayOf(t);
    if (doc.prefs.rollOver && _rolled != today) {
      _rolled = today;
      final late = [
        for (final i in doc.items)
          if (i.day != null && !i.repeats && !doc.readOnly(i) && isLate(i, today))
            i.id,
      ];
      if (late.isNotEmpty) {
        run({'op': 'bulk', 'ids': late, 'do': {'op': 'move', 'day': today}});
      }
    }
    var next = PlannerDoc.momentOf(today + 1, 0);
    final at = doc.prefs.dailyAt;
    if (at >= 0) {
      final ring = PlannerDoc.momentOf(today, at);
      if (ring.isAfter(t)) {
        next = ring;
      } else if (_told != today && t.difference(ring) < const Duration(minutes: 5)) {
        _told = today;
        onDaily?.call();
      }
    }
    final wait = next.difference(t) + const Duration(seconds: 1);
    _daily = Timer(
        wait > const Duration(hours: 1) ? const Duration(hours: 1) : wait,
        _newDay);
  }

  Timer? _daily;
  int _rolled = 0, _told = 0;

  /// Time for the day's summary.
  void Function()? onDaily;

  void snooze(Upcoming u, Duration d) {
    Timer(d, () {
      if (enabled && doc.byId(u.item.id) != null) onBell(u);
    });
  }

  bool run(Map<String, Object?> op) => _run(op, share: true);

  bool _run(Map<dynamic, dynamic> op, {required bool share}) {
    if (!enabled || !doc.apply(op)) return false;
    if (share && _open.contains('planner')) _post({'op': op});
    _save.touch();
    _arm();
    notifyListeners();
    return true;
  }

  PlanItem add(String text) {
    final i = parsePlan(text, now);
    run({'op': 'put', 'item': i.toJson()});
    return i;
  }

  void openWindow([String? itemId]) {
    _open.add('planner');
    _select = itemId;
    unawaited(_bridge.call<void>('openWindow',
        {'id': 'planner', 'title': 'Planner', 'w': 1180.0, 'h': 760.0, 'minW': 640.0, 'minH': 420.0}));
    if (itemId != null) _post({'select': itemId});
  }

  String? _select;

  bool get windowOpen => _open.contains('planner');
  void post(Map<String, Object?> message) => _post(message);

  void _post(Map<String, Object?> message) => _bridge.post('planner', message);

  @override
  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (!enabled) return;
    if (name == 'power') _arm(); // also sent when the PC wakes
    if (name != 'window' || data['id'] != 'planner') return;
    if (data['event'] == 'closed') {
      _open.remove('planner');
      return;
    }
    final m = Bridge.message(data);
    if (m == null) return;
    if (m['hello'] == true) {
      _open.add('planner');
      _post({
        'doc': doc.toJson(),
        'select': ?_select,
        'look': ?look?.call(),
      });
      _select = null;
    } else if (m['op'] is Map) {
      _run(m['op'] as Map, share: false);
    } else {
      onCommand?.call('planner', m);
    }
  }

  /// Sends the whole plan again, after many changes at once.
  void resend() {
    if (_open.contains('planner')) _post({'doc': doc.toJson()});
  }

  Future<void> flush() => _save.flush();

  @override
  void dispose() {
    _bell?.cancel();
    _save.cancel();
    super.dispose();
  }
}
