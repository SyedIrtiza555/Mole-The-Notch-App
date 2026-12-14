import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ui.dart';
import '../modules/planner_doc.dart';
import 'ctx.dart';
import 'editor.dart';
import 'parts.dart';
import 'timeline.dart';

const _smartIcons = {
  'today': I.sun, 'tomorrow': I.arrow, 'week': I.week, 'inbox': I.shelf, //
  'all': I.list, 'done': I.check, 'wont': I.ban, 'trash': I.trash,
};

/// Lists at the side, tasks in the middle, one task on the right.
class TasksView extends StatefulWidget {
  const TasksView({super.key});

  @override
  State<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends State<TasksView> {
  bool _side = true;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    return LayoutBuilder(builder: (context, box) {
      final narrow = box.maxWidth < 620;
      final editor = x.item == null
          ? null
          : PlanEditor(
              key: ValueKey(x.sel),
              item: x.item!,
              day: x.selDay,
              floating: box.maxWidth < 900);
      final main = ScopeView(
          key: ValueKey(x.scope),
          onSide: () => setState(() => _side = !_side),
          side: _side && !narrow);
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_side && !narrow) const SizedBox(width: 216, child: ScopeSide()),
        Expanded(
          child: editor != null && box.maxWidth < 900
              ? Stack(children: [
                  Positioned.fill(child: main),
                  Positioned(
                      top: 0,
                      right: 0,
                      bottom: 0,
                      child: Align(
                          alignment: Alignment.topRight, child: editor)),
                ])
              : main,
        ),
        if (editor != null && box.maxWidth >= 900) editor,
      ]);
    });
  }
}

// ------------------------------------------------------------------ the side

class ScopeSide extends StatelessWidget {
  const ScopeSide({super.key});

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final d = x.doc;
    final lists = [...d.lists]..sort((a, b) => a.order.compareTo(b.order));
    bool showSmart(String id) {
      final v = d.prefs.smart[id] ?? 'show';
      return v == 'show' ||
          (v == 'auto' && d.countOf(Scope('smart', id), x.today) > 0);
    }

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: ListView(children: [
        for (final id in ['today', 'tomorrow', 'week', 'inbox', 'all'])
          if (id == 'inbox' || showSmart(id))
            _Row(Scope('smart', id), smartNames[id]!, icon: _smartIcons[id]!),
        _head(context, 'Lists', [
          IconBtn(I.folder, 'New folder', () => _folder(context, x),
              bare: true, box: 26, size: 14, color: T.dim),
          IconBtn(I.plus, 'New list', () => editList(context, x, null),
              bare: true, box: 26, size: 14, color: T.dim),
        ]),
        for (final l in lists)
          if (l.folder.isEmpty && !l.archived) _list(x, l, 0),
        for (final f in [...d.folders]..sort((a, b) => a.order.compareTo(b.order))) ...[
          _Row(Scope('folder', f.id), f.name,
              icon: I.dir,
              open: !f.shut,
              onFold: () => x.run({
                    'op': 'putFolder',
                    'folder': (PlanFolder.fromJson(f.toJson())!..shut = !f.shut)
                        .toJson(),
                  }),
              onMenu: (c, at) => _folderMenu(c, x, f, at)),
          if (!f.shut)
            for (final l in lists)
              if (l.folder == f.id && !l.archived) _list(x, l, 1),
        ],
        if (d.tags.isNotEmpty) ...[
          _head(context, 'Tags', const []),
          for (final t in d.tags)
            if (t.parent.isEmpty) ...[
              _tag(x, t, 0),
              for (final k in d.tags)
                if (k.parent == t.name) _tag(x, k, 1),
            ],
        ],
        _head(context, 'Filters', [
          IconBtn(I.plus, 'New filter', () => editFilter(context, x, null),
              bare: true, box: 26, size: 14, color: T.dim),
        ]),
        for (final f in d.filters)
          _Row(Scope('filter', f.id), '${f.emoji} ${f.name}'.trim(),
              icon: I.funnel,
              onMenu: (c, at) async {
                final v = await menuAt(c, at, [
                  const MenuLine('edit', 'Edit', icon: I.edit),
                  MenuLine('del', 'Delete', icon: I.trash, color: T.danger),
                ]);
                if (v == 'edit' && c.mounted) await editFilter(c, x, f);
                if (v == 'del') {
                  x.run({'op': 'delFilter', 'filter': f.id},
                      say: 'Deleted ${f.name}');
                  if (x.scope == Scope('filter', f.id)) {
                    x.show(const Scope('smart', 'today'));
                  }
                }
              }),
        const SizedBox(height: 10),
        for (final id in ['done', 'wont', 'trash'])
          if (showSmart(id))
            _Row(Scope('smart', id), smartNames[id]!, icon: _smartIcons[id]!),
        if (lists.any((l) => l.archived)) ...[
          _head(context, 'Archived', const []),
          for (final l in lists)
            if (l.archived) _list(x, l, 0),
        ],
      ]),
    );
  }

  Widget _head(BuildContext context, String text, List<Widget> actions) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 0, 0),
        child: SizedBox(
            height: 26,
            child: Row(children: [
              Expanded(child: Text(text, style: T.small)),
              ...actions,
            ])),
      );

  Widget _list(PlanCtx x, PlanList l, int depth) => _Row(
        Scope('list', l.id),
        l.name,
        icon: l.notes ? I.note : I.list,
        emoji: l.emoji,
        color: hueColor(l.hue),
        depth: depth,
        onMenu: (c, at) => _listMenu(c, x, l, at),
      );

  Widget _tag(PlanCtx x, PlanTag t, int depth) => _Row(
        Scope('tag', t.name),
        t.name,
        icon: I.tag,
        color: hueColor(t.hue),
        depth: depth,
        onMenu: (c, at) async {
          final v = await menuAt(c, at, [
            const MenuLine('name', 'Rename or join', icon: I.edit),
            const MenuLine('hue', 'Colour', icon: I.palette),
            const MenuLine('in', 'Put inside another', icon: I.folder),
            MenuLine('del', 'Delete', icon: I.trash, color: T.danger),
          ]);
          if (!c.mounted || v == null) return;
          void put(PlanTag n) => x.run({
                'op': 'putTag',
                'was': t.name,
                'tag': n.toJson(),
              });
          switch (v) {
            case 'name':
              final n = await askText(c, 'Rename the tag', value: t.name);
              if (n != null && n.isNotEmpty) {
                put(PlanTag(n.replaceAll(RegExp(r'[\s#]+'), '-'),
                    hue: t.hue, parent: t.parent));
              }
            case 'hue':
              final h = await _pickHue(c, t.hue);
              if (h != null) put(PlanTag(t.name, hue: h, parent: t.parent));
            case 'in':
              final n = await menuAt(c, at, [
                const MenuLine('', 'No other tag'),
                for (final o in x.doc.tags)
                  if (o.name != t.name && o.parent.isEmpty)
                    MenuLine(o.name, o.name, on: o.name == t.parent),
              ]);
              if (n != null) put(PlanTag(t.name, hue: t.hue, parent: n));
            case 'del':
              x.run({'op': 'delTag', 'tag': t.name}, say: 'Deleted ${t.name}');
          }
        },
      );

  Future<void> _folder(BuildContext context, PlanCtx x) async {
    final n = await askText(context, 'New folder');
    if (n == null || n.isEmpty) return;
    x.run({
      'op': 'putFolder',
      'folder': PlanFolder(newPlanId(), n, order: x.doc.folders.length + 1)
          .toJson(),
    });
  }

  Future<void> _folderMenu(
      BuildContext c, PlanCtx x, PlanFolder f, Offset at) async {
    final v = await menuAt(c, at, [
      const MenuLine('name', 'Rename', icon: I.edit),
      const MenuLine('list', 'New list inside', icon: I.plus),
      MenuLine('del', 'Remove the folder', icon: I.trash, color: T.danger),
    ]);
    if (!c.mounted) return;
    switch (v) {
      case 'name':
        final n = await askText(c, 'Rename the folder', value: f.name);
        if (n != null && n.isNotEmpty) {
          x.run({
            'op': 'putFolder',
            'folder': (PlanFolder.fromJson(f.toJson())!..name = n).toJson(),
          });
        }
      case 'list':
        await editList(c, x, null, folder: f.id);
      case 'del':
        x.run({'op': 'delFolder', 'folder': f.id}, say: 'Removed ${f.name}');
    }
  }

  Future<void> _listMenu(
      BuildContext c, PlanCtx x, PlanList l, Offset at) async {
    final v = await menuAt(c, at, [
      const MenuLine('edit', 'Edit', icon: I.edit),
      const MenuLine('copy', 'Duplicate', icon: I.copy),
      MenuLine('arch', l.archived ? 'Bring back' : 'Archive', icon: I.archive),
      MenuLine('del', 'Delete with its tasks', icon: I.trash, color: T.danger),
    ]);
    if (!c.mounted) return;
    switch (v) {
      case 'edit':
        await editList(c, x, l);
      case 'copy':
        final id = 'l${newPlanId()}';
        x.run({
          'op': 'many',
          'ops': [
            {
              'op': 'putList',
              'list': {...l.toJson(), 'id': id, 'name': '${l.name} (copy)'},
            },
            for (final (k, i) in x.doc.items.where((i) => i.list == l.id && i.live && i.parent.isEmpty).indexed)
              {
                'op': 'put',
                'item': {...i.toJson(), 'id': '${newPlanId()}$k', 'list': id},
              },
          ],
        });
      case 'arch':
        x.run({
          'op': 'putList',
          'list': {...l.toJson(), 'arch': !l.archived},
        });
      case 'del':
        x.run({'op': 'delList', 'list': l.id}, say: 'Deleted ${l.name}');
        if (x.scope == Scope('list', l.id)) {
          x.show(const Scope('smart', 'today'));
        }
    }
  }
}

Future<int?> _pickHue(BuildContext c, int hue) => box<int>(
    c, 'Colour', Builder(builder: (c) => HuePick(hue, (h) => Navigator.pop(c, h))),
    width: 320);

/// One line of the side: shows its tasks, and takes tasks dropped on it.
class _Row extends StatelessWidget {
  const _Row(this.scope, this.name,
      {required this.icon,
      this.emoji = '',
      this.color,
      this.depth = 0,
      this.open,
      this.onFold,
      this.onMenu});
  final Scope scope;
  final String name, emoji;
  final IcData icon;
  final Color? color;
  final int depth;
  final bool? open;
  final VoidCallback? onFold;
  final void Function(BuildContext c, Offset at)? onMenu;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final on = x.scope == scope;
    final n = x.doc.countOf(scope, x.today);
    return DragTarget<PlanItem>(
      onWillAcceptWithDetails: (_) =>
          scope.kind == 'list' ||
          scope.kind == 'tag' ||
          const {'today', 'tomorrow', 'inbox', 'trash', 'done'}.contains(scope.id),
      onAcceptWithDetails: (e) {
        final ids = x.picked.contains(e.data.id) ? x.picked.toList() : [e.data.id];
        Map<String, Object?> op() => switch (scope.kind) {
              'list' => {'op': 'set', 'list': scope.id},
              'tag' => {
                  'op': 'set',
                  'tags': {...e.data.tags, scope.id}.toList(),
                },
              _ => switch (scope.id) {
                  'today' => {'op': 'move', 'day': x.today, 'all': true},
                  'tomorrow' => {'op': 'move', 'day': x.today + 1, 'all': true},
                  'inbox' => {'op': 'set', 'list': ''},
                  'trash' => {'op': 'trash'},
                  _ => {'op': 'tick', 'day': x.today},
                },
            };
        x.run({'op': 'bulk', 'ids': ids, 'do': op()}, say: 'Moved to $name');
      },
      builder: (context, over, _) => Semantics(
        selected: on,
        button: true,
        child: Material(
          color: over.isNotEmpty
              ? T.accent.withValues(alpha: .3)
              : on
                  ? T.hover
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            hoverColor: T.raised,
            onTap: () => x.show(scope),
            onSecondaryTapUp: onMenu == null
                ? null
                : (e) => onMenu!(context, e.globalPosition),
            child: SizedBox(
              height: 34,
              child: Row(children: [
                SizedBox(width: 10.0 + depth * 16),
                if (open != null)
                  InkWell(
                      onTap: onFold,
                      child: RotatedBox(
                          quarterTurns: open! ? 0 : 3,
                          child: Ic(I.chev, size: 14, color: T.dim)))
                else if (emoji.isNotEmpty)
                  SizedBox(
                      width: 18,
                      child: Text(emoji, style: const TextStyle(fontSize: 13)))
                else
                  Ic(icon, size: 17, color: on ? T.accent : color ?? T.dim),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(name,
                        style: T.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
                if (n > 0 && !const {'done', 'trash', 'wont'}.contains(scope.id))
                  Text('$n', style: T.digits(13, color: T.faint)),
                const SizedBox(width: 10),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> editList(BuildContext context, PlanCtx x, PlanList? l,
    {String folder = ''}) async {
  final draft = PlanList.fromJson(l?.toJson() ??
      PlanList(
              id: 'l${newPlanId()}',
              hue: x.doc.lists.length * 3 % planHues.length,
              folder: folder)
          .toJson())!;
  final c = TextEditingController(text: draft.name);
  final ok = await box<bool>(
    context,
    l == null ? 'New list' : 'Edit list',
    StatefulBuilder(
      builder: (context, set) => SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final e = await pickEmoji(context);
                if (e != null) set(() => draft.emoji = e);
              },
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: T.well, borderRadius: BorderRadius.circular(12)),
                child: draft.emoji.isEmpty
                    ? Ic(I.emoji, color: T.faint)
                    : Text(draft.emoji, style: const TextStyle(fontSize: 20)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Field(c, 'Name', autofocus: true)),
          ]),
          const SizedBox(height: 12),
          HuePick(draft.hue, (h) => set(() => draft.hue = h)),
          const SizedBox(height: 8),
          if (x.doc.folders.isNotEmpty)
            SoftMenu<String>(
              tip: 'Folder',
              items: () => [
                const MenuLine('', 'No folder'),
                for (final f in x.doc.folders)
                  MenuLine(f.id, f.name, on: f.id == draft.folder),
              ],
              onPick: (v) => set(() => draft.folder = v),
              child: _line(
                  'Folder',
                  Text(x.doc.folderById(draft.folder)?.name ?? 'None',
                      style: T.small)),
            ),
          _line('Holds notes',
              Sw('Holds notes', draft.notes, (v) => set(() => draft.notes = v))),
          _line('Keep out of Today and All',
              Sw('Keep out of Today and All', draft.quiet, (v) => set(() => draft.quiet = v))),
          _line('Show in the calendar',
              Sw('Show in the calendar', draft.shown, (v) => set(() => draft.shown = v))),
        ]),
      ),
    ),
    actions: [
      IconBtn(I.check, 'Save', () => Navigator.pop(context, true),
          fill: T.accent, color: T.ink),
    ],
  );
  if (ok != true || c.text.trim().isEmpty) return;
  draft.name = c.text.trim();
  x.run({'op': 'putList', 'list': draft.toJson()});
  if (l == null) x.show(Scope('list', draft.id));
}

Widget _line(String text, Widget end) => SizedBox(
      height: 40,
      child: Row(children: [
        Expanded(child: Text(text, style: T.body)),
        end,
      ]),
    );

Future<void> editFilter(BuildContext context, PlanCtx x, PlanFilter? f) async {
  final draft = PlanFilter.fromJson(
      f?.toJson() ?? PlanFilter(id: 'f${newPlanId()}').toJson())!;
  final c = TextEditingController(text: draft.name);
  const fields = {
    'list': 'List', 'tag': 'Tag', 'priority': 'Priority', 'date': 'Date', //
    'kind': 'Kind', 'text': 'Words',
  };
  const dates = {
    'overdue': 'Overdue', 'today': 'Today', 'tomorrow': 'Tomorrow', //
    'week': 'This week', 'next7': 'Next 7 days', 'month': 'This month',
    'none': 'No date', 'repeat': 'Repeats',
  };
  List<(String, String)> choices(String field) => switch (field) {
        'list' => [
            ('', 'Inbox'),
            for (final l in x.doc.lists) (l.id, l.name),
            for (final o in x.doc.folders) ('folder:${o.id}', 'Folder ${o.name}'),
          ],
        'tag' => [
            ('', 'No tag'),
            for (final t in x.doc.tags) (t.name, t.name),
          ],
        'priority' => [
            for (var p = 3; p >= 0; p--) ('$p', priorityNames[p]),
          ],
        'date' => [for (final e in dates.entries) (e.key, e.value)],
        'kind' => [
            for (final k in [PlanKind.task, PlanKind.event, PlanKind.focus, PlanKind.ooo])
              (k.name, planNames[k]!),
          ],
        _ => const [],
      };
  final ok = await box<bool>(
    context,
    f == null ? 'New filter' : 'Edit filter',
    StatefulBuilder(
      builder: (context, set) => SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Field(c, 'Name', autofocus: true),
          const SizedBox(height: 10),
          Row(children: [
            Btn('All of these', () => set(() => draft.any = false),
                on: !draft.any),
            const SizedBox(width: 8),
            Btn('Any of these', () => set(() => draft.any = true),
                on: draft.any),
          ]),
          for (final (n, r) in draft.rules.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
                decoration: BoxDecoration(
                    color: T.well, borderRadius: BorderRadius.circular(14)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(fields[r.field] ?? r.field,
                                style: T.strong)),
                        InkWell(
                          onTap: () => set(() => draft.rules[n] =
                              FilterRule(r.field, r.values, not: !r.not)),
                          child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Text(r.not ? 'is not' : 'is',
                                  style: T.small.copyWith(color: T.accent))),
                        ),
                        IconBtn(I.x, 'Remove',
                            () => set(() => draft.rules.removeAt(n)),
                            bare: true, box: 30, size: 12),
                      ]),
                      if (r.field == 'text')
                        TextFormField(
                          initialValue: r.values.join(', '),
                          style: T.body,
                          cursorColor: T.accent,
                          onChanged: (v) => draft.rules[n] = FilterRule(
                              'text',
                              [
                                for (final w in v.split(','))
                                  if (w.trim().isNotEmpty) w.trim(),
                              ],
                              not: r.not),
                          decoration: InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              hintText: 'Words, with commas between',
                              hintStyle: T.small),
                        )
                      else
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final (v, name) in choices(r.field))
                            Material(
                              color: r.values.contains(v) ? T.accent : T.hover,
                              borderRadius: BorderRadius.circular(12),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => set(() {
                                  draft.rules[n] = FilterRule(
                                      r.field,
                                      r.values.contains(v)
                                          ? ([...r.values]..remove(v))
                                          : [...r.values, v],
                                      not: r.not);
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  child: Text(name,
                                      style: T.small.copyWith(
                                          color: r.values.contains(v)
                                              ? T.ink
                                              : T.text)),
                                ),
                              ),
                            ),
                        ]),
                    ]),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in fields.entries)
              Btn(e.value, () => set(() => draft.rules.add(FilterRule(e.key, []))),
                  icon: I.plus),
          ]),
          const SizedBox(height: 8),
          Text(
              '${x.doc.items.where((i) => i.live && isTask(i) && !i.closed && x.doc.matches(draft, i, x.today)).length} tasks match',
              style: T.small),
        ]),
      ),
    ),
    width: 440,
    actions: [
      IconBtn(I.check, 'Save', () => Navigator.pop(context, true),
          fill: T.accent, color: T.ink),
    ],
  );
  if (ok != true || c.text.trim().isEmpty) return;
  draft.name = c.text.trim();
  x.run({'op': 'putFilter', 'filter': draft.toJson()});
  x.show(Scope('filter', draft.id));
}

// --------------------------------------------------------------- the middle

class ScopeView extends StatefulWidget {
  const ScopeView({super.key, required this.onSide, required this.side});
  final VoidCallback onSide;
  final bool side;

  @override
  State<ScopeView> createState() => _ScopeViewState();
}

class _ScopeViewState extends State<ScopeView> {
  final _quick = TextEditingController();
  final _focus = FocusNode();
  // For scopes that are not lists these are kept only while on show.
  ListView2 _view = ListView2.list;
  SortBy _sort = SortBy.date;
  GroupBy _group = GroupBy.date;
  bool _done = false;

  PlanCtx get x => PlanScope.of(context);
  Scope get s => x.scope;
  PlanList? get list => s.kind == 'list' ? x.doc.listById(s.id) : null;

  ListView2 get view => list?.view ?? _view;
  SortBy get sort => list?.sort ?? _sort;
  GroupBy get group => list?.group ?? _group;
  bool get showDone => list?.showDone ?? _done;

  @override
  void dispose() {
    _quick.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _choose({ListView2? view, SortBy? sort, GroupBy? group, bool? done}) {
    final l = list;
    if (l != null) {
      x.run({
        'op': 'putList',
        'list': {
          ...l.toJson(),
          if (view != null) 'view': view.name,
          if (sort != null) 'sort': sort.name,
          if (group != null) 'group': group.name,
          'done': ?done,
        },
      });
    } else {
      setState(() {
        _view = view ?? _view;
        _sort = sort ?? _sort;
        _group = group ?? _group;
        _done = done ?? _done;
      });
    }
  }

  String get _title => switch (s.kind) {
        'smart' => smartNames[s.id] ?? '',
        'list' => list?.name ?? 'Inbox',
        'folder' => x.doc.folderById(s.id)?.name ?? '',
        'tag' => '#${s.id}',
        _ => x.doc.filters.where((f) => f.id == s.id).firstOrNull?.name ?? '',
      };

  bool get _bin => s == const Scope('smart', 'trash');
  bool get _log =>
      s.kind == 'smart' && const {'done', 'wont', 'trash'}.contains(s.id);

  void _add() {
    final text = _quick.text;
    _quick.clear();
    if (text.contains('\n')) {
      x.addLines(text, into: s);
    } else {
      x.quickAdd(text, into: s);
    }
    setState(() {});
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final day = dateOf(x.today);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 44,
        child: Row(children: [
          IconBtn(I.sidebar, widget.side ? 'Fold the lists' : 'Open the lists',
              widget.onSide,
              bare: true, box: 36),
          const SizedBox(width: 6),
          Expanded(
              child: Row(children: [
            Flexible(
                child: Text(_title,
                    style: T.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            if (s.id == 'today') ...[
              const SizedBox(width: 10),
              Text('${dayNames[day.weekday - 1]} ${day.day}', style: T.small),
            ],
          ])),
          if (!_log) ...[
            ViewSwitch(const [
              (I.list, 'List'),
              (I.columns, 'Board'),
              (I.timeline, 'Timeline'),
            ], view.index, (i) => _choose(view: ListView2.values[i])),
            const SizedBox(width: 8),
            SoftMenu<Object>(
              tip: 'Group and sort',
              items: () => [
                for (final (g, n) in const [
                  (GroupBy.none, 'No groups'),
                  (GroupBy.section, 'By section'),
                  (GroupBy.date, 'By date'),
                  (GroupBy.priority, 'By priority'),
                  (GroupBy.list, 'By list'),
                  (GroupBy.tag, 'By tag'),
                ])
                  MenuLine<Object>(g, n, icon: I.lines, on: g == group),
                const MenuLine<Object>('', '', line: true),
                for (final (o, n) in const [
                  (SortBy.manual, 'My order'),
                  (SortBy.date, 'Date'),
                  (SortBy.priority, 'Priority'),
                  (SortBy.title, 'Name'),
                  (SortBy.tag, 'Tag'),
                  (SortBy.created, 'Newest first'),
                  (SortBy.changed, 'Last changed'),
                ])
                  MenuLine<Object>(o, n, icon: I.sort, on: o == sort),
                const MenuLine<Object>('', '', line: true),
                MenuLine<Object>('done', 'Show completed',
                    icon: I.check, on: showDone),
                if (list != null)
                  const MenuLine<Object>('section', 'New section', icon: I.plus),
                if (x.doc.templates.isNotEmpty)
                  const MenuLine<Object>('template', 'Add from a template',
                      icon: I.star),
                const MenuLine<Object>('copy', 'Copy as text', icon: I.clip),
              ],
              onPick: (v) => unawaited(_menu(v)),
              child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration:
                      BoxDecoration(color: T.key, shape: BoxShape.circle),
                  child: const Ic(I.sort)),
            ),
          ],
          if (_bin)
            IconBtn(
                I.trash,
                'Empty the trash',
                () => x.run({'op': 'emptyBin'}, say: 'The trash is empty')),
          const SizedBox(width: 8),
          IconBtn(I.undo, 'Undo', x.canUndo ? x.undo : null,
              color: x.canUndo ? null : T.faint),
          const SizedBox(width: 4),
        ]),
      ),
      if (!_log) _quickAdd(),
      const SizedBox(height: 6),
      Expanded(
          child: switch (_log ? ListView2.list : view) {
        ListView2.list => TaskList(
            group: group, sort: sort, showDone: showDone, scope: s),
        ListView2.board => TaskBoard(
            scope: s,
            group: group == GroupBy.none ? GroupBy.section : group,
            sort: sort,
            showDone: showDone),
        ListView2.timeline => TaskTimeline(scope: s, group: group),
      }),
      if (x.picked.isNotEmpty) const BatchBar(),
    ]);
  }

  Future<void> _menu(Object v) async {
    if (v is GroupBy) _choose(group: v);
    if (v is SortBy) _choose(sort: v);
    switch (v) {
      case 'done':
        _choose(done: !showDone);
      case 'section':
        final n = await askText(context, 'New section');
        if (n == null || n.isEmpty || !mounted) return;
        final l = PlanList.fromJson(list!.toJson())!
          ..sections.add(PlanSection('s${newPlanId()}', n));
        x.run({'op': 'putList', 'list': l.toJson()});
      case 'template':
        final t = await box<PlanTemplate>(
          context,
          'Templates',
          Builder(
            builder: (c) => ListView(shrinkWrap: true, children: [
              for (final t in x.doc.templates)
                Line(
                    title: t.name,
                    onTap: () => Navigator.pop(c, t),
                    trailing: [
                      IconBtn(I.x, 'Forget ${t.name}', () {
                        x.run({'op': 'delTemplate', 'template': t.id});
                        Navigator.pop(c);
                      }, bare: true, box: 30, size: 12),
                    ]),
            ]),
          ),
          width: 320,
        );
        if (t == null || !mounted) return;
        final id = newPlanId();
        x.run({
          'op': 'put',
          'item': {
            ...t.item,
            'id': id,
            'list': s.kind == 'list' ? s.id : t.item['list'],
            if (s.id == 'today') 'day': x.today,
            'made': x.now.millisecondsSinceEpoch,
          },
        });
        x.select(x.doc.byId(id));
      case 'copy':
        await x.copyText([
          for (final g in x.doc.rowsOf(s, x.today, group: group, sort: sort)) ...[
            if (g.name.isNotEmpty) '\n${g.name}',
            for (final r in g.rows) '${'  ' * r.depth}- ${r.item.title}',
          ],
        ].join('\n').trim());
    }
  }

  Widget _quickAdd() {
    final text = _quick.text;
    final p = text.trim().isEmpty
        ? null
        : parseQuick(text, x.now, plain: true, lists: x.doc.lists);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): _add,
          const SingleActivator(LogicalKeyboardKey.enter, shift: true): () {
            final i = x.quickAdd(_quick.text, into: s);
            _quick.clear();
            if (i != null) x.select(i);
          },
        },
        child: Field(_quick, 'Add a task.  tomorrow 3pm  !high  #tag  ~list',
            focusNode: _focus, onChanged: (_) => setState(() {}), lines: 1),
      ),
      if (p != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 0, 0),
          child: Wrap(spacing: 6, runSpacing: 4, children: [
            if (p.item.day != null)
              _chip(I.calendar,
                  '${relDay(p.item.day!, x.today)}${p.item.timed ? ' ${clock(p.item.start!)}' : ''}'),
            if (p.item.repeats) _chip(I.loop, p.item.rule.label(p.item.day ?? x.today)),
            if (p.item.priority > 0)
              _chip(I.flag, priorityNames[p.item.priority],
                  priorityColor(p.item.priority)),
            for (final t in p.item.tags) _chip(I.tag, t),
            if (p.item.list.isNotEmpty)
              _chip(I.folder, x.doc.listById(p.item.list)!.name),
            if (p.listName.isNotEmpty) _chip(I.folder, 'New list ${p.listName}'),
            for (final b in p.item.bells) _chip(I.bell, bellText(b)),
          ]),
        ),
    ]);
  }

  Widget _chip(IcData icon, String text, [Color? c]) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: T.raised, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Ic(icon, size: 13, color: c ?? T.accent),
          const SizedBox(width: 5),
          Text(text, style: T.small.copyWith(color: T.text)),
        ]),
      );
}

// ------------------------------------------------------------------------ list

class TaskList extends StatelessWidget {
  const TaskList(
      {super.key,
      required this.scope,
      required this.group,
      required this.sort,
      required this.showDone});
  final Scope scope;
  final GroupBy group;
  final SortBy sort;
  final bool showDone;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final groups = x.doc.rowsOf(scope, x.today,
        group: group,
        sort: sort,
        showDone: showDone,
        folded: x.folded,
        empty: scope.kind == 'list' && group == GroupBy.section);
    final order = [for (final g in groups) for (final r in g.rows) r.item.id];
    if (groups.isEmpty || (order.isEmpty && groups.length < 2)) {
      return Empty(switch (scope.id) {
        'today' => 'Nothing left for today.',
        'trash' => 'The trash is empty.',
        'done' => 'Nothing finished yet.',
        'wont' => 'Nothing here.',
        _ => 'No tasks yet. Type above to add one.',
      });
    }
    return ListView(children: [
      for (final g in groups) ...[
        if (g.name.isNotEmpty || groups.length > 1)
          _GroupHead(scope, g, group),
        if (!x.folded.contains('g:${g.id}'))
          for (final r in g.rows)
            TaskRow(r,
                key: ValueKey('${g.id}/${r.item.id}/${r.day}'),
                order: order,
                group: g,
                by: group,
                sort: sort,
                scope: scope),
      ],
      const SizedBox(height: 40),
    ]);
  }
}

class _GroupHead extends StatelessWidget {
  const _GroupHead(this.scope, this.g, this.by);
  final Scope scope;
  final RowGroup g;
  final GroupBy by;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final shut = x.folded.contains('g:${g.id}');
    final late = by == GroupBy.date && g.id == 'late';
    final section = scope.kind == 'list' && by == GroupBy.section && g.id.isNotEmpty && g.id != 'done';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          shut ? x.folded.remove('g:${g.id}') : x.folded.add('g:${g.id}');
          x.refresh();
        },
        onSecondaryTapUp: !section
            ? null
            : (e) async {
                final v = await menuAt(context, e.globalPosition, [
                  const MenuLine('name', 'Rename', icon: I.edit),
                  MenuLine('del', 'Remove the section', icon: I.trash, color: T.danger),
                ]);
                final l = x.doc.listById(scope.id);
                if (l == null || v == null || !context.mounted) return;
                final copy = PlanList.fromJson(l.toJson())!;
                final s = copy.sections.firstWhere((s) => s.id == g.id);
                if (v == 'del') {
                  copy.sections.remove(s);
                } else {
                  final n = await askText(context, 'Rename the section', value: s.name);
                  if (n == null || n.isEmpty) return;
                  s.name = n;
                }
                x.run({'op': 'putList', 'list': copy.toJson()});
              },
        child: SizedBox(
          height: 30,
          child: Row(children: [
            const SizedBox(width: 8),
            RotatedBox(
                quarterTurns: shut ? 3 : 0,
                child: Ic(I.chev, size: 13, color: T.dim)),
            const SizedBox(width: 8),
            Text(g.name.isEmpty ? 'No section' : g.name,
                style: T.small.copyWith(
                    color: late ? T.danger : T.dim,
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Text('${g.rows.length}', style: T.digits(12, color: T.faint)),
            const Spacer(),
            if (late)
              InkWell(
                  onTap: () => x.run({
                        'op': 'bulk',
                        'ids': [for (final r in g.rows) r.item.id],
                        'do': {'op': 'move', 'day': x.today, 'all': true},
                      }, say: 'Moved to today'),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text('Move to today',
                          style: T.small.copyWith(color: T.accent)))),
          ]),
        ),
      ),
    );
  }
}

/// One task as a line: tick, title, what it carries, and its date.
class TaskRow extends StatefulWidget {
  const TaskRow(this.row,
      {super.key,
      this.order = const [],
      this.group,
      this.by = GroupBy.none,
      this.sort = SortBy.manual,
      this.scope = const Scope('smart', 'all')});
  final Row2 row;
  final List<String> order;
  final RowGroup? group;
  final GroupBy by;
  final SortBy sort;
  final Scope scope;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> {
  bool _over = false;
  PlanItem get i => widget.row.item;

  // Dropped on the right half it goes inside; otherwise it goes before.
  void _drop(PlanCtx x, PlanItem d, bool inside) {
    if (d.id == i.id) return;
    if (inside) {
      x.run({'op': 'set', 'id': d.id, 'parent': i.id});
      return;
    }
    final g = widget.group;
    final ids = [
      for (final r in g?.rows ?? const <Row2>[])
        if (r.item.id != d.id) r.item.id,
    ];
    ids.insert(max(0, ids.indexOf(i.id)), d.id);
    x.run({
      'op': 'many',
      'ops': [
        {'op': 'set', 'id': d.id, 'parent': i.parent, ...fieldFor(x, widget.by, g?.id ?? '')},
        if (widget.by == GroupBy.date && g != null && dayFor(x, g.id) != null)
          {'op': 'move', 'id': d.id, 'day': dayFor(x, g.id), 'all': true},
        for (final (k, id) in ids.indexed)
          {'op': 'set', 'id': id, 'order': k + 1},
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final r = widget.row;
    final done = r.item.repeats
        ? r.day != null && i.done.contains(r.day)
        : i.doneAt != null;
    final late = isLate(i, x.today);
    final on = x.sel == i.id, picked = x.picked.contains(i.id);
    final kids = r.parts > 0;
    final list = x.doc.listById(i.list);
    final line = Padding(
      padding: EdgeInsets.only(left: r.depth * 22.0),
      child: Material(
        color: picked
            ? T.accent.withValues(alpha: .2)
            : on
                ? T.hover
                : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: T.raised,
          onTap: () {
            final k = HardwareKeyboard.instance;
            if (k.isControlPressed || k.isShiftPressed) {
              x.pick(i.id, range: k.isShiftPressed, order: widget.order);
            } else if (x.picked.isNotEmpty) {
              x.picked.clear();
              x.select(i, r.day);
            } else {
              x.select(i, r.day);
            }
          },
          onSecondaryTapUp: (e) async {
            final v =
                await menuAt(context, e.globalPosition, taskMenu(i, x.today));
            if (v != null && context.mounted) {
              await runTaskMenu(context, x, i, v, r.day);
            }
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: LayoutBuilder(builder: (context, size) {
              final narrow = size.maxWidth < 460;
              return Row(children: [
              SizedBox(
                width: 22,
                child: kids
                    ? InkWell(
                        onTap: () {
                          x.folded.contains(i.id)
                              ? x.folded.remove(i.id)
                              : x.folded.add(i.id);
                          x.refresh();
                        },
                        child: RotatedBox(
                            quarterTurns: x.folded.contains(i.id) ? 3 : 0,
                            child: Ic(I.chev, size: 13, color: T.faint)))
                    : null,
              ),
              if (i.kind == PlanKind.note)
                Padding(
                    padding: const EdgeInsets.all(7),
                    child: Ic(I.note, size: 18, color: T.dim))
              else if (i.kind == PlanKind.countdown)
                Padding(
                    padding: const EdgeInsets.all(7),
                    child: Ic(I.flag, size: 18, color: T.accent))
              else
                TickBox(i, () => i.live ? x.tick(i, r.day) : null, done: done),
              const SizedBox(width: 6),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${i.emoji} ${i.title}'.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.body.copyWith(
                                color: done || i.wont ? T.faint : T.text,
                                decoration: done || i.wont
                                    ? TextDecoration.lineThrough
                                    : null)),
                        if (i.desc.isNotEmpty ||
                            i.tags.isNotEmpty ||
                            i.checks.isNotEmpty ||
                            kids)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(children: [
                              if (kids)
                                _bit(I.list, '${r.ticked}/${r.parts}'),
                              if (i.checks.isNotEmpty)
                                _bit(I.check,
                                    '${i.checks.where((c) => c.done).length}/${i.checks.length}'),
                              for (final t in i.tags.take(narrow ? 0 : 3))
                                Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: TagChip(t,
                                        onTap: () => x.show(Scope('tag', t)))),
                              if (i.desc.isNotEmpty)
                                Flexible(
                                    child: Text(
                                        i.desc.split('\n').first,
                                        style: T.small,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis)),
                            ]),
                          ),
                      ]),
                ),
              ),
              if (i.pinned)
                Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Ic(I.pin, size: 14, color: T.accent)),
              if (i.bells.isNotEmpty && !narrow)
                Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Ic(I.bell, size: 13, color: T.faint)),
              if (i.repeats)
                Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Ic(I.loop, size: 13, color: T.faint)),
              if (list != null && widget.scope.kind != 'list' && !narrow) ...[
                const SizedBox(width: 10),
                ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text('${list.emoji} ${list.name}'.trim(),
                        style: T.small.copyWith(color: hueText(list.hue)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
              ],
              if (r.day != null) ...[
                const SizedBox(width: 10),
                Text(
                    '${relDay(r.day!, x.today)}${i.timed && !narrow ? ' ${clock(i.start!)}' : ''}',
                    style: T.small.copyWith(
                        color: late
                            ? T.danger
                            : r.day == x.today
                                ? T.accent
                                : T.dim)),
              ],
              const SizedBox(width: 10),
            ]);
            }),
          ),
        ),
      ),
    );
    return DragTarget<PlanItem>(
      onMove: (_) => _over ? null : setState(() => _over = true),
      onLeave: (_) => setState(() => _over = false),
      onAcceptWithDetails: (e) {
        setState(() => _over = false);
        final b = context.findRenderObject()! as RenderBox;
        final at = b.globalToLocal(e.offset);
        _drop(x, e.data, at.dx > b.size.width * .35);
      },
      builder: (context, over, _) => Container(
        decoration: BoxDecoration(
            border: Border(
                top: BorderSide(
                    color: _over ? T.accent : Colors.transparent, width: 2))),
        child: Draggable<PlanItem>(
          data: i,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: DragChip(i, x.picked.contains(i.id) ? x.picked.length : 1),
          childWhenDragging: Opacity(opacity: .4, child: line),
          child: line,
        ),
      ),
    );
  }

  Widget _bit(IcData icon, String text) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Ic(icon, size: 12, color: T.faint),
          const SizedBox(width: 3),
          Text(text, style: T.small),
        ]),
      );
}

/// What follows the pointer while a task is dragged.
class DragChip extends StatelessWidget {
  const DragChip(this.i, this.n, {super.key});
  final PlanItem i;
  final int n;

  @override
  Widget build(BuildContext context) => Material(
        color: T.hover.withAlpha(255),
        elevation: 8,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(n > 1 ? '$n tasks' : '${i.emoji} ${i.title}'.trim(),
                    style: T.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis))),
      );
}

/// The field a group stands for, as a change to an item dropped into it.
Map<String, Object?> fieldFor(PlanCtx x, GroupBy by, String id) => switch (by) {
      GroupBy.section => id == 'done' ? {} : {'section': id},
      GroupBy.priority => {'priority': int.tryParse(id) ?? 0},
      GroupBy.list => {'list': id},
      GroupBy.tag => id.isEmpty ? {} : {'tags': [id]},
      _ => {},
    };

int? dayFor(PlanCtx x, String id) => switch (id) {
      'late' => x.today - 1,
      'today' => x.today,
      'tomorrow' => x.today + 1,
      'week' => x.today + 2,
      'later' => x.today + 7,
      _ => null,
    };

/// Changes several tasks at once.
class BatchBar extends StatelessWidget {
  const BatchBar({super.key});

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final ids = x.picked.toList();
    void all(Map<String, Object?> op, {String? say}) =>
        x.run({'op': 'bulk', 'ids': ids, 'do': op}, say: say);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Center(
        child: Glass(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 12),
            Text('${ids.length}', style: T.digits(18)),
            const SizedBox(width: 8),
            IconBtn(I.check, 'Complete',
                () => all({'op': 'tick', 'day': x.today}, say: 'Completed ${ids.length}'),
                bare: true, tipBelow: false),
            IconBtn(I.calendar, 'Set the day', () async {
              final p = await pickDay(context, null, x.today);
              if (p != null) all({'op': 'move', 'day': p.$1, 'all': true});
            }, bare: true, tipBelow: false),
            for (var p = 3; p >= 0; p--)
              IconBtn(I.flag, priorityNames[p],
                  () => all({'op': 'set', 'priority': p}),
                  bare: true, box: 32, size: 17, tipBelow: false,
                  color: priorityColor(p)),
            IconBtn(I.tag, 'Tags', () async {
              final t = await pickTags(context, x, {});
              if (t != null && t.isNotEmpty) {
                x.run({
                  'op': 'many',
                  'ops': [
                    for (final id in ids)
                      {
                        'op': 'set',
                        'id': id,
                        'tags': {...?x.doc.byId(id)?.tags, ...t}.toList(),
                      },
                  ],
                });
              }
            }, bare: true, tipBelow: false),
            SoftMenu<String>(
              tip: 'Move to a list',
              items: () => listLines(x.doc, '-'),
              onPick: (v) => all({'op': 'set', 'list': v}),
              child: const SizedBox.square(
                  dimension: 40, child: Center(child: Ic(I.folder))),
            ),
            IconBtn(I.pin, 'Pin', () => all({'op': 'set', 'pinned': true}),
                bare: true, tipBelow: false),
            IconBtn(I.trash, 'Delete',
                () => all({'op': 'trash'}, say: 'Deleted ${ids.length}'),
                bare: true, tipBelow: false),
            IconBtn(I.x, 'Choose none', () {
              x.picked.clear();
              x.refresh();
            }, bare: true, tipBelow: false),
          ]),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------- board

class TaskBoard extends StatelessWidget {
  const TaskBoard(
      {super.key,
      required this.scope,
      required this.group,
      required this.sort,
      required this.showDone});
  final Scope scope;
  final GroupBy group;
  final SortBy sort;
  final bool showDone;

  @override
  Widget build(BuildContext context) {
    final x = PlanScope.of(context);
    final by = group == GroupBy.section && scope.kind != 'list' ? GroupBy.date : group;
    final cols = x.doc.rowsOf(scope, x.today,
        group: by, sort: sort, showDone: showDone, empty: true, nest: false);
    return ListView(scrollDirection: Axis.horizontal, children: [
      for (final g in cols) _col(context, x, g, by),
      if (scope.kind == 'list' && by == GroupBy.section)
        Align(
          alignment: Alignment.topLeft,
          child: Btn('New section', () async {
            final n = await askText(context, 'New section');
            final l = x.doc.listById(scope.id);
            if (n == null || n.isEmpty || l == null) return;
            x.run({
              'op': 'putList',
              'list': (PlanList.fromJson(l.toJson())!
                    ..sections.add(PlanSection('s${newPlanId()}', n)))
                  .toJson(),
            });
          }, icon: I.plus),
        ),
    ]);
  }

  Widget _col(BuildContext context, PlanCtx x, RowGroup g, GroupBy by) =>
      DragTarget<PlanItem>(
        onAcceptWithDetails: (e) {
          final d = dayFor(x, g.id);
          x.run({
            'op': 'many',
            'ops': [
              if (g.id == 'done')
                {'op': 'tick', 'id': e.data.id, 'day': x.today}
              else ...[
                {'op': 'set', 'id': e.data.id, ...fieldFor(x, by, g.id)},
                if (by == GroupBy.date)
                  {'op': 'move', 'id': e.data.id, 'day': d, 'all': true},
              ],
            ],
          });
        },
        builder: (context, over, _) => Container(
          width: 248,
          margin: const EdgeInsets.only(right: 10),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: over.isNotEmpty ? T.hover : T.raised,
              borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            SizedBox(
              height: 32,
              child: Row(children: [
                const SizedBox(width: 6),
                Expanded(
                    child: Text(g.name.isEmpty ? 'No section' : g.name,
                        style: T.strong,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
                Text('${g.rows.length}', style: T.digits(13, color: T.dim)),
                if (g.id != 'done')
                  IconBtn(I.plus, 'Add here', () async {
                    final n = await askText(context, 'Add to ${g.name.isEmpty ? 'this list' : g.name}');
                    if (n == null || n.isEmpty) return;
                    final i = x.quickAdd(n, into: scope);
                    if (i == null) return;
                    x.run({
                      'op': 'many',
                      'ops': [
                        {'op': 'set', 'id': i.id, ...fieldFor(x, by, g.id)},
                        if (by == GroupBy.date && i.day == null)
                          {'op': 'move', 'id': i.id, 'day': dayFor(x, g.id), 'all': true},
                      ],
                    });
                  }, bare: true, box: 30, size: 15),
              ]),
            ),
            Expanded(
              child: ListView(children: [
                for (final r in g.rows)
                  Draggable<PlanItem>(
                    data: r.item,
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    feedback: DragChip(r.item, 1),
                    child: _card(context, x, r),
                  ),
              ]),
            ),
          ]),
        ),
      );

  Widget _card(BuildContext context, PlanCtx x, Row2 r) {
    final i = r.item;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: T.smoke,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => x.select(i, r.day),
          onSecondaryTapUp: (e) async {
            final v = await menuAt(context, e.globalPosition, taskMenu(i, x.today));
            if (v != null && context.mounted) {
              await runTaskMenu(context, x, i, v, r.day);
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 10, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TickBox(i, () => x.tick(i, r.day), done: i.closed, size: 17),
              const SizedBox(width: 2),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${i.emoji} ${i.title}'.trim(),
                            style: T.body.copyWith(
                                color: i.closed ? T.faint : T.text)),
                        if (i.tags.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Wrap(spacing: 4, runSpacing: 4, children: [
                                for (final t in i.tags) TagChip(t),
                              ])),
                        if (r.day != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                                '${relDay(r.day!, x.today)}${i.timed ? ' ${clock(i.start!)}' : ''}',
                                style: T.small.copyWith(
                                    color: isLate(i, x.today)
                                        ? T.danger
                                        : T.dim)),
                          ),
                      ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
