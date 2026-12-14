import 'dart:math';

/// Days are whole numbers since 1970-01-01, so no time zone or clock change
/// can move an item to another day.
int dayOf(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
DateTime dateOf(int day) =>
    DateTime.fromMillisecondsSinceEpoch(day * 86400000, isUtc: true);

/// Monday is 0.
int weekdayOf(int day) => dateOf(day).weekday - 1;
int monthStart(int day) {
  final d = dateOf(day);
  return dayOf(DateTime.utc(d.year, d.month));
}

int addMonths(int day, int n) {
  final d = dateOf(day);
  return dayOf(DateTime.utc(d.year, d.month + n));
}

int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String clock(int minutes) => '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';
String dayLabel(int day) {
  final d = dateOf(day);
  return '${dayNames[d.weekday - 1]} ${d.day} ${monthNames[d.month - 1]}';
}

String shortDay(int day) {
  final d = dateOf(day);
  return '${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
}

/// Today, Tomorrow, a weekday this week, or a date.
String relDay(int day, int today) => switch (day - today) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      > 1 && < 7 => dayNames[weekdayOf(day)],
      _ => dateOf(day).year == dateOf(today).year
          ? shortDay(day)
          : '${shortDay(day)} ${dateOf(day).year}',
    };

enum Freq { none, daily, weekly, monthly, yearly, dates }

/// The plain choices; anything else is custom.
enum Repeat { none, daily, weekdays, weekly, monthly, yearly, custom }

const _nth = {1: 'first', 2: 'second', 3: 'third', 4: 'fourth', -1: 'last'};

/// When something comes round again.
class Rule {
  const Rule({
    this.freq = Freq.none,
    this.every = 1,
    this.weekdays = 0,
    this.monthDays = const [],
    this.nth = 0,
    this.nthDay = 0,
    this.until,
    this.count,
    this.fromDone = false,
    this.dates = const [],
    this.skip = const {},
  });

  factory Rule.of(Repeat r) => switch (r) {
        Repeat.none || Repeat.custom => const Rule(),
        Repeat.daily => const Rule(freq: Freq.daily),
        Repeat.weekdays => const Rule(freq: Freq.weekly, weekdays: 31),
        Repeat.weekly => const Rule(freq: Freq.weekly),
        Repeat.monthly => const Rule(freq: Freq.monthly),
        Repeat.yearly => const Rule(freq: Freq.yearly),
      };

  final Freq freq;
  final int every;

  /// Monday is bit 0; none means the weekday it starts on.
  final int weekdays;

  /// Days of the month; -1 is the last day. None means the day it starts on.
  final List<int> monthDays;

  /// The [nth] (1 to 4, or -1 for last) [nthDay] (Monday is 0) of a month.
  final int nth, nthDay;

  /// The last day, or how many times.
  final int? until, count;

  /// Counted from the day it is ticked rather than from its date.
  final bool fromDone;

  /// Hand-picked days.
  final List<int> dates;

  /// Single days left out.
  final Set<int> skip;

  bool get isNone => freq == Freq.none;

  Repeat get preset {
    if (freq == Freq.none) return Repeat.none;
    if (every != 1 || until != null || count != null || fromDone) {
      return Repeat.custom;
    }
    if (freq == Freq.daily) return Repeat.daily;
    if (freq == Freq.weekly) {
      return weekdays == 0
          ? Repeat.weekly
          : weekdays == 31
              ? Repeat.weekdays
              : Repeat.custom;
    }
    if (monthDays.isNotEmpty || nth != 0 || freq == Freq.dates) {
      return Repeat.custom;
    }
    return freq == Freq.monthly ? Repeat.monthly : Repeat.yearly;
  }

  Rule copy({
    Freq? freq,
    int? every,
    int? weekdays,
    List<int>? monthDays,
    int? nth,
    int? nthDay,
    (int?,)? until,
    (int?,)? count,
    bool? fromDone,
    List<int>? dates,
    Set<int>? skip,
  }) =>
      Rule(
        freq: freq ?? this.freq,
        every: every ?? this.every,
        weekdays: weekdays ?? this.weekdays,
        monthDays: monthDays ?? this.monthDays,
        nth: nth ?? this.nth,
        nthDay: nthDay ?? this.nthDay,
        until: until == null ? this.until : until.$1,
        count: count == null ? this.count : count.$1,
        fromDone: fromDone ?? this.fromDone,
        dates: dates ?? this.dates,
        skip: skip ?? this.skip,
      );

  bool _pattern(int from, int d) {
    switch (freq) {
      case Freq.none:
        return d == from;
      case Freq.dates:
        return d == from || dates.contains(d);
      case Freq.daily:
        return (d - from) % every == 0;
      case Freq.weekly:
        final bit = weekdayOf(d);
        final on = weekdays == 0
            ? bit == weekdayOf(from)
            : weekdays & (1 << bit) != 0;
        final weeks = (d - bit - (from - weekdayOf(from))) ~/ 7;
        return on && weeks % every == 0;
      case Freq.monthly:
        final a = dateOf(from), b = dateOf(d);
        final months = (b.year - a.year) * 12 + b.month - a.month;
        return months % every == 0 && _inMonth(a, b, d);
      case Freq.yearly:
        final a = dateOf(from), b = dateOf(d);
        return (b.year - a.year) % every == 0 &&
            b.month == a.month &&
            _inMonth(a, b, d);
    }
  }

  bool _inMonth(DateTime a, DateTime b, int d) {
    final last = daysInMonth(b.year, b.month);
    if (nth != 0) {
      if (weekdayOf(d) != nthDay) return false;
      return nth > 0 ? (b.day - 1) ~/ 7 + 1 == nth : b.day + 7 > last;
    }
    if (monthDays.isEmpty) return b.day == a.day;
    return monthDays.contains(b.day) ||
        (monthDays.contains(-1) && b.day == last);
  }

  /// Whether a showing starts on [d].
  bool startsOn(int from, int d) {
    if (d < from || skip.contains(d)) return false;
    if (until != null && d > until!) return false;
    if (!_pattern(from, d)) return false;
    final n = count;
    if (n == null || isNone) return true;
    // Counting is only needed for rules that end after so many times.
    var seen = 0;
    for (var k = from; k <= d; k++) {
      if (_pattern(from, k) && ++seen > n) return false;
    }
    return true;
  }

  /// The first start on or after [d], or null when there is none.
  int? next(int from, int d, {int reach = 1500}) {
    for (var k = max(from, d); k < max(from, d) + reach; k++) {
      if (startsOn(from, k)) return k;
      if (until != null && k > until!) return null;
    }
    return null;
  }

  /// The last start on or before [d].
  int? last(int from, int d, {int reach = 400}) {
    for (var k = d; k >= from && k > d - reach; k--) {
      if (startsOn(from, k)) return k;
    }
    return null;
  }

  /// "Every 2 weeks on Mon and Wed, until 5 Dec".
  String label(int from) {
    final n = every == 1 ? '' : '$every ';
    final s = every == 1 ? '' : 's';
    final base = switch (freq) {
      Freq.none => 'Does not repeat',
      Freq.dates => 'On ${dates.length + 1} chosen days',
      Freq.daily => 'Every ${n}day$s',
      Freq.weekly => weekdays == 31 && every == 1
          ? 'Weekdays'
          : weekdays == 0
              ? 'Every ${n}week$s'
              : 'Every ${n}week$s on ${[
                  for (var k = 0; k < 7; k++)
                    if (weekdays & (1 << k) != 0) dayNames[k],
                ].join(', ')}',
      Freq.monthly => nth != 0
          ? 'Every ${n}month$s, the ${_nth[nth]} ${dayNames[nthDay]}'
          : monthDays.isEmpty
              ? 'Every ${n}month$s'
              : 'Every ${n}month$s on ${[
                  for (final d in monthDays) d == -1 ? 'the last day' : '$d',
                ].join(', ')}',
      Freq.yearly => nth != 0
          ? 'Every ${n}year$s, the ${_nth[nth]} ${dayNames[nthDay]}'
          : 'Every ${n}year$s',
    };
    return [
      base,
      if (fromDone) 'after it is done',
      if (until != null) 'until ${shortDay(until!)}',
      if (count != null) '$count times',
    ].join(', ');
  }

  Object toJson() {
    final p = preset;
    if (p != Repeat.custom && skip.isEmpty) return p.name;
    return {
      'f': freq.name,
      if (every != 1) 'n': every,
      if (weekdays != 0) 'w': weekdays,
      if (monthDays.isNotEmpty) 'md': monthDays,
      if (nth != 0) ...{'nth': nth, 'nd': nthDay},
      if (until != null) 'u': until,
      if (count != null) 'c': count,
      if (fromDone) 'fd': true,
      if (dates.isNotEmpty) 'ds': dates,
      if (skip.isNotEmpty) 's': skip.toList(),
    };
  }

  static Rule fromJson(Object? j) {
    if (j is String) {
      for (final r in Repeat.values) {
        if (r.name == j) return Rule.of(r);
      }
      return const Rule();
    }
    if (j is! Map) return const Rule();
    int? n(String k, int lo, int hi) => j[k] is num && (j[k] as num).isFinite
        ? (j[k] as num).toInt().clamp(lo, hi)
        : null;
    List<int> l(String k, int lo, int hi) => [
          if (j[k] is List)
            for (final e in (j[k] as List).whereType<num>().take(400))
              if (e.isFinite && e >= lo && e <= hi) e.toInt(),
        ];
    final nth = n('nth', -1, 4) ?? 0;
    return Rule(
      freq: Freq.values.firstWhere((f) => f.name == j['f'],
          orElse: () => Freq.none),
      every: n('n', 1, 999) ?? 1,
      weekdays: n('w', 0, 127) ?? 0,
      monthDays: l('md', -1, 31).where((d) => d != 0).toList(),
      nth: nth,
      nthDay: n('nd', 0, 6) ?? 0,
      until: n('u', 0, 60000),
      count: n('c', 1, 999),
      fromDone: j['fd'] == true,
      dates: l('ds', 0, 60000),
      skip: l('s', 0, 60000).toSet(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Rule && '${other.toJson()}' == '${toJson()}';
  @override
  int get hashCode => '${toJson()}'.hashCode;
}
