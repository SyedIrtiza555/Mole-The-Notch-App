import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/modules/planner_doc.dart';

void main() {
  // A Monday.
  final now = DateTime(2026, 11, 30, 13, 20);
  final today = dayOf(now);
  PlanItem task(String id,
          {int? day,
          int? start,
          int pri = 0,
          String list = '',
          String section = '',
          String parent = '',
          Set<String>? tags,
          Rule? rule,
          PlanKind kind = PlanKind.task}) =>
      PlanItem(
          id: id,
          title: id,
          day: day,
          start: start,
          priority: pri,
          list: list,
          section: section,
          parent: parent,
          tags: tags,
          rule: rule,
          kind: kind);
  List<String> ids(Iterable<PlanItem> l) => [for (final i in l) i.id];

  group('rules', () {
    List<int> starts(Rule r, {int? from, int span = 70}) => [
          for (var d = today; d < today + span; d++)
            if (r.startsOn(from ?? today, d)) d - today,
        ];

    test('every so many days, weeks and months', () {
      expect(starts(const Rule(freq: Freq.daily, every: 3), span: 10),
          [0, 3, 6, 9]);
      expect(
          starts(const Rule(freq: Freq.weekly, every: 2, weekdays: 1 | 4),
              span: 21),
          [0, 2, 14, 16]);
      expect(starts(Rule.of(Repeat.weekdays), span: 8), [0, 1, 2, 3, 4, 7]);
      expect(starts(const Rule(freq: Freq.monthly, monthDays: [1, -1]), span: 40),
          [0, 1, 31, 32]);
      expect(
          starts(const Rule(freq: Freq.monthly, nth: -1, nthDay: 4), span: 40),
          [25]);
      expect(starts(const Rule(freq: Freq.monthly, nth: 2, nthDay: 1), span: 40),
          [8]);
    });

    test('a day a month does not have is passed over', () {
      final from = dayOf(DateTime.utc(2027, 1, 31));
      const r = Rule(freq: Freq.monthly);
      expect([
        for (var d = from; d < from + 130; d++)
          if (r.startsOn(from, d)) dateOf(d).month,
      ], [1, 3, 5]);
      final leap = dayOf(DateTime.utc(2028, 2, 29));
      expect(dateOf(const Rule(freq: Freq.yearly).next(leap, leap + 1)!).year,
          2032);
    });

    test('ends, skips and chosen days', () {
      expect(starts(const Rule(freq: Freq.daily, count: 3)), [0, 1, 2]);
      expect(starts(Rule(freq: Freq.daily, until: today + 1)), [0, 1]);
      expect(
          starts(Rule(freq: Freq.daily, skip: {today + 1}, until: today + 2)),
          [0, 2]);
      expect(starts(Rule(freq: Freq.dates, dates: [today + 5, today + 9])),
          [0, 5, 9]);
    });

    test('round trips, and plain ones stay plain in the file', () {
      for (final r in [
        Rule.of(Repeat.weekdays),
        const Rule(freq: Freq.weekly, every: 2, weekdays: 5),
        Rule(freq: Freq.monthly, nth: -1, nthDay: 4, until: today),
        const Rule(freq: Freq.daily, fromDone: true, count: 4),
        Rule(freq: Freq.dates, dates: [today], skip: {today + 1}),
      ]) {
        expect(Rule.fromJson(jsonDecode(jsonEncode(r.toJson()))), r);
      }
      expect(Rule.of(Repeat.weekly).toJson(), 'weekly');
      expect(Rule.fromJson('nonsense').isNone, isTrue);
      expect(Rule.fromJson({'f': 'daily', 'n': -4}).every, 1);
    });

    test('says what it does', () {
      expect(const Rule(freq: Freq.weekly, every: 2, weekdays: 5).label(today),
          'Every 2 weeks on Mon, Wed');
      expect(const Rule(freq: Freq.monthly, nth: -1, nthDay: 4).label(today),
          'Every month, the last Fri');
      expect(Rule.of(Repeat.weekdays).label(today), 'Weekdays');
    });
  });

  group('quick add', () {
    final lists = [PlanList(id: 'w', name: 'Work'), PlanList(id: 'h', name: 'Home')];
    Parsed p(String s) => parseQuick(s, now, plain: true, lists: lists);

    test('signs', () {
      final a = p('Buy milk tomorrow !high #shop #weekly ~home');
      expect((a.item.title, a.item.day, a.item.priority, a.item.list),
          ('Buy milk', today + 1, 3, 'h'));
      expect(a.item.tags, {'shop', 'weekly'});
      expect(p('Plan ~"New list"/Ideas').listName, 'New list');
      expect(p('Plan ~work/Ideas').sectionName, 'Ideas');
      expect(p('Email a#b about C#').item.title, 'Email a#b about C#');
      expect(p('Wow! great').item.title, 'Wow! great');
      expect(p('Read https://x.test/a#top today').item.url,
          'https://x.test/a#top');
    });

    test('times', () {
      (int?, int?, int) t(String s) =>
          (p(s).item.day, p(s).item.start, p(s).item.len);
      expect(t('Review fri 3-4pm'), (today + 4, 900, 60));
      expect(t('Review fri 11-1pm'), (today + 4, 660, 120));
      expect(t('Review 9:00 to 10:30 tomorrow'), (today + 1, 540, 90));
      expect(t('Ping in 2 hours').$2, 15 * 60 + 20);
      expect(t('Gym tomorrow morning').$2, 540);
      expect(t('Send 2026-12-24'), (dayOf(DateTime.utc(2026, 12, 24)), null, 60));
      expect(t('Send dec 24 at noon').$2, 720);
      expect(p('Morning pages').item.title, 'Morning pages');
      expect(p('Chapters 3-4').item.start, isNull);
      expect(p('Pay rent next month').item.day, dayOf(DateTime.utc(2026, 12)));
      expect(p('Trip weekend').item.day, today + 5);
      expect(p('Call remind me 30 min before tomorrow 3pm').item.bells, [30]);
    });

    test('repeats', () {
      Rule r(String s) => p(s).item.rule;
      expect(r('Report every 2 weeks'), const Rule(freq: Freq.weekly, every: 2));
      expect(r('Bins every mon and thu'),
          const Rule(freq: Freq.weekly, weekdays: 1 | 8));
      expect(r('Rent every month on 1'),
          const Rule(freq: Freq.monthly, monthDays: [1]));
      expect(r('Review every last friday'),
          const Rule(freq: Freq.monthly, nth: -1, nthDay: 4));
      expect(r('Water every day until 5 dec').until, today + 5);
      expect(r('Pill every day 10 times').count, 10);
      expect(r('Backup weekly').preset, Repeat.weekly);
      expect(p('Bins every thu').item.day, today + 3);
      expect(r('Weekly report').isNone, isTrue);
    });
  });

  group('tasks', () {
    test('a repeating task shows what is due now, not every miss', () {
      final i = task('a', day: today - 10, rule: Rule.of(Repeat.daily));
      expect(i.due(today), today);
      i.done.add(today);
      expect(i.due(today), today + 1);
      final w = task('b', day: today - 9, rule: Rule.of(Repeat.weekly));
      expect(w.due(today), today - 2);
      w.done.add(today - 2);
      expect(w.due(today), today + 5);
    });

    test('counted from when it was done', () {
      final d = PlannerDoc()
        ..items = [
          task('a',
              day: today - 5,
              rule: const Rule(freq: Freq.daily, every: 7, fromDone: true)),
        ];
      d.apply({
        'op': 'tick',
        'id': 'a',
        'day': today - 5,
        'at': now.millisecondsSinceEpoch,
      });
      expect(d.byId('a')!.day, today + 7);
      expect(d.byId('a')!.done, {today - 5});
    });

    test('old files keep what was done', () {
      final i = PlanItem.fromJson({
        'id': 'a', 'day': today, 'done': [today], 'bell': 10, 'repeat': 'none', //
      })!;
      expect((i.doneAt != null, i.isDone(today)), (true, true));
      expect(i.bells, [10]);
      final r = PlanItem.fromJson(
          {'id': 'b', 'day': today, 'repeat': 'daily', 'done': [today]})!;
      expect(r.done, {today});
      expect(r.isDone(today + 1), isFalse);
    });

    test('local calendars become lists', () {
      final d = PlannerDoc.fromJson({
        'items': [
          {'id': 'a', 'cal': 'c1'},
          {'id': 'b', 'cal': 'g'},
        ],
        'cals': [
          {'id': 'c1', 'name': 'Side', 'kind': 'local'},
          {'id': 'g', 'name': 'Work', 'kind': 'google'},
        ],
      });
      expect((d.byId('a')!.list, d.byId('a')!.cal), ('c1', ''));
      expect(d.byId('b')!.cal, 'g');
      expect((d.lists.single.name, d.cals.single.name), ('Side', 'Work'));
    });

    test('finishing a task finishes its parts, and undo brings them back', () {
      final d = PlannerDoc()
        ..items = [
          task('a'),
          task('b', parent: 'a'),
          task('c', parent: 'b'),
          task('other'),
        ];
      final op = {'op': 'tick', 'id': 'a'};
      final undo = d.undoFor(op)!;
      d.apply(op);
      expect([for (final i in d.items) i.closed], [true, true, true, false]);
      d.apply(undo);
      expect(d.items.any((i) => i.closed), isFalse);
    });

    test('a task can not go inside itself or too deep', () {
      final d = PlannerDoc()
        ..items = [
          task('0'),
          for (var k = 1; k < 8; k++) task('$k'),
        ];
      for (var k = 1; k < 8; k++) {
        d.apply({'op': 'set', 'id': '$k', 'parent': '${k - 1}'});
      }
      expect(d.depthOf(d.byId('5')!), 5);
      expect(d.byId('6')!.parent, '');
      d.apply({'op': 'set', 'id': '0', 'parent': '3'});
      expect(d.byId('0')!.parent, '');
    });

    test('the bin', () {
      final d = PlannerDoc()
        ..lists = [PlanList(id: 'l', name: 'L')]
        ..items = [task('a', list: 'l', day: today), task('b', parent: 'a', list: 'l')];
      d.apply({'op': 'trash', 'id': 'a', 'at': 5});
      expect(d.on(today), isEmpty);
      expect(ids(d.inScope(const Scope('smart', 'trash'), today)), ['a', 'b']);
      d.apply({'op': 'delList', 'list': 'l'});
      d.apply({'op': 'restore', 'id': 'a'});
      expect((d.byId('a')!.live, d.byId('a')!.list), (true, ''));
      d.apply({'op': 'trash', 'id': 'a', 'at': 5});
      d.apply({'op': 'emptyBin', 'before': 4});
      expect(d.items, hasLength(2));
      d.apply({'op': 'emptyBin', 'before': 6});
      expect(d.items, isEmpty);
    });

    test('a deleted list can be brought back with its tasks', () {
      final d = PlannerDoc()
        ..lists = [PlanList(id: 'l', name: 'L')]
        ..items = [task('a', list: 'l')];
      final op = {'op': 'delList', 'list': 'l'};
      final undo = d.undoFor(op)!;
      d.apply(op);
      expect(d.lists, isEmpty);
      d.apply(undo);
      expect((d.lists.single.name, d.byId('a')!.live), ('L', true));
    });

    test('tags rename, join and go', () {
      final d = PlannerDoc();
      d.apply({'op': 'put', 'item': task('a', tags: {'x'}).toJson()});
      d.apply({'op': 'put', 'item': task('b', tags: {'y'}).toJson()});
      expect([for (final t in d.tags) t.name], ['x', 'y']);
      d.apply({'op': 'putTag', 'was': 'x', 'tag': {'name': 'y', 'hue': 1}});
      expect(d.tags, hasLength(1));
      expect(d.byId('a')!.tags, {'y'});
      d.apply({'op': 'delTag', 'tag': 'y'});
      expect(d.tags, isEmpty);
      expect(d.byId('b')!.tags, isEmpty);
      expect(d.apply({'op': 'putTag', 'tag': {'name': 'a b'}}), isFalse);
    });

    test('many at once, and one undo', () {
      final d = PlannerDoc()..items = [task('a'), task('b'), task('c')];
      final op = {
        'op': 'bulk',
        'ids': ['a', 'b'],
        'do': {'op': 'set', 'priority': 3},
      };
      final undo = d.undoFor(op)!;
      expect(d.apply(op), isTrue);
      expect([for (final i in d.items) i.priority], [3, 3, 0]);
      d.apply(undo);
      expect([for (final i in d.items) i.priority], [0, 0, 0]);
    });

    test('outside calendars can not be changed', () {
      final d = PlannerDoc()
        ..cals = [PlanCal(id: 'g', kind: CalKind.google)]
        ..items = [PlanItem(id: 'x', day: today, cal: 'g')];
      for (final op in ['del', 'trash', 'tick', 'move', 'set', 'wont']) {
        expect(d.apply({'op': op, 'id': 'x', 'title': 'no', 'day': 1}), isFalse,
            reason: op);
      }
    });
  });

  group('repeating events', () {
    PlannerDoc doc() => PlannerDoc()
      ..items = [task('a', day: today, start: 600, rule: Rule.of(Repeat.daily))];

    test('only this one', () {
      final d = doc();
      d.apply({
        'op': 'only', 'id': 'a', 'day': today + 2, 'new': 'n', //
        'to': today + 3, 'start': 660,
      });
      expect(d.byId('a')!.on(today + 2), isFalse);
      expect((d.byId('n')!.day, d.byId('n')!.start, d.byId('n')!.repeats),
          (today + 3, 660, false));
      d.apply({'op': 'only', 'id': 'a', 'day': today + 4});
      expect(d.byId('a')!.on(today + 4), isFalse);
      expect(d.items, hasLength(2));
    });

    test('this one and those after it', () {
      final d = doc();
      d.apply({
        'op': 'following', 'id': 'a', 'day': today + 2, 'new': 'n', //
        'start': 720,
      });
      expect([for (var k = 0; k < 4; k++) d.byId('a')!.on(today + k)],
          [true, true, false, false]);
      expect((d.byId('n')!.on(today + 3), d.byId('n')!.start), (true, 720));
      d.apply({'op': 'following', 'id': 'n', 'day': today + 2});
      expect(d.byId('n'), isNull);
    });
  });

  group('smart lists', () {
    late PlannerDoc d;
    setUp(() => d = PlannerDoc()
      ..tags = [PlanTag('fun')]
      ..lists = [
        PlanList(id: 'w', name: 'Work', sections: [PlanSection('s', 'Doing')]),
        PlanList(id: 'q', name: 'Quiet', quiet: true),
        PlanList(id: 'old', name: 'Old', archived: true),
      ]
      ..items = [
        task('late', day: today - 2),
        task('now', day: today, pri: 3),
        task('next', day: today + 1, list: 'w', section: 's'),
        task('sat', day: today + 5, tags: {'fun'}),
        task('far', day: today + 40, pri: 1),
        task('none', list: 'w'),
        task('quiet', day: today, list: 'q'),
        task('arch', day: today, list: 'old'),
        task('past', day: today - 1, kind: PlanKind.event),
        PlanItem(id: 'trip', day: today - 1, days: 4, kind: PlanKind.ooo),
        PlanItem(id: 'fin', day: today - 9, doneAt: now.millisecondsSinceEpoch),
        task('habit', day: today, kind: PlanKind.habit),
      ]);
    Set<String> s(String id) =>
        ids(d.inScope(Scope('smart', id), today)).toSet();

    test('hold what they say', () {
      expect(s('today'), {'late', 'now', 'trip'});
      expect(s('tomorrow'), {'next', 'trip'});
      expect(s('week'), {'late', 'now', 'next', 'sat', 'trip'});
      expect(s('done'), {'fin'});
      expect(s('inbox'), containsAll(['late', 'none'].take(1)));
      expect(s('inbox').contains('none'), isFalse);
      expect(d.countOf(const Scope('smart', 'today'), today), 3);
    });

    test('group, sort and nest', () {
      List<(String, List<String>)> g(GroupBy by, {SortBy sort = SortBy.date}) => [
            for (final x in d.rowsOf(const Scope('smart', 'all'), today,
                group: by, sort: sort))
              (x.name, [for (final r in x.rows) r.item.id]),
          ];
      void same((String, List<String>) a, String name, List<String> ids) {
        expect(a.$1, name);
        expect(a.$2, ids);
      }

      same(g(GroupBy.date).first, 'Overdue', ['late']);
      same(g(GroupBy.date).last, 'No date', ['none']);
      same(g(GroupBy.priority).first, 'High', ['now']);
      same(g(GroupBy.tag).last, 'No tag', g(GroupBy.tag).last.$2);
      same(g(GroupBy.tag).first, '#fun', ['sat']);
      d.items.add(task('part', parent: 'none', list: 'w'));
      d.touch();
      final rows = d
          .rowsOf(const Scope('list', 'w'), today, group: GroupBy.section)
          .expand((x) => x.rows)
          .toList();
      expect([for (final r in rows) (r.item.id, r.depth)],
          [('none', 0), ('part', 1), ('next', 0)]);
      expect(rows.first.parts, 1);
    });

    test('empty sections stay on a board', () {
      final b = d.rowsOf(const Scope('list', 'w'), today,
          group: GroupBy.section, empty: true);
      expect([for (final x in b) x.name], ['', 'Doing']);
    });

    test('filters', () {
      PlanFilter f(List<FilterRule> r, {bool any = false}) =>
          PlanFilter(id: 'f', rules: r, any: any);
      Set<String> m(PlanFilter x) => {
            for (final i in d.items)
              if (isTask(i) && i.live && d.matches(x, i, today)) i.id,
          };
      expect(m(f([FilterRule('priority', ['3'])])), {'now'});
      expect(m(f([FilterRule('date', ['overdue', 'today'])])),
          {'late', 'now', 'quiet', 'arch'});
      expect(m(f([FilterRule('tag', ['fun'])])), {'sat'});
      expect(
          m(f([FilterRule('list', ['w']), FilterRule('date', ['none'], not: true)])),
          {'next'});
      expect(
          m(f([FilterRule('tag', ['fun']), FilterRule('text', ['FAR'])], any: true)),
          {'sat', 'far'});
      expect(m(f([])), isEmpty);
    });

    test('the matrix by priority, or by time and priority', () {
      expect([for (final r in d.matrix(today)[0]) r.item.id], ['now']);
      d.apply({'op': 'prefs', 'v': {'matrix': 'time'}});
      final m = [
        for (final q in d.matrix(today)) [for (final r in q) r.item.id],
      ];
      expect(m[0], ['now']);
      expect(m[2], containsAll(['late', 'next']));
      expect(m[3], containsAll(['sat', 'far', 'none']));
    });

    test('search', () {
      d.byId('far')!.desc = 'Bring the umbrella';
      expect(ids(d.find('umbrella', today)), ['far']);
      expect(ids(d.find('#fun', today)), ['sat']);
      expect(ids(d.find('is:done fin', today)), isEmpty, reason: 'no title');
      expect(d.find('', today), isEmpty);
    });
  });

  group('habits', () {
    test('amounts, skips and weeks', () {
      final d = PlannerDoc()
        ..items = [
          PlanItem(
              id: 'w',
              kind: PlanKind.habit,
              day: today - 6,
              repeat: Repeat.daily,
              habit: HabitPlan(goal: 8, unit: 'glasses')),
        ];
      final i = d.items.single;
      d.apply({'op': 'check', 'id': 'w', 'day': today, 'v': 5});
      expect(i.done, isEmpty);
      d.apply({'op': 'check', 'id': 'w', 'day': today, 'v': 8});
      expect(i.done, {today});
      d.apply({'op': 'check', 'id': 'w', 'day': today - 1, 'state': 'skip'});
      d.apply({'op': 'check', 'id': 'w', 'day': today - 2, 'state': 'done'});
      expect(i.streak(today), 2, reason: 'a skipped day does not break it');
      expect(d.habitMonth(i, monthStart(today), today), (2, 6));
      d.apply({'op': 'check', 'id': 'w', 'day': today - 2, 'state': null});
      expect(i.habit!.log.containsKey(today - 2), isFalse);
      final back = PlannerDoc.fromJson(jsonDecode(jsonEncode(d.toJson())));
      expect(back.items.single.habit!.log[today]!.v, 8);
    });

    test('so many times a week', () {
      final i = PlanItem(
          id: 'g',
          kind: PlanKind.habit,
          day: today - 21,
          repeat: Repeat.daily,
          habit: HabitPlan(perWeek: 2),
          done: {today - 7, today - 5, today - 14, today - 13});
      expect(i.streak(today), 2);
      i.done.addAll({today, today + 1});
      expect(i.streak(today + 1), 3);
    });
  });

  test('countdowns', () {
    final d = PlannerDoc()
      ..items = [
        PlanItem(
            id: 'b',
            kind: PlanKind.countdown,
            title: 'Birthday',
            day: dayOf(DateTime.utc(1990, 12, 4)),
            repeat: Repeat.yearly,
            count: CountPlan(type: CountType.birthday, show: 7)),
        PlanItem(id: 'p', kind: PlanKind.countdown, day: today - 10),
        PlanItem(id: 'x', kind: PlanKind.countdown, day: today + 90, pinned: true),
      ];
    expect([for (final i in d.countdowns(today)) d.daysTo(i, today)], [90, 4, -10]);
    expect(ids(d.inScope(const Scope('smart', 'today'), today)), ['b']);
  });

  group('reminders', () {
    test('several, all-day ones and habits', () {
      final d = PlannerDoc()
        ..items = [
          PlanItem(id: 'a', day: today, start: 840, bells: [0, 30]),
          PlanItem(id: 'b', day: today + 1, bells: [1440]),
          PlanItem(
              id: 'h',
              kind: PlanKind.habit,
              day: today,
              repeat: Repeat.daily,
              habit: HabitPlan(times: [1200])),
        ];
      final got = d.bellsIn(DateTime(2026, 11, 30), DateTime(2026, 11, 30, 23, 59));
      expect([for (final u in got) (u.item.id, u.at.hour, u.at.minute)],
          [('b', 9, 0), ('a', 13, 30), ('a', 14, 0), ('h', 20, 0)]);
      expect(d.nextBell(now)!.at, DateTime(2026, 11, 30, 13, 30));
      d.apply({'op': 'tick', 'id': 'a', 'day': today});
      expect(d.nextBell(now)!.item.id, 'h');
    });
  });

  test('statistics and a summary', () {
    final at = now.millisecondsSinceEpoch;
    final d = PlannerDoc()
      ..lists = [PlanList(id: 'w', name: 'Work')]
      ..items = [
        PlanItem(id: 'a', title: 'Ship', list: 'w', day: today, doneAt: at),
        PlanItem(id: 'b', title: 'Wait', day: today),
        PlanItem(
            id: 'c', title: 'Daily', day: today - 2, repeat: Repeat.daily,
            done: {today - 1, today}),
      ];
    d.apply({
      'op': 'logFocus',
      'record': FocusRecord(
              id: 'f', start: at, minutes: 50, item: 'a', title: 'Ship')
          .toJson(),
    });
    expect(d.finished(today - 1, today), [1, 2]);
    expect(d.rate(today - 2, today), (3, 5));
    expect(d.focusBy('list', today, today), [('Work', 50)]);
    expect(d.focusHours(today, today)[13], 50);
    final s = d.summary(today, today, today);
    expect(s, contains('- [x] Ship, 30 Nov (Work)'));
    expect(s, contains('- [ ] Wait'));
    expect(s, contains('50 min'));
  });

  test('a full round trip', () {
    final d = PlannerDoc();
    d.apply({
      'op': 'putList',
      'list': PlanList(
              id: 'l', name: 'L', folder: 'f', sections: [PlanSection('s', 'S')])
          .toJson(),
    });
    d.apply({'op': 'putFolder', 'folder': PlanFolder('f', 'F').toJson()});
    d.apply({
      'op': 'put',
      'item': PlanItem(
              id: 'a',
              title: 'x',
              desc: 'y',
              list: 'l',
              section: 's',
              priority: 2,
              checks: [CheckItem('c', done: true)],
              tags: {'t'},
              files: [r'C:\a.txt'],
              pomos: 2,
              bells: [0, 10],
              created: 4)
          .toJson(),
    });
    d.apply({
      'op': 'putTemplate',
      'template': PlanTemplate('p', 'P', d.items.single.toJson()).toJson(),
    });
    d.apply({
      'op': 'putFilter',
      'filter': PlanFilter(
          id: 'q', name: 'Q', rules: [FilterRule('tag', ['t'], not: true)]).toJson(),
    });
    final j = jsonEncode(d.toJson());
    expect(jsonEncode(PlannerDoc.fromJson(jsonDecode(j)).toJson()), j);
    expect(PlannerDoc.fromJson({'items': [], 'lists': 4, 'prefs': 'x'}).lists,
        isEmpty);
  });
}
