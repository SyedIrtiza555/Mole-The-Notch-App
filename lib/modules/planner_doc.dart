import 'dart:math';

import 'plan_model.dart';

export 'plan_model.dart';
export 'plan_parse.dart';
export 'plan_query.dart';

/// Built-in calendars: plain items, and habits.
const personalCal = 'personal', habitsCal = 'habits';

class PlannerDoc {
  List<PlanItem> items = [];

  /// Outside calendars, read only.
  List<PlanCal> cals = [];
  List<PlanList> lists = [];
  List<PlanFolder> folders = [];
  List<PlanTag> tags = [];
  List<PlanFilter> filters = [];
  List<PlanTemplate> templates = [];
  List<FocusRecord> focus = [];
  PlanPrefs prefs = PlanPrefs();

  /// Built-in calendars that are switched off.
  final hiddenBuiltIns = <String>{};

  PlannerDoc();

  PlanCal? calOf(PlanItem i) => calById(i.cal);
  PlanCal? calById(String id) =>
      cals.where((c) => c.id == id).firstOrNull;
  PlanList? listById(String id) =>
      id.isEmpty ? null : lists.where((l) => l.id == id).firstOrNull;
  PlanTag? tagByName(String n) => tags.where((t) => t.name == n).firstOrNull;
  PlanFolder? folderById(String id) =>
      folders.where((f) => f.id == id).firstOrNull;

  bool readOnly(PlanItem i) => calOf(i)?.readOnly ?? false;

  /// Shown in the calendar.
  bool visible(PlanItem i) {
    if (!i.live || i.wont) return false;
    if (i.cal.isNotEmpty) return calOf(i)?.shown ?? true;
    if (i.kind == PlanKind.habit) {
      return !hiddenBuiltIns.contains(habitsCal) &&
          !(i.habit?.archived ?? false);
    }
    if (i.list.isEmpty) return !hiddenBuiltIns.contains(personalCal);
    final l = listById(i.list);
    return l == null || (l.shown && !l.archived);
  }

  Map<String, PlanItem>? _ids;
  Map<int, List<PlanItem>>? _days;
  List<PlanItem> _again = const [];
  int _size = -1;

  // Lookups are kept until something changes.
  void _index() {
    if (_ids != null && _size == items.length) return;
    _size = items.length;
    _ids = {for (final i in items) i.id: i};
    final days = <int, List<PlanItem>>{};
    final again = <PlanItem>[];
    for (final i in items) {
      final d = i.day;
      if (d == null) continue;
      if (i.repeats || i.kind == PlanKind.habit) {
        again.add(i);
        continue;
      }
      for (var k = 0; k < i.days; k++) {
        (days[d + k] ??= []).add(i);
      }
    }
    _days = days;
    _again = again;
  }

  /// Forgets lookups after items were changed from outside.
  void touch() => _ids = null;

  PlanItem? byId(Object? id) {
    _index();
    return _ids![id];
  }

  /// What waits for a date.
  List<PlanItem> get tray => [
        for (final i in items)
          if (i.day == null &&
              i.live &&
              !i.closed &&
              i.parent.isEmpty &&
              i.kind != PlanKind.habit &&
              i.kind != PlanKind.countdown &&
              !(listById(i.list)?.archived ?? false))
            i,
      ];

  List<PlanItem> get habits => [
        for (final i in items)
          if (i.kind == PlanKind.habit && i.day != null && visible(i)) i,
      ]..sort((a, b) => a.order.compareTo(b.order));

  List<PlanItem> on(int day) {
    _index();
    return [
      for (final i in _days![day] ?? const <PlanItem>[]) if (visible(i)) i,
      for (final i in _again) if (visible(i) && i.on(day)) i,
    ]..sort((a, b) {
        final c = (a.start ?? -1).compareTo(b.start ?? -1);
        return c != 0 ? c : a.title.compareTo(b.title);
      });
  }

  List<PlanItem> childrenOf(String id) => [
        for (final i in items) if (i.parent == id && i.live) i,
      ]..sort((a, b) => a.order.compareTo(b.order));

  /// An item and everything under it.
  List<PlanItem> family(PlanItem root) {
    final out = [root];
    for (var k = 0; k < out.length; k++) {
      for (final i in items) {
        if (i.parent == out[k].id && !out.contains(i)) out.add(i);
      }
    }
    return out;
  }

  int depthOf(PlanItem i) {
    var n = 0;
    for (PlanItem? p = byId(i.parent);
        p != null && n < 20;
        p = byId(p.parent)) {
      n++;
    }
    return n;
  }

  Map<String, Object> toJson() => {
        'v': 2,
        'items': [for (final i in items) i.toJson()],
        'cals': [for (final c in cals) c.toJson()],
        'hidden': hiddenBuiltIns.toList(),
        'lists': [for (final l in lists) l.toJson()],
        'folders': [for (final f in folders) f.toJson()],
        'tags': [for (final t in tags) t.toJson()],
        'filters': [for (final f in filters) f.toJson()],
        'templates': [for (final t in templates) t.toJson()],
        'focus': [for (final f in focus) f.toJson()],
        'prefs': prefs.toJson(),
      };

  factory PlannerDoc.fromJson(Object? json) {
    final d = PlannerDoc();
    if (json is! Map || json['items'] is! List) return d;
    List<T> read<T>(String k, T? Function(Object? j) f) => [
          if (json[k] is List)
            for (final e in json[k] as List) ?f(e),
        ];
    d
      ..lists = read('lists', PlanList.fromJson)
      ..folders = read('folders', PlanFolder.fromJson)
      ..tags = read('tags', PlanTag.fromJson)
      ..filters = read('filters', PlanFilter.fromJson)
      ..templates = read('templates', PlanTemplate.fromJson)
      ..focus = read('focus', FocusRecord.fromJson)
      ..prefs = PlanPrefs.fromJson(json['prefs']);
    // Local calendars became lists.
    final moved = <String>{};
    for (final c in read('cals', PlanCal.fromJson)) {
      if (c.kind != CalKind.local) {
        d.cals.add(c);
      } else if (d.listById(c.id) == null) {
        moved.add(c.id);
        d.lists.add(PlanList(
            id: c.id,
            name: c.name,
            emoji: c.emoji,
            shown: c.shown,
            order: d.lists.length.toDouble()));
      }
    }
    if (json['hidden'] is List) {
      d.hiddenBuiltIns.addAll((json['hidden'] as List).whereType<String>());
    }
    final seen = <String>{};
    for (final j in json['items'] as List) {
      final i = PlanItem.fromJson(j);
      if (i == null || !seen.add(i.id)) continue;
      if (moved.contains(i.cal)) {
        i
          ..list = i.cal
          ..cal = '';
      }
      d.items.add(i);
      for (final t in i.tags) {
        d._needTag(t);
      }
    }
    return d;
  }

  void _needTag(String name) {
    if (tagByName(name) == null) {
      tags.add(PlanTag(name, hue: tags.length * 3 % planHues.length));
    }
  }

  // --------------------------------------------------------------- operations

  static const _edits = {
    'del', 'move', 'set', 'tick', 'wont', 'trash', 'only', 'following', //
    'check',
  };

  bool apply(Map<dynamic, dynamic> op) {
    final ok = _apply(op);
    if (ok) touch();
    return ok;
  }

  bool _apply(Map<dynamic, dynamic> op) {
    final i = byId(op['id']);
    if (i != null && readOnly(i) && _edits.contains(op['op'])) return false;
    final at = op['at'] is int
        ? op['at'] as int
        : DateTime.now().millisecondsSinceEpoch;
    switch (op['op']) {
      case 'many':
        if (op['ops'] is! List) return false;
        var any = false;
        for (final o in (op['ops'] as List).whereType<Map<dynamic, dynamic>>()) {
          any = apply(o) || any;
        }
        return any;
      case 'bulk':
        if (op['ids'] is! List || op['do'] is! Map) return false;
        var any = false;
        for (final id in op['ids'] as List) {
          any = apply({...op['do'] as Map, 'id': id}) || any;
        }
        return any;
      case 'back': // undoes
        return _back(op);

      // outside calendars
      case 'putCal':
        final c = PlanCal.fromJson(op['cal']);
        if (c == null || c.id.isEmpty || c.id == habitsCal) return false;
        final k = cals.indexWhere((o) => o.id == c.id);
        k < 0 ? cals.add(c) : cals[k] = c;
      case 'delCal':
        if (!cals.any((c) => c.id == op['cal'])) return false;
        cals.removeWhere((c) => c.id == op['cal']);
        items.removeWhere((o) => o.cal == op['cal']);
      case 'showCal':
        final id = op['cal'];
        if (id is! String) return false;
        if (id == personalCal || id == habitsCal) {
          op['v'] == false ? hiddenBuiltIns.add(id) : hiddenBuiltIns.remove(id);
        } else if (listById(id) case final l?) {
          l.shown = op['v'] != false;
        } else {
          final c = calById(id);
          if (c == null) return false;
          c.shown = op['v'] != false;
        }
      case 'fillCal': // replaces everything in one calendar
        final id = op['cal'];
        if (id is! String || calById(id) == null || op['items'] is! List) {
          return false;
        }
        items.removeWhere((o) => o.cal == id);
        final ids = {for (final o in items) o.id};
        for (final j in op['items'] as List) {
          final n = PlanItem.fromJson(j);
          if (n != null && ids.add(n.id)) items.add(n..cal = id);
        }

      // items
      case 'put':
        final n = PlanItem.fromJson(op['item']);
        if (n == null) return false;
        if (n.created == 0) n.created = at;
        n.changed = at;
        items
          ..removeWhere((o) => o.id == n.id)
          ..add(n);
        n.tags.forEach(_needTag);
      case 'del':
        if (i == null) return false;
        final gone = family(i).toSet();
        items.removeWhere(gone.contains);
      case 'trash':
        if (i == null) return false;
        for (final o in family(i)) {
          o.trashed ??= at;
        }
      case 'restore':
        if (i == null || i.live) return false;
        for (final o in family(i)) {
          o.trashed = null;
          if (o.list.isNotEmpty && listById(o.list) == null) {
            o
              ..list = ''
              ..section = '';
          }
        }
        final p = byId(i.parent);
        if (i.parent.isNotEmpty && (p == null || !p.live)) i.parent = '';
      case 'emptyBin':
        items.removeWhere((o) =>
            !o.live && (op['before'] is! int || o.trashed! < (op['before'] as int)));
      case 'tick':
        if (i == null) return false;
        return _tick(i, op['day'], at);
      case 'wont':
        if (i == null || i.repeats) return false;
        i
          ..wont = op['v'] != false
          ..doneAt = null
          ..changed = at;
      case 'move':
        if (i == null) return false;
        final d = op['day'], s = op['start'], len = op['len'], n = op['days'];
        // A repeating item keeps its days; only its time moves.
        if (op.containsKey('day') && (!i.repeats || op['all'] == true)) {
          i.day = d is int ? d.clamp(0, 60000) : null;
          if (i.day == null) i.start = null;
        }
        if (op.containsKey('start')) {
          i.start = s is int ? s.clamp(0, 1439) : null;
        }
        if (len is int) i.len = len.clamp(15, 1440);
        if (n is int) i.days = n.clamp(1, 366);
        i.changed = at;
      case 'only' || 'following':
        if (i == null) return false;
        return _split(i, op, at);
      case 'check':
        if (i == null || i.kind != PlanKind.habit) return false;
        return _check(i, op);
      case 'set':
        if (i == null) return false;
        _set(i, op);
        i.changed = at;

      // where things live
      case 'putList':
        final l = PlanList.fromJson(op['list']);
        if (l == null || l.id.isEmpty || l.name.trim().isEmpty) return false;
        final k = lists.indexWhere((o) => o.id == l.id);
        if (k < 0) {
          if (l.order == 0) l.order = lists.length + 1.0;
          lists.add(l);
        } else {
          lists[k] = l;
        }
      case 'delList':
        final l = listById('${op['list']}');
        if (l == null) return false;
        lists.remove(l);
        for (final o in items) {
          if (o.list == l.id) o.trashed ??= at;
        }
      case 'putFolder':
        final f = PlanFolder.fromJson(op['folder']);
        if (f == null || f.name.trim().isEmpty) return false;
        final k = folders.indexWhere((o) => o.id == f.id);
        k < 0 ? folders.add(f) : folders[k] = f;
      case 'delFolder':
        final f = folderById('${op['folder']}');
        if (f == null) return false;
        folders.remove(f);
        for (final l in lists) {
          if (l.folder == f.id) l.folder = '';
        }
      case 'putTag':
        final t = PlanTag.fromJson(op['tag']);
        if (t == null || RegExp(r'[\s#]').hasMatch(t.name)) return false;
        if (t.parent == t.name) t.parent = '';
        final was = op['was'];
        // A new name that is taken joins the two.
        if (was is String && was != t.name) {
          tags.removeWhere((o) => o.name == was);
          for (final o in items) {
            if (o.tags.remove(was)) o.tags.add(t.name);
          }
          for (final o in tags) {
            if (o.parent == was) o.parent = t.name;
          }
        }
        final k = tags.indexWhere((o) => o.name == t.name);
        k < 0 ? tags.add(t) : tags[k] = t;
      case 'delTag':
        final n = op['tag'];
        if (n is! String || tagByName(n) == null) return false;
        tags.removeWhere((t) => t.name == n);
        for (final t in tags) {
          if (t.parent == n) t.parent = '';
        }
        for (final o in items) {
          o.tags.remove(n);
        }
      case 'putFilter':
        final f = PlanFilter.fromJson(op['filter']);
        if (f == null || f.name.trim().isEmpty) return false;
        final k = filters.indexWhere((o) => o.id == f.id);
        k < 0 ? filters.add(f) : filters[k] = f;
      case 'delFilter':
        final n = filters.length;
        filters.removeWhere((f) => f.id == op['filter']);
        return filters.length != n;
      case 'putTemplate':
        final t = PlanTemplate.fromJson(op['template']);
        if (t == null) return false;
        templates
          ..removeWhere((o) => o.id == t.id)
          ..add(t);
      case 'delTemplate':
        final n = templates.length;
        templates.removeWhere((t) => t.id == op['template']);
        return templates.length != n;
      case 'logFocus':
        final r = FocusRecord.fromJson(op['record']);
        if (r == null) return false;
        focus
          ..removeWhere((o) => o.id == r.id)
          ..add(r)
          ..sort((a, b) => a.start - b.start);
      case 'delFocus':
        final n = focus.length;
        focus.removeWhere((r) => r.id == op['record']);
        return focus.length != n;
      case 'prefs':
        if (op['v'] is! Map) return false;
        prefs = PlanPrefs.fromJson({...prefs.toJson(), ...op['v'] as Map});
      default:
        return false;
    }
    return true;
  }

  bool _tick(PlanItem i, Object? day, int at) {
    i.changed = at;
    if (i.repeats || i.kind == PlanKind.habit) {
      if (day is! int) return false;
      final d = i.startFor(day) ?? day;
      if (!i.done.remove(d)) {
        i.done.add(d);
        if (i.rule.fromDone) {
          // It comes round counted from today, not from when it was due.
          final today = dayOf(DateTime.fromMillisecondsSinceEpoch(at));
          final next = i.rule.next(today, today + 1);
          if (next != null) i.day = next;
        }
      }
      return true;
    }
    if (i.doneAt != null) {
      i.doneAt = null;
      return true;
    }
    for (final o in family(i)) {
      if (o.repeats || o.closed || !o.live) continue;
      o
        ..doneAt = at
        ..wont = false
        ..changed = at;
    }
    i
      ..doneAt = at
      ..wont = false;
    return true;
  }

  bool _check(PlanItem i, Map<dynamic, dynamic> op) {
    final d = op['day'], h = i.habit;
    if (d is! int || h == null) return false;
    final log = h.log[d] ??= HabitLog();
    if (op['note'] is String) log.note = op['note'] as String;
    if (op['mood'] is String) log.mood = op['mood'] as String;
    if (op.containsKey('state')) {
      log.state =
          CheckIn.values.where((c) => c.name == op['state']).firstOrNull;
      if (log.state == CheckIn.done) {
        i.done.add(d);
        if (h.goal > 0 && log.v < h.goal) log.v = h.goal;
      } else {
        i.done.remove(d);
        if (log.state == null) log.v = 0;
      }
    }
    if (op['v'] is num) {
      log.v = (op['v'] as num).toDouble().clamp(0, 1e6);
      log.state = null;
      if (h.goal > 0 ? log.v >= h.goal : log.v > 0) {
        i.done.add(d);
      } else {
        i.done.remove(d);
      }
    }
    if (log.empty) h.log.remove(d);
    return true;
  }

  /// Changes one showing of a repeating item, or that one and those after it.
  bool _split(PlanItem i, Map<dynamic, dynamic> op, int at) {
    final d = op['day'], id = op['new'];
    if (!i.repeats || d is! int || !i.startsOn(d)) return false;
    final only = op['op'] == 'only';
    final n = id is String && byId(id) == null ? i.clone(id) : null;
    if (n != null) {
      n
        ..day = op['to'] is int ? op['to'] as int : d
        ..created = at
        ..changed = at;
      if (op.containsKey('start')) {
        n.start = op['start'] is int ? op['start'] as int : null;
      }
      if (op['len'] is int) n.len = (op['len'] as int).clamp(15, 1440);
      n.done.clear();
      if (only) n.rule = const Rule();
    }
    if (only) {
      i.rule = i.rule.copy(skip: {...i.rule.skip, d});
    } else {
      if (i.day == d) {
        if (n == null) {
          items.remove(i);
          return true;
        }
        items.remove(i);
      } else {
        i.rule = i.rule.copy(until: (d - 1,), count: (null,));
      }
    }
    if (n != null) items.add(n);
    i.changed = at;
    return true;
  }

  void _set(PlanItem i, Map<dynamic, dynamic> op) {
    String? s(String k) => op[k] is String ? op[k] as String : null;
    int? n(String k, int lo, int hi) =>
        op[k] is int ? (op[k] as int).clamp(lo, hi) : null;
    i
      ..title = s('title') ?? i.title
      ..emoji = s('emoji') ?? i.emoji
      ..desc = s('desc') ?? i.desc
      ..place = s('place') ?? i.place
      ..priority = n('priority', 0, 3) ?? i.priority
      ..progress = n('progress', 0, 100) ?? i.progress
      ..pomos = n('pomos', 0, 99) ?? i.pomos
      ..estimate = n('estimate', 0, 6000) ?? i.estimate
      ..days = n('days', 1, 366) ?? i.days;
    if (op['pinned'] is bool) i.pinned = op['pinned'] as bool;
    if (op['order'] is num) i.order = (op['order'] as num).toDouble();
    if (s('url') case final u?) i.url = webUrl(u);
    final b = op['bell'];
    if (b is int && bells.contains(b)) i.bell = b;
    if (op['bells'] is List) {
      i.bells = {
        for (final v in (op['bells'] as List).whereType<int>())
          v.clamp(0, 43200),
      }.take(5).toList();
    }
    final list = s('list');
    if (list != null && (list.isEmpty || listById(list) != null)) {
      for (final o in family(i)) {
        o
          ..list = list
          ..section = '';
      }
    }
    if (s('section') case final x?) i.section = x;
    if (s('parent') case final p?) {
      final to = byId(p);
      if (p.isEmpty) {
        i.parent = '';
      } else if (to != null && !family(i).contains(to)) {
        final under = family(i).map(depthOf).reduce(max) - depthOf(i);
        if (depthOf(to) + 1 + under <= PlanItem.maxDepth) {
          i
            ..parent = p
            ..list = to.list
            ..section = to.section;
        }
      }
    }
    for (final k in PlanKind.values) {
      if (k.name == op['kind']) {
        i.kind = k;
        if (k == PlanKind.habit) {
          i.habit ??= HabitPlan();
          if (i.rule.isNone) i.rule = Rule.of(Repeat.daily);
          i.day ??= dayOf(DateTime.now());
        }
        if (k == PlanKind.countdown) i.count ??= CountPlan();
      }
    }
    if (op.containsKey('repeat')) {
      final r = Rule.fromJson(op['repeat']);
      if (!r.isNone) i.doneAt = null;
      i.rule = r;
    }
    if (op['tags'] is List) {
      i.tags = {...(op['tags'] as List).whereType<String>()};
      i.tags.forEach(_needTag);
    }
    if (op['files'] is List) {
      i.files = [...(op['files'] as List).whereType<String>().take(20)];
    }
    if (op['checks'] is List) {
      i.checks = [
        for (final c in op['checks'] as List) ?CheckItem.fromJson(c),
      ];
    }
    if (op['habit'] is Map) {
      i.habit = HabitPlan.fromJson(
          {...?i.habit?.toJson(), ...op['habit'] as Map});
    }
    if (op['count'] is Map) {
      i.count =
          CountPlan.fromJson({...?i.count?.toJson(), ...op['count'] as Map});
    }
  }

  // --------------------------------------------------------------------- undo

  /// The operation that takes [op] back. Ask before applying it.
  Map<String, Object?>? undoFor(Map<dynamic, dynamic> op) {
    final ids = <String>{};
    var meta = false, all = false;
    void look(Map<dynamic, dynamic> o) {
      switch (o['op']) {
        case 'many':
          for (final x in (o['ops'] as List).whereType<Map<dynamic, dynamic>>()) {
            look(x);
          }
        case 'bulk':
          for (final id in o['ids'] as List) {
            look({...o['do'] as Map, 'id': id});
          }
        case 'put':
          if (o['item'] is Map) ids.add('${(o['item'] as Map)['id']}');
        case 'delList' || 'delTag' || 'putTag' || 'emptyBin':
          meta = all = true;
        case 'putList' || 'putFolder' || 'delFolder' || 'putFilter' ||
              'delFilter' || 'putTemplate' || 'delTemplate' || 'logFocus' ||
              'delFocus':
          meta = true;
        default:
          if (byId(o['id']) case final i?) {
            ids.addAll([for (final f in family(i)) f.id]);
          }
          if (o['new'] is String) ids.add(o['new'] as String);
      }
    }

    look(op);
    if (all) {
      for (final i in items) {
        if (i.cal.isEmpty) ids.add(i.id);
      }
    }
    if (ids.isEmpty && !meta) return null;
    final j = meta ? toJson() : null;
    return {
      'op': 'back',
      'ids': ids.toList(),
      'items': [
        for (final id in ids) ?byId(id)?.toJson(),
      ],
      if (j != null)
        for (final k in ['lists', 'folders', 'tags', 'filters', 'templates', 'focus'])
          k: j[k],
    };
  }

  bool _back(Map<dynamic, dynamic> op) {
    if (op['ids'] is! List || op['items'] is! List) return false;
    final ids = {...(op['ids'] as List).whereType<String>()};
    items.removeWhere((i) => ids.contains(i.id) && i.cal.isEmpty);
    for (final j in op['items'] as List) {
      final i = PlanItem.fromJson(j);
      if (i != null) items.add(i);
    }
    if (op['lists'] is List) {
      final d = PlannerDoc.fromJson({...op, 'items': const <Object>[]});
      lists = d.lists;
      folders = d.folders;
      tags = d.tags;
      filters = d.filters;
      templates = d.templates;
      focus = d.focus;
    }
    return true;
  }

  // ------------------------------------------------------------ what is coming

  /// The next timed things that are not done, soonest first.
  List<Upcoming> next(DateTime now, {int count = 3, int days = 7}) {
    final out = <Upcoming>[];
    final today = dayOf(now);
    for (var d = today; d < today + days && out.length < count; d++) {
      for (final i in on(d)) {
        if (!i.timed || i.isDone(d) || !i.startsOn(d)) continue;
        final at = momentOf(d, i.start!);
        if (at.add(Duration(minutes: i.len)).isAfter(now)) {
          out.add(Upcoming(i, d, at));
        }
      }
    }
    return out.take(count).toList();
  }

  Iterable<Upcoming> _bells(PlanItem i, int from, int to) sync* {
    if (i.day == null || i.closed || !visible(i)) return;
    final h = i.habit;
    if (i.kind == PlanKind.habit && h != null && h.times.isNotEmpty) {
      for (var d = max(from, i.day!); d <= to; d++) {
        if (!i.startsOn(d) || i.done.contains(d)) continue;
        for (final t in h.times) {
          yield Upcoming(i, d, momentOf(d, t));
        }
      }
    }
    if (i.bells.isEmpty) return;
    final reach = i.bells.reduce(max) ~/ 1440 + 1;
    for (var d = max(from, i.day!); d <= to + reach; d++) {
      if (!i.repeats && d > i.day!) return;
      if (!i.startsOn(d) || i.isDone(d)) continue;
      final at = momentOf(d, i.start ?? prefs.allDayAt);
      for (final b in i.bells) {
        yield Upcoming(i, d, at.subtract(Duration(minutes: b)), b);
      }
    }
  }

  /// Reminders after [after], up to and including [until], in order.
  List<Upcoming> bellsIn(DateTime after, DateTime until) => [
        for (final i in items)
          for (final u in _bells(i, dayOf(after) - 1, dayOf(until)))
            if (u.at.isAfter(after) && !u.at.isAfter(until)) u,
      ]..sort((a, b) => a.at.compareTo(b.at));

  /// The first reminder strictly after [after].
  Upcoming? nextBell(DateTime after) {
    Upcoming? best;
    final today = dayOf(after);
    for (final i in items) {
      for (final u in _bells(i, today - 1, today + 8)) {
        if (u.at.isAfter(after) && (best == null || u.at.isBefore(best.at))) {
          best = u;
        }
      }
    }
    return best;
  }

  // Built from parts so a clock change cannot shift it.
  static DateTime momentOf(int day, int minutes) {
    final d = dateOf(day);
    return DateTime(d.year, d.month, d.day, minutes ~/ 60, minutes % 60);
  }
}

/// Places overlapping items side by side: item to (lane, lanes).
Map<PlanItem, (int, int)> lanes(List<PlanItem> timed) {
  final list = [...timed]..sort((a, b) => a.start!.compareTo(b.start!));
  final out = <PlanItem, (int, int)>{};
  var group = <PlanItem>[];
  var ends = <int>[];
  var groupEnd = -1;
  final lane = <PlanItem, int>{};
  void close() {
    for (final i in group) {
      out[i] = (lane[i]!, ends.length);
    }
    group = [];
    ends = [];
    groupEnd = -1;
  }

  for (final i in list) {
    // Short items still take half an hour of room.
    final int end = i.start! + max<int>(i.len, 30);
    if (i.start! >= groupEnd) close();
    var l = ends.indexWhere((e) => e <= i.start!);
    if (l < 0) {
      l = ends.length;
      ends.add(end);
    } else {
      ends[l] = end;
    }
    lane[i] = l;
    group.add(i);
    groupEnd = max<int>(groupEnd, end);
  }
  close();
  return out;
}
