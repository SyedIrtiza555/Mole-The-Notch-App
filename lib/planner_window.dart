import 'dart:async';

import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:flutter/services.dart';

import 'core/ui.dart';
import 'core/window_link.dart';
import 'modules/planner_doc.dart';
import 'planner/calendar_view.dart';
import 'planner/ctx.dart';
import 'planner/more_views.dart';
import 'planner/parts.dart';
import 'planner/tasks_view.dart';

export 'planner/editor.dart' show PlanEditor;

class PlannerWindowApp extends StatefulWidget {
  const PlannerWindowApp(this.link, {super.key, this.now});
  final WindowLink link;
  final DateTime Function()? now;

  @override
  State<PlannerWindowApp> createState() => _PlannerWindowAppState();
}

class _PlannerWindowAppState extends State<PlannerWindowApp> {
  late final ctx = PlanCtx(widget.link, widget.now ?? DateTime.now);

  @override
  void initState() {
    super.initState();
    widget.link.listen(ctx.onMessage);
    widget.link.hello();
  }

  @override
  void dispose() {
    ctx.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ToolApp(widget.link,
      title: 'Planner',
      messenger: ctx.messenger,
      child: PlanScope(ctx: ctx, child: const PlannerWindow()));
}

class PlannerWindow extends StatefulWidget {
  const PlannerWindow({super.key});

  @override
  State<PlannerWindow> createState() => _PlannerWindowState();
}

class _PlannerWindowState extends State<PlannerWindow> {
  final _root = FocusNode(), _quick = FocusNode();
  final _cal = GlobalKey<CalendarViewState>();

  PlanCtx get x => PlanScope.of(context);

  @override
  void dispose() {
    _root.dispose();
    _quick.dispose();
    super.dispose();
  }

  bool get _typing {
    final c = FocusManager.instance.primaryFocus?.context;
    return c?.widget is EditableText ||
        c?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  // Single keys act only while nothing is being typed.
  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = HardwareKeyboard.instance;
    final key = e.logicalKey;
    if (k.isControlPressed) {
      if (key == LogicalKeyboardKey.keyN) {
        if (x.tab == PlanTab.calendar) {
          _quick.requestFocus();
        } else {
          unawaited(_add());
        }
      } else if (key == LogicalKeyboardKey.keyF || key == LogicalKeyboardKey.keyK) {
        unawaited(_search());
      } else if (key == LogicalKeyboardKey.keyZ && !_typing) {
        x.undo();
      } else {
        final d = int.tryParse(key.keyLabel);
        if (d == null || d < 1 || d > PlanTab.values.length) {
          return KeyEventResult.ignored;
        }
        x.go(PlanTab.values[d - 1]);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (x.picked.isNotEmpty) {
        x.picked.clear();
        x.refresh();
      } else {
        x.select(null);
      }
      _root.requestFocus();
      return KeyEventResult.handled;
    }
    if (_typing) return KeyEventResult.ignored;
    final i = x.item;
    if (key == LogicalKeyboardKey.delete) {
      if (x.picked.isNotEmpty) {
        x.run({'op': 'bulk', 'ids': x.picked.toList(), 'do': {'op': 'trash'}},
            say: 'Deleted ${x.picked.length}');
      } else if (i != null) {
        x.trash(i);
      }
      return KeyEventResult.handled;
    }
    if (e.character == '?') {
      unawaited(_help());
      return KeyEventResult.handled;
    }
    if (x.tab == PlanTab.calendar) {
      final cal = _cal.currentState;
      switch (key) {
        case LogicalKeyboardKey.arrowLeft:
          cal?.shift(-1);
        case LogicalKeyboardKey.arrowRight:
          cal?.shift(1);
        case LogicalKeyboardKey.keyT:
          cal?.today();
        default:
          final d = int.tryParse(e.character ?? '');
          if (d == null || d < 1 || d > CalMode.values.length) {
            return KeyEventResult.ignored;
          }
          cal?.setMode(d - 1);
      }
      return KeyEventResult.handled;
    }
    if (i == null) return KeyEventResult.ignored;
    switch (key) {
      case LogicalKeyboardKey.space:
        x.tick(i, x.selDay);
      case LogicalKeyboardKey.keyT:
        x.setDay(i, x.today);
      case LogicalKeyboardKey.keyM:
        x.setDay(i, x.today + 1);
      case LogicalKeyboardKey.keyP:
        x.setOn(i, {'pinned': !i.pinned});
      default:
        final d = int.tryParse(e.character ?? '');
        if (d == null || d > 3) return KeyEventResult.ignored;
        x.setOn(i, {'priority': d});
    }
    return KeyEventResult.handled;
  }

  Future<void> _add() async {
    final v = await askText(context, 'New task',
        hint: 'tomorrow 3pm  !high  #tag  ~list');
    if (v == null || v.isEmpty || !mounted) return;
    final i = x.quickAdd(v,
        into: x.tab == PlanTab.tasks ? x.scope : const Scope('smart', 'inbox'));
    if (i != null) x.select(i);
  }

  Future<void> _search() async {
    final c = x;
    await showFDialog<void>(
      context: context,
      builder: (context, style, animation) =>
          PlanScope(ctx: c, child: const SearchBox()),
    );
  }

  Future<void> _help() => box<void>(
        context,
        'Keyboard',
        SingleChildScrollView(
          child: Column(children: [
            for (final (k, v) in const [
              ('Ctrl 1 to 7', 'Switch sections'),
              ('Ctrl N', 'New task'),
              ('Ctrl K', 'Find anything'),
              ('Ctrl Z', 'Undo'),
              ('Ctrl click, Shift click', 'Choose several'),
              ('Space', 'Complete the open task'),
              ('T, M', 'Move it to today, tomorrow'),
              ('0 to 3', 'Priority'),
              ('P', 'Pin'),
              ('Delete', 'Delete'),
              ('1 to 6 in the calendar', 'Day, Days, Week, Month, Year, Agenda'),
              ('Arrows in the calendar', 'Earlier, later'),
              ('Esc', 'Close'),
            ])
              SizedBox(
                  height: 30,
                  child: Row(children: [
                    SizedBox(width: 190, child: Text(k, style: T.strong)),
                    Expanded(child: Text(v, style: T.body)),
                  ])),
          ]),
        ),
        width: 460,
      );

  @override
  Widget build(BuildContext context) {
    if (!x.ready) return const SizedBox();
    return Focus(
      focusNode: _root,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 20, 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _rail(),
          const SizedBox(width: 8),
          Expanded(
            child: switch (x.tab) {
              PlanTab.tasks => const TasksView(),
              PlanTab.calendar => CalendarView(key: _cal, quickFocus: _quick),
              PlanTab.matrix => const MatrixView(),
              PlanTab.habits => const HabitsView(),
              PlanTab.focus => const FocusView(),
              PlanTab.counts => const CountsView(),
              PlanTab.stats => const StatsView(),
            },
          ),
        ]),
      ),
    );
  }

  Widget _rail() => SizedBox(
        width: 44,
        child: LayoutBuilder(builder: (context, box) {
          final size = box.maxHeight < 460 ? 34.0 : 40.0;
          return Column(children: [
            for (final t in PlanTab.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: IconBtn(tabLook[t]!.$1, tabLook[t]!.$2, () => x.go(t),
                    on: x.tab == t, bare: true, box: size),
              ),
            const Spacer(),
            IconBtn(I.search, 'Find anything', () => unawaited(_search()),
                bare: true, box: size),
            if (box.maxHeight > 420) ...[
              OnTopBtn(x.link),
              const SizedBox(height: 4),
              IconBtn(I.cloud, 'Calendars and accounts',
                  () => x.command('calendars'), bare: true, box: size),
            ],
          ]);
        }),
      );
}

/// Finds tasks, lists, tags and commands.
class SearchBox extends StatefulWidget {
  const SearchBox({super.key});

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  final _c = TextEditingController();
  int _at = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  List<(IcData, String, String, VoidCallback)> _rows(PlanCtx x) {
    final q = _c.text.trim().toLowerCase();
    bool hit(String s) => q.isEmpty || s.toLowerCase().contains(q);
    return [
      for (final i in x.doc.find(_c.text, x.today, limit: 30))
        (
          i.kind == PlanKind.note ? I.note : (i.closed ? I.check : I.list),
          '${i.emoji} ${i.title}'.trim(),
          i.day == null ? '' : relDay(i.day!, x.today),
          () {
            if (x.tab != PlanTab.tasks && x.tab != PlanTab.calendar) {
              x.tab = PlanTab.tasks;
            }
            x.select(i);
          },
        ),
      for (final t in PlanTab.values)
        if (hit(tabLook[t]!.$2))
          (tabLook[t]!.$1, tabLook[t]!.$2, 'Section', () => x.go(t)),
      for (final e in smartNames.entries)
        if (q.isNotEmpty && hit(e.value))
          (I.list, e.value, 'List', () => x.show(Scope('smart', e.key))),
      for (final l in x.doc.lists)
        if (q.isNotEmpty && hit(l.name))
          (I.folder, l.name, 'List', () => x.show(Scope('list', l.id))),
      for (final t in x.doc.tags)
        if (q.isNotEmpty && hit(t.name))
          (I.tag, '#${t.name}', 'Tag', () => x.show(Scope('tag', t.name))),
      if (q.isNotEmpty)
        (
          I.plus,
          'Add “${_c.text.trim()}”',
          'New task',
          () => x.select(x.quickAdd(_c.text, into: const Scope('smart', 'inbox')))
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final rows = _rows(x);
    _at = _at.clamp(0, rows.isEmpty ? 0 : rows.length - 1);
    void run(int k) {
      Navigator.pop(context);
      rows[k].$4();
    }

    return Align(
      alignment: const Alignment(0, -.5),
      child: Material(
        color: T.raised.withAlpha(255),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 520,
          height: 420,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      setState(() => _at++),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      setState(() => _at--),
                  const SingleActivator(LogicalKeyboardKey.enter): () =>
                      rows.isEmpty ? null : run(_at),
                },
                child: Field(_c, 'Find a task, list or tag.  #tag  is:done',
                    autofocus: true, onChanged: (_) => setState(() => _at = 0)),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, k) {
                    final (icon, name, hint, _) = rows[k];
                    return Material(
                      color: k == _at ? T.hover : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => run(k),
                        child: SizedBox(
                          height: 40,
                          child: Row(children: [
                            const SizedBox(width: 12),
                            Ic(icon, size: 18, color: T.dim),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Text(name,
                                    style: T.body,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                            Text(hint, style: T.small),
                            const SizedBox(width: 12),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
