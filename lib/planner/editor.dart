import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ui.dart';
import '../modules/file_tools.dart' show baseName;
import '../modules/planner_doc.dart';
import 'ctx.dart';
import 'parts.dart';

/// What can be done to one task, as a menu.
List<MenuLine<String>> taskMenu(PlanItem i, int today) => [
      if (i.live) ...[
        MenuLine('tick', i.closed ? 'Not done' : 'Done', icon: I.check),
        const MenuLine('today', 'Today', icon: I.sun),
        const MenuLine('tomorrow', 'Tomorrow', icon: I.arrow),
        const MenuLine('nextweek', 'Next week', icon: I.week),
        if (!i.repeats && !i.closed)
          const MenuLine('wont', 'Will not do', icon: I.ban),
        if (i.repeats) const MenuLine('skip', 'Skip this one', icon: I.next),
        MenuLine('pin', i.pinned ? 'Unpin' : 'Pin to the top', icon: I.pin),
        const MenuLine('focus', 'Start focus', icon: I.play),
        const MenuLine('copy', 'Duplicate', icon: I.copy),
        const MenuLine('text', 'Copy as text', icon: I.clip),
        const MenuLine('stick', 'Stick to desktop', icon: I.sticky),
        MenuLine('note', i.kind == PlanKind.note ? 'Turn into a task' : 'Turn into a note',
            icon: I.note),
        const MenuLine('template', 'Save as a template', icon: I.star),
        MenuLine('del', 'Delete', icon: I.trash, color: T.danger),
      ] else ...[
        const MenuLine('restore', 'Put back', icon: I.undo),
        MenuLine('gone', 'Delete for good', icon: I.trash, color: T.danger),
      ],
    ];

Future<void> runTaskMenu(
    BuildContext context, PlanCtx x, PlanItem i, String v, [int? day]) async {
  final t = x.today;
  switch (v) {
    case 'tick':
      x.tick(i, day);
    case 'today' || 'tomorrow' || 'nextweek':
      x.setDay(i, v == 'today' ? t : v == 'tomorrow' ? t + 1 : t - weekdayOf(t) + 7);
    case 'wont':
      x.run({'op': 'wont', 'id': i.id}, say: '${i.title}, will not do');
    case 'skip':
      final d = day ?? i.due(t);
      if (d != null) x.run({'op': 'only', 'id': i.id, 'day': d}, say: 'Skipped ${shortDay(d)}');
    case 'pin':
      x.setOn(i, {'pinned': !i.pinned});
    case 'focus':
      x.startFocus(i);
    case 'copy':
      x.select(x.duplicate(i));
    case 'text':
      await x.copyText(taskText(x.doc, i));
    case 'stick':
      x.command('stick', {'id': i.id});
    case 'note':
      x.setOn(i, {'kind': i.kind == PlanKind.note ? 'task' : 'note'});
    case 'template':
      final n = await askText(context, 'Name the template', value: i.title);
      if (n != null && n.isNotEmpty) {
        x.run({
          'op': 'putTemplate',
          'template': PlanTemplate(newPlanId(), n, {
            ...i.toJson(),
            'day': null,
            'start': null,
            'doneAt': null,
            'parent': '',
          }).toJson(),
        });
        x.say('Saved as a template');
      }
    case 'del':
      x.trash(i);
    case 'restore':
      x.run({'op': 'restore', 'id': i.id});
    case 'gone':
      x.run({'op': 'del', 'id': i.id}, say: 'Deleted for good');
  }
}

String taskText(PlannerDoc d, PlanItem i, [int depth = 0]) => [
      '${'  ' * depth}- [${i.closed ? 'x' : ' '}] ${i.title}'
          '${i.day == null ? '' : ', ${shortDay(i.day!)}'}',
      for (final c in i.checks)
        '${'  ' * (depth + 1)}- [${c.done ? 'x' : ' '}] ${c.title}',
      for (final k in d.childrenOf(i.id)) taskText(d, k, depth + 1),
    ].join('\n');

/// Everything about one item, changed in place.
class PlanEditor extends StatefulWidget {
  const PlanEditor(
      {super.key, required this.item, required this.day, this.floating = true});
  final PlanItem item;
  final int? day;

  /// Over the calendar; otherwise a pane at the side.
  final bool floating;

  @override
  State<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<PlanEditor> {
  late final _title = TextEditingController(text: i.title);
  late final _desc = TextEditingController(text: i.desc);
  final _check = TextEditingController(), _sub = TextEditingController();
  final _descFocus = FocusNode();
  Timer? _typing;

  PlanItem get i => widget.item;
  PlanCtx get x => PlanScope.of(context);

  @override
  void dispose() {
    _typing?.cancel();
    for (final c in [_title, _desc, _check, _sub]) {
      c.dispose();
    }
    _descFocus.dispose();
    super.dispose();
  }

  void _set(Map<String, Object?> f) => x.setOn(i, f);

  // Typing is kept in one piece, so undo does not go letter by letter.
  void _later(Map<String, Object?> f) {
    _typing?.cancel();
    final ctx = x, item = i;
    _typing = Timer(const Duration(milliseconds: 350), () => ctx.setOn(item, f));
  }

  Future<void> _moveDay() async {
    final p = await pickDay(context, widget.day ?? i.day, x.today);
    if (p == null || !mounted) return;
    final from = widget.day;
    if (i.repeats && from != null && p.$1 != null && i.startsOn(from)) {
      final how = await askWhich(context, 'Move which?');
      if (how == null || !mounted) return;
      if (how != 'all') {
        final id = newPlanId();
        x.run({'op': how, 'id': i.id, 'day': from, 'new': id, 'to': p.$1});
        x.select(x.doc.byId(id), p.$1);
        return;
      }
    }
    x.setDay(i, p.$1);
    if (mounted) x.selDay = p.$1;
  }

  Future<void> _moveTime() async {
    final v = await pickTime(context, i.start ?? 9 * 60);
    if (v == null || !mounted) return;
    x.run({
      'op': 'move',
      'id': i.id,
      'start': v,
      if (i.day == null) 'day': x.today,
    });
  }

  Future<void> _end() async {
    final v = await pickTime(context, (i.start! + i.len) % 1440);
    if (v == null || !mounted) return;
    x.run({
      'op': 'move',
      'id': i.id,
      'start': i.start,
      'len': v > i.start! ? v - i.start! : v + 1440 - i.start!,
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = x.doc.readOnly(i) ? _readOnly() : _edit();
    if (!widget.floating) {
      return Container(
          width: 340,
          decoration: BoxDecoration(
              border: Border(left: BorderSide(color: T.line))),
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
          child: body);
    }
    return Container(
      width: 340,
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: T.raised.withAlpha(255),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: T.line),
        boxShadow: [
          BoxShadow(color: T.shade, blurRadius: 40, offset: const Offset(0, 16))
        ],
      ),
      child: body,
    );
  }

  Widget _edit() {
    final d = widget.day;
    final done = i.repeats || i.kind == PlanKind.habit
        ? d != null && i.isDone(d)
        : i.doneAt != null;
    final kids = x.doc.childrenOf(i.id);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Semantics(
          button: true,
          label: 'Emoji',
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final e = await pickEmoji(context);
              if (e != null && mounted) _set({'emoji': e});
            },
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: T.well, borderRadius: BorderRadius.circular(12)),
              child: i.emoji.isEmpty
                  ? Ic(I.emoji, size: 18, color: T.faint)
                  : Text(i.emoji, style: const TextStyle(fontSize: 18)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _title,
            onChanged: (v) => _later({'title': v}),
            cursorColor: T.accent,
            maxLines: null,
            style: T.strong.copyWith(fontSize: 16),
            decoration: const InputDecoration(
                border: InputBorder.none, isDense: true, hintText: 'Title'),
          ),
        ),
        SoftMenu<String>(
          tip: 'More',
          items: () => taskMenu(i, x.today),
          onPick: (v) => unawaited(runTaskMenu(context, x, i, v, d)),
          child: SizedBox.square(
              dimension: 36, child: Center(child: Ic(I.more, color: T.dim))),
        ),
        IconBtn(I.x, 'Close', () => x.select(null), bare: true, box: 36),
      ]),
      const SizedBox(height: 8),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(right: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (i.kind != PlanKind.countdown)
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (final k in editKinds)
                  IconBtn(planLook[k]!.$3, planNames[k]!,
                      () => _set({'kind': k.name}),
                      box: 40,
                      fill: i.kind == k ? planLook[k]!.$1 : T.hover,
                      color: i.kind == k ? planLook[k]!.$2 : T.dim),
              ]),
            const SizedBox(height: 6),
            _row(
                I.calendar,
                i.day == null
                    ? 'No day yet'
                    : dayLabel(i.repeats ? (d ?? i.due(x.today) ?? i.day!) : i.day!) +
                        (i.days > 1 ? ' to ${shortDay(i.day! + i.days - 1)}' : ''),
                _moveDay,
                trailing: i.day == null || i.timed
                    ? null
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        if (i.days > 1)
                          IconBtn(I.min, 'One day shorter',
                              () => _set({'days': i.days - 1}),
                              bare: true, box: 28, size: 13),
                        IconBtn(I.plus, 'One day longer',
                            () => _set({'days': i.days + 1}),
                            bare: true, box: 28, size: 13),
                      ])),
            _row(
                I.timer,
                i.timed ? '${clock(i.start!)} to ' : 'All day',
                _moveTime,
                after: i.timed
                    ? InkWell(
                        onTap: _end,
                        child: Text(clock((i.start! + i.len) % 1440),
                            style: T.body.copyWith(
                                decoration: TextDecoration.underline,
                                decorationColor: T.faint)))
                    : null,
                trailing: i.timed
                    ? IconBtn(
                        I.x,
                        'Make it all day',
                        () => x.run({'op': 'move', 'id': i.id, 'start': null}),
                        bare: true,
                        box: 32,
                        size: 14)
                    : null),
            _row(I.loop, i.rule.label(i.day ?? x.today), () async {
              final r = await pickRepeat(context, i.rule, i.day ?? x.today);
              if (r == null || !mounted) return;
              x.run({
                'op': 'many',
                'ops': [
                  if (i.day == null && !r.isNone)
                    {'op': 'move', 'id': i.id, 'day': x.today, 'all': true},
                  {'op': 'set', 'id': i.id, 'repeat': r.toJson()},
                ],
              });
            }),
            _row(
                I.bell,
                i.day == null
                    ? 'Set a day to be reminded'
                    : i.bells.isEmpty
                        ? 'No reminder'
                        : i.bells
                            .map((b) => bellText(b, allDay: !i.timed))
                            .join(', '),
                i.day == null
                    ? null
                    : () async {
                        final b = await pickBells(context, i.bells, !i.timed);
                        if (b != null && mounted) _set({'bells': b});
                      }),
            if (i.kind == PlanKind.countdown) ..._countdown(),
            if (i.kind != PlanKind.habit && i.kind != PlanKind.countdown) ...[
              SoftMenu<String>(
                tip: 'List',
                items: () => listLines(x.doc, i.list),
                onPick: (v) => _set({'list': v}),
                child: _row(
                    I.folder, x.doc.listById(i.list)?.name ?? 'Inbox', null,
                    live: true),
              ),
              if (x.doc.listById(i.list)?.sections.isNotEmpty ?? false)
                SoftMenu<String>(
                  tip: 'Section',
                  items: () => [
                    MenuLine('', 'No section', on: i.section.isEmpty),
                    for (final s in x.doc.listById(i.list)!.sections)
                      MenuLine(s.id, s.name, on: s.id == i.section),
                  ],
                  onPick: (v) => _set({'section': v}),
                  child: _row(
                      I.columns,
                      x.doc
                              .listById(i.list)!
                              .sections
                              .where((s) => s.id == i.section)
                              .firstOrNull
                              ?.name ??
                          'No section',
                      null,
                      live: true),
                ),
            ],
            SizedBox(
              height: 40,
              child: Row(children: [
                const SizedBox(width: 6),
                Ic(I.flag, size: 18, color: T.dim),
                const SizedBox(width: 12),
                for (var p = 3; p >= 0; p--)
                  IconBtn(I.flag, priorityNames[p], () => _set({'priority': p}),
                      bare: true,
                      box: 34,
                      size: 18,
                      fill: i.priority == p ? T.hover : null,
                      color: priorityColor(p)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(width: 6),
                Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Ic(I.tag, size: 18, color: T.dim)),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final t in i.tags)
                          TagChip(t,
                              onTap: () => x.show(Scope('tag', t)),
                              onRemove: () => _set(
                                  {'tags': [...i.tags]..remove(t)})),
                        IconBtn(I.plus, 'Tags', () async {
                          final t = await pickTags(context, x, i.tags);
                          if (t != null && mounted) _set({'tags': t.toList()});
                        }, bare: true, box: 28, size: 14),
                      ]),
                ),
              ]),
            ),
            if (i.kind == PlanKind.habit) _habit(),
            _row(I.link, i.url.isEmpty ? 'Add a link' : (Uri.tryParse(i.url)?.host ?? i.url),
                () async {
              final v = await askText(context, 'Link',
                  value: i.url, hint: 'https://');
              if (v != null && mounted) _set({'url': v});
            },
                trailing: i.url.isEmpty
                    ? null
                    : IconBtn(I.open, 'Join', () => x.command('open', {'url': i.url}),
                        bare: true, box: 32, size: 16)),
            _row(I.mapPin, i.place.isEmpty ? 'Add a place' : i.place, () async {
              final v = await askText(context, 'Place', value: i.place);
              if (v != null && mounted) _set({'place': v});
            }),
            if (isTask(i))
              SizedBox(
                height: 40,
                child: Row(children: [
                  const SizedBox(width: 6),
                  Ic(I.target, size: 18, color: T.dim),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(
                          i.pomos == 0
                              ? 'No focus planned'
                              : '${i.pomos} focus ${i.pomos == 1 ? 'period' : 'periods'}, ${minutesText(_spent)} so far',
                          style: T.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                  IconBtn(I.min, 'One less',
                      i.pomos > 0 ? () => _set({'pomos': i.pomos - 1}) : null,
                      bare: true, box: 30, size: 13),
                  IconBtn(I.plus, 'One more',
                      () => _set({'pomos': i.pomos + 1}),
                      bare: true, box: 30, size: 13),
                ]),
              ),
            const SizedBox(height: 6),
            TextField(
              controller: _desc,
              focusNode: _descFocus,
              onChanged: (v) => _later({'desc': v}),
              maxLines: null,
              minLines: 2,
              cursorColor: T.accent,
              style: T.body,
              decoration: InputDecoration(
                  hintText: 'Notes',
                  hintStyle: T.small,
                  isDense: true,
                  filled: true,
                  fillColor: T.well,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none)),
            ),
            for (final (k, c) in i.checks.indexed)
              Row(children: [
                Semantics(
                  checked: c.done,
                  label: c.title,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _checks((l) => l[k].done = !l[k].done),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Ic(c.done ? I.check : I.ring,
                          size: 16, color: c.done ? T.faint : T.dim),
                    ),
                  ),
                ),
                Expanded(
                    child: Text(c.title,
                        style: T.body.copyWith(
                            color: c.done ? T.faint : T.text,
                            decoration: c.done
                                ? TextDecoration.lineThrough
                                : null))),
                IconBtn(I.x, 'Remove ${c.title}', () => _checks((l) => l.removeAt(k)),
                    bare: true, box: 28, size: 11, color: T.faint),
              ]),
            _addLine(_check, I.list, 'Add a check item',
                (v) => _checks((l) => l.add(CheckItem(v)))),
            for (final k in kids)
              Row(children: [
                TickBox(k, () => x.tick(k), done: k.closed, size: 16),
                Expanded(
                  child: InkWell(
                    onTap: () => x.select(k),
                    child: Text(k.title,
                        style: T.body.copyWith(
                            color: k.closed ? T.faint : T.text,
                            decoration: k.closed
                                ? TextDecoration.lineThrough
                                : null)),
                  ),
                ),
              ]),
            if (isTask(i) && x.doc.depthOf(i) < PlanItem.maxDepth)
              _addLine(
                  _sub,
                  I.plus,
                  'Add a subtask',
                  (v) => x.quickAdd(v,
                      into: Scope('list', i.list), parent: i.id, section: i.section)),
            for (final f in i.files)
              _row(I.file, baseName(f), () => x.command('openFile', {'path': f}),
                  trailing: IconBtn(I.x, 'Remove',
                      () => _set({'files': [...i.files]..remove(f)}),
                      bare: true, box: 28, size: 11)),
            _row(I.file, 'Attach a file', () async {
              final l = await x.sys.pickFiles('Attach', 'Files', '*.*', many: true);
              if (l.isNotEmpty && mounted) {
                _set({'files': {...i.files, ...l}.toList()});
              }
            }, dim: true),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
            child: Text(
                i.created == 0
                    ? ''
                    : 'Made ${shortDay(dayOf(DateTime.fromMillisecondsSinceEpoch(i.created)))}',
                style: T.small)),
        IconBtn(I.trash, 'Delete', () => x.trash(i)),
        const SizedBox(width: 8),
        IconBtn(I.sticky, 'Stick to desktop',
            () => x.command('stick', {'id': i.id})),
        const SizedBox(width: 8),
        IconBtn(I.play, 'Start focus on this', () => x.startFocus(i)),
        const SizedBox(width: 8),
        IconBtn(I.check, done ? 'Mark not done' : 'Mark done',
            () => x.tick(i, d),
            fill: done ? T.calm : T.accent, color: T.ink),
        const SizedBox(width: 4),
      ]),
    ]);
  }

  int get _spent => x.doc.focus
      .where((r) => r.item == i.id)
      .fold(0, (a, r) => a + r.minutes);

  void _checks(void Function(List<CheckItem> l) f) {
    final l = [for (final c in i.checks) CheckItem(c.title, done: c.done)];
    f(l);
    _set({'checks': [for (final c in l) c.toJson()]});
  }

  Widget _addLine(TextEditingController c, IcData icon, String hint,
          void Function(String v) add) =>
      Row(children: [
        const SizedBox(width: 6),
        Ic(icon, size: 16, color: T.faint),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: c,
            style: T.body,
            cursorColor: T.accent,
            decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 9),
                hintText: hint,
                hintStyle: T.small),
            onSubmitted: (v) {
              if (v.trim().isEmpty) return;
              add(v.trim());
              c.clear();
            },
          ),
        ),
      ]);

  List<Widget> _countdown() {
    final c = i.count ?? CountPlan();
    void set(Map<String, Object?> f) => _set({'count': f});
    return [
      SoftMenu<CountType>(
        tip: 'Type',
        items: () => [
          for (final t in CountType.values)
            MenuLine(t, _typeName(t), on: t == c.type),
        ],
        onPick: (t) => set({'type': t.name}),
        child: _row(I.flag, _typeName(c.type), null, live: true),
      ),
      SoftMenu<int>(
        tip: 'Show in Today',
        items: () => [
          for (final (v, n) in const [
            (-1, 'Never'),
            (0, 'On the day'),
            (3, '3 days before'),
            (7, '7 days before'),
            (9999, 'Always'),
          ])
            MenuLine(v, n, on: v == c.show),
        ],
        onPick: (v) => set({'show': v}),
        child: _row(
            I.sun,
            'In Today: ${switch (c.show) {
              -1 => 'never',
              0 => 'on the day',
              9999 => 'always',
              _ => '${c.show} days before',
            }}',
            null,
            live: true),
      ),
      Row(children: [
        const SizedBox(width: 36),
        Expanded(child: Text('Count the first day', style: T.body)),
        Sw('Count the first day', c.dayOne, (v) => set({'one': v})),
      ]),
      Padding(
          padding: const EdgeInsets.fromLTRB(36, 8, 0, 4),
          child: Wrap(spacing: 4, children: [
            for (var s = 0; s < countStyles.length; s++)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => set({'style': s}),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [
                        Color(countStyles[s].$1),
                        Color(countStyles[s].$2),
                      ]),
                      border: Border.all(
                          width: 2,
                          color: s == c.style ? T.text : Colors.transparent)),
                ),
              ),
          ])),
    ];
  }

  Widget _habit() {
    final h = i.habit ?? HabitPlan();
    void set(Map<String, Object?> f) => _set({'habit': f});
    return Column(children: [
      _row(
          I.target,
          h.goal == 0
              ? 'Simply do it'
              : 'Reach ${_num(h.goal)} ${h.unit}'.trim(), () async {
        final v = await askText(context, 'How much a day (0 to simply do it)',
            value: _num(h.goal), hint: '8 glasses');
        if (v == null || !mounted) return;
        final m = RegExp(r'^([\d.]+)\s*(.*)$').firstMatch(v);
        set({
          'goal': double.tryParse(m?[1] ?? '') ?? 0,
          'unit': m?[2]?.trim() ?? '',
        });
      }),
      _row(I.week, h.perWeek == 0 ? 'On its own days' : '${h.perWeek} times a week',
          () => set({'pw': (h.perWeek + 1) % 8})),
      SoftMenu<String>(
        tip: 'Part of the day',
        items: () => [
          for (final (v, n) in habitParts) MenuLine(v, n, on: v == h.part),
        ],
        onPick: (v) => set({'part': v}),
        child: _row(
            I.sun, habitParts.firstWhere((p) => p.$1 == h.part, orElse: () => habitParts.first).$2, null,
            live: true),
      ),
      _row(
          I.bell,
          h.times.isEmpty
              ? 'No reminder times'
              : h.times.map(clock).join(', '), () async {
        final v = await pickTime(context, 9 * 60);
        if (v != null && mounted) {
          set({
            'times': ({...h.times, v}.toList()..sort()).take(5).toList()
          });
        }
      },
          trailing: h.times.isEmpty
              ? null
              : IconBtn(I.x, 'No reminder times', () => set({'times': <int>[]}),
                  bare: true, box: 28, size: 12)),
    ]);
  }

  Widget _readOnly() => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                  child: Text(i.title, style: T.strong.copyWith(fontSize: 16))),
              IconBtn(I.x, 'Close', () => x.select(null), bare: true),
            ]),
            const SizedBox(height: 8),
            _row(I.calendar, i.day == null ? '' : dayLabel(i.day!), null),
            if (i.timed)
              _row(
                  I.timer,
                  '${clock(i.start!)} to ${clock((i.start! + i.len) % 1440)}',
                  null),
            if (i.place.isNotEmpty) _row(I.mapPin, i.place, null),
            _row(I.eye, '${x.doc.calOf(i)?.name ?? ''}, read only', null),
            if (i.url.isNotEmpty)
              Align(
                  alignment: Alignment.centerRight,
                  child: IconBtn(
                      I.video, 'Join', () => x.command('open', {'url': i.url}),
                      fill: T.accent, color: T.ink)),
          ]);

  Widget _row(IcData icon, String text, VoidCallback? onTap,
          {Widget? trailing, Widget? after, bool live = false, bool dim = false}) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: T.hover,
        child: SizedBox(
          height: 38,
          child: Row(children: [
            const SizedBox(width: 6),
            Ic(icon, size: 18, color: dim ? T.faint : T.dim),
            const SizedBox(width: 12),
            Expanded(
              child: Row(children: [
                Flexible(
                    child: Text(text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body.copyWith(
                            color: (onTap == null && !live) || dim
                                ? T.dim
                                : T.text))),
                ?after,
              ]),
            ),
            ?trailing,
          ]),
        ),
      );
}

String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

String _typeName(CountType t) => switch (t) {
      CountType.birthday => 'Birthday',
      CountType.anniversary => 'Anniversary',
      CountType.holiday => 'Holiday',
      CountType.countdown => 'Countdown',
    };

const habitParts = [
  ('', 'Any time'),
  ('morning', 'Morning'),
  ('afternoon', 'Afternoon'),
  ('evening', 'Evening'),
];

/// Backdrops of countdown cards.
const countStyles = [
  (0xFF8A4A21, 0xFF24466A),
  (0xFF17463C, 0xFF24466A),
  (0xFF5A2440, 0xFF463B5E),
  (0xFF24466A, 0xFF1F6B5E),
  (0xFF6B3A12, 0xFF8C2F45),
  (0xFF2B2F38, 0xFF17181B),
];

/// A field that opens a new line with Ctrl and Enter.
class NoBeep extends StatelessWidget {
  const NoBeep({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              FocusManager.instance.primaryFocus?.unfocus(),
        },
        child: child,
      );
}
