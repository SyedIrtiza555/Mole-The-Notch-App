import 'notes_doc.dart' show leadingEmoji;
import 'plan_model.dart';

final _guesses = <(RegExp, String)>[
  (RegExp(r'call|phone'), '📞'),
  (RegExp(r'dent|tooth'), '🦷'),
  (RegExp(r'lunch|dinner|eat|breakfast'), '🍽️'),
  (RegExp(r'\brun|walk'), '🏃'),
  (RegExp(r'gym'), '🏋️'),
  (RegExp(r'flight|fly|trip'), '✈️'),
  (RegExp(r'invoice|\bpay|bill'), '🧾'),
  (RegExp(r'meet|review|sync'), '👥'),
  (RegExp(r'birthday'), '🎂'),
  (RegExp(r'read|book'), '📖'),
  (RegExp(r'water'), '💧'),
];
const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];
const _wd = 'mon|tue|wed|thu|fri|sat|sun';
const _wdLong =
    'monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun';
const _ordinals = {
  'first': 1, '1st': 1, 'second': 2, '2nd': 2, 'third': 3, '3rd': 3, //
  'fourth': 4, '4th': 4, 'last': -1,
};

int _weekday(String w) => dayNames
    .indexWhere((n) => w.toLowerCase().startsWith(n.toLowerCase()));

/// What was understood, besides the item itself.
class Parsed {
  Parsed(this.item, {this.listName = '', this.sectionName = ''});
  final PlanItem item;

  /// A list named with ~, when it is not one of ours yet.
  final String listName, sectionName;
}

/// Reads "Dentist fri 3pm for 30 min every week" into an item.
/// Without a day or a time it has no date.
PlanItem parsePlan(String input, DateTime now, {String? id, int? onDay}) =>
    parseQuick(input, now, id: id, onDay: onDay).item;

/// As [parsePlan], and also reads !priority, #tags and ~list. With [plain] it
/// stays a task and gets no emoji it was not given.
Parsed parseQuick(String input, DateTime now,
    {String? id,
    int? onDay,
    bool plain = false,
    List<PlanList> lists = const []}) {
  var s = ' ${input.trim()} ';
  final today = dayOf(now);
  int? day, start, len;
  var rule = const Rule();
  var priority = 0;
  final tags = <String>{};
  final bell = <int>[];
  String? take(RegExp r, String Function(Match m) use) {
    final m = r.firstMatch(s);
    if (m == null) return null;
    final v = use(m);
    if (v.isEmpty) return null;
    s = s.replaceRange(m.start, m.end, ' ');
    return v;
  }

  RegExp re(String p) => RegExp(p, caseSensitive: false);

  // A link may hold any of the signs below, so it goes first.
  var url = '';
  take(re(r'\s(https?://\S+)(?=\s)'), (m) => url = m[1]!);

  // Signs.
  take(re(r'\s!(high|medium|med|low|none|[0-3]|!{1,2})(?=\s)'), (m) {
    final w = m[1]!.toLowerCase();
    priority = switch (w) {
      'high' || '3' || '!!' => 3,
      'medium' || 'med' || '2' || '!' => 2,
      'low' || '1' => 1,
      _ => 0,
    };
    return 'x';
  });
  while (take(re(r'\s#([\p{L}\d_][\p{L}\d_/-]*)(?=\s)'.replaceAll(r'\p{L}', 'a-zA-ZÀ-￿')),
          (m) {
        tags.add(m[1]!);
        return 'x';
      }) !=
      null) {}
  String listId = '', listName = '', sectionName = '';
  take(re(r'\s[~^]("[^"]+"|[^\s/]+)(?:/("[^"]+"|\S+))?(?=\s)'), (m) {
    String clean(String? v) => (v ?? '').replaceAll('"', '').trim();
    final want = clean(m[1]).toLowerCase();
    final hit = lists.where((l) => l.name.toLowerCase() == want).firstOrNull ??
        lists.where((l) => l.name.toLowerCase().startsWith(want)).firstOrNull;
    if (hit != null) {
      listId = hit.id;
    } else if (want != 'inbox') {
      listName = clean(m[1]);
    }
    sectionName = clean(m[2]);
    return 'x';
  });
  take(re(r'\sremind(?:er)?(?:\s+me)?\s+(\d{1,3})\s*(min|minutes|m|h|hr|hours?|days?|d)(?:\s+before)?(?=\s)'),
      (m) {
    final n = int.parse(m[1]!), u = m[2]!.toLowerCase();
    bell.add(u.startsWith('h') ? n * 60 : u.startsWith('d') ? n * 1440 : n);
    return 'x';
  });

  // Repeats, the most particular first.
  take(re('\\severy\\s+(?:(\\d{1,3}|other)\\s+)?(first|1st|second|2nd|third|3rd|fourth|4th|last)\\s+($_wdLong)(?:\\s+of\\s+the\\s+month)?(?=\\s)'),
      (m) {
    rule = Rule(
        freq: Freq.monthly,
        nth: _ordinals[m[2]!.toLowerCase()]!,
        nthDay: _weekday(m[3]!));
    day = rule.next(today, today) ?? today;
    return 'x';
  });
  if (rule.isNone) {
    take(re('\\severy\\s+((?:$_wdLong)(?:\\s*(?:,|and|&)\\s*(?:$_wdLong))+)(?=\\s)'),
        (m) {
      var bits = 0;
      for (final w in re('($_wdLong)').allMatches(m[1]!)) {
        bits |= 1 << _weekday(w[1]!);
      }
      rule = Rule(freq: Freq.weekly, weekdays: bits);
      day = rule.next(today - weekdayOf(today), today) ?? today;
      return 'x';
    });
  }
  if (rule.isNone) {
    take(re(r'\severy\s+month\s+on\s+(?:the\s+)?(\d{1,2})(?:st|nd|rd|th)?(?=\s)'),
        (m) {
      final d = int.parse(m[1]!);
      if (d < 1 || d > 31) return '';
      rule = Rule(freq: Freq.monthly, monthDays: [d]);
      day = rule.next(today, today) ?? today;
      return 'x';
    });
  }
  if (rule.isNone) {
    take(re(r'\severy\s+(\d{1,3}|other)\s+(day|week|month|year)s?(?=\s)'),
        (m) {
      final n = m[1]!.toLowerCase() == 'other' ? 2 : int.parse(m[1]!);
      rule = Rule(
          freq: switch (m[2]!.toLowerCase()) {
            'day' => Freq.daily,
            'week' => Freq.weekly,
            'month' => Freq.monthly,
            _ => Freq.yearly,
          },
          every: n < 1 ? 1 : n);
      return 'x';
    });
  }
  if (rule.isNone) {
    take(re('\\severy\\s+(day|weekday|weekend|week|month|year|$_wd)[a-z]*(?=\\s)'),
        (m) {
      final w = m[1]!.toLowerCase();
      rule = switch (w) {
        'day' => Rule.of(Repeat.daily),
        'weekday' => Rule.of(Repeat.weekdays),
        'weekend' => const Rule(freq: Freq.weekly, weekdays: 96),
        'month' => Rule.of(Repeat.monthly),
        'year' => Rule.of(Repeat.yearly),
        _ => Rule.of(Repeat.weekly),
      };
      final i = dayNames.indexWhere((n) => n.toLowerCase() == w);
      if (i >= 0) day = today + (i - weekdayOf(today)) % 7;
      if (w == 'weekend') day = rule.next(today - weekdayOf(today), today);
      return w;
    });
  }
  if (rule.isNone) {
    take(re(r'\s(daily|weekly|monthly|yearly|annually)(?=\s+$)'), (m) {
      rule = Rule.of(switch (m[1]!.toLowerCase()) {
        'daily' => Repeat.daily,
        'weekly' => Repeat.weekly,
        'monthly' => Repeat.monthly,
        _ => Repeat.yearly,
      });
      return 'x';
    });
  }
  int? dated(int n, int mo, [int? year]) {
    if (n < 1 || mo < 1 || mo > 12 || n > 31) return null;
    var d = dayOf(DateTime.utc(year ?? now.year, mo, n));
    if (dateOf(d).day != n) return null;
    if (year == null && d < today) d = dayOf(DateTime.utc(now.year + 1, mo, n));
    return d;
  }

  if (!rule.isNone) {
    take(re('\\suntil\\s+(\\d{1,2})\\s+(${_months.join('|')})[a-z]*(?=\\s)'),
        (m) {
      final d = dated(
          int.parse(m[1]!), _months.indexOf(m[2]!.toLowerCase()) + 1);
      if (d == null) return '';
      rule = rule.copy(until: (d,));
      return 'x';
    });
    take(re(r'\s(\d{1,3})\s+times(?=\s)'), (m) {
      rule = rule.copy(count: (int.parse(m[1]!).clamp(1, 999),));
      return 'x';
    });
  }

  take(re(r'\sfor\s+(\d{1,3})\s*(min|minutes|m|h|hr|hours?)(?=\s)'), (m) {
    final n = int.parse(m[1]!);
    len = (m[2]!.toLowerCase().startsWith('h') ? n * 60 : n).clamp(15, 1440);
    return 'x';
  });
  take(re(r'\sin\s+(\d{1,3})\s*(min|minutes|h|hr|hours?)(?=\s)'), (m) {
    final n = int.parse(m[1]!);
    final at = now.add(Duration(
        minutes: m[2]!.toLowerCase().startsWith('h') ? n * 60 : n));
    day = dayOf(at);
    start = at.hour * 60 + at.minute;
    return 'x';
  });
  take(re(r'\sin\s+(\d{1,3})\s+(day|week|month)s?(?=\s)'), (m) {
    final n = int.parse(m[1]!);
    day = switch (m[2]!.toLowerCase()) {
      'week' => today + n * 7,
      'month' => dayOf(DateTime.utc(now.year, now.month + n, now.day)),
      _ => today + n,
    };
    return 'x';
  });
  take(re(r'\s(\d{4})-(\d{1,2})-(\d{1,2})(?=\s)'), (m) {
    final d = dated(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
    if (d == null) return '';
    day = d;
    return 'x';
  });
  take(re('\\s(\\d{1,2})(?:st|nd|rd|th)?\\s+(${_months.join('|')})[a-z]*(?:\\s+(\\d{4}))?(?=\\s)'),
      (m) {
    final d = dated(int.parse(m[1]!), _months.indexOf(m[2]!.toLowerCase()) + 1,
        m[3] == null ? null : int.parse(m[3]!));
    if (d == null) return '';
    day = d;
    return 'x';
  });
  if (day == null) {
    take(re('\\s(${_months.join('|')})[a-z]*\\s+(\\d{1,2})(?:st|nd|rd|th)?(?=\\s)'),
        (m) {
      final d = dated(
          int.parse(m[2]!), _months.indexOf(m[1]!.toLowerCase()) + 1);
      if (d == null) return '';
      day = d;
      return 'x';
    });
  }
  if (day == null) {
    take(re(r'\s(?:on\s+)?(next\s+week|next\s+month|this\s+weekend|weekend)(?=\s)'),
        (m) {
      final w = m[1]!.toLowerCase();
      day = w.startsWith('next w')
          ? today - weekdayOf(today) + 7
          : w.startsWith('next m')
              ? addMonths(today, 1)
              : today + (5 - weekdayOf(today)) % 7;
      return 'x';
    });
  }
  if (day == null) {
    take(
        re('\\s(?:on\\s+)?(?:(next)\\s+)?(today|tomorrow|tmr|tonight|$_wdLong)(?=\\s)'),
        (m) {
      final w = m[2]!.toLowerCase();
      if (w == 'today' || w == 'tonight') {
        day = today;
        if (w == 'tonight') start = 20 * 60;
      } else if (w == 'tomorrow' || w == 'tmr') {
        day = today + 1;
      } else {
        day = today +
            (_weekday(w) - weekdayOf(today)) % 7 +
            (m[1] != null ? 7 : 0);
      }
      return 'x';
    });
  }
  if (day == null) {
    take(re(r'\son\s+the\s+(\d{1,2})(?:st|nd|rd|th)(?=\s)'), (m) {
      final n = int.parse(m[1]!);
      if (n < 1 || n > 28) return '';
      var d = dayOf(DateTime.utc(now.year, now.month, n));
      if (d < today) d = dayOf(DateTime.utc(now.year, now.month + 1, n));
      day = d;
      return 'x';
    });
  }

  int? hour(String h, String? m, String? ap) {
    var v = int.parse(h);
    final min = int.parse(m ?? '0');
    if (min > 59) return null;
    if (ap == null) return v > 23 ? null : v * 60 + min;
    if (v < 1 || v > 12) return null;
    v = v % 12 + (ap.toLowerCase() == 'pm' ? 12 : 0);
    return v * 60 + min;
  }

  // "3-4pm", "9:00 to 10:30", "from 2pm to 3pm".
  final range = take(
      re(r'\s(?:from\s+|at\s+)?(\d{1,2})(?::(\d\d))?\s*(am|pm)?\s*(?:-|–|to)\s*(\d{1,2})(?::(\d\d))?\s*(am|pm)?(?=\s)'),
      (m) {
    if (m[2] == null && m[3] == null && m[5] == null && m[6] == null) return '';
    final b = hour(m[4]!, m[5], m[6]);
    var a = hour(m[1]!, m[2], m[3] ?? m[6]);
    if (a != null && b != null && m[3] == null && a >= b) {
      a = hour(m[1]!, m[2], 'am');
    }
    if (a == null || b == null || a == b) return '';
    start = a;
    len = ((b - a) % 1440).clamp(15, 1440);
    return 'x';
  });
  if (range == null) {
    final t = take(
        re(r'\s(?:at\s+|by\s+)?(\d{1,2})(?::(\d\d))?\s*(am|pm)(?=\s)'), (m) {
      final v = hour(m[1]!, m[2], m[3]);
      if (v == null) return '';
      start = v;
      return 'x';
    });
    if (t == null) {
      final u = take(re(r'\s(?:at\s+|by\s+)?(\d{1,2}):(\d\d)(?=\s)'), (m) {
        final v = hour(m[1]!, m[2], null);
        if (v == null) return '';
        start = v;
        return 'x';
      });
      if (u == null && start == null) {
        take(re(r'\s(?:at\s+|in\s+the\s+|this\s+)?(noon|morning|afternoon|evening)(?=\s+$)'),
            (m) {
          start = switch (m[1]!.toLowerCase()) {
            'noon' => 720,
            'morning' => 540,
            'afternoon' => 840,
            _ => 1140,
          };
          return 'x';
        });
      }
    }
  }

  var title = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  var emoji = leadingEmoji(title);
  if (emoji.isNotEmpty) title = title.substring(emoji.length).trim();
  final l = title.toLowerCase();
  final kind = plain
      ? PlanKind.task
      : RegExp(r'out of office|holiday|\bleave\b|\booo\b').hasMatch(l)
          ? PlanKind.ooo
          : rule.preset == Repeat.daily ||
                  RegExp(r'\b(run|gym|read|walk|water|meditate)\b').hasMatch(l)
              ? PlanKind.habit
              : RegExp(r'\bfocus\b|deep work').hasMatch(l)
                  ? PlanKind.focus
                  : RegExp(r'meet|call|lunch|dinner|dentist|review|sync|flight|party')
                          .hasMatch(l)
                      ? PlanKind.event
                      : PlanKind.task;
  if (emoji.isEmpty && !plain) {
    emoji = kind == PlanKind.ooo
        ? '🌴'
        : _guesses.firstWhere((g) => g.$1.hasMatch(l),
            orElse: () => (RegExp(''), '✨')).$2;
  }
  // A time with no day means its next chance: today, or tomorrow if past.
  if (day == null && start != null) {
    day = onDay ??
        (start! > now.hour * 60 + now.minute ? today : today + 1);
  }
  day ??= onDay ??
      (kind == PlanKind.habit || kind == PlanKind.ooo || !rule.isNone
          ? today
          : null);
  final item = PlanItem(
    id: id ?? newPlanId(),
    kind: kind,
    title: title.isEmpty ? planNames[kind]! : title,
    emoji: emoji,
    day: day,
    start: kind == PlanKind.ooo ? null : start,
    len: len ?? 60,
    url: url,
    priority: priority,
    tags: tags,
    list: listId,
    rule: rule.isNone && kind == PlanKind.habit
        ? Rule.of(Repeat.daily)
        : rule,
    bells: bell.isNotEmpty
        ? bell
        : (kind == PlanKind.event && start != null ? [10] : []),
    created: now.millisecondsSinceEpoch,
  );
  return Parsed(item, listName: listName, sectionName: sectionName);
}
