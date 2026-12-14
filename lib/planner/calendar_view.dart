import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ui.dart';
import '../modules/planner_doc.dart';
import 'ctx.dart';
import 'editor.dart';
import 'parts.dart';

enum CalMode { day, days, week, month, year, agenda }

class CalendarView extends StatefulWidget {
  const CalendarView({super.key, required this.quickFocus});
  final FocusNode quickFocus;

  @override
  State<CalendarView> createState() => CalendarViewState();
}

class CalendarViewState extends State<CalendarView> {
  static const hourH = 48.0;
  CalMode mode = CalMode.days;
  int _n = 4, _weeks = 6;
  int? _atDay;
  bool _arrange = false;
  final _off = <PlanKind>{};
  final _quick = TextEditingController();
  late final _hours = ScrollController();
  bool _placed = false;
  Timer? _minute;

  PlanCtx get x => PlanScope.of(context);
  PlannerDoc get doc => x.doc;
  int get _today => x.today;
  int get _at => _atDay ?? _today;
  set _at(int d) => _atDay = d;
  PlanPrefs get p => doc.prefs;
  double get _top => p.dayFrom * hourH;

  @override
  void initState() {
    super.initState();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_placed) return;
    _placed = true;
    // Opening on something shows its day.
    final i = x.item;
    if (i?.day != null && x.selDay != null) _at = x.selDay!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_hours.hasClients) {
        _hours.jumpTo(min(_hours.position.maxScrollExtent, max(0, 7 * hourH - _top)));
      }
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    _quick.dispose();
    _hours.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ commands

  void setMode(int i) => setState(() => mode = CalMode.values[i]);
  void today() => setState(() => _atDay = null);

  void shift(int k) => setState(() => _at = switch (mode) {
        CalMode.day || CalMode.agenda => _at + k * (mode == CalMode.agenda ? 7 : 1),
        CalMode.days => _at + k * _n,
        CalMode.week => _at + k * 7,
        CalMode.month => _weeks < 6 ? _at + k * 7 * _weeks : addMonths(_at, k),
        CalMode.year => addMonths(_at, k * 12),
      });

  void _go(CalMode m, int at) {
    setState(() {
      mode = m;
      _at = at;
    });
    x.select(null);
  }

  void _addQuick() {
    if (_quick.text.trim().isEmpty) return;
    final i = parsePlan(_quick.text, x.now);
    _quick.clear();
    x.run({'op': 'put', 'item': i.toJson()});
    setState(() {
      if (i.day != null && mode.index < 3) _at = i.day!;
    });
    x.select(x.doc.byId(i.id), i.day);
  }

  void _addAt(int day, int? start, {int len = 60, int days = 1}) {
    final i = PlanItem(
        id: newPlanId(),
        title: 'New task',
        emoji: '✨',
        day: day,
        start: start,
        len: len,
        days: days,
        list: doc.listById(p.list) == null ? '' : p.list,
        bells: start == null ? [...p.allDay] : [...p.bells]);
    x.run({'op': 'put', 'item': i.toJson()});
    x.select(doc.byId(i.id), day);
  }

  /// Moves one showing. A repeating item asks which ones are meant when its
  /// day changes; a new time alone applies to all of them.
  Future<void> _move(PlanItem i, int from, int day, int? start,
      {bool keepTime = false, int? len}) async {
    if (i.repeats && day != from && i.kind != PlanKind.habit) {
      final how = await askWhich(context, 'Move which?');
      if (how == null || !mounted) return;
      if (how != 'all') {
        x.run({
          'op': how, 'id': i.id, 'day': from, 'new': newPlanId(), 'to': day, //
          if (!keepTime) 'start': start,
          'len': ?len,
        });
        return;
      }
      x.run({
        'op': 'move', 'id': i.id, 'day': i.day! + day - from, 'all': true, //
        if (!keepTime) 'start': start,
        'len': ?len,
      });
      return;
    }
    x.run({
      'op': 'move', 'id': i.id, 'day': day, //
      if (!keepTime) 'start': start,
      'len': ?len,
    });
  }

  // -------------------------------------------------------------------- what is on

  int get _first => mode == CalMode.week ? _at - (weekdayOf(_at) - p.weekStart) % 7 : _at;
  int get _count => switch (mode) {
        CalMode.days => _n,
        CalMode.week => 7,
        _ => 1,
      };

  List<int> get _cols => [
        for (var d = _first; d < _first + _count; d++)
          if (p.weekends || weekdayOf(d) < 5 || mode != CalMode.week) d,
      ];

  List<PlanItem> _on(int day) => [
        for (final i in doc.on(day))
          if (!_off.contains(i.kind) &&
              (p.showDone || !i.isDone(day)) &&
              (p.showHabits || i.kind != PlanKind.habit) &&
              (p.showCounts || i.kind != PlanKind.countdown))
            i,
      ];

  (Color, Color) _look(PlanItem i) {
    final base = planLook[i.kind]!;
    Color? c;
    switch (p.colour) {
      case 'list':
        final l = doc.listById(i.list);
        if (l != null) c = hueColor(l.hue);
      case 'priority':
        if (i.kind == PlanKind.task) c = i.priority == 0 ? T.faint : priorityColor(i.priority);
      case 'tag':
        final t = i.tags.firstOrNull;
        if (t != null) c = hueColor(doc.tagByName(t)?.hue ?? 7);
    }
    return c == null ? (base.$1, base.$2) : (c, inkOn(c));
  }

  String get _heading {
    final d = dateOf(_at);
    return switch (mode) {
      CalMode.day => dayLabel(_at),
      CalMode.month => '${monthNames[d.month - 1]} ${d.year}',
      CalMode.year => '${d.year}',
      CalMode.agenda => 'From ${shortDay(_at)}',
      _ => '${shortDay(_cols.first)} to ${shortDay(_cols.last)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final e = x.item;
    return Column(children: [
      _header(),
      const SizedBox(height: 10),
      Expanded(
        child: Row(children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: switch (mode) {
                  CalMode.day => _dayView(),
                  CalMode.month => _monthView(),
                  CalMode.year => _yearView(),
                  CalMode.agenda => _agenda(),
                  _ => _columns(),
                },
              ),
              if (e != null)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: PlanEditor(
                        key: ValueKey(x.sel), item: e, day: x.selDay),
                  ),
                ),
            ]),
          ),
          if (_arrange) SizedBox(width: 220, child: _arrangePane()),
        ]),
      ),
      const SizedBox(height: 10),
      _footer(),
    ]);
  }

  Widget _header() {
    final wide = MediaQuery.sizeOf(context).width > 860;
    return Row(children: [
      IconBtn(I.prevDay, 'Earlier', () => shift(-1), bare: true),
      IconBtn(I.nextDay, 'Later', () => shift(1), bare: true),
      const SizedBox(width: 8),
      Expanded(
          child: Text(_heading,
              style: T.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      if (wide && (mode == CalMode.days || mode == CalMode.month)) ...[
        IconBtn(
            I.min,
            mode == CalMode.days ? 'Fewer days' : 'Fewer weeks',
            mode == CalMode.days
                ? (_n > 2 ? () => setState(() => _n--) : null)
                : (_weeks > 1 ? () => setState(() => _weeks--) : null),
            bare: true,
            size: 16),
        Text('${mode == CalMode.days ? _n : _weeks}', style: T.digits(18)),
        IconBtn(
            I.plus,
            mode == CalMode.days ? 'More days' : 'More weeks',
            mode == CalMode.days
                ? (_n < 6 ? () => setState(() => _n++) : null)
                : (_weeks < 6 ? () => setState(() => _weeks++) : null),
            bare: true,
            size: 16),
        const SizedBox(width: 8),
      ],
      ViewSwitch(const [
        (I.lines, 'Day'),
        (I.columns, 'Days'),
        (I.week, 'Week'),
        (I.calendar, 'Month'),
        (I.grid, 'Year'),
        (I.list, 'Agenda'),
      ], mode.index, setMode),
      const SizedBox(width: 8),
      IconBtn(I.target, 'Today', today),
      if (wide) ...[
        const SizedBox(width: 8),
        IconBtn(I.sidebar, 'Arrange tasks',
            () => setState(() => _arrange = !_arrange), on: _arrange),
        const SizedBox(width: 8),
        IconBtn(I.tune, 'View options', _options),
      ],
      const SizedBox(width: 8),
      IconBtn(I.plus, 'New task', () => _addAt(_at, 9 * 60),
          fill: T.accent, color: T.ink),
    ]);
  }

  Future<void> _options() => box<void>(
        context,
        'View options',
        PlanScope(
          ctx: x,
          child: StatefulBuilder(builder: (context, set) {
            final p = PlanScope.of(context).doc.prefs;
            void put(Map<String, Object?> v) => x.run({'op': 'prefs', 'v': v});
            Widget sw(String text, bool v, String key) => SizedBox(
                height: 40,
                child: Row(children: [
                  Expanded(child: Text(text, style: T.body)),
                  Sw(text, v, (b) => put({key: b})),
                ]));
            Widget menu<V>(String text, String now, List<MenuLine<V>> items,
                    ValueChanged<V> f) =>
                SoftMenu<V>(
                  tip: text,
                  items: () => items,
                  onPick: f,
                  child: SizedBox(
                      height: 40,
                      child: Row(children: [
                        Expanded(child: Text(text, style: T.body)),
                        Text(now, style: T.small.copyWith(color: T.accent)),
                        const SizedBox(width: 8),
                        Ic(I.chev, size: 13, color: T.dim),
                      ])),
                );
            return SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                menu(
                    'Colour by',
                    const {'kind': 'Kind', 'list': 'List', 'priority': 'Priority', 'tag': 'Tag'}[p.colour]!,
                    const [
                      MenuLine('kind', 'Kind'),
                      MenuLine('list', 'List'),
                      MenuLine('priority', 'Priority'),
                      MenuLine('tag', 'Tag'),
                    ],
                    (String v) => put({'colour': v})),
                menu('Week starts on', dayNames[p.weekStart], const [
                  MenuLine(0, 'Monday'),
                  MenuLine(5, 'Saturday'),
                  MenuLine(6, 'Sunday'),
                ], (int v) => put({'weekStart': v})),
                menu(
                    'Day runs',
                    '${p.dayFrom}:00 to ${p.dayTo}:00',
                    const [
                      MenuLine((0, 24), 'All 24 hours'),
                      MenuLine((6, 24), '6:00 to midnight'),
                      MenuLine((7, 21), '7:00 to 21:00'),
                      MenuLine((8, 18), '8:00 to 18:00'),
                    ],
                    ((int, int) v) => put({'dayFrom': v.$1, 'dayTo': v.$2})),
                sw('Weekends', p.weekends, 'weekends'),
                sw('Week numbers', p.weekNumbers, 'weekNumbers'),
                sw('Finished tasks', p.showDone, 'showDone'),
                sw('Habits', p.showHabits, 'showHabits'),
                sw('Focus records', p.showFocus, 'showFocus'),
                sw('Countdowns', p.showCounts, 'showCounts'),
                sw('Move what is undone to today', p.rollOver, 'rollOver'),
              ]),
            );
          }),
        ),
        width: 360,
      );

  Widget _footer() => Row(children: [
        SizedBox(
          width: 240,
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter): _addQuick,
            },
            child: Field(_quick, 'Dentist fri 3pm', focusNode: widget.quickFocus),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final i in doc.tray.take(30))
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Draggable<PlanItem>(
                    data: i,
                    feedback: Material(
                        color: Colors.transparent,
                        child: Btn('${i.emoji} ${i.title}'.trim(), () {})),
                    child: Tip(
                      message: 'Drag onto a day, or click',
                      child: Btn('${i.emoji} ${i.title}'.trim(), () => x.select(i)),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        for (final k in editKinds)
          IconBtn(
              planLook[k]!.$3,
              '${_off.contains(k) ? 'Show' : 'Hide'} ${planNames[k]!.toLowerCase()}',
              () => setState(() => _off.remove(k) ? null : _off.add(k)),
              bare: true,
              tipBelow: false,
              color: _off.contains(k)
                  ? T.faint
                  : T.skin.dark
                      ? Color.lerp(planLook[k]!.$1, Colors.white, .35)
                      : readable(planLook[k]!.$1, T.skin)),
      ]);

  /// Open tasks with no date, and overdue ones, to drag onto a day.
  Widget _arrangePane() {
    final late = [
      for (final i in doc.items)
        if (isLate(i, _today) && i.cal.isEmpty) i,
    ];
    Widget line(PlanItem i) => Draggable<PlanItem>(
          data: i,
          feedback: Material(
              color: Colors.transparent, child: Btn(i.title, () {})),
          child: Line(
              title: '${i.emoji} ${i.title}'.trim(), onTap: () => x.select(i)),
        );
    return Container(
      margin: const EdgeInsets.only(left: 10),
      padding: const EdgeInsets.all(8),
      decoration:
          BoxDecoration(color: T.raised, borderRadius: BorderRadius.circular(16)),
      child: ListView(children: [
        if (late.isNotEmpty)
          Padding(
              padding: const EdgeInsets.all(8),
              child: Text('Overdue', style: T.small.copyWith(color: T.danger))),
        for (final i in late) line(i),
        Padding(
            padding: const EdgeInsets.all(8),
            child: Text('No date', style: T.small)),
        for (final i in doc.unplanned) line(i),
        if (doc.unplanned.isEmpty)
          Padding(
              padding: const EdgeInsets.all(8),
              child: Text('Everything has a date.', style: T.small)),
      ]),
    );
  }

  // ------------------------------------------------------------------ columns

  Widget _columns() {
    final cols = _cols;
    final hours = p.dayTo - p.dayFrom;
    return LayoutBuilder(builder: (context, box) {
      const gutter = 44.0;
      final colW = (box.maxWidth - gutter) / cols.length;
      return Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: gutter,
              child: p.weekNumbers
                  ? Text('W${weekNumber(cols.first)}',
                      style: T.digits(13, color: T.dim))
                  : null),
          for (final d in cols)
            SizedBox(width: colW, child: _columnHead(d, cols)),
        ]),
        const SizedBox(height: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SingleChildScrollView(
              controller: _hours,
              child: SizedBox(
                height: hours * hourH,
                child: Stack(children: [
                  for (var h = p.dayFrom + 1; h < p.dayTo; h++)
                    Positioned(
                        left: 0,
                        top: h * hourH - _top - 8,
                        child: Text(clock(h * 60),
                            style: T.digits(12, color: T.dim))),
                  for (final (k, d) in cols.indexed)
                    Positioned(
                      left: gutter + k * colW + 3,
                      width: colW - 6,
                      top: 0,
                      bottom: 0,
                      child: _column(d, colW - 6, k, cols),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ]);
    });
  }

  Widget _columnHead(int d, List<int> cols) {
    final all = _on(d).where((i) => !i.timed && i.kind != PlanKind.habit).toList();
    final now = d == _today;
    return DragTarget<PlanItem>(
      onAcceptWithDetails: (e) =>
          _move(e.data, e.data.due(_today) ?? d, d, null),
      builder: (context, over, _) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
            color: over.isEmpty ? null : T.hover,
            borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => _go(CalMode.day, d),
            onDoubleTap: null,
            onSecondaryTap: () => _addAt(d, null),
            child: Row(children: [
              Text('${dateOf(d).day}',
                  style: T.digits(26, color: now ? T.accent : T.text)),
              const SizedBox(width: 8),
              Flexible(
                  child: Text(dayNames[weekdayOf(d)],
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      style:
                          T.body.copyWith(color: now ? T.accent : T.dim))),
            ]),
          ),
          for (final i in all.take(2)) _strip(i, d, first: d == cols.first),
          if (all.length > 2)
            InkWell(
                onTap: () => _go(CalMode.day, d),
                child: Text('${all.length - 2} more', style: T.small)),
          if (p.showHabits && doc.habits.isNotEmpty && !_off.contains(PlanKind.habit))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 4, children: [
                for (final h in doc.habits)
                  if (h.on(d) && !h.timed) _habitDot(h, d),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _habitDot(PlanItem h, int d) {
    final done = h.done.contains(d);
    return Tip(
      message: done ? '${h.title}, done' : h.title,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        checked: done,
        label: h.title,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => x.run({'op': 'tick', 'id': h.id, 'day': d}),
          onSecondaryTap: () => x.select(h, d),
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? T.calm.withValues(alpha: .25) : T.raised,
                border: Border.all(
                    color: done ? T.calm : Colors.transparent, width: 1.5)),
            child: Opacity(
                opacity: done ? 1 : .55,
                child: Text(h.emoji, style: const TextStyle(fontSize: 13))),
          ),
        ),
      ),
    );
  }

  Widget _strip(PlanItem i, int d, {bool first = false}) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: _block(i, d, 24, single: true),
      );

  Widget _column(int d, double w, int index, List<int> cols) {
    final items = _on(d).where((i) => i.timed).toList();
    final lane = lanes(items);
    final away = _on(d).any((i) => i.kind == PlanKind.ooo);
    final now = x.now;
    final mins = now.hour * 60 + now.minute;
    final focus = p.showFocus ? [for (final r in doc.focus) if (r.day == d) r] : const <FocusRecord>[];
    return DragTarget<PlanItem>(
      onAcceptWithDetails: (e) {
        final b = _colKeys[d]?.currentContext?.findRenderObject();
        if (b is! RenderBox) return;
        final y = b.globalToLocal(e.offset).dy;
        unawaited(_move(e.data, e.data.due(_today) ?? d, d,
            _snap((y + _top) / hourH * 60)));
      },
      builder: (context, over, _) => GestureDetector(
        key: _colKeys.putIfAbsent(d, GlobalKey.new),
        behavior: HitTestBehavior.opaque,
        supportedDevices: dragDevices,
        onTapUp: (e) => _emptyTap(d, e.localPosition.dy),
        onVerticalDragStart: (e) => setState(() => _draw = (d, e.localPosition.dy, e.localPosition.dy)),
        onVerticalDragUpdate: (e) => setState(() => _draw = (d, _draw!.$2, e.localPosition.dy)),
        onVerticalDragEnd: (_) {
          final (day, a, b) = _draw!;
          setState(() => _draw = null);
          if ((a - b).abs() < 12) return;
          final s = _snap((min(a, b) + _top) / hourH * 60);
          final e = _snap((max(a, b) + _top) / hourH * 60);
          _addAt(day, s, len: max(15, e - s));
        },
        child: CustomPaint(
          painter: _HoursPainter(
              away: away,
              over: over.isNotEmpty,
              hours: p.dayTo - p.dayFrom,
              ground: T.cell,
              lit: T.hover,
              line: T.line),
          child: Stack(clipBehavior: Clip.none, children: [
            for (final r in focus)
              Positioned(
                right: 0,
                width: 5,
                top: _y(DateTime.fromMillisecondsSinceEpoch(r.start)) - _top,
                height: max(4, r.minutes / 60 * hourH),
                child: Tip(
                    message: 'Focus, ${minutesText(r.minutes)} ${r.title}',
                    child: Container(
                        decoration: BoxDecoration(
                            color: T.calm,
                            borderRadius: BorderRadius.circular(3)))),
              ),
            if (_draw != null && _draw!.$1 == d)
              Positioned(
                left: 2,
                right: 2,
                top: min(_draw!.$2, _draw!.$3),
                height: max(4, (_draw!.$2 - _draw!.$3).abs()),
                child: Container(
                    decoration: BoxDecoration(
                        color: T.accent.withValues(alpha: .35),
                        borderRadius: BorderRadius.circular(8))),
              ),
            for (final i in items)
              if (i.start! < p.dayTo * 60 && i.start! + i.len > p.dayFrom * 60)
                Positioned(
                  left: 2 + (w - 4) * lane[i]!.$1 / lane[i]!.$2,
                  width: (w - 4) / lane[i]!.$2 - 1,
                  top: max(0, i.start! / 60 * hourH - _top) + 1,
                  height: max(24, i.len / 60 * hourH - 2),
                  child: doc.readOnly(i)
                      ? _block(i, d, max(24, i.len / 60 * hourH - 2))
                      : _Movable(
                          onMove: (dx, dy) {
                            final step = (dx / (w + 6)).round();
                            final to = (index + step).clamp(0, cols.length - 1);
                            final start = _snap(i.start! + dy / hourH * 60);
                            if (cols[to] == d && start == i.start) return;
                            unawaited(_move(i, d, cols[to], start));
                          },
                          onResize: (dy) => x.run({
                            'op': 'move',
                            'id': i.id,
                            'start': i.start,
                            'len': max(15, ((i.len + dy / hourH * 60) / 15).round() * 15),
                          }),
                          child: _block(i, d, max(24, i.len / 60 * hourH - 2)),
                        ),
                ),
            if (d == _today)
              Positioned(
                left: 0,
                right: 0,
                top: mins / 60 * hourH - _top - 1,
                child: IgnorePointer(
                  child: Row(children: [
                    Led(color: T.accent),
                    Expanded(child: Container(height: 2, color: T.accent)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  (int, double, double)? _draw;
  double _y(DateTime t) => (t.hour * 60 + t.minute) / 60 * hourH;

  DateTime _tapAt = DateTime(0);
  Offset _tapSpot = Offset.zero;

  // Two quick clicks add here. A double-tap recogniser would make every
  // single click on a block wait for it.
  void _emptyTap(int d, double y) {
    final t = DateTime.now(), spot = Offset(d.toDouble(), y);
    final twice = t.difference(_tapAt) < const Duration(milliseconds: 400) &&
        spot.dx == _tapSpot.dx &&
        (spot.dy - _tapSpot.dy).abs() < 8;
    _tapAt = twice ? DateTime(0) : t;
    _tapSpot = spot;
    if (twice) {
      _addAt(d, _snap((y + _top) / hourH * 60));
    } else if (x.sel != null) {
      x.select(null);
    }
  }

  final _colKeys = <int, GlobalKey>{};

  int _snap(double m) => ((m / 15).round() * 15).clamp(0, 1425);

  Widget _block(PlanItem i, int d, double h, {bool single = false}) {
    final (bg0, fg0) = _look(i);
    final done = i.isDone(d);
    final bg = done ? T.hover : bg0;
    final fg = done ? T.dim : fg0;
    return Semantics(
      button: true,
      label: '${planNames[i.kind]}: ${i.title}'
          '${i.timed ? ', ${clock(i.start!)}' : ''}${done ? ', done' : ''}',
      excludeSemantics: true,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: i.id == x.sel
                ? BorderSide(color: T.text, width: 2)
                : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => x.select(i, d),
          onSecondaryTapUp: doc.readOnly(i)
              ? null
              : (e) async {
                  final v = await menuAt(
                      context, e.globalPosition, taskMenu(i, _today));
                  if (v != null && mounted) {
                    await runTaskMenu(context, x, i, v, d);
                  }
                },
          child: Container(
            height: single ? 24 : null,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Column(
                mainAxisAlignment: h < 40
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${i.emoji} ${i.title}'.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.small.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          decoration:
                              done ? TextDecoration.lineThrough : null)),
                  if (!single && h >= 44)
                    Text(clock(i.start!),
                        maxLines: 1,
                        softWrap: false,
                        style: T.digits(12, color: fg)),
                ]),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------- day

  Widget _dayView() {
    final items =
        _on(_at).where((i) => i.kind != PlanKind.habit || i.timed).toList();
    return LayoutBuilder(builder: (context, box) {
      final list = items.isEmpty
          ? const Empty('Nothing planned. Type below to add something.')
          : ListView(children: [for (final i in items) _line(i, _at)]);
      if (box.maxWidth < 520) return list;
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 280,
          child: ListView(children: [
            _miniMonth(),
            const SizedBox(height: 14),
            _balance(),
            if (p.showHabits)
              for (final h in doc.habits) _habitRow(h),
          ]),
        ),
        const SizedBox(width: 24),
        Expanded(child: list),
      ]);
    });
  }

  Widget _line(PlanItem i, int d) {
    final (bg, fg0) = _look(i);
    final done = i.isDone(d);
    final fg = done ? T.dim : fg0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        SizedBox(
            width: 56,
            child: Text(i.timed ? clock(i.start!) : '',
                style: T.digits(15, color: T.dim))),
        Expanded(
          child: Material(
            color: done ? T.hover : bg,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => x.select(i, d),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(children: [
                  SizedBox(
                      width: 30,
                      child: Text(i.emoji,
                          style: const TextStyle(fontSize: 18))),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(i.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.strong.copyWith(
                                  color: fg,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null)),
                          Text(
                              [
                                planNames[i.kind]!,
                                if (i.timed) '${i.len} min',
                                if (i.place.isNotEmpty) i.place,
                                if (done) 'done',
                              ].join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.small.copyWith(color: fg)),
                        ]),
                  ),
                  Ic(planLook[i.kind]!.$3, color: fg, size: 18),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _agenda() {
    final days = <(int, List<PlanItem>)>[];
    for (var d = _at; d < _at + 60; d++) {
      final l = _on(d).where((i) => i.kind != PlanKind.habit || i.timed).toList();
      if (l.isNotEmpty || d == _today) days.add((d, l));
    }
    return ListView(children: [
      for (final (d, l) in days) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 6),
          child: Row(children: [
            Text('${dateOf(d).day}',
                style: T.digits(24, color: d == _today ? T.accent : T.text)),
            const SizedBox(width: 8),
            Text(
                '${dayNames[weekdayOf(d)]}, ${monthNames[dateOf(d).month - 1]}',
                style: T.small),
          ]),
        ),
        for (final i in l) _line(i, d),
        if (l.isEmpty) Text('Nothing today.', style: T.small),
      ],
    ]);
  }

  Widget _miniMonth() {
    final start = monthStart(_at), m = dateOf(_at).month;
    final s = start - (weekdayOf(start) - p.weekStart) % 7;
    return Column(children: [
      Row(children: [
        for (var k = 0; k < 7; k++)
          Expanded(
              child: Center(
                  child: Text(dayNames[(p.weekStart + k) % 7], style: T.small))),
      ]),
      for (var w = 0; w < 6; w++)
        Row(children: [
          for (var d = s + w * 7; d < s + w * 7 + 7; d++)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _at = d),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: d == _today ? T.accent : null,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        width: 2,
                        color: d == _at ? T.text : Colors.transparent),
                  ),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${dateOf(d).day}',
                            style: T.digits(14,
                                color: d == _today
                                    ? T.ink
                                    : dateOf(d).month == m
                                        ? T.text
                                        : T.faint)),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _on(d).any(
                                      (i) => i.kind != PlanKind.habit)
                                  ? (d == _today ? T.ink : T.accent)
                                  : Colors.transparent),
                        ),
                      ]),
                ),
              ),
            ),
        ]),
    ]);
  }

  /// How the day's hours are shared out, against an eight hour day.
  Widget _balance() {
    final by = <PlanKind, int>{};
    for (final i in _on(_at)) {
      if (i.timed) by[i.kind] = (by[i.kind] ?? 0) + i.len;
    }
    final used = by.values.fold(0, (a, b) => a + b);
    return Tip(
      message: used == 0
          ? 'No hours planned'
          : by.entries
              .map((e) =>
                  '${planNames[e.key]} ${(e.value / 60).toStringAsFixed(1)} h')
              .join(', '),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final e in by.entries)
              Expanded(
                  flex: e.value, child: ColoredBox(color: planLook[e.key]!.$1)),
            if (used < 480)
              Expanded(flex: 480 - used, child: ColoredBox(color: T.raised)),
          ]),
        ),
      ),
    );
  }

  Widget _habitRow(PlanItem h) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          _habitDot(h, _at),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: () => x.select(h, _at),
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: h.title, style: T.body),
                    TextSpan(text: '  ${h.streak(_today)} days', style: T.small),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          ),
          for (var d = _today - 6; d <= _today; d++)
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(left: 3),
              decoration: BoxDecoration(
                  color: h.done.contains(d) ? T.calm : T.raised,
                  borderRadius: BorderRadius.circular(2)),
            ),
        ]),
      );

  // ------------------------------------------------------------ month and year

  Widget _monthView() {
    final m = dateOf(_at).month;
    final start = _weeks < 6 ? _at : monthStart(_at);
    final s = start - (weekdayOf(start) - p.weekStart) % 7;
    final heads = [
      for (var k = 0; k < 7; k++)
        if (p.weekends || (p.weekStart + k) % 7 < 5) (p.weekStart + k) % 7,
    ];
    return Column(children: [
      Row(children: [
        if (p.weekNumbers) const SizedBox(width: 26),
        for (final k in heads)
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 4),
                  child: Text(dayNames[k], style: T.small))),
      ]),
      for (var w = 0; w < _weeks; w++)
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (p.weekNumbers)
              SizedBox(
                  width: 26,
                  child: Align(
                      alignment: Alignment.topCenter,
                      child: Text('${weekNumber(s + w * 7)}',
                          style: T.digits(12, color: T.faint)))),
            for (var d = s + w * 7; d < s + w * 7 + 7; d++)
              if (p.weekends || weekdayOf(d) < 5)
                Expanded(
                    child: _monthCell(d, _weeks < 6 || dateOf(d).month == m)),
          ]),
        ),
    ]);
  }

  Widget _monthCell(int d, bool inside) => DragTarget<PlanItem>(
        onAcceptWithDetails: (e) => _move(
            e.data, e.data.due(_today) ?? d, d, null, keepTime: true),
        builder: (context, over, _) => Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            color: over.isNotEmpty ? T.hover : inside ? T.cell : T.cellOut,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: d == _today
                    ? BorderSide(color: T.accent, width: 2)
                    : BorderSide.none),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _go(CalMode.day, d),
              onSecondaryTap: () => _addAt(d, null),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 3, 6, 2),
                child: LayoutBuilder(builder: (context, box) {
                  final list = _on(d)
                      .where((i) => i.kind != PlanKind.habit || i.timed)
                      .toList();
                  final fit = max(0, ((box.maxHeight - 22) / 23).floor());
                  final shown = list.length > fit ? max(0, fit - 1) : fit;
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${dateOf(d).day}',
                            style: T.digits(15,
                                color: inside ? T.text : T.faint)),
                        for (final i in list.take(shown))
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: SizedBox(
                              height: 20,
                              child: doc.readOnly(i)
                                  ? _block(i, d, 20)
                                  : Draggable<PlanItem>(
                                      data: i,
                                      feedback: Material(
                                          color: Colors.transparent,
                                          child: Btn(i.title, () {})),
                                      child: _block(i, d, 20)),
                            ),
                          ),
                        if (list.length > shown && fit > 0)
                          Text('${list.length - shown} more',
                              style: T.small.copyWith(height: 1.2)),
                      ]);
                }),
              ),
            ),
          ),
        ),
      );

  Widget _yearView() {
    final y = dateOf(_at).year;
    final heat = [
      T.raised,
      for (final k in [.35, .55, .78, 1.0]) Color.lerp(T.raised, T.accent, k)!,
    ];
    return LayoutBuilder(
        builder: (context, box) => GridView.count(
              crossAxisCount: 4,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              // Twelve months fill the window, and scroll when it is small.
              childAspectRatio: ((box.maxWidth - 36) / 4) /
                  max(130, (box.maxHeight - 24) / 3),
              children: [
                for (var m = 1; m <= 12; m++)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    hoverColor: T.raised,
                    onTap: () => _go(CalMode.month, dayOf(DateTime.utc(y, m))),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(monthNames[m - 1], style: T.strong),
                            const SizedBox(height: 6),
                            Expanded(
                              child: CustomPaint(
                                  size: Size.infinite,
                                  painter: _HeatPainter(
                                      dayOf(DateTime.utc(y, m)),
                                      daysInMonth(y, m),
                                      (d) => min(
                                          4,
                                          _on(d)
                                              .where((i) =>
                                                  i.kind != PlanKind.habit)
                                              .length),
                                      heat,
                                      _today,
                                      T.text)),
                            ),
                          ]),
                    ),
                  ),
              ],
            ));
  }
}

/// The ISO week a day belongs to.
int weekNumber(int day) {
  final thursday = dateOf(day - weekdayOf(day) + 3);
  final first = dayOf(DateTime.utc(thursday.year, 1, 1));
  return (dayOf(thursday) - first) ~/ 7 + 1;
}

class _HoursPainter extends CustomPainter {
  const _HoursPainter(
      {required this.away,
      required this.over,
      required this.hours,
      required this.ground,
      required this.lit,
      required this.line});
  final bool away, over;
  final int hours;
  final Color ground, lit, line;

  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(10));
    canvas.save();
    canvas.clipRRect(r);
    canvas.drawRect(Offset.zero & s, Paint()..color = over ? lit : ground);
    final p = Paint()..color = line.withValues(alpha: line.a * .6);
    for (var h = 1; h < hours; h++) {
      final y = h * s.height / hours;
      canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
    if (away) {
      final stripe = Paint()
        ..color = const Color(0x3D8A7AB0)
        ..strokeWidth = 5;
      for (var x = -s.height; x < s.width; x += 18) {
        canvas.drawLine(Offset(x, s.height), Offset(x + s.height, 0), stripe);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HoursPainter o) =>
      o.away != away || o.over != over || o.hours != hours || o.ground != ground;
}

class _HeatPainter extends CustomPainter {
  const _HeatPainter(
      this.first, this.days, this.level, this.heat, this.today, this.ring);
  final int first, days, today;
  final int Function(int d) level;
  final List<Color> heat;
  final Color ring;

  @override
  void paint(Canvas canvas, Size s) {
    final cell = min(s.width / 7, s.height / 6);
    for (var i = 0; i < days; i++) {
      final at = weekdayOf(first) + i;
      final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(at % 7 * cell, at ~/ 7 * cell, cell - 3, cell - 3),
          const Radius.circular(4));
      canvas.drawRRect(r, Paint()..color = heat[level(first + i)]);
      if (first + i == today) {
        canvas.drawRRect(
            r,
            Paint()
              ..color = ring
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5);
      }
    }
  }

  @override
  bool shouldRepaint(_HeatPainter o) => true;
}

/// Drag to move, drag the lower edge to change the length.
class _Movable extends StatefulWidget {
  const _Movable(
      {required this.onMove, required this.onResize, required this.child});
  final void Function(double dx, double dy) onMove;
  final ValueChanged<double> onResize;
  final Widget child;

  @override
  State<_Movable> createState() => _MovableState();
}

class _MovableState extends State<_Movable> {
  Offset _by = Offset.zero;
  double _grow = 0;

  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: _by,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            bottom: -_grow,
            child: GestureDetector(
              supportedDevices: dragDevices,
              onPanUpdate: (e) => setState(() => _by += e.delta),
              onPanEnd: (_) {
                final by = _by;
                setState(() => _by = Offset.zero);
                widget.onMove(by.dx, by.dy);
              },
              onPanCancel: () => setState(() => _by = Offset.zero),
              child: widget.child,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 7,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeUpDown,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                supportedDevices: dragDevices,
                onVerticalDragUpdate: (e) =>
                    setState(() => _grow += e.delta.dy),
                onVerticalDragEnd: (_) {
                  final g = _grow;
                  setState(() => _grow = 0);
                  widget.onResize(g);
                },
              ),
            ),
          ),
        ]),
      );
}
