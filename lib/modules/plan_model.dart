import 'dart:math';

import 'plan_rule.dart';

export 'plan_rule.dart';

enum PlanKind { task, habit, event, ooo, focus, note, countdown }

const planNames = {
  PlanKind.task: 'Task',
  PlanKind.habit: 'Habit',
  PlanKind.event: 'Event',
  PlanKind.ooo: 'Out of office',
  PlanKind.focus: 'Focus time',
  PlanKind.note: 'Note',
  PlanKind.countdown: 'Countdown',
};

/// Kinds a person can turn one item into another of.
const editKinds = [
  PlanKind.task, PlanKind.habit, PlanKind.event, //
  PlanKind.ooo, PlanKind.focus, PlanKind.note,
];

enum Priority { none, low, medium, high }

const priorityNames = ['No priority', 'Low', 'Medium', 'High'];

/// Minutes before the start that are offered as reminders.
const bells = [0, 5, 10, 15, 30, 60, 120, 1440];

/// For all-day items, counted from the all-day reminder time on the day.
const allDayBells = [0, 1440, 2880, 4320, 10080];

String bellText(int b, {bool allDay = false}) {
  if (allDay) {
    return switch (b) {
      0 => 'On the day',
      1440 => '1 day before',
      10080 => '1 week before',
      _ => '${b ~/ 1440} days before',
    };
  }
  return switch (b) {
    0 => 'On time',
    1440 => '1 day before',
    >= 60 when b % 60 == 0 => '${b ~/ 60} h before',
    _ => '$b min before',
  };
}

String newPlanId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '${Random().nextInt(1296).toRadixString(36).padLeft(2, '0')}';

/// A web address, or nothing. Calendars come from outside, and a file or
/// program must never be opened because one of them says so.
String webUrl(Object? v) {
  final u = v is String ? Uri.tryParse(v.trim()) : null;
  return u != null &&
          (u.scheme == 'https' || u.scheme == 'http') &&
          u.host.isNotEmpty
      ? v! as String
      : '';
}

String _s(Object? v, [String d = '']) => v is String ? v : d;
bool _b(Object? v) => v == true;
int? _n(Object? v, int lo, int hi) =>
    v is num && v.isFinite ? v.toInt().clamp(lo, hi) : null;
List<T> _l<T>(Object? v, T? Function(Object? j) f) => [
      if (v is List)
        for (final e in v) ?f(e),
    ];

class CheckItem {
  CheckItem(this.title, {this.done = false});
  String title;
  bool done;

  Map<String, Object> toJson() => {'t': title, if (done) 'd': true};
  static CheckItem? fromJson(Object? j) =>
      j is Map && j['t'] is String ? CheckItem(j['t'] as String, done: _b(j['d'])) : null;
}

enum CheckIn { done, skip, miss }

/// One day of a habit: how much, how it went, and a line about it.
class HabitLog {
  HabitLog({this.v = 0, this.state, this.note = '', this.mood = ''});
  double v;
  CheckIn? state;
  String note, mood;

  bool get empty => v == 0 && state == null && note.isEmpty && mood.isEmpty;

  Map<String, Object> toJson() => {
        if (v != 0) 'v': v,
        if (state != null) 's': state!.name,
        if (note.isNotEmpty) 'n': note,
        if (mood.isNotEmpty) 'm': mood,
      };

  static HabitLog fromJson(Object? j) {
    final m = j is Map ? j : const {};
    return HabitLog(
      v: m['v'] is num && (m['v'] as num).isFinite
          ? (m['v'] as num).toDouble()
          : 0,
      state: CheckIn.values.where((c) => c.name == m['s']).firstOrNull,
      note: _s(m['n']),
      mood: _s(m['m']),
    );
  }
}

/// What makes an item a habit.
class HabitPlan {
  HabitPlan({
    this.goal = 0,
    this.step = 1,
    this.unit = '',
    this.perWeek = 0,
    this.part = '',
    this.quote = '',
    this.goalDays = 0,
    this.archived = false,
    List<int>? times,
    Map<int, HabitLog>? log,
  })  : times = times ?? [],
        log = log ?? {};

  /// An amount to reach, or 0 to simply do it.
  double goal, step;
  String unit;

  /// Any so many days of a week, or 0 to follow the rule.
  int perWeek;

  /// morning, afternoon, evening, or empty.
  String part;
  String quote;
  int goalDays;
  bool archived;

  /// Minutes after midnight at which it reminds.
  List<int> times;
  final Map<int, HabitLog> log;

  Map<String, Object> toJson() => {
        if (goal != 0) 'goal': goal,
        if (step != 1) 'step': step,
        if (unit.isNotEmpty) 'unit': unit,
        if (perWeek != 0) 'pw': perWeek,
        if (part.isNotEmpty) 'part': part,
        if (quote.isNotEmpty) 'quote': quote,
        if (goalDays != 0) 'gd': goalDays,
        if (archived) 'arch': true,
        if (times.isNotEmpty) 'times': times,
        if (log.isNotEmpty)
          'log': {for (final e in log.entries) '${e.key}': e.value.toJson()},
      };

  static HabitPlan? fromJson(Object? j) {
    if (j is! Map) return null;
    double d(String k, double z) => j[k] is num && (j[k] as num).isFinite
        ? (j[k] as num).toDouble().clamp(0, 1e6)
        : z;
    return HabitPlan(
      goal: d('goal', 0),
      step: max(.1, d('step', 1)),
      unit: _s(j['unit']),
      perWeek: _n(j['pw'], 0, 7) ?? 0,
      part: _s(j['part']),
      quote: _s(j['quote']),
      goalDays: _n(j['gd'], 0, 10000) ?? 0,
      archived: _b(j['arch']),
      times: _l(j['times'], (e) => _n(e, 0, 1439)).take(5).toList(),
      log: {
        if (j['log'] is Map)
          for (final e in (j['log'] as Map).entries)
            ?int.tryParse('${e.key}'): HabitLog.fromJson(e.value),
      },
    );
  }
}

enum CountType { countdown, birthday, anniversary, holiday }

/// What makes an item a countdown.
class CountPlan {
  CountPlan({
    this.type = CountType.countdown,
    this.style = 0,
    this.dayOne = false,
    this.show = 0,
  });
  CountType type;
  int style;

  /// The day itself counts as day one.
  bool dayOne;

  /// Days before it that it joins Today; -1 never.
  int show;

  Map<String, Object> toJson() => {
        'type': type.name,
        if (style != 0) 'style': style,
        if (dayOne) 'one': true,
        if (show != 0) 'show': show,
      };

  static CountPlan? fromJson(Object? j) => j is Map
      ? CountPlan(
          type: CountType.values.firstWhere((t) => t.name == j['type'],
              orElse: () => CountType.countdown),
          style: _n(j['style'], 0, 5) ?? 0,
          dayOne: _b(j['one']),
          show: _n(j['show'], -1, 9999) ?? 0)
      : null;
}

class PlanItem {
  PlanItem({
    required this.id,
    this.kind = PlanKind.task,
    this.title = '',
    this.emoji = '',
    this.day,
    this.start,
    this.len = 60,
    this.days = 1,
    Repeat repeat = Repeat.none,
    Rule? rule,
    int bell = 0,
    List<int>? bells,
    this.url = '',
    this.place = '',
    this.cal = '',
    this.desc = '',
    this.list = '',
    this.section = '',
    this.parent = '',
    this.priority = 0,
    this.pinned = false,
    this.order = 0,
    this.created = 0,
    this.changed = 0,
    this.doneAt,
    this.wont = false,
    this.trashed,
    this.progress = 0,
    this.pomos = 0,
    this.estimate = 0,
    List<CheckItem>? checks,
    Set<String>? tags,
    List<String>? files,
    Set<int>? done,
    this.habit,
    this.count,
  })  : rule = rule ?? Rule.of(repeat),
        bells = bells ?? (bell > 0 ? [bell] : []),
        checks = checks ?? [],
        tags = tags ?? {},
        files = files ?? [],
        done = done ?? {} {
    // A single thing is either done or not, whichever day it is seen on.
    if (this.rule.isNone && this.done.isNotEmpty) {
      doneAt ??= this.done.first * 86400000 + 43200000;
      this.done.clear();
    }
    if (kind == PlanKind.habit) habit ??= HabitPlan();
    if (kind == PlanKind.countdown) count ??= CountPlan();
  }

  final String id;
  PlanKind kind;
  String title, emoji;

  /// Null while it has no date.
  int? day;

  /// Minutes after midnight; null means all day.
  int? start;
  int len;

  /// How many days an all-day item covers.
  int days;
  Rule rule;

  /// Minutes before the start; 0 is on time.
  List<int> bells;

  /// A meeting or page to open, and where it happens.
  String url, place;

  /// The outside calendar it belongs to; empty is our own.
  String cal;

  /// Notes about it, as light Markdown.
  String desc;

  /// Where it is kept; an empty list is the Inbox.
  String list, section;

  /// The task this is a part of.
  String parent;
  int priority;
  bool pinned;
  double order;
  int created, changed;

  /// When a single item was finished, and whether it was dropped instead.
  int? doneAt;
  bool wont;

  /// When it was thrown away.
  int? trashed;
  int progress;

  /// Planned focus, in sessions and minutes.
  int pomos, estimate;
  List<CheckItem> checks;
  Set<String> tags;
  List<String> files;

  /// The days a repeating item was ticked.
  final Set<int> done;
  HabitPlan? habit;
  CountPlan? count;

  static const maxDepth = 5;

  bool get timed => start != null;
  bool get repeats => !rule.isNone;
  Repeat get repeat => rule.preset;
  set repeat(Repeat r) => rule = Rule.of(r);
  int get bell => bells.isEmpty ? 0 : bells.first;
  set bell(int b) => bells = b > 0 ? [b] : [];
  bool get closed => doneAt != null || wont;
  bool get live => trashed == null;

  bool isDone(int d) => repeats ? done.contains(startFor(d) ?? d) : doneAt != null;

  bool startsOn(int d) {
    final from = day;
    if (from == null) return false;
    if (kind == PlanKind.habit && (habit?.perWeek ?? 0) > 0) return d >= from;
    return rule.startsOn(from, d);
  }

  /// The start of the showing that covers [d], or null.
  int? startFor(int d) {
    final from = day;
    if (from == null || d < from) return null;
    for (var k = 0; k < max(1, days); k++) {
      if (startsOn(d - k)) return d - k;
    }
    return null;
  }

  bool on(int d) => startFor(d) != null;

  /// The showing to act on: the latest one that is due, or the next to come.
  int? due(int today) {
    final from = day;
    if (from == null || !repeats) return from;
    if (from <= today) {
      final back = rule.last(from, today);
      if (back != null && !done.contains(back)) return back;
    }
    return rule.next(from, today + 1);
  }

  /// Days in a row up to [today]; an unticked today does not break it.
  int streak(int today) {
    final h = habit;
    if (h != null && h.perWeek > 0) return _weekStreak(today, h);
    var n = 0;
    var d = isDone(today) ? today : today - 1;
    while (d >= (day ?? today)) {
      if (!on(d) || h?.log[d]?.state == CheckIn.skip) {
        d--;
        continue;
      }
      if (!done.contains(d) && !isDone(d)) break;
      n++;
      d--;
    }
    return n;
  }

  int _weekStreak(int today, HabitPlan h) {
    var n = 0;
    var monday = today - weekdayOf(today);
    int hits(int m) =>
        [for (var d = m; d < m + 7; d++) if (done.contains(d)) d].length;
    if (hits(monday) >= h.perWeek) n++;
    for (monday -= 7; monday + 6 >= (day ?? today); monday -= 7) {
      if (hits(monday) < h.perWeek) break;
      n++;
    }
    return n;
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'emoji': emoji,
        'day': day,
        'start': start,
        'len': len,
        'repeat': rule.toJson(),
        'bells': bells,
        if (done.isNotEmpty) 'done': done.toList(),
        if (days != 1) 'days': days,
        if (url.isNotEmpty) 'url': url,
        if (place.isNotEmpty) 'place': place,
        if (cal.isNotEmpty) 'cal': cal,
        if (desc.isNotEmpty) 'desc': desc,
        if (list.isNotEmpty) 'list': list,
        if (section.isNotEmpty) 'sec': section,
        if (parent.isNotEmpty) 'parent': parent,
        if (priority != 0) 'pri': priority,
        if (pinned) 'pin': true,
        if (order != 0) 'ord': order,
        if (created != 0) 'made': created,
        if (changed != 0) 'mod': changed,
        if (doneAt != null) 'doneAt': doneAt,
        if (wont) 'wont': true,
        if (trashed != null) 'bin': trashed,
        if (progress != 0) 'prog': progress,
        if (pomos != 0) 'pomos': pomos,
        if (estimate != 0) 'est': estimate,
        if (checks.isNotEmpty) 'checks': [for (final c in checks) c.toJson()],
        if (tags.isNotEmpty) 'tags': tags.toList(),
        if (files.isNotEmpty) 'files': files,
        if (habit != null) 'habit': habit!.toJson(),
        if (count != null) 'count': count!.toJson(),
      };

  static PlanItem? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    const now = 4102444800000; // a time stamp can not be after 2100
    final old = _n(j['bell'], 0, 1440) ?? 0;
    return PlanItem(
      id: j['id'] as String,
      kind: PlanKind.values.firstWhere((e) => e.name == j['kind'],
          orElse: () => PlanKind.task),
      title: _s(j['title']),
      emoji: _s(j['emoji']),
      day: _n(j['day'], 0, 60000),
      start: _n(j['start'], 0, 1439),
      len: _n(j['len'], 5, 1440) ?? 60,
      days: _n(j['days'], 1, 366) ?? 1,
      rule: Rule.fromJson(j['repeat']),
      bells: j['bells'] is List
          ? _l(j['bells'], (e) => _n(e, 0, 43200)).take(5).toList()
          : (old > 0 ? [old] : []),
      url: webUrl(j['url']),
      place: _s(j['place']),
      cal: _s(j['cal']),
      desc: _s(j['desc']),
      list: _s(j['list']),
      section: _s(j['sec']),
      parent: _s(j['parent']),
      priority: _n(j['pri'], 0, 3) ?? 0,
      pinned: _b(j['pin']),
      order: j['ord'] is num && (j['ord'] as num).isFinite
          ? (j['ord'] as num).toDouble()
          : 0,
      created: _n(j['made'], 0, now) ?? 0,
      changed: _n(j['mod'], 0, now) ?? 0,
      doneAt: _n(j['doneAt'], 0, now),
      wont: _b(j['wont']),
      trashed: _n(j['bin'], 0, now),
      progress: _n(j['prog'], 0, 100) ?? 0,
      pomos: _n(j['pomos'], 0, 99) ?? 0,
      estimate: _n(j['est'], 0, 6000) ?? 0,
      checks: _l(j['checks'], CheckItem.fromJson),
      tags: {..._l(j['tags'], (e) => e is String && e.isNotEmpty ? e : null)},
      files: _l(j['files'], (e) => e is String ? e : null),
      done: {..._l(j['done'], (e) => _n(e, 0, 60000))},
      habit: HabitPlan.fromJson(j['habit']),
      count: CountPlan.fromJson(j['count']),
    );
  }

  PlanItem clone(String id) => PlanItem.fromJson({...toJson(), 'id': id})!;
}

/// One showing of an item on a day, starting at a moment.
class Upcoming {
  const Upcoming(this.item, this.day, this.at, [this.bell = 0]);
  final PlanItem item;
  final int day;
  final DateTime at; // local

  /// Minutes before the start this reminder belongs to.
  final int bell;
}

// ----------------------------------------------------------- where things live

enum CalKind { local, file, link, google, outlook }

/// An outside calendar. Its items are read only.
class PlanCal {
  PlanCal({
    required this.id,
    this.name = '',
    this.emoji = '🗓️',
    this.kind = CalKind.local,
    this.shown = true,
    this.source = '',
    this.checked = 0,
    this.error = '',
  });
  final String id;
  String name, emoji;
  CalKind kind;
  bool shown;

  /// The address or file it comes from, and when it was last read (ms).
  String source;
  int checked;
  String error;

  bool get readOnly => kind != CalKind.local;

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
        'kind': kind.name,
        'shown': shown,
        'source': source,
        'checked': checked,
        'error': error,
      };

  static PlanCal? fromJson(Object? j) =>
      j is Map && j['id'] is String && j['name'] is String
          ? PlanCal(
              id: j['id'] as String,
              name: j['name'] as String,
              emoji: _s(j['emoji'], '🗓️'),
              kind: CalKind.values.firstWhere((k) => k.name == j['kind'],
                  orElse: () => CalKind.local),
              shown: j['shown'] != false,
              source: _s(j['source']),
              checked: j['checked'] is int ? j['checked'] as int : 0,
              error: _s(j['error']))
          : null;
}

enum ListView2 { list, board, timeline }

enum SortBy { manual, date, title, priority, tag, created, changed }

enum GroupBy { none, section, date, priority, list, tag }

/// Colours for lists, tags, habits and countdowns.
const planHues = <int>[
  0xFFFF9F45, 0xFFFF7468, 0xFFFF8FB3, 0xFFC9A7FF, 0xFF8F9BFF, //
  0xFF6DB8FF, 0xFF4FC6D0, 0xFF6FD6B4, 0xFFA6D86A, 0xFFFFD166, 0xFFD9DCE3,
];

class PlanSection {
  PlanSection(this.id, this.name, {this.shut = false});
  final String id;
  String name;
  bool shut;

  Map<String, Object> toJson() =>
      {'id': id, 'name': name, if (shut) 'shut': true};
  static PlanSection? fromJson(Object? j) =>
      j is Map && j['id'] is String && j['name'] is String
          ? PlanSection(j['id'] as String, j['name'] as String,
              shut: _b(j['shut']))
          : null;
}

class PlanList {
  PlanList({
    required this.id,
    this.name = '',
    this.emoji = '',
    this.hue = 5,
    this.folder = '',
    this.notes = false,
    this.view = ListView2.list,
    this.sort = SortBy.manual,
    this.group = GroupBy.section,
    this.showDone = false,
    this.archived = false,
    this.quiet = false,
    this.shown = true,
    this.order = 0,
    List<PlanSection>? sections,
  }) : sections = sections ?? [];

  final String id;
  String name, emoji;
  int hue;
  String folder;

  /// Holds notes rather than tasks.
  bool notes;
  ListView2 view;
  SortBy sort;
  GroupBy group;
  bool showDone, archived;

  /// Kept out of Today, All and the other smart lists.
  bool quiet;

  /// Shown in the calendar.
  bool shown;
  double order;
  final List<PlanSection> sections;

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        if (emoji.isNotEmpty) 'emoji': emoji,
        'hue': hue,
        if (folder.isNotEmpty) 'folder': folder,
        if (notes) 'notes': true,
        'view': view.name,
        'sort': sort.name,
        'group': group.name,
        if (showDone) 'done': true,
        if (archived) 'arch': true,
        if (quiet) 'quiet': true,
        if (!shown) 'shown': false,
        'ord': order,
        if (sections.isNotEmpty)
          'secs': [for (final s in sections) s.toJson()],
      };

  static T _pick<T extends Enum>(List<T> all, Object? v, T d) =>
      all.firstWhere((e) => e.name == v, orElse: () => d);

  static PlanList? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    return PlanList(
      id: j['id'] as String,
      name: j['name'] as String,
      emoji: _s(j['emoji']),
      hue: _n(j['hue'], 0, planHues.length - 1) ?? 5,
      folder: _s(j['folder']),
      notes: _b(j['notes']),
      view: _pick(ListView2.values, j['view'], ListView2.list),
      sort: _pick(SortBy.values, j['sort'], SortBy.manual),
      group: _pick(GroupBy.values, j['group'], GroupBy.section),
      showDone: _b(j['done']),
      archived: _b(j['arch']),
      quiet: _b(j['quiet']),
      shown: j['shown'] != false,
      order: j['ord'] is num && (j['ord'] as num).isFinite
          ? (j['ord'] as num).toDouble()
          : 0,
      sections: _l(j['secs'], PlanSection.fromJson),
    );
  }
}

class PlanFolder {
  PlanFolder(this.id, this.name, {this.shut = false, this.order = 0});
  final String id;
  String name;
  bool shut;
  double order;

  Map<String, Object> toJson() =>
      {'id': id, 'name': name, if (shut) 'shut': true, 'ord': order};
  static PlanFolder? fromJson(Object? j) =>
      j is Map && j['id'] is String && j['name'] is String
          ? PlanFolder(j['id'] as String, j['name'] as String,
              shut: _b(j['shut']),
              order: j['ord'] is num ? (j['ord'] as num).toDouble() : 0)
          : null;
}

class PlanTag {
  PlanTag(this.name, {this.hue = 7, this.parent = ''});
  final String name;
  int hue;

  /// Tags nest one level.
  String parent;

  Map<String, Object> toJson() =>
      {'name': name, 'hue': hue, if (parent.isNotEmpty) 'in': parent};
  static PlanTag? fromJson(Object? j) =>
      j is Map && j['name'] is String && (j['name'] as String).isNotEmpty
          ? PlanTag(j['name'] as String,
              hue: _n(j['hue'], 0, planHues.length - 1) ?? 7,
              parent: _s(j['in']))
          : null;
}

/// One line of a filter: a field, the values that count, and whether to turn
/// it round.
class FilterRule {
  FilterRule(this.field, this.values, {this.not = false});

  /// list, tag, priority, date, kind or text.
  final String field;
  final List<String> values;
  final bool not;

  Map<String, Object> toJson() =>
      {'f': field, 'v': values, if (not) 'not': true};
  static FilterRule? fromJson(Object? j) => j is Map && j['f'] is String
      ? FilterRule(
          j['f'] as String, _l(j['v'], (e) => e is String ? e : null),
          not: _b(j['not']))
      : null;
}

class PlanFilter {
  PlanFilter({
    required this.id,
    this.name = '',
    this.emoji = '',
    this.any = false,
    List<FilterRule>? rules,
  }) : rules = rules ?? [];
  final String id;
  String name, emoji;

  /// Any rule is enough; otherwise all must hold.
  bool any;
  List<FilterRule> rules;

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        if (emoji.isNotEmpty) 'emoji': emoji,
        if (any) 'any': true,
        'rules': [for (final r in rules) r.toJson()],
      };
  static PlanFilter? fromJson(Object? j) =>
      j is Map && j['id'] is String && j['name'] is String
          ? PlanFilter(
              id: j['id'] as String,
              name: j['name'] as String,
              emoji: _s(j['emoji']),
              any: _b(j['any']),
              rules: _l(j['rules'], FilterRule.fromJson))
          : null;
}

class PlanTemplate {
  PlanTemplate(this.id, this.name, this.item);
  final String id, name;
  final Map<String, Object?> item;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'item': item};
  static PlanTemplate? fromJson(Object? j) =>
      j is Map && j['id'] is String && j['name'] is String && j['item'] is Map
          ? PlanTemplate(j['id'] as String, j['name'] as String,
              (j['item'] as Map).cast<String, Object?>())
          : null;
}

/// Time spent on purpose.
class FocusRecord {
  FocusRecord({
    required this.id,
    required this.start,
    required this.minutes,
    this.item = '',
    this.title = '',
    this.note = '',
    this.watch = false,
  });
  final String id;

  /// When it began (ms), and for how long.
  final int start;
  int minutes;
  String item, title, note;

  /// A stopwatch rather than a set period.
  bool watch;

  int get day => dayOf(DateTime.fromMillisecondsSinceEpoch(start));

  Map<String, Object> toJson() => {
        'id': id,
        'at': start,
        'min': minutes,
        if (item.isNotEmpty) 'item': item,
        if (title.isNotEmpty) 'title': title,
        if (note.isNotEmpty) 'note': note,
        if (watch) 'watch': true,
      };
  static FocusRecord? fromJson(Object? j) => j is Map &&
          j['id'] is String &&
          j['at'] is int &&
          _n(j['min'], 1, 1440) != null
      ? FocusRecord(
          id: j['id'] as String,
          start: j['at'] as int,
          minutes: _n(j['min'], 1, 1440)!,
          item: _s(j['item']),
          title: _s(j['title']),
          note: _s(j['note']),
          watch: _b(j['watch']))
      : null;
}

/// Choices about the planner itself.
class PlanPrefs {
  PlanPrefs();

  /// Where a quick add lands, and what it starts with.
  String list = '';
  int priority = 0;
  List<int> bells = [10];
  List<int> allDay = [];

  /// The moment all-day reminders ring, and the day's summary (-1 is off).
  int allDayAt = 540, dailyAt = -1;

  /// Monday is 0.
  int weekStart = 0;
  bool weekends = true, weekNumbers = false, showDone = true;
  bool showHabits = true, showFocus = false, showCounts = true;

  /// Hours before and after which the day folds away.
  int dayFrom = 0, dayTo = 24;

  /// kind, list, priority or tag.
  String colour = 'kind';

  /// priority, or time and priority.
  String matrix = 'priority';

  /// Smart lists: shown, hidden, or only when they hold something.
  Map<String, String> smart = {'wont': 'auto', 'trash': 'show'};

  /// Focus lengths in minutes, and how many sessions before a long break.
  int pomo = 25, rest = 5, longRest = 15, rounds = 4;
  bool autoRest = true, autoPomo = false;
  int goalMin = 120;

  /// Moves what was left undone to today.
  bool rollOver = false;

  Map<String, Object> toJson() => {
        'list': list,
        'pri': priority,
        'bells': bells,
        'allDay': allDay,
        'allDayAt': allDayAt,
        'dailyAt': dailyAt,
        'weekStart': weekStart,
        'weekends': weekends,
        'weekNumbers': weekNumbers,
        'showDone': showDone,
        'showHabits': showHabits,
        'showFocus': showFocus,
        'showCounts': showCounts,
        'dayFrom': dayFrom,
        'dayTo': dayTo,
        'colour': colour,
        'matrix': matrix,
        'smart': smart,
        'pomo': pomo,
        'rest': rest,
        'longRest': longRest,
        'rounds': rounds,
        'autoRest': autoRest,
        'autoPomo': autoPomo,
        'goalMin': goalMin,
        'rollOver': rollOver,
      };

  factory PlanPrefs.fromJson(Object? j) {
    final p = PlanPrefs();
    if (j is! Map) return p;
    bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    p
      ..list = _s(j['list'])
      ..priority = _n(j['pri'], 0, 3) ?? 0
      ..bells = j['bells'] is List
          ? _l(j['bells'], (e) => _n(e, 0, 43200)).take(5).toList()
          : p.bells
      ..allDay = _l(j['allDay'], (e) => _n(e, 0, 43200)).take(5).toList()
      ..allDayAt = _n(j['allDayAt'], 0, 1439) ?? 540
      ..dailyAt = _n(j['dailyAt'], -1, 1439) ?? -1
      ..weekStart = _n(j['weekStart'], 0, 6) ?? 0
      ..weekends = b('weekends', true)
      ..weekNumbers = b('weekNumbers', false)
      ..showDone = b('showDone', true)
      ..showHabits = b('showHabits', true)
      ..showFocus = b('showFocus', false)
      ..showCounts = b('showCounts', true)
      ..dayFrom = _n(j['dayFrom'], 0, 12) ?? 0
      ..dayTo = _n(j['dayTo'], 13, 24) ?? 24
      ..colour = const {'kind', 'list', 'priority', 'tag'}.contains(j['colour'])
          ? j['colour'] as String
          : 'kind'
      ..matrix = j['matrix'] == 'time' ? 'time' : 'priority'
      ..pomo = _n(j['pomo'], 5, 180) ?? 25
      ..rest = _n(j['rest'], 1, 60) ?? 5
      ..longRest = _n(j['longRest'], 1, 60) ?? 15
      ..rounds = _n(j['rounds'], 1, 12) ?? 4
      ..autoRest = b('autoRest', true)
      ..autoPomo = b('autoPomo', false)
      ..goalMin = _n(j['goalMin'], 0, 1440) ?? 120
      ..rollOver = b('rollOver', false);
    if (j['smart'] is Map) {
      p.smart = {
        for (final e in (j['smart'] as Map).entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
      };
    }
    return p;
  }
}
