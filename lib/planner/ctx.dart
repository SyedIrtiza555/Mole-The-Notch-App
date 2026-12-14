import 'dart:async';

import 'package:flutter/material.dart';

import '../core/sys.dart';
import '../core/ui.dart';
import '../core/window_link.dart';
import '../modules/planner_doc.dart';

enum PlanTab { tasks, calendar, matrix, habits, focus, counts, stats }

const tabLook = <PlanTab, (IcData, String)>{
  PlanTab.tasks: (I.list, 'Tasks'),
  PlanTab.calendar: (I.calendar, 'Calendar'),
  PlanTab.matrix: (I.grid, 'Matrix'),
  PlanTab.habits: (I.loop, 'Habits'),
  PlanTab.focus: (I.timer, 'Focus'),
  PlanTab.counts: (I.flag, 'Countdowns'),
  PlanTab.stats: (I.chart, 'Statistics'),
};

/// Colour, text colour and icon of each kind.
final planLook = <PlanKind, (Color, Color, IcData)>{
  PlanKind.task: (const Color(0xFFFF9F45), const Color(0xFF1C0F02), I.list),
  PlanKind.habit: (const Color(0xFF1F6B5E), Colors.white, I.loop),
  PlanKind.event: (const Color(0xFF2F6A94), Colors.white, I.calendar),
  PlanKind.ooo: (const Color(0xFF463B5E), Colors.white, I.palm),
  PlanKind.focus: (const Color(0xFF8C2F45), Colors.white, I.target),
  PlanKind.note: (
    const Color(0xFFF1EEE8),
    const Color(0xFF17181B),
    I.note
  ),
  PlanKind.countdown: (const Color(0xFF6B3A12), Colors.white, I.flag),
};

const _flags = [0xFF8A8E98, 0xFF6DB8FF, 0xFFFFC24B, 0xFFFF7468];
Color priorityColor(int p) => p == 0
    ? T.faint
    : readable(Color(_flags[p.clamp(0, 3)]), T.skin);
Color hueColor(int h) => Color(planHues[h.clamp(0, planHues.length - 1)]);
Color hueText(int h) => readable(hueColor(h), T.skin);

/// Everything the planner's screens share.
class PlanCtx extends ChangeNotifier {
  PlanCtx(this.link, this._now);

  final WindowLink link;
  final DateTime Function() _now;
  final messenger = GlobalKey<ScaffoldMessengerState>();
  late final Sys sys = Sys(link.call);

  PlannerDoc doc = PlannerDoc();
  bool ready = false;
  PlanTab tab = PlanTab.calendar;
  Scope scope = const Scope('smart', 'today');

  /// What is open in the editor, and the day it was opened from.
  String? sel;
  int? selDay;

  /// Several at once.
  final picked = <String>{};
  final folded = <String>{};

  /// What the island's timer is doing. It changes every second, so it has
  /// its own notifier: only views that show it rebuild, not the whole window.
  final clock = ValueNotifier<Map<dynamic, dynamic>>(const {});
  Map<dynamic, dynamic> get timer => clock.value;
  final _undo = <Map<String, Object?>>[];

  DateTime get now => _now();
  int get today => dayOf(now);
  PlanItem? get item => doc.byId(sel);
  bool get canUndo => _undo.isNotEmpty;

  void onMessage(Map<dynamic, dynamic> m) {
    if (m['timer'] is Map) clock.value = m['timer'] as Map;
    if (m.length == 1 && m.containsKey('timer')) return;
    if (m['doc'] != null) {
      doc = PlannerDoc.fromJson(m['doc']);
      ready = true;
    }
    if (m['op'] is Map) doc.apply(m['op'] as Map);
    if (m['tab'] is String) {
      tab = PlanTab.values
          .firstWhere((t) => t.name == m['tab'], orElse: () => tab);
    }
    if (m['select'] is String) sel = m['select'] as String;
    if (item == null) sel = null;
    notifyListeners();
  }

  bool run(Map<String, Object?> op, {String? say}) {
    final back = doc.undoFor(op);
    if (!doc.apply(op)) return false;
    link.send({'op': op});
    if (back != null) {
      _undo.add(back);
      if (_undo.length > 60) _undo.removeAt(0);
    }
    if (item == null || !item!.live) sel = null;
    picked.removeWhere((id) => !(doc.byId(id)?.live ?? false));
    notifyListeners();
    if (say != null && messenger.currentState != null) {
      showUndo(messenger.currentContext!, say, undo,
          messenger: messenger.currentState);
    }
    return true;
  }

  void undo() {
    if (_undo.isEmpty) return;
    final op = _undo.removeLast();
    if (doc.apply(op)) link.send({'op': op});
    notifyListeners();
  }

  void command(String cmd, [Map<String, Object?> more = const {}]) =>
      link.send({'cmd': cmd, ...more});

  void select(PlanItem? i, [int? day]) {
    sel = i?.id;
    selDay = day ?? i?.due(today);
    notifyListeners();
  }

  void go(PlanTab t) {
    tab = t;
    sel = null;
    picked.clear();
    notifyListeners();
  }

  void show(Scope s) {
    scope = s;
    tab = PlanTab.tasks;
    sel = null;
    picked.clear();
    notifyListeners();
  }

  void pick(String id, {bool range = false, List<String> order = const []}) {
    if (range && picked.isNotEmpty) {
      final a = order.indexOf(picked.last), b = order.indexOf(id);
      if (a >= 0 && b >= 0) {
        picked.addAll(order.sublist(a < b ? a : b, (a < b ? b : a) + 1));
      }
    } else if (!picked.remove(id)) {
      picked.add(id);
    }
    notifyListeners();
  }

  void refresh() => notifyListeners();

  // ------------------------------------------------------------------ actions

  void tick(PlanItem i, [int? day]) {
    if (i.repeats || i.kind == PlanKind.habit) {
      run({'op': 'tick', 'id': i.id, 'day': day ?? i.due(today) ?? today});
    } else {
      final shut = i.doneAt == null;
      run({'op': 'tick', 'id': i.id},
          say: shut ? 'Completed ${i.title}' : null);
    }
  }

  void trash(PlanItem i) =>
      run({'op': 'trash', 'id': i.id}, say: 'Deleted ${i.title}');

  void setOn(PlanItem i, Map<String, Object?> f) =>
      run({'op': 'set', 'id': i.id, ...f});

  void setDay(PlanItem i, int? day) =>
      run({'op': 'move', 'id': i.id, 'day': day, 'all': true});

  PlanItem duplicate(PlanItem i) {
    final ids = <String, String>{};
    final all = doc.family(i).where((o) => o.live).toList();
    for (final o in all) {
      ids[o.id] = newPlanId() + ids.length.toRadixString(36);
    }
    run({
      'op': 'many',
      'ops': [
        for (final o in all)
          {
            'op': 'put',
            'item': {
              ...o.toJson(),
              'id': ids[o.id],
              'parent': ids[o.parent] ?? o.parent,
              'doneAt': null,
              'wont': null,
              'made': now.millisecondsSinceEpoch,
              if (o == i) 'title': '${o.title} (copy)',
            },
          },
      ],
    });
    return doc.byId(ids[i.id])!;
  }

  /// Reads a line and adds it where [into] points. Makes a list that is named
  /// but not there yet.
  PlanItem? quickAdd(String text,
      {Scope? into, int? day, String section = '', String parent = ''}) {
    if (text.trim().isEmpty) return null;
    final p = parseQuick(text, now, plain: true, lists: doc.lists, onDay: day);
    final i = p.item;
    final ops = <Map<String, Object?>>[];
    final s = into ?? scope;
    if (p.listName.isNotEmpty) {
      final l = PlanList(id: 'l${newPlanId()}', name: p.listName);
      ops.add({'op': 'putList', 'list': l.toJson()});
      i.list = l.id;
    }
    final named = i.list.isNotEmpty;
    switch (s.kind) {
      case 'list' when !named:
        i.list = s.id;
        if (doc.listById(s.id)?.notes ?? false) i.kind = PlanKind.note;
      case 'tag':
        i.tags.add(s.id);
      case 'folder' when !named:
        i.list = doc.lists.where((l) => l.folder == s.id).firstOrNull?.id ?? '';
      case 'smart':
        if (s.id == 'today') i.day ??= today;
        if (s.id == 'tomorrow') i.day ??= today + 1;
        if (s.id == 'week') i.day ??= today;
        if (!named) i.list = doc.listById(doc.prefs.list)?.id ?? '';
      case 'filter':
        final f = doc.filters.where((f) => f.id == s.id).firstOrNull;
        for (final r in f?.rules ?? const <FilterRule>[]) {
          if (r.not || r.values.isEmpty) continue;
          if (r.field == 'list' && !named && doc.listById(r.values.first) != null) {
            i.list = r.values.first;
          }
          if (r.field == 'tag') i.tags.add(r.values.first);
          if (r.field == 'priority' && i.priority == 0) {
            i.priority = int.tryParse(r.values.first) ?? 0;
          }
          if (r.field == 'date' && r.values.first == 'today') i.day ??= today;
        }
    }
    if (i.priority == 0) i.priority = doc.prefs.priority;
    if (i.bells.isEmpty && i.day != null) {
      i.bells = [...(i.timed ? doc.prefs.bells : doc.prefs.allDay)];
    }
    if (p.sectionName.isNotEmpty) {
      final l = doc.listById(i.list);
      final hit = l?.sections
          .where((x) => x.name.toLowerCase() == p.sectionName.toLowerCase())
          .firstOrNull;
      if (hit != null) {
        i.section = hit.id;
      } else if (l != null) {
        final x = PlanSection('s${newPlanId()}', p.sectionName);
        final copy = PlanList.fromJson(l.toJson())!..sections.add(x);
        ops.add({'op': 'putList', 'list': copy.toJson()});
        i.section = x.id;
      }
    } else if (section.isNotEmpty) {
      i.section = section;
    }
    i
      ..parent = parent
      ..order = -now.millisecondsSinceEpoch / 1000;
    ops.add({'op': 'put', 'item': i.toJson()});
    run(ops.length == 1 ? ops.single : {'op': 'many', 'ops': ops});
    return doc.byId(i.id);
  }

  /// Each line of a paste becomes a task; indented lines go under the one
  /// before.
  void addLines(String text, {Scope? into}) {
    PlanItem? last;
    for (final raw in text.split('\n')) {
      final line = raw.replaceFirst(RegExp(r'^\s*(?:[-*•]|\d+[.)]|\[[ x]?\])\s+'), '');
      if (line.trim().isEmpty) continue;
      final under = raw.startsWith(RegExp(r'\s')) && last != null;
      final i = quickAdd(line.trim(), into: into, parent: under ? last.id : '');
      if (!under) last = i;
    }
  }

  void startFocus(PlanItem i) => command('focus', {'id': i.id});

  void say(String text) {
    if (messenger.currentState == null) return;
    messenger.currentState!
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 320,
          backgroundColor: T.hover,
          content: Text(text, style: T.body)));
  }

  Future<void> copyText(String s) async {
    command('copy', {'text': s});
    say('Copied');
  }
}

/// Gives the screens their shared state.
class PlanScope extends InheritedNotifier<PlanCtx> {
  const PlanScope({super.key, required PlanCtx ctx, required super.child})
      : super(notifier: ctx);

  static PlanCtx of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<PlanScope>()!.notifier!;
}

void later(void Function() f) => scheduleMicrotask(f);
