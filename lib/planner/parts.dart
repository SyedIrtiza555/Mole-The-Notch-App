import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../core/ui.dart';
import '../modules/planner_doc.dart';
import 'ctx.dart';

/// One line of a menu.
class MenuLine<V> {
  const MenuLine(
    this.value,
    this.label, {
    this.icon,
    this.color,
    this.on = false,
    this.line = false,
  });
  final V value;
  final String label;
  final IcData? icon;
  final Color? color;
  final bool on, line;
}

PopupMenuEntry<V> _entry<V>(MenuLine<V> l) => l.line
    ? const PopupMenuDivider(height: 8) as PopupMenuEntry<V>
    : PopupMenuItem<V>(
        value: l.value,
        height: 38,
        child: Row(
          children: [
            if (l.icon != null) ...[
              Ic(l.icon!, size: 18, color: l.color ?? T.dim),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                l.label,
                style: T.body.copyWith(
                  color: l.color == T.danger ? T.danger : T.text,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (l.on) Ic(I.check, size: 16, color: T.accent),
          ],
        ),
      );

/// Anything that opens a menu when clicked.
class SoftMenu<V> extends StatelessWidget {
  const SoftMenu({
    super.key,
    required this.tip,
    required this.items,
    required this.onPick,
    required this.child,
  });
  final String tip;
  final List<MenuLine<V>> Function() items;
  final ValueChanged<V> onPick;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopupMenuButton<V>(
    tooltip: tip,
    color: T.hover.withAlpha(255),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: T.line),
    ),
    constraints: const BoxConstraints(minWidth: 180, maxWidth: 300),
    onSelected: onPick,
    itemBuilder: (_) => [for (final l in items()) _entry(l)],
    child: child,
  );
}

Future<V?> menuAt<V>(
  BuildContext context,
  Offset at,
  List<MenuLine<V>> items,
) => showMenu<V>(
  context: context,
  color: T.hover.withAlpha(255),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
    side: BorderSide(color: T.line),
  ),
  constraints: const BoxConstraints(minWidth: 180, maxWidth: 300),
  position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx + 1, at.dy + 1),
  items: [for (final l in items) _entry(l)],
);

/// A box in the middle of the window.
Future<R?> box<R>(
  BuildContext context,
  String title,
  Widget child, {
  double width = 380,
  List<Widget> actions = const [],
}) => showFDialog<R>(
  context: context,
  builder: (context, style, animation) => FDialog(
    animation: animation,
    constraints: BoxConstraints(
      minWidth: 280,
      maxWidth: width,
      maxHeight: MediaQuery.sizeOf(context).height - 60,
    ),
    // Text fields and menus inside still need a Material ancestor.
    builder: (context, style) => Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: T.title)),
                IconBtn(I.x, 'Close', () => Navigator.pop(context), bare: true),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(child: child),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: 8,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    ),
  ),
);

/// Asks for a line of text.
Future<String?> askText(
  BuildContext context,
  String title, {
  String value = '',
  String hint = '',
}) {
  final c = TextEditingController(text: value);
  return box<String>(
    context,
    title,
    TextField(
      controller: c,
      autofocus: true,
      style: T.body,
      cursorColor: T.accent,
      onSubmitted: (v) => Navigator.pop(context, v.trim()),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: T.small,
        filled: true,
        fillColor: T.well,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    actions: [
      IconBtn(
        I.check,
        'Done',
        () => Navigator.pop(context, c.text.trim()),
        fill: T.accent,
        color: T.ink,
      ),
    ],
  );
}

/// The round mark that finishes a task; its ring is the priority.
class TickBox extends StatelessWidget {
  const TickBox(
    this.item,
    this.onTap, {
    super.key,
    this.done = false,
    this.size = 20,
  });
  final PlanItem item;
  final VoidCallback onTap;
  final bool done;
  final double size;

  @override
  Widget build(BuildContext context) {
    final wont = item.wont;
    final c = priorityColor(item.priority);
    return Semantics(
      checked: done || wont,
      button: true,
      label: done ? 'Mark ${item.title} not done' : 'Complete ${item.title}',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: item.kind == PlanKind.task
                  ? BoxShape.rectangle
                  : BoxShape.circle,
              borderRadius: item.kind == PlanKind.task
                  ? BorderRadius.circular(6)
                  : null,
              color: done
                  ? T.faint
                  : item.priority > 0
                  ? c.withValues(alpha: .18)
                  : null,
              border: done
                  ? null
                  : Border.all(
                      color: item.priority > 0 ? c : T.dim,
                      width: 1.6,
                    ),
            ),
            child: done
                ? Ic(I.check, size: size * .7, color: T.smoke.withAlpha(255))
                : wont
                ? Ic(I.x, size: size * .6, color: T.dim)
                : null,
          ),
        ),
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip(this.name, {super.key, this.onTap, this.onRemove});
  final String name;
  final VoidCallback? onTap, onRemove;

  @override
  Widget build(BuildContext context) {
    final t = PlanScope.of(context).doc.tagByName(name);
    final c = hueColor(t?.hue ?? 7);
    return Material(
      color: c.withValues(alpha: T.skin.dark ? .18 : .22),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, style: T.small.copyWith(color: hueText(t?.hue ?? 7))),
              if (onRemove != null) ...[
                const SizedBox(width: 2),
                InkWell(
                  onTap: onRemove,
                  child: Semantics(
                    button: true,
                    label: 'Remove tag $name',
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Ic(I.x, size: 11, color: hueText(t?.hue ?? 7)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Eleven colours in a row.
class HuePick extends StatelessWidget {
  const HuePick(this.hue, this.onPick, {super.key});
  final int hue;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (var h = 0; h < planHues.length; h++)
        Semantics(
          button: true,
          selected: h == hue,
          label: 'Colour ${h + 1}',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => onPick(h),
            child: Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  width: 2,
                  color: h == hue ? T.text : Colors.transparent,
                ),
              ),
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hueColor(h),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

const emojiChoices = [
  '✨', '🎯', '📞', '🍽️', '🏃', '🎁', '✈️', '💡', '👥', '🧾', //
  '📖', '💧', '🎂', '🦷', '🏋️', '🎨', '🚀', '🏠', '💼', '🌴',
  '🛒', '💊', '🧹', '🎵', '📷', '🐾', '🌱', '💻', '📚', '❤️',
];

Future<String?> pickEmoji(BuildContext context) {
  final c = TextEditingController();
  return box<String>(
    context,
    'Emoji',
    Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          children: [
            for (final e in emojiChoices)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.pop(context, e),
                child: SizedBox.square(
                  dimension: 44,
                  child: Center(
                    child: Text(e, style: const TextStyle(fontSize: 20)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: c,
          maxLength: 8,
          style: T.body,
          cursorColor: T.accent,
          decoration: InputDecoration(
            counterText: '',
            isDense: true,
            hintText: 'Any emoji',
            hintStyle: T.small,
          ),
          onSubmitted: (v) => Navigator.pop(context, v.trim()),
        ),
      ],
    ),
    width: 340,
    actions: [IconBtn(I.x, 'No emoji', () => Navigator.pop(context, ''))],
  );
}

// -------------------------------------------------------------------- pickers

/// Today, tomorrow, next week, no date, or a day from the calendar.
Future<(int?,)?> pickDay(BuildContext context, int? day, int today) =>
    box<(int?,)>(context, 'When', _DayPick(day, today), width: 320);

class _DayPick extends StatefulWidget {
  const _DayPick(this.day, this.today);
  final int? day;
  final int today;

  @override
  State<_DayPick> createState() => _DayPickState();
}

class _DayPickState extends State<_DayPick> {
  late int _month = monthStart(widget.day ?? widget.today);

  @override
  Widget build(BuildContext context) {
    final t = widget.today;
    void go(int? d) => Navigator.pop(context, (d,));
    final m = dateOf(_month);
    final s = _month - weekdayOf(_month);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final (icon, label, d) in <(IcData, String, int?)>[
              (I.sun, 'Today', t),
              (I.arrow, 'Tomorrow', t + 1),
              (I.week, 'Next Monday', t - weekdayOf(t) + 7),
              (I.calendar, 'Next month', addMonths(t, 1)),
              (I.x, 'No date', null),
            ])
              IconBtn(
                icon,
                label,
                () => go(d),
                on: widget.day == d && d != null,
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            IconBtn(
              I.prevDay,
              'Earlier',
              () => setState(() => _month = addMonths(_month, -1)),
              bare: true,
            ),
            Expanded(
              child: Center(
                child: Text(
                  '${monthNames[m.month - 1]} ${m.year}',
                  style: T.strong,
                ),
              ),
            ),
            IconBtn(
              I.nextDay,
              'Later',
              () => setState(() => _month = addMonths(_month, 1)),
              bare: true,
            ),
          ],
        ),
        Row(
          children: [
            for (final n in dayNames)
              Expanded(
                child: Center(child: Text(n[0], style: T.small)),
              ),
          ],
        ),
        for (var w = 0; w < 6; w++)
          Row(
            children: [
              for (var d = s + w * 7; d < s + w * 7 + 7; d++)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => go(d),
                    child: Container(
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: d == widget.day ? T.accent : null,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: d == t ? T.accent : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        '${dateOf(d).day}',
                        style: T.digits(
                          14,
                          color: d == widget.day
                              ? T.ink
                              : dateOf(d).month == m.month
                              ? T.text
                              : T.faint,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

Future<int?> pickTime(BuildContext context, int minutes) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}

/// Every choice a repeat can have.
Future<Rule?> pickRepeat(BuildContext context, Rule rule, int from) =>
    box<Rule>(context, 'Repeat', _RepeatPick(rule, from), width: 420);

class _RepeatPick extends StatefulWidget {
  const _RepeatPick(this.rule, this.from);
  final Rule rule;
  final int from;

  @override
  State<_RepeatPick> createState() => _RepeatPickState();
}

class _RepeatPickState extends State<_RepeatPick> {
  late Rule r = widget.rule;
  bool _more = false;

  @override
  void initState() {
    super.initState();
    _more = r.preset == Repeat.custom;
  }

  void _set(Rule v) => setState(() => r = v);

  @override
  Widget build(BuildContext context) {
    final from = widget.from;
    final d = dateOf(from);
    final nth = (d.day - 1) ~/ 7 + 1;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (p, label) in const [
                (Repeat.none, 'Never'),
                (Repeat.daily, 'Daily'),
                (Repeat.weekdays, 'Weekdays'),
                (Repeat.weekly, 'Weekly'),
                (Repeat.monthly, 'Monthly'),
                (Repeat.yearly, 'Yearly'),
              ])
                Btn(
                  label,
                  () => _set(Rule.of(p).copy(skip: r.skip)),
                  on: r.preset == p,
                ),
              Btn(
                'Custom',
                () => setState(() => _more = !_more),
                on: r.preset == Repeat.custom,
              ),
            ],
          ),
          if (_more) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Text('Every', style: T.body),
                const SizedBox(width: 8),
                IconBtn(
                  I.min,
                  'Less often',
                  r.every > 1 ? () => _set(r.copy(every: r.every - 1)) : null,
                  box: 32,
                  size: 14,
                ),
                SizedBox(
                  width: 34,
                  child: Center(child: Text('${r.every}', style: T.digits(18))),
                ),
                IconBtn(
                  I.plus,
                  'More',
                  () => _set(r.copy(every: r.every + 1)),
                  box: 32,
                  size: 14,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SoftMenu<Freq>(
                    tip: 'Unit',
                    items: () => [
                      for (final (f, n) in const [
                        (Freq.daily, 'day'),
                        (Freq.weekly, 'week'),
                        (Freq.monthly, 'month'),
                        (Freq.yearly, 'year'),
                        (Freq.dates, 'chosen days'),
                      ])
                        MenuLine(f, n, on: r.freq == f),
                    ],
                    onPick: (f) => _set(
                      Rule(
                        freq: f,
                        every: f == Freq.dates ? 1 : r.every,
                        until: r.until,
                        count: r.count,
                        fromDone: r.fromDone && f != Freq.dates,
                      ),
                    ),
                    child: _value(switch (r.freq) {
                      Freq.weekly => 'week',
                      Freq.monthly => 'month',
                      Freq.yearly => 'year',
                      Freq.dates => 'chosen days',
                      _ => 'day',
                    }),
                  ),
                ),
              ],
            ),
            if (r.freq == Freq.weekly) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (var k = 0; k < 7; k++)
                    _pill(
                      dayNames[k],
                      r.weekdays & (1 << k) != 0,
                      () => _set(r.copy(weekdays: r.weekdays ^ (1 << k))),
                    ),
                ],
              ),
            ],
            if (r.freq == Freq.monthly) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _pill(
                    'On day ${d.day}',
                    r.nth == 0 && r.monthDays.isEmpty,
                    () => _set(r.copy(nth: 0, monthDays: [])),
                  ),
                  _pill(
                    'On the ${const ['', 'first', 'second', 'third', 'fourth', 'fifth'][nth]} ${dayNames[weekdayOf(from)]}',
                    r.nth == nth,
                    nth > 4
                        ? null
                        : () => _set(
                            r.copy(
                              nth: nth,
                              nthDay: weekdayOf(from),
                              monthDays: [],
                            ),
                          ),
                  ),
                  _pill(
                    'On the last ${dayNames[weekdayOf(from)]}',
                    r.nth == -1,
                    () => _set(
                      r.copy(nth: -1, nthDay: weekdayOf(from), monthDays: []),
                    ),
                  ),
                  _pill(
                    'On the last day',
                    r.monthDays.contains(-1),
                    () => _set(r.copy(nth: 0, monthDays: [-1])),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 2,
                runSpacing: 2,
                children: [
                  for (var k = 1; k <= 31; k++)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _set(
                        r.copy(
                          nth: 0,
                          monthDays: [
                            ...r.monthDays.where((m) => m != k && m != -1),
                            if (!r.monthDays.contains(k)) k,
                          ],
                        ),
                      ),
                      child: Container(
                        width: 34,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: r.monthDays.contains(k) ? T.accent : T.well,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$k',
                          style: T.digits(
                            13,
                            color: r.monthDays.contains(k) ? T.ink : T.dim,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (r.freq == Freq.dates) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final x in [...r.dates]..sort())
                    _pill(
                      shortDay(x),
                      true,
                      () => _set(r.copy(dates: [...r.dates]..remove(x))),
                    ),
                  _pill('Add a day', false, () async {
                    final p = await pickDay(context, null, from);
                    if (p?.$1 != null && mounted) {
                      _set(r.copy(dates: {...r.dates, p!.$1!}.toList()));
                    }
                  }),
                ],
              ),
            ] else if (r.freq != Freq.none)
              _line(
                'Count from the day it is done',
                Sw(
                  'Count from the day it is done',
                  r.fromDone,
                  (v) => _set(r.copy(fromDone: v)),
                ),
              ),
          ],
          if (!r.isNone && r.freq != Freq.dates) ...[
            _line(
              r.until != null
                  ? 'Ends ${shortDay(r.until!)} ${dateOf(r.until!).year}'
                  : r.count != null
                  ? 'Ends after ${r.count} times'
                  : 'Never ends',
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconBtn(
                    I.calendar,
                    'End on a day',
                    () async {
                      final p = await pickDay(context, r.until, from);
                      if (p != null && mounted) {
                        _set(r.copy(until: (p.$1,), count: (null,)));
                      }
                    },
                    box: 34,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  IconBtn(
                    I.loop,
                    'End after so many times',
                    () async {
                      final v = await askText(
                        context,
                        'How many times',
                        value: '${r.count ?? 10}',
                      );
                      final n = int.tryParse(v ?? '');
                      if (n != null && n > 0 && mounted) {
                        _set(r.copy(count: (n.clamp(1, 999),), until: (null,)));
                      }
                    },
                    box: 34,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  IconBtn(
                    I.x,
                    'Never end',
                    () => _set(r.copy(until: (null,), count: (null,))),
                    box: 34,
                    size: 14,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  r.label(from),
                  style: T.small,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconBtn(
                I.check,
                'Set',
                () => Navigator.pop(context, r),
                fill: T.accent,
                color: T.ink,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _line(String text, Widget end) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      children: [
        Expanded(child: Text(text, style: T.body)),
        end,
      ],
    ),
  );

  Widget _value(String text) => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: T.well,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Expanded(child: Text(text, style: T.body)),
        Ic(I.chev, size: 14, color: T.dim),
      ],
    ),
  );

  Widget _pill(String text, bool on, VoidCallback? tap) => Material(
    color: on ? T.accent : T.well,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          text,
          style: T.small.copyWith(
            color: tap == null ? T.faint : (on ? T.ink : T.text),
          ),
        ),
      ),
    ),
  );
}

/// Several reminders at once.
Future<List<int>?> pickBells(
  BuildContext context,
  List<int> bells,
  bool allDay,
) {
  final chosen = {...bells};
  final offered = allDay ? allDayBells : bells0;
  return box<List<int>>(
    context,
    'Reminders',
    StatefulBuilder(
      builder: (context, set) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final b in {...offered, ...chosen}.toList()..sort())
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => set(
                () => chosen.remove(b) || chosen.length >= 5
                    ? null
                    : chosen.add(b),
              ),
              child: SizedBox(
                height: 38,
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(bellText(b, allDay: allDay), style: T.body),
                    ),
                    if (chosen.contains(b))
                      Ic(I.check, size: 18, color: T.accent),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn('Another time', () async {
              final v = await askText(
                context,
                allDay ? 'How many days before' : 'How many minutes before',
              );
              final n = int.tryParse(v ?? '');
              if (n != null && n >= 0 && chosen.length < 5) {
                set(() => chosen.add((allDay ? n * 1440 : n).clamp(0, 43200)));
              }
            }),
          ),
        ],
      ),
    ),
    width: 300,
    actions: [
      IconBtn(I.x, 'No reminders', () => Navigator.pop(context, <int>[])),
      Builder(
        builder: (context) => IconBtn(
          I.check,
          'Set',
          () => Navigator.pop(context, chosen.toList()..sort()),
          fill: T.accent,
          color: T.ink,
        ),
      ),
    ],
  );
}

const bells0 = [0, 5, 10, 15, 30, 60, 120, 1440];

/// Tags to switch on and off, and a line to make a new one.
Future<Set<String>?> pickTags(
  BuildContext context,
  PlanCtx x,
  Set<String> tags,
) {
  final chosen = {...tags};
  final c = TextEditingController();
  return box<Set<String>>(
    context,
    'Tags',
    StatefulBuilder(
      builder: (context, set) {
        final q = c.text.trim().replaceAll('#', '').toLowerCase();
        final all = {
          ...chosen,
          for (final t in x.doc.tags) t.name,
        }.where((t) => t.toLowerCase().contains(q)).toList();
        void add() {
          final n = c.text.trim().replaceAll(RegExp(r'[\s#]+'), '-');
          if (n.isEmpty) return;
          set(() => chosen.add(n));
          c.clear();
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: c,
              autofocus: true,
              style: T.body,
              cursorColor: T.accent,
              onChanged: (_) => set(() {}),
              onSubmitted: (_) => add(),
              decoration: InputDecoration(
                hintText: 'Find or add a tag',
                hintStyle: T.small,
                isDense: true,
                filled: true,
                fillColor: T.well,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final t in all)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () =>
                          set(() => chosen.remove(t) ? null : chosen.add(t)),
                      child: SizedBox(
                        height: 36,
                        child: Row(
                          children: [
                            const SizedBox(width: 8),
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: hueColor(x.doc.tagByName(t)?.hue ?? 7),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(t, style: T.body)),
                            if (chosen.contains(t))
                              Ic(I.check, size: 18, color: T.accent),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
    width: 320,
    actions: [
      Builder(
        builder: (context) => IconBtn(
          I.check,
          'Set',
          () {
            final n = c.text.trim().replaceAll(RegExp(r'[\s#]+'), '-');
            if (n.isNotEmpty) chosen.add(n);
            Navigator.pop(context, chosen);
          },
          fill: T.accent,
          color: T.ink,
        ),
      ),
    ],
  );
}

List<MenuLine<String>> listLines(PlannerDoc doc, String current) => [
  MenuLine('', 'Inbox', icon: I.shelf, on: current.isEmpty),
  for (final l in doc.lists)
    if (!l.archived)
      MenuLine(
        l.id,
        '${l.emoji} ${l.name}'.trim(),
        icon: l.notes ? I.note : I.list,
        color: hueText(l.hue),
        on: l.id == current,
      ),
];

/// How a moved or changed repeating item is meant: one, the rest, or all.
Future<String?> askWhich(BuildContext context, String what) => box<String>(
  context,
  what,
  Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (v, label) in const [
        ('only', 'Only this one'),
        ('following', 'This one and those after it'),
        ('all', 'All of them'),
      ])
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.pop(context, v),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Text(label, style: T.body),
              ],
            ),
          ),
        ),
    ],
  ),
  width: 320,
);
