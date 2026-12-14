import 'dart:math';

/// What a tile can show.
enum WidgetKind {
  playing, focus, next, todo, memory, cpu, shelf, clock, battery, mixer, //
  notes, clipboard, calendar, habit, banner, leave, sessions, pause, ambient,
}

const widgetNames = <WidgetKind, String>{
  WidgetKind.playing: 'Now playing',
  WidgetKind.focus: 'Focus',
  WidgetKind.next: 'Up next',
  WidgetKind.todo: 'To-do',
  WidgetKind.memory: 'Memory',
  WidgetKind.cpu: 'CPU',
  WidgetKind.shelf: 'Shelf',
  WidgetKind.clock: 'Clock',
  WidgetKind.battery: 'Battery',
  WidgetKind.mixer: 'Mixer',
  WidgetKind.notes: 'Notes',
  WidgetKind.clipboard: 'Clipboard',
  WidgetKind.calendar: 'Calendar',
  WidgetKind.habit: 'Habit',
  WidgetKind.banner: 'Next event',
  WidgetKind.leave: 'Leave in',
  WidgetKind.sessions: 'Sessions',
  WidgetKind.pause: 'Break in',
  WidgetKind.ambient: 'Ambient sound',
};

/// Sizes a tile may take, smallest first.
List<(int, int)> sizesOf(WidgetKind k) => switch (k) {
      WidgetKind.playing ||
      WidgetKind.todo ||
      WidgetKind.mixer ||
      WidgetKind.banner ||
      WidgetKind.clipboard =>
        const [(2, 1), (4, 1), (2, 2)],
      WidgetKind.calendar => const [(2, 2), (4, 2)],
      WidgetKind.focus || WidgetKind.next || WidgetKind.notes => const [
          (1, 1),
          (2, 1),
          (2, 2)
        ],
      _ => const [(1, 1), (2, 1)],
    };

class WidgetItem {
  WidgetItem(this.kind, this.x, this.y, this.w, this.h, {this.arg = ''});
  final WidgetKind kind;
  int x, y, w, h;

  /// A city for a clock, otherwise unused.
  String arg;

  WidgetItem copy() => WidgetItem(kind, x, y, w, h, arg: arg);
  bool hits(WidgetItem o) =>
      x < o.x + o.w && o.x < x + w && y < o.y + o.h && o.y < y + h;

  Map<String, Object> toJson() => {
        'k': kind.name,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        if (arg.isNotEmpty) 'a': arg,
      };

  static WidgetItem? fromJson(Object? j) {
    if (j is! Map) return null;
    for (final k in WidgetKind.values) {
      if (k.name != j['k']) continue;
      int n(String f, int d, int lo, int hi) =>
          j[f] is int ? (j[f] as int).clamp(lo, hi) : d;
      final (dw, dh) = sizesOf(k).first;
      final w = n('w', dw, 1, gridCols), h = n('h', dh, 1, 2);
      return WidgetItem(
          k, n('x', 0, 0, gridCols - w), n('y', 0, 0, maxRows - h), w, h,
          arg: j['a'] is String ? j['a'] as String : '');
    }
    return null;
  }
}

const gridCols = 4, maxRows = 6;

/// The same widgets in reading order on [cols] columns, as on a rail's two.
/// Copies: the saved layout keeps its four columns.
List<WidgetItem> flow(List<WidgetItem> items, int cols) {
  final order = [...items]
    ..sort((a, b) => a.y != b.y ? a.y - b.y : a.x - b.x);
  final used = <(int, int)>{};
  final out = <WidgetItem>[];
  for (final i in order) {
    final w = min(i.w, cols);
    bool free(int x, int y) => [
          for (var dx = 0; dx < w; dx++)
            for (var dy = 0; dy < i.h; dy++) (x + dx, y + dy),
        ].every((c) => !used.contains(c));
    for (var y = 0;; y++) {
      final x = [for (var x = 0; x <= cols - w; x++) x]
          .where((x) => free(x, y))
          .firstOrNull;
      if (x == null) continue;
      for (var dx = 0; dx < w; dx++) {
        for (var dy = 0; dy < i.h; dy++) {
          used.add((x + dx, y + dy));
        }
      }
      out.add(WidgetItem(i.kind, x, y, w, i.h, arg: i.arg));
      break;
    }
  }
  return out;
}

/// When a layout opens by itself.
class LayoutRule {
  const LayoutRule(this.kind,
      {this.from = 0, this.to = 0, this.days = 127, this.text = ''});

  /// hours, wifi, event, focus or away.
  final String kind;
  final int from, to; // minutes; for an event, how long before in [to]
  final int days; // bit 0 is Monday
  final String text; // Wi-Fi name, or words separated by |

  static const weekdays = 31, weekend = 96;

  Map<String, Object> toJson() =>
      {'k': kind, 'f': from, 't': to, 'd': days, 'x': text};

  static LayoutRule? fromJson(Object? j) {
    if (j is! Map || j['k'] is! String) return null;
    int n(String f, int d) => j[f] is int ? j[f] as int : d;
    return LayoutRule(j['k'] as String,
        from: n('f', 0),
        to: n('t', 0),
        days: n('d', 127) & 127,
        text: j['x'] is String ? j['x'] as String : '');
  }

  String get label {
    String t(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';
    return switch (kind) {
      'hours' => '${t(from)} to ${t(to)}'
          '${days == weekdays ? '' : days == 127 ? ', every day' : days == weekend ? ', weekends' : ''}',
      'wifi' => text.isEmpty ? 'Wi-Fi' : text,
      'event' => 'Event says ${text.split('|').take(2).join(' or ')}'
          '${to >= 60 ? ', ${to ~/ 60} h before' : to > 0 ? ', $to min before' : ''}',
      'focus' => 'When a focus timer runs',
      'away' => 'Away from home',
      _ => kind,
    };
  }

  bool matches(LayoutContext c) {
    switch (kind) {
      case 'hours':
        if (days & (1 << (c.now.weekday - 1)) == 0) return false;
        final m = c.now.hour * 60 + c.now.minute;
        return from <= to ? m >= from && m < to : m >= from || m < to;
      case 'wifi':
        return text.isNotEmpty && c.wifi.toLowerCase() == text.toLowerCase();
      case 'event':
        final words = [
          for (final w in text.split('|'))
            if (w.trim().isNotEmpty)
              // Whole words, so "date" is not found in "update".
              RegExp(
                  r'(?<![\p{L}\d])'
                  '${RegExp.escape(w.trim())}'
                  r'(?![\p{L}\d])',
                  caseSensitive: false, unicode: true),
        ];
        return c.events
            .any((e) => e.$2 <= to && words.any((w) => w.hasMatch(e.$1)));
      case 'focus':
        return c.focusing;
      case 'away':
        return c.away;
    }
    return false;
  }
}

class LayoutContext {
  const LayoutContext(this.now,
      {this.wifi = '',
      this.events = const [],
      this.focusing = false,
      this.away = false});
  final DateTime now;
  final String wifi;

  /// Titles with the minutes until they start (negative while they run).
  final List<(String, int)> events;
  final bool focusing, away;
}

class WidgetLayout {
  WidgetLayout(this.id, this.name, this.icon, this.tint,
      {List<LayoutRule>? rules, List<WidgetItem>? items})
      : rules = rules ?? [],
        items = items ?? [];
  final String id;
  String name, icon;
  int tint; // index into the backdrops
  final List<LayoutRule> rules;
  List<WidgetItem> items;

  int get rows => items.fold(2, (m, i) => max(m, i.y + i.h));

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'tint': tint,
        'rules': [for (final r in rules) r.toJson()],
        'items': [for (final i in items) i.toJson()],
      };

  static WidgetLayout? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    final l = WidgetLayout(
      j['id'] as String,
      j['name'] as String,
      j['icon'] is String ? j['icon'] as String : 'grid',
      j['tint'] is int ? (j['tint'] as int).clamp(0, 4) : 0,
      rules: j['rules'] is List
          ? (j['rules'] as List)
              .map(LayoutRule.fromJson)
              .whereType<LayoutRule>()
              .toList()
          : null,
    );
    if (j['items'] is List) {
      for (final i
          in (j['items'] as List).map(WidgetItem.fromJson).whereType<WidgetItem>()) {
        final spot = firstFree(l.items, i.w, i.h, at: (i.x, i.y));
        if (spot == null) continue;
        l.items.add(i
          ..x = spot.$1
          ..y = spot.$2);
      }
    }
    return l;
  }
}

/// The first place a w by h tile fits, trying [at] first.
(int, int)? firstFree(List<WidgetItem> items, int w, int h,
    {(int, int)? at, WidgetItem? ignore}) {
  bool free(int x, int y) {
    if (x < 0 || y < 0 || x + w > gridCols || y + h > maxRows) return false;
    final t = WidgetItem(WidgetKind.cpu, x, y, w, h);
    return !items.any((o) => o != ignore && o.hits(t));
  }

  if (at != null && free(at.$1, at.$2)) return at;
  for (var y = 0; y <= maxRows - h; y++) {
    for (var x = 0; x <= gridCols - w; x++) {
      if (free(x, y)) return (x, y);
    }
  }
  return null;
}

/// Puts [moved] where it is and finds new places for what it covers. False,
/// with nothing changed, when there is no room.
bool settle(List<WidgetItem> items, WidgetItem moved) {
  final before = [for (final i in items) (i, i.x, i.y)];
  final placed = <WidgetItem>[moved];
  final rest = [for (final i in items) if (i != moved) i]
    ..sort((a, b) => a.y != b.y ? a.y - b.y : a.x - b.x);
  for (final i in rest) {
    final spot = firstFree(placed, i.w, i.h, at: (i.x, i.y));
    if (spot == null) {
      for (final (o, x, y) in before) {
        o
          ..x = x
          ..y = y;
      }
      return false;
    }
    i
      ..x = spot.$1
      ..y = spot.$2;
    placed.add(i);
  }
  return true;
}

WidgetItem _w(WidgetKind k, int x, int y, [String arg = '']) {
  final (w, h) = sizesOf(k).first;
  return WidgetItem(k, x, y, w, h, arg: arg);
}

/// Three to start: Home, Work and Vibe Coding. More are made in Home's editor.
List<WidgetLayout> defaultLayouts() => [
      WidgetLayout('home', 'Home', 'home', 1, rules: [
        const LayoutRule('hours', from: 1080, to: 1380),
        const LayoutRule('hours', from: 540, to: 1380, days: LayoutRule.weekend),
      ], items: [
        _w(WidgetKind.todo, 0, 0),
        _w(WidgetKind.habit, 2, 0),
        _w(WidgetKind.next, 3, 0),
        _w(WidgetKind.playing, 0, 1),
        _w(WidgetKind.clock, 2, 1),
        _w(WidgetKind.notes, 3, 1),
      ]),
      WidgetLayout('work', 'Work', 'work', 0, rules: [
        const LayoutRule('hours', from: 540, to: 1080, days: LayoutRule.weekdays),
      ], items: [
        _w(WidgetKind.playing, 0, 0),
        _w(WidgetKind.focus, 2, 0),
        _w(WidgetKind.next, 3, 0),
        _w(WidgetKind.todo, 0, 1),
        _w(WidgetKind.memory, 2, 1),
        _w(WidgetKind.shelf, 3, 1),
      ]),
      WidgetLayout('vibe', 'Vibe Coding', 'code', 3, rules: [
        const LayoutRule('focus'),
      ], items: [
        WidgetItem(WidgetKind.focus, 0, 0, 2, 1),
        _w(WidgetKind.pause, 2, 0),
        _w(WidgetKind.ambient, 3, 0),
        _w(WidgetKind.todo, 0, 1),
        _w(WidgetKind.sessions, 2, 1),
        _w(WidgetKind.next, 3, 1),
      ]),
    ];
