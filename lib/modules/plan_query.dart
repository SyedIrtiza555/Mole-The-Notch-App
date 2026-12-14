import 'dart:math';

import 'planner_doc.dart';

/// A task in a list: the showing that is due, how deep it sits under another,
/// and how many parts it has.
class Row2 {
  Row2(this.item, this.day, this.depth, {this.parts = 0, this.ticked = 0});
  final PlanItem item;
  final int? day;
  final int depth, parts, ticked;
}

class RowGroup {
  RowGroup(this.id, this.name, this.rows);
  final String id, name;
  final List<Row2> rows;
}

/// Which list of tasks is on show.
class Scope {
  const Scope(this.kind, [this.id = '']);

  /// smart, list, folder, tag or filter.
  final String kind;
  final String id;

  String get key => '$kind:$id';
  static Scope parse(Object? s) {
    if (s is! String || !s.contains(':')) return const Scope('smart', 'today');
    final i = s.indexOf(':');
    return Scope(s.substring(0, i), s.substring(i + 1));
  }

  @override
  bool operator ==(Object other) => other is Scope && other.key == key;
  @override
  int get hashCode => key.hashCode;
}

const smartNames = <String, String>{
  'today': 'Today',
  'tomorrow': 'Tomorrow',
  'week': 'Next 7 days',
  'inbox': 'Inbox',
  'all': 'All',
  'done': 'Completed',
  'wont': 'Will not do',
  'trash': 'Trash',
};

/// Kinds that are things to do; habits and countdowns have their own places.
bool isTask(PlanItem i) =>
    i.kind == PlanKind.task ||
    i.kind == PlanKind.event ||
    i.kind == PlanKind.focus ||
    i.kind == PlanKind.ooo;

/// Only tasks can be late; an event that has passed has simply passed.
bool isLate(PlanItem i, int today) {
  final d = i.due(today);
  if (d == null || i.closed || !i.live) return false;
  return i.kind == PlanKind.task && d + i.days - 1 < today;
}

extension PlanQuery on PlannerDoc {
  bool _kept(PlanItem i) {
    if (!i.live || i.cal.isNotEmpty) return false;
    final l = listById(i.list);
    return l == null || !l.archived;
  }

  bool _open(PlanItem i, int today) =>
      !i.closed && !(i.repeats && i.due(today) == null);

  /// What belongs to [s], open or not, before grouping.
  List<PlanItem> inScope(Scope s, int today) {
    switch (s.kind) {
      case 'list':
        return [
          for (final i in items)
            if (i.live &&
                i.cal.isEmpty &&
                i.list == s.id &&
                (isTask(i) || i.kind == PlanKind.note))
              i,
        ];
      case 'folder':
        final ids = {for (final l in lists) if (l.folder == s.id) l.id};
        return [
          for (final i in items)
            if (_kept(i) && ids.contains(i.list) && isTask(i)) i,
        ];
      case 'tag':
        final names = {
          s.id,
          for (final t in tags) if (t.parent == s.id) t.name,
        };
        return [
          for (final i in items)
            if (_kept(i) && i.tags.any(names.contains)) i,
        ];
      case 'filter':
        final f = filters.where((f) => f.id == s.id).firstOrNull;
        if (f == null) return const [];
        return [
          for (final i in items)
            if (_kept(i) && isTask(i) && matches(f, i, today)) i,
        ];
      default:
        return [for (final i in items) if (_smart(s.id, i, today)) i];
    }
  }

  bool _smart(String id, PlanItem i, int today) {
    if (id == 'trash') return !i.live && i.cal.isEmpty;
    if (!_kept(i)) return false;
    if (id == 'inbox') {
      return i.list.isEmpty && (isTask(i) || i.kind == PlanKind.note);
    }
    if (id == 'wont') return i.wont;
    if (id == 'done') {
      return isTask(i) && (i.doneAt != null || (i.repeats && i.done.isNotEmpty));
    }
    if (listById(i.list)?.quiet ?? false) return false;
    if (i.kind == PlanKind.countdown) {
      if (id != 'today') return false;
      final n = daysTo(i, today), show = i.count?.show ?? 0;
      return show >= 0 && n >= 0 && n <= show;
    }
    if (!isTask(i)) return false;
    final d = i.due(today);
    return switch (id) {
      'today' => d != null &&
          (d <= today && (d + i.days > today || isLate(i, today)) ||
              _finishedOn(i, today)),
      'tomorrow' => i.startsOn(today + 1) || (d != null && d <= today && d + i.days > today + 1),
      'week' => d != null && d <= today + 6 && (d + i.days > today || isLate(i, today)),
      'all' => i.kind == PlanKind.task || d == null || d + i.days > today,
      _ => false,
    };
  }

  bool _finishedOn(PlanItem i, int today) =>
      i.doneAt != null &&
      dayOf(DateTime.fromMillisecondsSinceEpoch(i.doneAt!)) == today &&
      i.day == today;

  int countOf(Scope s, int today) => [
        for (final i in inScope(s, today))
          if ((s.id == 'trash' || s.id == 'done' || s.id == 'wont') ||
              (i.kind != PlanKind.note && _open(i, today)))
            i,
      ].length;

  bool matches(PlanFilter f, PlanItem i, int today) {
    if (f.rules.isEmpty) return false;
    bool one(FilterRule r) {
      final hit = switch (r.field) {
        'list' => r.values.contains(i.list) ||
            r.values.contains('folder:${listById(i.list)?.folder ?? ''}'),
        'tag' => r.values.contains('') && i.tags.isEmpty ||
            i.tags.any((t) =>
                r.values.contains(t) ||
                r.values.contains(tagByName(t)?.parent ?? '-')),
        'priority' => r.values.contains('${i.priority}'),
        'kind' => r.values.contains(i.kind.name),
        'text' => r.values.any((v) {
            final q = v.toLowerCase();
            return q.isNotEmpty &&
                ('${i.title}\n${i.desc}'.toLowerCase().contains(q));
          }),
        'date' => r.values.any((v) => _dateHit(v, i, today)),
        _ => false,
      };
      return hit != r.not;
    }

    return f.any ? f.rules.any(one) : f.rules.every(one);
  }

  bool _dateHit(String v, PlanItem i, int today) {
    final d = i.due(today);
    return switch (v) {
      'none' => d == null,
      'overdue' => isLate(i, today),
      'today' => d == today,
      'tomorrow' => d == today + 1,
      'week' => d != null &&
          d >= today - weekdayOf(today) &&
          d < today - weekdayOf(today) + 7,
      'next7' => d != null && d >= today && d < today + 7,
      'month' => d != null && monthStart(d) == monthStart(today),
      'repeat' => i.repeats,
      _ => false,
    };
  }

  // ---------------------------------------------------------------- arranging

  int _compare(PlanItem a, PlanItem b, SortBy by, int today) {
    int date(PlanItem i) {
      final d = i.due(today);
      return d == null ? 1 << 40 : d * 1440 + (i.start ?? -1);
    }

    final c = switch (by) {
      SortBy.manual => 0,
      SortBy.date => date(a).compareTo(date(b)),
      SortBy.title => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      SortBy.priority => b.priority.compareTo(a.priority),
      SortBy.tag => (a.tags.firstOrNull ?? '￿')
          .compareTo(b.tags.firstOrNull ?? '￿'),
      SortBy.created => b.created.compareTo(a.created),
      SortBy.changed => b.changed.compareTo(a.changed),
    };
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    if (c != 0) return c;
    final o = a.order.compareTo(b.order);
    return o != 0 ? o : a.created.compareTo(b.created);
  }

  /// The groups an item could be dropped into, and the one it is in.
  String groupOf(PlanItem i, GroupBy g, int today) {
    switch (g) {
      case GroupBy.none:
        return '';
      case GroupBy.section:
        final l = listById(i.list);
        return l != null && l.sections.any((s) => s.id == i.section)
            ? i.section
            : '';
      case GroupBy.priority:
        return '${i.priority}';
      case GroupBy.list:
        return i.list;
      case GroupBy.tag:
        return i.tags.firstOrNull ?? '';
      case GroupBy.date:
        final d = i.due(today);
        if (d == null) return 'none';
        if (d + i.days - 1 < today) return 'late';
        if (d <= today) return 'today';
        if (d == today + 1) return 'tomorrow';
        return d < today + 7 ? 'week' : 'later';
    }
  }

  List<(String, String)> _groupNames(Scope s, GroupBy g) => switch (g) {
        GroupBy.none => const [('', '')],
        GroupBy.section => [
            ('', ''),
            if (s.kind == 'list')
              for (final x in listById(s.id)?.sections ?? const <PlanSection>[])
                (x.id, x.name),
          ],
        GroupBy.priority => [
            for (var p = 3; p >= 0; p--) ('$p', priorityNames[p]),
          ],
        GroupBy.list => [
            ('', 'Inbox'),
            for (final l in lists) (l.id, l.name),
          ],
        GroupBy.tag => [
            for (final t in tags) (t.name, '#${t.name}'),
            ('', 'No tag'),
          ],
        GroupBy.date => const [
            ('late', 'Overdue'),
            ('today', 'Today'),
            ('tomorrow', 'Tomorrow'),
            ('week', 'Next 7 days'),
            ('later', 'Later'),
            ('none', 'No date'),
          ],
      };

  List<RowGroup> rowsOf(
    Scope s,
    int today, {
    GroupBy group = GroupBy.none,
    SortBy sort = SortBy.manual,
    bool showDone = false,
    bool nest = true,
    bool empty = false,
    Set<String> folded = const {},
  }) {
    final bin = s.kind == 'smart' && s.id == 'trash';
    final log = s.kind == 'smart' && (s.id == 'done' || s.id == 'wont');
    if (log) return _log(s, today);
    final all = inScope(s, today);
    final open = [
      for (final i in all) if (bin || _open(i, today)) i,
    ]..sort((a, b) => _compare(a, b, sort, today));
    final ids = {for (final i in open) i.id};
    final kids = <String, List<PlanItem>>{};
    if (nest && !bin) {
      for (final i in open) {
        if (ids.contains(i.parent)) (kids[i.parent] ??= []).add(i);
      }
    }
    final parts = <String, (int, int)>{};
    for (final i in items) {
      if (i.parent.isEmpty || !i.live) continue;
      final (n, k) = parts[i.parent] ?? (0, 0);
      parts[i.parent] = (n + 1, k + (i.closed ? 1 : 0));
    }
    Row2 row(PlanItem i, int depth) => Row2(i, i.due(today), depth,
        parts: parts[i.id]?.$1 ?? 0, ticked: parts[i.id]?.$2 ?? 0);
    final by = <String, List<Row2>>{};
    void put(List<Row2> to, PlanItem i, int depth, Set<String> seen) {
      if (!seen.add(i.id)) return;
      to.add(row(i, depth));
      if (folded.contains(i.id) || depth >= PlanItem.maxDepth) return;
      for (final k in kids[i.id] ?? const <PlanItem>[]) {
        put(to, k, depth + 1, seen);
      }
    }

    final seen = <String>{};
    for (final i in open) {
      if (nest && !bin && ids.contains(i.parent)) continue;
      put(by[bin ? '' : groupOf(i, group, today)] ??= [], i, 0, seen);
    }
    final out = <RowGroup>[];
    final names = bin ? const [('', '')] : _groupNames(s, group);
    for (final (id, name) in names) {
      final rows = by.remove(id);
      if (rows != null || (empty && (id.isNotEmpty || group != GroupBy.section))) {
        out.add(RowGroup(id, name, rows ?? []));
      }
    }
    for (final e in by.entries) {
      out.add(RowGroup(e.key, '', e.value));
    }
    if (showDone && !bin) {
      final shut = [for (final i in all) if (i.closed) i]
        ..sort((a, b) => (b.doneAt ?? 0).compareTo(a.doneAt ?? 0));
      if (shut.isNotEmpty) {
        out.add(RowGroup(
            'done', 'Completed', [for (final i in shut) row(i, 0)]));
      }
    }
    return out;
  }

  /// What was finished, newest day first.
  List<RowGroup> _log(Scope s, int today) {
    final by = <int, List<(int, Row2)>>{};
    for (final i in inScope(s, today)) {
      if (i.repeats && s.id == 'done') {
        for (final d in i.done) {
          (by[d] ??= []).add((d * 86400000, Row2(i, d, 0)));
        }
      } else {
        final at = i.doneAt ?? i.changed;
        (by[dayOf(DateTime.fromMillisecondsSinceEpoch(at))] ??= [])
            .add((at, Row2(i, i.day, 0)));
      }
    }
    final days = by.keys.toList()..sort((a, b) => b - a);
    return [
      for (final d in days.take(120))
        RowGroup('$d', relDay(d, today), [
          for (final (_, r) in by[d]!..sort((a, b) => b.$1.compareTo(a.$1))) r,
        ]),
    ];
  }

  /// Four boxes: urgent and important, important, urgent, neither.
  int quadrant(PlanItem i, int today) {
    if (prefs.matrix == 'priority') return 3 - i.priority;
    final d = i.due(today);
    final urgent = d != null && d <= today + 1;
    final important = i.priority >= 2;
    return important ? (urgent ? 0 : 1) : (urgent ? 2 : 3);
  }

  List<List<Row2>> matrix(int today) {
    final out = [<Row2>[], <Row2>[], <Row2>[], <Row2>[]];
    final list = [
      for (final i in inScope(const Scope('smart', 'all'), today))
        if (_open(i, today) && i.kind != PlanKind.ooo) i,
    ]..sort((a, b) => _compare(a, b, SortBy.date, today));
    for (final i in list) {
      out[quadrant(i, today)].add(Row2(i, i.due(today), 0));
    }
    return out;
  }

  /// Open tasks with no date, to arrange on the calendar.
  List<PlanItem> get unplanned => [
        for (final i in items)
          if (i.day == null && !i.closed && _kept(i) && isTask(i)) i,
      ]..sort((a, b) => _compare(a, b, SortBy.priority, 0));

  // --------------------------------------------------------------- searching

  List<PlanItem> find(String query, int today, {int limit = 60}) {
    var q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    var done = false;
    final tagsWanted = <String>{};
    q = q.replaceAllMapped(RegExp(r'#(\S+)'), (m) {
      tagsWanted.add(m[1]!);
      return '';
    }).replaceAllMapped(RegExp(r'\bis:(done|open)\b'), (m) {
      done = m[1] == 'done';
      return '';
    }).trim();
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final scored = <(int, PlanItem)>[];
    for (final i in items) {
      if (!i.live || (done && !i.closed)) continue;
      if (tagsWanted.any((t) => !i.tags.any((x) => x.toLowerCase().startsWith(t)))) {
        continue;
      }
      final t = i.title.toLowerCase();
      final more =
          '${i.desc}\n${i.checks.map((c) => c.title).join('\n')}\n${i.place}'
              .toLowerCase();
      if (!words.every((w) => t.contains(w) || more.contains(w))) continue;
      var score = i.closed ? 0 : 4;
      if (words.isNotEmpty && t.startsWith(words.first)) score += 3;
      if (words.every(t.contains)) score += 2;
      scored.add((score, i));
    }
    scored.sort((a, b) => b.$1 - a.$1);
    return [for (final (_, i) in scored.take(limit)) i];
  }

  // --------------------------------------------------------------- countdowns

  /// Days from [today] to the next time it comes round (or since, when it does
  /// not come again).
  int daysTo(PlanItem i, int today) {
    final from = i.day;
    if (from == null) return 0;
    if (!i.repeats || from >= today) return from - today;
    final n = i.rule.next(from, today);
    return n == null ? from - today : n - today;
  }

  List<PlanItem> countdowns(int today) => [
        for (final i in items)
          if (i.kind == PlanKind.countdown && i.live) i,
      ]..sort((a, b) {
          if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
          int k(PlanItem i) {
            final d = daysTo(i, today);
            return d < 0 ? 100000 - d : d;
          }

          return k(a).compareTo(k(b));
        });

  // ------------------------------------------------------------------- habits

  List<PlanItem> habitList({bool archived = false}) => [
        for (final i in items)
          if (i.kind == PlanKind.habit &&
              i.live &&
              i.day != null &&
              (i.habit?.archived ?? false) == archived)
            i,
      ]..sort((a, b) => a.order.compareTo(b.order));

  /// Days it was expected and done in a month, up to [today].
  (int done, int wanted) habitMonth(PlanItem i, int month, int today) {
    final m = dateOf(month);
    final n = daysInMonth(m.year, m.month);
    var done = 0, wanted = 0;
    for (var d = month; d < month + n; d++) {
      if (i.done.contains(d)) done++;
      if (d > today || d < (i.day ?? 0)) continue;
      if (i.habit?.log[d]?.state == CheckIn.skip) continue;
      if (i.startsOn(d)) wanted++;
    }
    final pw = i.habit?.perWeek ?? 0;
    if (pw > 0) wanted = (wanted * pw / 7).ceil();
    return (done, max(wanted, done));
  }

  // --------------------------------------------------------------- statistics

  /// Tasks finished on each day from [from] to [to].
  List<int> finished(int from, int to) {
    final out = List.filled(to - from + 1, 0);
    for (final i in items) {
      if (!isTask(i) || i.cal.isNotEmpty) continue;
      if (i.repeats) {
        for (final d in i.done) {
          if (d >= from && d <= to) out[d - from]++;
        }
      } else if (i.doneAt != null) {
        final d = dayOf(DateTime.fromMillisecondsSinceEpoch(i.doneAt!));
        if (d >= from && d <= to) out[d - from]++;
      }
    }
    return out;
  }

  List<int> focused(int from, int to) {
    final out = List.filled(to - from + 1, 0);
    for (final r in focus) {
      if (r.day >= from && r.day <= to) out[r.day - from] += r.minutes;
    }
    return out;
  }

  /// Minutes of focus shared out by list, tag or task name.
  List<(String, int)> focusBy(String what, int from, int to) {
    final m = <String, int>{};
    for (final r in focus) {
      if (r.day < from || r.day > to) continue;
      final i = byId(r.item);
      final names = switch (what) {
        'tag' => i == null || i.tags.isEmpty
            ? const ['No tag']
            : [for (final t in i.tags) '#$t'],
        'task' => [r.title.isEmpty ? 'No task' : r.title],
        _ => [
            i == null || i.list.isEmpty
                ? 'Inbox'
                : listById(i.list)?.name ?? 'Inbox'
          ],
      };
      for (final n in names) {
        m[n] = (m[n] ?? 0) + r.minutes;
      }
    }
    final out = [for (final e in m.entries) (e.key, e.value)];
    out.sort((a, b) => b.$2 - a.$2);
    return out;
  }

  /// Minutes of focus in each hour of the day.
  List<int> focusHours(int from, int to) {
    final out = List.filled(24, 0);
    for (final r in focus) {
      if (r.day < from || r.day > to) continue;
      out[DateTime.fromMillisecondsSinceEpoch(r.start).hour] += r.minutes;
    }
    return out;
  }

  /// Of the tasks that fell due in a span, how many were finished.
  (int done, int due) rate(int from, int to) {
    var done = 0, due = 0;
    for (final i in items) {
      if (i.kind != PlanKind.task || !i.live || i.day == null) continue;
      if (i.cal.isNotEmpty || i.wont) continue;
      if (i.repeats) {
        for (var d = max(from, i.day!); d <= to; d++) {
          if (!i.startsOn(d)) continue;
          due++;
          if (i.done.contains(d)) done++;
        }
      } else if (i.day! >= from && i.day! <= to) {
        due++;
        if (i.doneAt != null) done++;
      }
    }
    return (done, due);
  }

  /// A plain report of a span, ready to paste or keep as a note.
  String summary(int from, int to, int today,
      {bool done = true,
      bool open = true,
      bool withList = true,
      bool withNotes = false,
      bool withFocus = true,
      String list = '*'}) {
    final b = StringBuffer('# ${shortDay(from)} to ${shortDay(to)}\n');
    bool here(PlanItem i) => list == '*' || i.list == list;
    void line(PlanItem i, int? d, bool tick) {
      b.write('- [${tick ? 'x' : ' '}] ${'${i.emoji} ${i.title}'.trim()}');
      if (d != null) b.write(', ${shortDay(d)}');
      if (withList && i.list.isNotEmpty) {
        b.write(' (${listById(i.list)?.name ?? ''})');
      }
      b.writeln();
      if (withNotes && i.desc.trim().isNotEmpty) {
        for (final l in i.desc.trim().split('\n')) {
          b.writeln('    $l');
        }
      }
    }

    if (done) {
      b.writeln('\n## Done');
      for (final i in items) {
        if (!isTask(i) || i.cal.isNotEmpty || !here(i)) continue;
        if (i.repeats) {
          for (final d in i.done.toList()..sort()) {
            if (d >= from && d <= to) line(i, d, true);
          }
        } else if (i.doneAt != null) {
          final d = dayOf(DateTime.fromMillisecondsSinceEpoch(i.doneAt!));
          if (d >= from && d <= to) line(i, d, true);
        }
      }
    }
    if (open) {
      b.writeln('\n## Still open');
      for (final i in items) {
        if (i.kind != PlanKind.task || !i.live || i.closed || !here(i)) continue;
        final d = i.due(today);
        if (d != null && d <= to) line(i, d, false);
      }
    }
    if (withFocus) {
      final n = focused(from, to).fold(0, (a, c) => a + c);
      b.writeln('\n## Focus\n${minutesText(n)}');
      for (final (name, m) in focusBy('task', from, to).take(8)) {
        b.writeln('- $name, ${minutesText(m)}');
      }
    }
    return b.toString().trimRight();
  }
}

String minutesText(int m) => m < 60
    ? '$m min'
    : m % 60 == 0
        ? '${m ~/ 60} h'
        : '${m ~/ 60} h ${m % 60} min';
