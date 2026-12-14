import 'planner_doc.dart';

/// Looks up minutes east of UTC for zones at many moments; null is unknown.
typedef ZoneTable = Future<List<int?>> Function(
    String zone, List<DateTime> utc);

class IcsError implements Exception {
  const IcsError(this.message);
  final String message;
  @override
  String toString() => message;
}

class IcsCalendar {
  const IcsCalendar(this.name, this.items);
  final String name;
  final List<PlanItem> items;
}

/// A date or time as written: wall parts held in a UTC value.
class _When {
  const _When(this.wall, {this.zone = '', this.utc = false, this.allDay = false});
  final DateTime wall;
  final String zone;
  final bool utc, allDay;
}

class _Event {
  String uid = '', title = '', place = '', url = '', notes = '';
  _When? start, end, replaces;
  Duration? length;
  Map<String, String> rule = {};
  final except = <DateTime>{};
  bool cancelled = false;
}

String _unescape(String s) => s
    .replaceAllMapped(RegExp(r'\\([nN,;\\])'),
        (m) => m[1]!.toLowerCase() == 'n' ? '\n' : m[1]!)
    .trim();

_When? _when(String params, String v) {
  final m = RegExp(r'^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)(\d\d)(Z)?)?$')
      .firstMatch(v.trim());
  if (m == null) return null;
  int n(int i) => int.parse(m[i] ?? '0');
  final zone = RegExp(r'TZID="?([^";:]+)"?', caseSensitive: false)
          .firstMatch(params)?[1] ??
      '';
  return _When(DateTime.utc(n(1), n(2), n(3), n(4), n(5), n(6)),
      zone: zone, utc: m[7] != null, allDay: m[4] == null);
}

Duration? _length(String v) {
  final m = RegExp(
          r'^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$')
      .firstMatch(v.trim());
  if (m == null) return null;
  int n(int i) => int.parse(m[i] ?? '0');
  return Duration(
      days: n(1) * 7 + n(2), hours: n(3), minutes: n(4), seconds: n(5));
}

final _meeting = RegExp(
    r'https://(?:[\w.-]*zoom\.us|teams\.microsoft\.com|teams\.live\.com|meet\.google\.com|[\w.-]*webex\.com|whereby\.com|meet\.jit\.si)/[^\s<>"\\]+',
    caseSensitive: false);

/// Reads an .ics file into items that fall between two days. Repeats are
/// written out, so nothing needs to be worked out later.
Future<IcsCalendar> parseIcs(
  String text, {
  required String cal,
  required int fromDay,
  required int toDay,
  required ZoneTable zones,
}) async {
  // Long lines are folded with a leading space.
  final lines = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll(RegExp(r'\n[ \t]'), '')
      .split('\n');
  if (!lines.any((l) => l.trim().toUpperCase() == 'BEGIN:VCALENDAR')) {
    throw const IcsError('This is not a calendar file.');
  }
  var name = '';
  final events = <_Event>[];
  _Event? e;
  var skip = 0; // inside an alarm or similar
  for (final raw in lines) {
    final colon = _colon(raw);
    if (colon < 0) continue;
    final head = raw.substring(0, colon), value = raw.substring(colon + 1);
    final semi = head.indexOf(';');
    final key = (semi < 0 ? head : head.substring(0, semi)).toUpperCase();
    final params = semi < 0 ? '' : head.substring(semi);
    if (key == 'BEGIN') {
      if (value.toUpperCase() == 'VEVENT') {
        e = _Event();
      } else if (e != null) {
        skip++;
      }
      continue;
    }
    if (key == 'END') {
      if (value.toUpperCase() == 'VEVENT' && e != null) {
        events.add(e);
        e = null;
      } else if (skip > 0) {
        skip--;
      }
      if (events.length > 20000) {
        throw const IcsError('This calendar is too large.');
      }
      continue;
    }
    if (e == null) {
      if (key == 'X-WR-CALNAME') name = _unescape(value);
      continue;
    }
    if (skip > 0) continue;
    switch (key) {
      case 'UID':
        e.uid = value.trim();
      case 'SUMMARY':
        e.title = _unescape(value);
      case 'LOCATION':
        e.place = _unescape(value);
      case 'DESCRIPTION':
        e.notes = _unescape(value);
      case 'URL':
        e.url = value.trim();
      case 'DTSTART':
        e.start = _when(params, value);
      case 'DTEND':
        e.end = _when(params, value);
      case 'DURATION':
        e.length = _length(value);
      case 'RECURRENCE-ID':
        e.replaces = _when(params, value);
      case 'STATUS':
        e.cancelled = value.trim().toUpperCase() == 'CANCELLED';
      case 'EXDATE':
        for (final v in value.split(',')) {
          final w = _when(params, v);
          if (w != null) e.except.add(w.wall);
        }
      case 'RRULE':
        e.rule = {
          for (final p in value.split(';'))
            if (p.contains('='))
              p.substring(0, p.indexOf('=')).toUpperCase():
                  p.substring(p.indexOf('=') + 1).toUpperCase(),
        };
    }
  }

  // A changed occurrence takes the place of the one it names.
  final moved = <String, Set<DateTime>>{};
  for (final v in events) {
    if (v.replaces != null) (moved[v.uid] ??= {}).add(v.replaces!.wall);
  }
  final shows = <(_Event, _When, Duration)>[];
  for (final v in events) {
    final s = v.start;
    if (s == null || v.cancelled) continue;
    var len = v.length ??
        (v.end == null
            ? (s.allDay ? const Duration(days: 1) : const Duration(hours: 1))
            : v.end!.wall.difference(s.wall));
    if (len.isNegative) len = Duration.zero;
    for (final w in _repeats(v, s.wall, fromDay - 40, toDay + 2)) {
      if (v.except.contains(w)) continue;
      if (v.replaces == null && (moved[v.uid]?.contains(w) ?? false)) continue;
      shows.add((
        v,
        _When(w, zone: s.zone, utc: s.utc, allDay: s.allDay),
        len
      ));
      if (shows.length > 6000) break;
    }
  }

  final local = await _toLocal([for (final (_, w, _) in shows) w], zones);
  final out = <PlanItem>[];
  final seen = <String>{};
  for (final (i, (v, w, len)) in shows.indexed) {
    final t = local[i];
    final until = v.rule['UNTIL'];
    if (until != null && until.endsWith('Z') && !w.allDay) {
      final end = _when('', until);
      if (end != null && t.toUtc().isAfter(end.wall)) continue;
    }
    final first = dayOf(t);
    final days = w.allDay ? (len.inHours / 24).ceil().clamp(1, 60) : 1;
    for (var d = first; d < first + days; d++) {
      if (d < fromDay || d > toDay) continue;
      final start = w.allDay ? null : t.hour * 60 + t.minute;
      final id = 'ics:$cal:${_hash(v.uid + v.title)}:$d:${start ?? 'a'}';
      if (!seen.add(id)) continue;
      final link = v.url.startsWith('http')
          ? v.url
          : _meeting.firstMatch('${v.place}\n${v.notes}')?[0] ?? '';
      out.add(PlanItem(
        id: id,
        kind: PlanKind.event,
        title: v.title.isEmpty ? 'Busy' : v.title,
        emoji: '🗓️',
        day: d,
        start: start,
        len: len.inMinutes.clamp(15, 1440),
        url: link,
        place: v.place.startsWith('http') ? '' : v.place.split('\n').first,
        cal: cal,
      ));
    }
  }
  return IcsCalendar(name, out);
}

/// The colon that ends the property name, ignoring quoted parameters.
int _colon(String l) {
  var quoted = false;
  for (var i = 0; i < l.length; i++) {
    final c = l.codeUnitAt(i);
    if (c == 34) quoted = !quoted;
    if (c == 58 && !quoted) return i;
  }
  return -1;
}

int _hash(String s) {
  var h = 0x811C9DC5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// Every wall time an event starts, within the window.
Iterable<DateTime> _repeats(_Event e, DateTime s, int from, int to) sync* {
  final r = e.rule;
  bool inside(DateTime d) => dayOf(d) >= from && dayOf(d) <= to;
  if (r.isEmpty || e.replaces != null) {
    if (inside(s)) yield s;
    return;
  }
  final every = (int.tryParse(r['INTERVAL'] ?? '1') ?? 1).clamp(1, 1000);
  final count = int.tryParse(r['COUNT'] ?? '');
  final until = r['UNTIL'] == null ? null : _when('', r['UNTIL']!)?.wall;
  final last = until == null
      ? null
      : (r['UNTIL']!.contains('T')
          // Written in UTC; the exact end is checked once the zone is known.
          ? (r['UNTIL']!.endsWith('Z') && !e.start!.utc
              ? until.add(const Duration(hours: 14))
              : until)
          : until.add(const Duration(hours: 23, minutes: 59)));
  final byDay = [
    for (final d in (r['BYDAY'] ?? '').split(','))
      if (RegExp(r'^([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)$').firstMatch(d)
          case final m?)
        (int.tryParse(m[1] ?? '') ?? 0, _days.indexOf(m[2]!)),
  ];
  final byMonthDay = [
    for (final d in (r['BYMONTHDAY'] ?? '').split(','))
      ?int.tryParse(d),
  ];
  final byMonth = [
    for (final d in (r['BYMONTH'] ?? '').split(','))
      ?int.tryParse(d),
  ];
  DateTime on(int y, int m, int d) =>
      DateTime.utc(y, m, d, s.hour, s.minute, s.second);
  int inMonth(int y, int m) => DateTime.utc(y, m + 1, 0).day;

  Iterable<DateTime> monthDays(int y, int m) sync* {
    final n = inMonth(y, m);
    final days = <int>{};
    if (byDay.isNotEmpty) {
      for (final (ord, wd) in byDay) {
        final all = [
          for (var d = 1; d <= n; d++)
            if (DateTime.utc(y, m, d).weekday - 1 == wd) d,
        ];
        if (ord == 0) {
          days.addAll(all);
        } else {
          final i = ord > 0 ? ord - 1 : all.length + ord;
          if (i >= 0 && i < all.length) days.add(all[i]);
        }
      }
      // "The last weekday of the month" and the like.
      final pos = int.tryParse(r['BYSETPOS'] ?? '');
      if (pos != null && days.isNotEmpty) {
        final l = days.toList()..sort();
        final i = pos > 0 ? pos - 1 : l.length + pos;
        days
          ..clear()
          ..addAll([if (i >= 0 && i < l.length) l[i]]);
      }
      if (byMonthDay.isNotEmpty) {
        days.retainWhere(
            (d) => byMonthDay.contains(d) || byMonthDay.contains(d - n - 1));
      }
    } else if (byMonthDay.isNotEmpty) {
      for (final d in byMonthDay) {
        final v = d > 0 ? d : n + d + 1;
        if (v >= 1 && v <= n) days.add(v);
      }
    } else if (s.day <= n) {
      days.add(s.day);
    }
    for (final d in days.toList()..sort()) {
      yield on(y, m, d);
    }
  }

  Iterable<DateTime> all() sync* {
    switch (r['FREQ']) {
      case 'DAILY':
        for (var d = s;; d = on(d.year, d.month, d.day + every)) {
          if (byDay.isEmpty || byDay.any((b) => b.$2 == d.weekday - 1)) yield d;
        }
      case 'WEEKLY':
        final wds = byDay.isEmpty
            ? [s.weekday - 1]
            : ([for (final b in byDay) b.$2]..sort());
        final monday = on(s.year, s.month, s.day - (s.weekday - 1));
        for (var w = 0;; w += every) {
          for (final wd in wds) {
            yield on(monday.year, monday.month, monday.day + w * 7 + wd);
          }
        }
      case 'MONTHLY':
        // Bounded: a rule such as "the 32nd" never comes round.
        for (var k = 0; k < 2400; k += every) {
          final m = DateTime.utc(s.year, s.month + k);
          yield* monthDays(m.year, m.month);
        }
      case 'YEARLY':
        for (var y = s.year; y < s.year + 200; y += every) {
          for (final m in byMonth.isEmpty ? [s.month] : byMonth) {
            yield* monthDays(y, m);
          }
        }
      default:
        yield s;
    }
  }

  var n = 0, steps = 0;
  for (final d in all()) {
    if (++steps > 60000) return;
    if (d.isBefore(s)) continue;
    if (last != null && d.isAfter(last)) return;
    if (count != null && n >= count) return;
    n++;
    if (dayOf(d) > to) return;
    if (inside(d)) yield d;
  }
}

/// Wall times in many zones to this PC's local time.
Future<List<DateTime>> _toLocal(List<_When> list, ZoneTable zones) async {
  final out = List<DateTime?>.filled(list.length, null);
  final by = <String, List<int>>{};
  for (final (i, w) in list.indexed) {
    if (w.allDay || (w.zone.isEmpty && !w.utc)) {
      out[i] = DateTime(w.wall.year, w.wall.month, w.wall.day, w.wall.hour,
          w.wall.minute); // written without a zone: it is local
    } else if (w.utc) {
      out[i] = w.wall.toLocal();
    } else {
      (by[w.zone] ??= []).add(i);
    }
  }
  for (final e in by.entries) {
    final walls = [for (final i in e.value) list[i].wall];
    // Twice, because the first guess can fall on the wrong side of a change.
    final a = await zones(e.key, walls);
    final guess = [
      for (final (k, w) in walls.indexed)
        w.subtract(Duration(minutes: a[k] ?? 0)),
    ];
    final b = await zones(e.key, guess);
    for (final (k, i) in e.value.indexed) {
      final o = b[k];
      final w = walls[k];
      out[i] = o == null
          ? DateTime(w.year, w.month, w.day, w.hour, w.minute)
          : w.subtract(Duration(minutes: o)).toLocal();
    }
  }
  return [for (final d in out) d!];
}

String _rrule(Rule r) {
  if (r.isNone || r.freq == Freq.dates) return '';
  return [
    'FREQ=${r.freq.name.toUpperCase()}',
    if (r.every > 1) 'INTERVAL=${r.every}',
    if (r.weekdays != 0)
      'BYDAY=${[
        for (var k = 0; k < 7; k++)
          if (r.weekdays & (1 << k) != 0) _days[k],
      ].join(',')}',
    if (r.nth != 0) 'BYDAY=${r.nth}${_days[r.nthDay]}',
    if (r.monthDays.isNotEmpty) 'BYMONTHDAY=${r.monthDays.join(',')}',
    if (r.until case final u?)
      'UNTIL=${dateOf(u).year}${_two(dateOf(u).month)}${_two(dateOf(u).day)}',
    if (r.count case final c?) 'COUNT=$c',
  ].join(';');
}

String _two(int n) => n.toString().padLeft(2, '0');

/// The items of local calendars as an .ics file, in local wall time.
String writeIcs(List<PlanItem> items, {required DateTime stamp}) {
  String esc(String s) => s
      .replaceAll('\\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll('\n', r'\n');
  String date(int day) {
    final d = dateOf(day);
    return '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';
  }

  final u = stamp.toUtc();
  final now =
      '${u.year}${_two(u.month)}${_two(u.day)}T${_two(u.hour)}${_two(u.minute)}${_two(u.second)}Z';
  final out = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Notch//Planner//EN',
    'CALSCALE:GREGORIAN',
  ];
  for (final i in items) {
    final day = i.day;
    if (day == null) continue;
    out
      ..add('BEGIN:VEVENT')
      ..add('UID:${i.id}@notch')
      ..add('DTSTAMP:$now')
      ..add('SUMMARY:${esc('${i.emoji} ${i.title}'.trim())}');
    final s = i.start;
    if (s == null) {
      out
        ..add('DTSTART;VALUE=DATE:${date(day)}')
        ..add('DTEND;VALUE=DATE:${date(day + i.days)}');
    } else {
      out
        ..add('DTSTART:${date(day)}T${_two(s ~/ 60)}${_two(s % 60)}00')
        ..add('DURATION:PT${i.len}M');
    }
    final rule = _rrule(i.rule);
    if (rule.isNotEmpty) out.add('RRULE:$rule');
    for (final d in i.rule.dates) {
      out.add(s == null
          ? 'RDATE;VALUE=DATE:${date(d)}'
          : 'RDATE:${date(d)}T${_two(s ~/ 60)}${_two(s % 60)}00');
    }
    for (final d in i.rule.skip) {
      out.add(s == null
          ? 'EXDATE;VALUE=DATE:${date(d)}'
          : 'EXDATE:${date(d)}T${_two(s ~/ 60)}${_two(s % 60)}00');
    }
    if (i.place.isNotEmpty) out.add('LOCATION:${esc(i.place)}');
    if (i.url.isNotEmpty) out.add('URL:${i.url}');
    for (final b in s == null ? const <int>[] : i.bells) {
      out.addAll([
        'BEGIN:VALARM', 'ACTION:DISPLAY', 'DESCRIPTION:Reminder', //
        'TRIGGER:-PT${b}M', 'END:VALARM',
      ]);
    }
    if (i.desc.isNotEmpty) out.add('DESCRIPTION:${esc(i.desc)}');
    out.add('END:VEVENT');
  }
  out.add('END:VCALENDAR');
  // Lines longer than 73 characters are folded.
  return out.map((l) {
    if (l.length <= 73) return l;
    final b = StringBuffer(l.substring(0, 73));
    for (var i = 73; i < l.length; i += 72) {
      b.write('\r\n ${l.substring(i, i + 72 > l.length ? l.length : i + 72)}');
    }
    return b.toString();
  }).join('\r\n');
}
