import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/ui.dart';
import '../modules/planner_doc.dart';
import 'ctx.dart';
import 'editor.dart';
import 'parts.dart';
import 'tasks_view.dart';

/// The open item beside a view, or over it when there is little room.
class WithEditor extends StatelessWidget {
  const WithEditor({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    return LayoutBuilder(builder: (context, box) {
      if (x.item == null) return child;
      final wide = box.maxWidth >= 900;
      final e = PlanEditor(
          key: ValueKey(x.sel), item: x.item!, day: x.selDay, floating: !wide);
      return wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: child),
              e,
            ])
          : Stack(children: [
              Positioned.fill(child: child),
              Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  child: Align(alignment: Alignment.topRight, child: e)),
            ]);
    });
  }
}

// ---------------------------------------------------------------------- matrix

/// Urgent across, important down.
class MatrixView extends StatelessWidget {
  const MatrixView({super.key});

  static const names = [
    ('Urgent and important', I.warn),
    ('Important, not urgent', I.target),
    ('Urgent, not important', I.timer),
    ('Neither', I.cup),
  ];
  static const _hues = [1, 9, 5, 7];

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final m = x.doc.matrix(x.today);
    final byTime = x.doc.prefs.matrix == 'time';
    return Column(children: [
      SizedBox(
        height: 44,
        child: Row(children: [
          Expanded(child: Text('Matrix', style: T.title)),
          ViewSwitch(
              const [(I.flag, 'By priority'), (I.calendar, 'By date and priority')],
              byTime ? 1 : 0,
              (i) => x.run({
                    'op': 'prefs',
                    'v': {'matrix': i == 1 ? 'time' : 'priority'},
                  })),
        ]),
      ),
      Expanded(
        child: WithEditor(
          child: Column(children: [
            for (final row in const [0, 2])
              Expanded(
                child: Row(children: [
                  for (final q in [row, row + 1])
                    Expanded(child: _quad(context, x, q, m[q], byTime)),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }

  // Dropping changes whatever put it in its old box.
  void _drop(PlanCtx x, PlanItem i, int q, bool byTime) {
    if (!byTime) {
      x.setOn(i, {'priority': 3 - q});
      return;
    }
    final important = q < 2, urgent = q.isEven;
    final d = i.due(x.today);
    x.run({
      'op': 'many',
      'ops': [
        if (important != (i.priority >= 2))
          {'op': 'set', 'id': i.id, 'priority': important ? 3 : 1},
        if (urgent && (d == null || d > x.today + 1))
          {'op': 'move', 'id': i.id, 'day': x.today, 'all': true},
        if (!urgent && d != null && d <= x.today + 1)
          {'op': 'move', 'id': i.id, 'day': x.today + 7, 'all': true},
      ],
    });
  }

  Widget _quad(BuildContext context, PlanCtx x, int q, List<Row2> rows, bool byTime) =>
      DragTarget<PlanItem>(
        onAcceptWithDetails: (e) => _drop(x, e.data, q, byTime),
        builder: (context, over, _) => Container(
          margin: const EdgeInsets.all(5),
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: BoxDecoration(
              color: over.isNotEmpty ? T.hover : T.raised,
              borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            SizedBox(
              height: 32,
              child: Row(children: [
                const SizedBox(width: 6),
                Ic(names[q].$2, size: 16, color: hueText(_hues[q])),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(names[q].$1,
                        style: T.strong.copyWith(color: hueText(_hues[q])),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
                Text('${rows.length}', style: T.digits(13, color: T.dim)),
                IconBtn(I.plus, 'Add here', () async {
                  final n = await askText(context, names[q].$1);
                  if (n == null || n.isEmpty) return;
                  final i = x.quickAdd(n, into: const Scope('smart', 'inbox'));
                  if (i != null) _drop(x, i, q, byTime);
                }, bare: true, box: 30, size: 15),
              ]),
            ),
            Expanded(
              child: ListView(children: [
                for (final r in rows) TaskRow(r, key: ValueKey(r.item.id)),
              ]),
            ),
          ]),
        ),
      );
}

// ---------------------------------------------------------------------- habits

const habitPresets = [
  ('💧', 'Drink water', 8.0, 'glasses', ''),
  ('🏃', 'Run', 0.0, '', 'morning'),
  ('📖', 'Read', 20.0, 'pages', 'evening'),
  ('🧘', 'Meditate', 10.0, 'min', 'morning'),
  ('🏋️', 'Exercise', 0.0, '', ''),
  ('😴', 'Sleep by 11', 0.0, '', 'evening'),
  ('🥗', 'Eat vegetables', 0.0, '', 'afternoon'),
  ('✍️', 'Write', 0.0, '', 'morning'),
  ('🚶', 'Walk', 8000.0, 'steps', ''),
  ('💊', 'Take vitamins', 0.0, '', 'morning'),
  ('🧹', 'Tidy up', 0.0, '', 'evening'),
  ('🙏', 'Be grateful', 0.0, '', 'evening'),
];

class HabitsView extends StatefulWidget {
  const HabitsView({super.key});

  @override
  State<HabitsView> createState() => _HabitsViewState();
}

class _HabitsViewState extends State<HabitsView> {
  String? _open;
  bool _arch = false;
  int? _month;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final list = x.doc.habitList(archived: _arch);
    final open = list.where((h) => h.id == _open).firstOrNull ?? list.firstOrNull;
    final monday = x.today - weekdayOf(x.today);
    return Column(children: [
      SizedBox(
        height: 44,
        child: Row(children: [
          Expanded(child: Text(_arch ? 'Archived habits' : 'Habits', style: T.title)),
          IconBtn(I.archive, _arch ? 'Current habits' : 'Archived habits',
              () => setState(() => _arch = !_arch), on: _arch),
          const SizedBox(width: 8),
          IconBtn(I.plus, 'New habit', () => _add(x), fill: T.accent, color: T.ink),
        ]),
      ),
      Expanded(
        child: list.isEmpty
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                Empty(_arch ? 'Nothing is archived.' : 'No habits yet.'),
                const SizedBox(height: 10),
                if (!_arch) Btn('Choose one', () => _add(x), icon: I.plus),
              ]))
            : LayoutBuilder(builder: (context, box) {
                final rows = ListView(children: [
                  for (final (part, name) in habitParts)
                    if (list.any((h) => (h.habit?.part ?? '') == part)) ...[
                      Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 0, 4),
                          child: Text(name, style: T.small)),
                      for (final h in list)
                        if ((h.habit?.part ?? '') == part)
                          _row(x, h, monday, h.id == open?.id),
                    ],
                ]);
                if (open == null || box.maxWidth < 760) return rows;
                return Row(children: [
                  Expanded(child: rows),
                  const SizedBox(width: 16),
                  SizedBox(width: 320, child: _detail(x, open)),
                ]);
              }),
      ),
    ]);
  }

  Widget _row(PlanCtx x, PlanItem h, int monday, bool on) {
    final g = h.habit!;
    final v = g.log[x.today]?.v ?? 0;
    final s = h.streak(x.today);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: on ? T.hover : T.raised,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _open = h.id),
          onSecondaryTapUp: (e) => unawaited(_menu(x, h, e.globalPosition)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
            child: Row(children: [
              SizedBox(
                  width: 34,
                  child: Text(h.emoji, style: const TextStyle(fontSize: 22))),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(h.title,
                          style: T.strong,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Text(
                          [
                            if (g.goal > 0)
                              '${_n(v)} of ${_n(g.goal)} ${g.unit}'.trim(),
                            g.perWeek > 0
                                ? '$s ${s == 1 ? 'week' : 'weeks'} in a row'
                                : '$s ${s == 1 ? 'day' : 'days'} in a row',
                          ].join(', '),
                          style: T.small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ]),
              ),
              for (var d = monday; d < monday + 7; d++) _dot(x, h, d),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _dot(PlanCtx x, PlanItem h, int d) {
    final g = h.habit!, log = g.log[d];
    final done = h.done.contains(d), future = d > x.today;
    final due = h.startsOn(d);
    final share = g.goal > 0 ? ((log?.v ?? 0) / g.goal).clamp(0, 1).toDouble() : 0.0;
    return Semantics(
      button: !future,
      checked: done,
      label: '${h.title}, ${dayLabel(d)}',
      child: Tip(
        message: '${dayNames[weekdayOf(d)]} ${dateOf(d).day}'
            '${log?.state == CheckIn.skip ? ', skipped' : log?.state == CheckIn.miss ? ', missed' : ''}',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: future ? null : () => _check(x, h, d),
          onSecondaryTapUp: future
              ? null
              : (e) async {
                  final v = await menuAt(context, e.globalPosition, const [
                    MenuLine('done', 'Done', icon: I.check),
                    MenuLine('skip', 'Skip, keep the streak', icon: I.next),
                    MenuLine('miss', 'Missed', icon: I.x),
                    MenuLine('', 'Clear', icon: I.undo),
                  ]);
                  if (v != null) {
                    x.run({
                      'op': 'check', 'id': h.id, 'day': d, //
                      'state': v.isEmpty ? null : v,
                    });
                  }
                },
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: SizedBox.square(
              dimension: 26,
              child: CustomPaint(
                painter: share > 0 && !done
                    ? RingPainter(share, T.calm, width: 2.5)
                    : null,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done
                          ? T.calm
                          : due && !future
                              ? T.well
                              : Colors.transparent,
                      border: Border.all(
                          color: d == x.today && !done
                              ? T.accent
                              : due
                                  ? T.line
                                  : Colors.transparent)),
                  child: done
                      ? Ic(I.check, size: 14, color: T.smoke.withAlpha(255))
                      : log?.state == CheckIn.skip
                          ? Ic(I.next, size: 11, color: T.dim)
                          : log?.state == CheckIn.miss
                              ? Ic(I.x, size: 11, color: T.danger)
                              : Text(dayNames[weekdayOf(d)][0],
                                  style: T.small.copyWith(
                                      fontSize: 10, color: T.faint)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _check(PlanCtx x, PlanItem h, int d) async {
    final g = h.habit!;
    if (g.goal <= 0) {
      x.run({
        'op': 'check', 'id': h.id, 'day': d, //
        'state': h.done.contains(d) ? null : 'done',
      });
      return;
    }
    final v = await askText(context, '${h.title}, ${dayLabel(d)}',
        value: _n(g.log[d]?.v ?? 0), hint: '${_n(g.goal)} ${g.unit}');
    final n = double.tryParse(v ?? '');
    if (n != null) x.run({'op': 'check', 'id': h.id, 'day': d, 'v': n});
  }

  Future<void> _menu(PlanCtx x, PlanItem h, Offset at) async {
    final v = await menuAt(context, at, [
      const MenuLine('edit', 'Edit', icon: I.edit),
      const MenuLine('focus', 'Start focus', icon: I.play),
      MenuLine('arch', _arch ? 'Bring back' : 'Archive', icon: I.archive),
      MenuLine('del', 'Delete', icon: I.trash, color: T.danger),
    ]);
    switch (v) {
      case 'edit':
        if (!mounted) return;
        await _edit(x, h);
      case 'focus':
        x.startFocus(h);
      case 'arch':
        x.setOn(h, {'habit': {'arch': !_arch}});
      case 'del':
        x.trash(h);
    }
  }

  Future<void> _edit(PlanCtx x, PlanItem h) async {
    x.select(h);
    await box<void>(
      context,
      'Habit',
      PlanScope(
        ctx: x,
        child: SizedBox(
            height: 520,
            child: Builder(
                builder: (c) => PlanEditor(
                    key: ValueKey(h.id), item: x.doc.byId(h.id) ?? h, day: x.today))),
      ),
      width: 390,
    );
    x.select(null);
  }

  Widget _detail(PlanCtx x, PlanItem h) {
    final g = h.habit!;
    final month = _month ?? monthStart(x.today);
    final m = dateOf(month);
    final n = daysInMonth(m.year, m.month);
    final (done, wanted) = x.doc.habitMonth(h, month, x.today);
    final first = weekdayOf(month);
    final log = g.log[x.today];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration:
          BoxDecoration(color: T.raised, borderRadius: BorderRadius.circular(20)),
      child: ListView(children: [
        Row(children: [
          Text(h.emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 10),
          Expanded(child: Text(h.title, style: T.title)),
          IconBtn(I.edit, 'Edit', () => _edit(x, h), bare: true),
        ]),
        if (g.quote.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(g.quote, style: T.small)),
        const SizedBox(height: 12),
        Row(children: [
          for (final (v, l) in [
            ('${h.streak(x.today)}', 'in a row'),
            ('${h.done.length}', 'in all'),
            (wanted == 0 ? '0%' : '${(done / wanted * 100).round()}%', 'this month'),
          ])
            Expanded(
                child: Column(children: [
              Text(v, style: T.digits(26)),
              Text(l, style: T.small),
            ])),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          IconBtn(I.prevDay, 'Month before',
              () => setState(() => _month = addMonths(month, -1)),
              bare: true),
          Expanded(
              child: Center(
                  child: Text('${monthNames[m.month - 1]} ${m.year}',
                      style: T.strong))),
          IconBtn(I.nextDay, 'Month after',
              () => setState(() => _month = addMonths(month, 1)),
              bare: true),
        ]),
        for (var w = 0; w * 7 < first + n; w++)
          Row(children: [
            for (var k = 0; k < 7; k++)
              Expanded(
                child: w * 7 + k < first || w * 7 + k >= first + n
                    ? const SizedBox(height: 32)
                    : Center(child: _dot(x, h, month + w * 7 + k - first)),
              ),
          ]),
        const SizedBox(height: 10),
        SizedBox(height: 78, child: _Year(h, x.today)),
        const SizedBox(height: 10),
        Row(children: [
          for (final e in const ['😀', '🙂', '😐', '😕', '😞'])
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => x.run({
                'op': 'check', 'id': h.id, 'day': x.today, //
                'mood': log?.mood == e ? '' : e,
              }),
              child: Opacity(
                opacity: log?.mood == e ? 1 : .4,
                child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(e, style: const TextStyle(fontSize: 18))),
              ),
            ),
        ]),
        TextFormField(
          key: ValueKey('note${h.id}${x.today}'),
          initialValue: log?.note ?? '',
          style: T.body,
          cursorColor: T.accent,
          maxLines: null,
          decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: T.well,
              hintText: 'How did it go today?',
              hintStyle: T.small,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none)),
          onFieldSubmitted: (v) => x.run(
              {'op': 'check', 'id': h.id, 'day': x.today, 'note': v}),
          onTapOutside: (_) {},
          onChanged: (v) => x.run(
              {'op': 'check', 'id': h.id, 'day': x.today, 'note': v}),
        ),
        for (final e in (g.log.entries
                .where((e) => e.value.note.isNotEmpty && e.key != x.today)
                .toList()
              ..sort((a, b) => b.key - a.key))
            .take(5))
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  '${shortDay(e.key)}  ${e.value.mood} ${e.value.note}',
                  style: T.small)),
      ]),
    );
  }

  Future<void> _add(PlanCtx x) async {
    final p = await box<(String, String, double, String, String)>(
      context,
      'New habit',
      Builder(
        builder: (c) => SingleChildScrollView(
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in habitPresets)
              Btn('${p.$1} ${p.$2}', () => Navigator.pop(c, p)),
            Btn('Something else', () => Navigator.pop(c, ('✨', '', 0.0, '', '')),
                icon: I.plus),
          ]),
        ),
      ),
      width: 460,
    );
    if (p == null || !mounted) return;
    var name = p.$2;
    if (name.isEmpty) {
      name = await askText(context, 'Name the habit') ?? '';
      if (name.isEmpty || !mounted) return;
    }
    final id = newPlanId();
    x.run({
      'op': 'put',
      'item': PlanItem(
        id: id,
        kind: PlanKind.habit,
        title: name,
        emoji: p.$1,
        day: x.today,
        repeat: Repeat.daily,
        order: x.doc.habitList().length + 1,
        habit: HabitPlan(goal: p.$3, unit: p.$4, part: p.$5),
      ).toJson(),
    });
    setState(() => _open = id);
  }
}

String _n(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// A year of one habit, a square for each day.
class _Year extends StatelessWidget {
  const _Year(this.h, this.today);
  final PlanItem h;
  final int today;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.infinite, painter: _YearPaint(h.done, today, T.calm, T.well));
}

class _YearPaint extends CustomPainter {
  _YearPaint(this.done, this.today, this.on, this.off);
  final Set<int> done;
  final int today;
  final Color on, off;

  @override
  void paint(Canvas canvas, Size s) {
    final c = min(s.width / 27, s.height / 7);
    final start = today - weekdayOf(today) - 26 * 7;
    for (var d = start; d <= today; d++) {
      final k = d - start;
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(k ~/ 7 * c, k % 7 * c, c - 2, c - 2),
              const Radius.circular(2)),
          Paint()..color = done.contains(d) ? on : off);
    }
  }

  @override
  bool shouldRepaint(_YearPaint o) => true;
}

// ----------------------------------------------------------------------- focus

class FocusView extends StatefulWidget {
  const FocusView({super.key});

  @override
  State<FocusView> createState() => _FocusViewState();
}

class _FocusViewState extends State<FocusView> {
  int _span = 7;
  String _by = 'list';
  String _task = '';

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    return ValueListenableBuilder(
        valueListenable: x.clock, builder: (context, _, _) => _build(x));
  }

  Widget _build(PlanCtx x) {
    final d = x.doc, p = d.prefs, t = x.timer;
    final from = x.today - _span + 1;
    final per = d.focused(from, x.today);
    final today = d.focused(x.today, x.today).single;
    final running = t['active'] == true;
    final total = per.fold(0, (a, b) => a + b);
    return Column(children: [
      SizedBox(
        height: 44,
        child: Row(children: [
          Expanded(child: Text('Focus', style: T.title)),
          ViewSwitch(const [(I.d0, 'Week'), (I.d1, 'Month'), (I.d2, 'Year')],
              _span == 7 ? 0 : _span == 30 ? 1 : 2,
              (i) => setState(() => _span = const [7, 30, 365][i])),
          const SizedBox(width: 8),
          IconBtn(I.plus, 'Add a record', () => _record(x)),
          const SizedBox(width: 8),
          IconBtn(I.tune, 'Lengths', () => _lengths(x)),
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          final left = Column(children: [
            const SizedBox(height: 8),
            SizedBox.square(
              dimension: 200,
              child: CustomPaint(
                painter: RingPainter(
                    running
                        ? ((t['share'] as num?) ?? 1).toDouble()
                        : p.goalMin == 0
                            ? 0
                            : (today / p.goalMin).clamp(0, 1).toDouble(),
                    running ? T.accent : T.calm,
                    width: 9),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(running ? '${t['display']}' : '${p.pomo}:00',
                        style: T.digits(44)),
                    SizedBox(
                      width: 140,
                      child: Text(
                          running
                              ? '${t['label']}'
                              : p.goalMin == 0
                                  ? minutesText(today)
                                  : '${minutesText(today)} of ${minutesText(p.goalMin)}',
                          textAlign: TextAlign.center,
                          style: T.small,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    ),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 8, children: [
              if (!running) ...[
                IconBtn(I.play, 'Start ${p.pomo} min',
                    () => x.command('focus', {'id': _task, 'min': p.pomo}),
                    fill: T.accent, color: T.ink, box: 48),
                IconBtn(I.clock, 'Stopwatch',
                    () => x.command('watch', {'id': _task}), box: 48),
                IconBtn(I.cup, 'Break', () => x.command('rest'), box: 48),
              ] else ...[
                IconBtn(t['running'] == true ? I.pause : I.play,
                    t['running'] == true ? 'Pause' : 'Resume',
                    () => x.command('pause'),
                    fill: T.accent, color: T.ink, box: 48),
                IconBtn(I.stop, 'Stop and keep the time',
                    () => x.command('stop'), box: 48),
              ],
            ]),
            const SizedBox(height: 12),
            SoftMenu<String>(
              tip: 'What for',
              items: () => [
                MenuLine('', 'No task', on: _task.isEmpty),
                for (final r in d
                    .rowsOf(const Scope('smart', 'today'), x.today)
                    .expand((g) => g.rows)
                    .take(14))
                  MenuLine(r.item.id, r.item.title, on: r.item.id == _task),
                for (final h in d.habitList().take(6))
                  MenuLine(h.id, '${h.emoji} ${h.title}', on: h.id == _task),
              ],
              onPick: (v) => setState(() => _task = v),
              child: Container(
                width: 220,
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                    color: T.well, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Ic(I.target, size: 16, color: T.dim),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(d.byId(_task)?.title ?? 'What for',
                          style: T.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                ]),
              ),
            ),
          ]);
          final right = ListView(children: [
            Tile(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(minutesText(total), style: T.digits(26))),
                  Text('${d.focus.where((r) => r.day >= from).length} periods',
                      style: T.small),
                ]),
                const SizedBox(height: 10),
                SizedBox(
                    height: 110,
                    child: Bars(
                        _span == 365
                            ? [
                                for (var k = 0; k < 52; k++)
                                  per
                                      .skip(k * 7)
                                      .take(7)
                                      .fold(0, (a, b) => a + b),
                              ]
                            : per,
                        tip: (k) => _span == 365
                            ? 'Week of ${shortDay(from + k * 7)}, ${minutesText(per.skip(k * 7).take(7).fold(0, (a, b) => a + b))}'
                            : '${shortDay(from + k)}, ${minutesText(per[k])}')),
              ]),
            ),
            const SizedBox(height: 10),
            Tile(
              child: Column(children: [
                Row(children: [
                  Expanded(child: Text('Where it went', style: T.strong)),
                  ViewSwitch(const [
                    (I.folder, 'By list'),
                    (I.tag, 'By tag'),
                    (I.list, 'By task'),
                  ], const ['list', 'tag', 'task'].indexOf(_by),
                      (i) => setState(() => _by = const ['list', 'tag', 'task'][i])),
                ]),
                const SizedBox(height: 8),
                for (final (name, m) in d.focusBy(_by, from, x.today).take(8))
                  _share(name, m, total),
                if (total == 0) Text('Nothing recorded yet.', style: T.small),
              ]),
            ),
            const SizedBox(height: 10),
            Tile(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Best hours', style: T.strong),
                const SizedBox(height: 8),
                SizedBox(
                    height: 60,
                    child: Bars(d.focusHours(from, x.today),
                        tip: (k) =>
                            '${clock(k * 60)}, ${minutesText(d.focusHours(from, x.today)[k])}')),
              ]),
            ),
            const SizedBox(height: 10),
            for (final r in ([...d.focus]
                      ..sort((a, b) => b.start.compareTo(a.start)))
                    .take(30))
                  _line(x, r),
          ]);
          return box.maxWidth < 620
              ? ListView(children: [
                  left,
                  const SizedBox(height: 14),
                  SizedBox(height: 640, child: right),
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 260, child: left),
                  const SizedBox(width: 16),
                  Expanded(child: right),
                ]);
        }),
      ),
    ]);
  }

  Widget _share(String name, int m, int total) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          SizedBox(
              width: 120,
              child: Text(name,
                  style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
          Expanded(child: Track(total == 0 ? 0 : m / total)),
          SizedBox(
              width: 84,
              child: Text(minutesText(m),
                  style: T.small, textAlign: TextAlign.right)),
        ]),
      );

  Widget _line(PlanCtx x, FocusRecord r) {
    final at = DateTime.fromMillisecondsSinceEpoch(r.start);
    return SizedBox(
      height: 38,
      child: Row(children: [
        Ic(r.watch ? I.clock : I.timer, size: 16, color: T.dim),
        const SizedBox(width: 10),
        SizedBox(
            width: 110,
            child: Text(
                '${relDay(r.day, x.today)} ${clock(at.hour * 60 + at.minute)}',
                style: T.small)),
        Expanded(
            child: Text(
                [if (r.title.isNotEmpty) r.title, if (r.note.isNotEmpty) r.note]
                    .join(', '),
                style: T.body,
                maxLines: 1,
                overflow: TextOverflow.ellipsis)),
        Text(minutesText(r.minutes), style: T.digits(15, color: T.dim)),
        IconBtn(I.edit, 'Note', () async {
          final v = await askText(context, 'Note', value: r.note);
          if (v != null) {
            x.run({
              'op': 'logFocus',
              'record': {...r.toJson(), 'note': v},
            });
          }
        }, bare: true, box: 30, size: 14),
        IconBtn(I.x, 'Remove',
            () => x.run({'op': 'delFocus', 'record': r.id}, say: 'Removed'),
            bare: true, box: 30, size: 12),
      ]),
    );
  }

  Future<void> _record(PlanCtx x) async {
    final v = await askText(context, 'How many minutes, and what for',
        hint: '50 Onboarding copy');
    final m = RegExp(r'^(\d{1,4})\s*(?:min|m)?\s*(.*)$').firstMatch(v ?? '');
    if (m == null) return;
    final min = int.parse(m[1]!).clamp(1, 1440);
    final hit = x.doc.find(m[2]!, x.today, limit: 1).firstOrNull;
    x.run({
      'op': 'logFocus',
      'record': FocusRecord(
        id: newPlanId(),
        start: x.now.millisecondsSinceEpoch - min * 60000,
        minutes: min,
        item: m[2]!.isEmpty ? '' : hit?.id ?? '',
        title: m[2]!.isEmpty ? '' : hit?.title ?? m[2]!,
      ).toJson(),
    });
  }

  Future<void> _lengths(PlanCtx x) => box<void>(
        context,
        'Lengths',
        StatefulBuilder(builder: (context, set) {
          final p = x.doc.prefs;
          void put(Map<String, Object?> v) {
            x.run({'op': 'prefs', 'v': v});
            set(() {});
          }

          Widget num(String text, int v, int step, int lo, int hi, String key,
                  [String unit = 'min']) =>
              SizedBox(
                height: 42,
                child: Row(children: [
                  Expanded(child: Text(text, style: T.body)),
                  IconBtn(I.min, 'Less',
                      v > lo ? () => put({key: max(lo, v - step)}) : null,
                      bare: true, box: 32, size: 14),
                  SizedBox(
                      width: 76,
                      child: Center(
                          child: Text('$v $unit', style: T.digits(16)))),
                  IconBtn(I.plus, 'More',
                      v < hi ? () => put({key: min(hi, v + step)}) : null,
                      bare: true, box: 32, size: 14),
                ]),
              );
          Widget sw(String text, bool v, String key) => SizedBox(
              height: 42,
              child: Row(children: [
                Expanded(child: Text(text, style: T.body)),
                Sw(text, v, (b) => put({key: b})),
              ]));
          return Column(mainAxisSize: MainAxisSize.min, children: [
            num('Focus', p.pomo, 5, 5, 180, 'pomo'),
            num('Short break', p.rest, 1, 1, 60, 'rest'),
            num('Long break', p.longRest, 5, 1, 60, 'longRest'),
            num('Long break after', p.rounds, 1, 1, 12, 'rounds', 'times'),
            num('Goal a day', p.goalMin, 15, 0, 1440, 'goalMin'),
            sw('Start breaks by themselves', p.autoRest, 'autoRest'),
            sw('Start the next focus by itself', p.autoPomo, 'autoPomo'),
          ]);
        }),
        width: 360,
      );
}

/// A row of bars; the tallest fills the height.
class Bars extends StatelessWidget {
  const Bars(this.values, {super.key, required this.tip, this.color});
  final List<int> values;
  final String Function(int i) tip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final top = values.fold(1, max);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final (k, v) in values.indexed)
        Expanded(
          child: Tip(
            message: tip(k),
            child: Container(
              alignment: Alignment.bottomCenter,
              padding: EdgeInsets.symmetric(
                  horizontal: values.length > 40 ? .5 : values.length > 20 ? 1.5 : 4),
              color: Colors.transparent,
              child: FractionallySizedBox(
                heightFactor: max(v / top, .02),
                widthFactor: 1,
                child: Container(
                    decoration: BoxDecoration(
                        color: v == 0 ? T.track : (color ?? T.accent),
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4)))),
              ),
            ),
          ),
        ),
    ]);
  }
}

// ------------------------------------------------------------------ countdowns

class CountsView extends StatelessWidget {
  const CountsView({super.key});

  Future<void> _add(BuildContext context, PlanCtx x) async {
    final n = await askText(context, 'New countdown', hint: 'Holiday in Lisbon');
    if (n == null || n.isEmpty || !context.mounted) return;
    final p = parseQuick(n, x.now, plain: true);
    var day = p.item.day;
    if (day == null) {
      final d = await pickDay(context, null, x.today);
      day = d?.$1;
      if (day == null) return;
    }
    final yearly = RegExp('birthday|anniversary', caseSensitive: false).hasMatch(n);
    final i = PlanItem(
      id: newPlanId(),
      kind: PlanKind.countdown,
      title: p.item.title,
      emoji: yearly ? '🎂' : p.item.emoji,
      day: day,
      repeat: yearly ? Repeat.yearly : Repeat.none,
      count: CountPlan(
          type: n.toLowerCase().contains('birthday')
              ? CountType.birthday
              : yearly
                  ? CountType.anniversary
                  : CountType.countdown,
          style: x.doc.countdowns(x.today).length % countStyles.length,
          show: 3),
    );
    x.run({'op': 'put', 'item': i.toJson()});
    x.select(x.doc.byId(i.id));
  }

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final list = x.doc.countdowns(x.today);
    return Column(children: [
      SizedBox(
        height: 44,
        child: Row(children: [
          Expanded(child: Text('Countdowns', style: T.title)),
          IconBtn(I.plus, 'New countdown', () => _add(context, x),
              fill: T.accent, color: T.ink),
        ]),
      ),
      Expanded(
        child: WithEditor(
          child: list.isEmpty
              ? const Empty('Count down to a day, or up from one.')
              : GridView(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 250,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: 168),
                  padding: const EdgeInsets.only(right: 8),
                  children: [for (final i in list) _card(context, x, i)]),
        ),
      ),
    ]);
  }

  Widget _card(BuildContext context, PlanCtx x, PlanItem i) {
    final c = i.count ?? CountPlan();
    final n = x.doc.daysTo(i, x.today);
    final (a, b) = countStyles[c.style];
    final years = i.day == null
        ? 0
        : dateOf(i.repeats ? x.today + max(0, n) : x.today).year - dateOf(i.day!).year;
    final shown = n < 0 ? -n + (c.dayOne ? 1 : 0) : n;
    return Semantics(
      button: true,
      label: '${i.title}, $shown days ${n < 0 ? 'ago' : 'to go'}',
      child: Material(
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => x.select(i),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(a), Color(b)])),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(i.emoji, style: const TextStyle(fontSize: 18)),
                const Spacer(),
                if (i.pinned) const Ic(I.pin, size: 15, color: Colors.white),
              ]),
              const Spacer(),
              Text(n == 0 ? 'Today' : '$shown',
                  style: T.digits(40, color: Colors.white)),
              Text(
                  n == 0
                      ? ''
                      : n < 0
                          ? '${shown == 1 ? 'day' : 'days'} since'
                          : '${shown == 1 ? 'day' : 'days'} to go',
                  style: T.small.copyWith(color: Colors.white70)),
              const SizedBox(height: 4),
              Text(
                  '${i.title}${years > 0 && i.repeats ? ', ${c.type == CountType.birthday ? 'turns $years' : '$years years'}' : ''}',
                  style: T.strong.copyWith(color: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ statistics

class StatsView extends StatefulWidget {
  const StatsView({super.key});

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  int _span = 7;
  bool _done = true, _open = true, _lists = true, _notes = false, _focus = true;
  String _list = '*';

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final d = x.doc;
    final from = x.today - _span + 1;
    final done = d.finished(from, x.today);
    final before = d.finished(from - _span, from - 1).fold(0, (a, b) => a + b);
    final total = done.fold(0, (a, b) => a + b);
    final (hit, due) = d.rate(from, x.today);
    final open = d.countOf(const Scope('smart', 'all'), x.today);
    final late = d.items.where((i) => isLate(i, x.today) && i.cal.isEmpty).length;
    final text = d.summary(from, x.today, x.today,
        done: _done, open: _open, withList: _lists, withNotes: _notes,
        withFocus: _focus, list: _list);
    Widget big(String v, String l) => Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: T.digits(30)),
          Text(l, style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]));
    return Column(children: [
      SizedBox(
        height: 44,
        child: Row(children: [
          Expanded(child: Text('Statistics', style: T.title)),
          ViewSwitch(const [(I.d0, 'Week'), (I.d1, 'Month'), (I.d2, 'Year')],
              _span == 7 ? 0 : _span == 30 ? 1 : 2,
              (i) => setState(() => _span = const [7, 30, 365][i])),
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          final left = ListView(children: [
            Tile(
              child: Row(children: [
                big('$total', 'finished${before == 0 || total == before ? '' : ', ${total > before ? '+' : '−'}${(total - before).abs()}'}'),
                big(due == 0 ? '0%' : '${(hit / due * 100).round()}%', 'of what was due'),
                big('$open', 'open'),
                big('$late', 'overdue'),
              ]),
            ),
            const SizedBox(height: 10),
            Tile(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Finished', style: T.strong),
                const SizedBox(height: 8),
                SizedBox(
                    height: 120,
                    child: Bars(
                        _span == 365
                            ? [
                                for (var k = 0; k < 52; k++)
                                  done.skip(k * 7).take(7).fold(0, (a, b) => a + b),
                              ]
                            : done,
                        color: T.calm,
                        tip: (k) => _span == 365
                            ? 'Week of ${shortDay(from + k * 7)}'
                            : '${shortDay(from + k)}, ${done[k]}')),
              ]),
            ),
            const SizedBox(height: 10),
            Tile(
              child: Column(children: [
                for (final l in [null, ...d.lists.where((l) => !l.archived)])
                  () {
                    final all = d.items.where((i) =>
                        i.live && isTask(i) && i.cal.isEmpty && i.list == (l?.id ?? ''));
                    final n = all.length, k = all.where((i) => i.closed).length;
                    return n == 0
                        ? const SizedBox()
                        : Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(children: [
                              SizedBox(
                                  width: 120,
                                  child: Text(l?.name ?? 'Inbox',
                                      style: T.body,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis)),
                              Expanded(child: Track(k / n)),
                              SizedBox(
                                  width: 70,
                                  child: Text('$k of $n',
                                      style: T.small,
                                      textAlign: TextAlign.right)),
                            ]));
                  }(),
              ]),
            ),
          ]);
          final right = Tile(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Summary', style: T.strong)),
                IconBtn(I.copy, 'Copy', () => x.copyText(text), bare: true),
                IconBtn(I.note, 'Keep as a note',
                    () => x.command('keepNote', {'text': text}), bare: true),
              ]),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (n, v, f) in <(String, bool, VoidCallback)>[
                  ('Done', _done, () => _done = !_done),
                  ('Open', _open, () => _open = !_open),
                  ('Lists', _lists, () => _lists = !_lists),
                  ('Notes', _notes, () => _notes = !_notes),
                  ('Focus', _focus, () => _focus = !_focus),
                ])
                  Material(
                    color: v ? T.accent : T.well,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(f),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          child: Text(n,
                              style: T.small
                                  .copyWith(color: v ? T.ink : T.text))),
                    ),
                  ),
                SoftMenu<String>(
                  tip: 'Which list',
                  items: () => [
                    MenuLine('*', 'Every list', on: _list == '*'),
                    ...listLines(d, _list),
                  ],
                  onPick: (v) => setState(() => _list = v),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        color: T.well, borderRadius: BorderRadius.circular(12)),
                    child: Text(
                        _list == '*'
                            ? 'Every list'
                            : d.listById(_list)?.name ?? 'Inbox',
                        style: T.small.copyWith(color: T.text)),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Expanded(
                child: SingleChildScrollView(
                    child: SelectableText(text, style: T.body)),
              ),
            ]),
          );
          return box.maxWidth < 700
              ? ListView(children: [
                  SizedBox(height: 420, child: left),
                  const SizedBox(height: 10),
                  SizedBox(height: 420, child: right),
                ])
              : Row(children: [
                  Expanded(child: left),
                  const SizedBox(width: 12),
                  Expanded(child: right),
                ]);
        }),
      ),
    ]);
  }
}
