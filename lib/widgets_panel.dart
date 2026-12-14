import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'live_panels.dart';
import 'modules/planner_doc.dart';
import 'modules/widgets_doc.dart';

const layoutIcons = <String, IcData>{
  'work': I.work,
  'home': I.home,
  'heart': I.heart,
  'target': I.target,
  'plane': I.plane,
  'star': I.star,
  'grid': I.grid,
  'code': I.code,
};

const widgetIcons = <WidgetKind, IcData>{
  WidgetKind.playing: I.wave,
  WidgetKind.focus: I.timer,
  WidgetKind.next: I.arrow,
  WidgetKind.todo: I.list,
  WidgetKind.memory: I.columns,
  WidgetKind.cpu: I.keys,
  WidgetKind.shelf: I.shelf,
  WidgetKind.clock: I.clock,
  WidgetKind.battery: I.battery,
  WidgetKind.mixer: I.mixer,
  WidgetKind.notes: I.note,
  WidgetKind.clipboard: I.clip,
  WidgetKind.calendar: I.calendar,
  WidgetKind.habit: I.loop,
  WidgetKind.banner: I.star,
  WidgetKind.leave: I.plane,
  WidgetKind.sessions: I.target,
  WidgetKind.pause: I.cup,
  WidgetKind.ambient: I.rain,
};

/// The kinds offered while editing.
const addable = [
  WidgetKind.calendar, WidgetKind.mixer, WidgetKind.clock, WidgetKind.notes, //
  WidgetKind.clipboard, WidgetKind.todo, WidgetKind.next, WidgetKind.focus,
  WidgetKind.playing, WidgetKind.habit, WidgetKind.memory, WidgetKind.cpu,
  WidgetKind.battery, WidgetKind.shelf, WidgetKind.ambient,
];


class HomePanel extends StatefulWidget {
  const HomePanel(this.app, {super.key});
  final App app;

  @override
  State<HomePanel> createState() => _HomePanelState();
}

class _HomePanelState extends State<HomePanel> {
  Timer? _poll;
  Map<dynamic, dynamic> _stats = const {};
  final _name = TextEditingController();
  bool _naming = false;

  App get app => widget.app;

  @override
  void initState() {
    super.initState();
    unawaited(app.widgets.refresh());
    unawaited(app.audio.refresh());
    unawaited(_read());
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _read());
  }

  Future<void> _read() async {
    final s = await app.bridge.call<Map<dynamic, dynamic>>('stats');
    if (mounted) setState(() => _stats = s ?? _stats);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _name.dispose();
    // Leaving the panel ends an unfinished edit.
    if (app.widgets.editing) scheduleMicrotask(app.widgets.cancel);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.widgets,
        builder: (context, _) {
          final w = app.widgets;
          return DecoratedBox(
            decoration: const BoxDecoration(),
            child: DecoratedBox(
              decoration: const BoxDecoration(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                child: Column(children: [
                  w.editing ? _editHead() : _head(),
                  const SizedBox(height: 8),
                  if (!w.editing) StartHere(app),
                  if (!w.editing) _context(),
                  Expanded(
                      child: w.editing
                          ? WidgetGridEditor(app)
                          : WidgetGrid(app, _stats)),
                  if (w.editing) _editTools(),
                ]),
              ),
            ),
          );
        },
      );

  Widget _head() {
    final w = app.widgets;
    return SizedBox(
      height: 40,
      child: Row(children: [
        Expanded(
            child: Text(w.layout.name,
                style: T.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Stack(children: [
          ViewSwitch([
            for (final l in w.layouts)
              (
                layoutIcons[l.icon] ?? I.grid,
                l.id == w.suggested ? '${l.name}, suggested' : l.name
              ),
          ], max(0, w.layouts.indexWhere((l) => l.id == w.current)),
              (i) => w.pick(w.layouts[i].id)),
          if (w.suggested != null)
            Positioned(
              left: 3 +
                  48.0 * w.layouts.indexWhere((l) => l.id == w.suggested) +
                  32,
              top: 7,
              child: IgnorePointer(
                  child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle, color: T.accent))),
            ),
        ]),
      ]),
    );
  }

  static IcData _ruleIcon(String kind) => switch (kind) {
        'wifi' || 'away' => I.wifi,
        'event' => I.calendar,
        _ => I.clock,
      };

  Widget _context() {
    final w = app.widgets;
    if (_naming) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Expanded(child: Field(_name, 'Name this layout', autofocus: true)),
          const SizedBox(width: 8),
          IconBtn(I.x, 'Cancel', () => setState(() => _naming = false)),
          const SizedBox(width: 8),
          IconBtn(I.check, 'Add layout', () {
            setState(() => _naming = false);
            w.addLayout(_name.text);
            _name.clear();
          }, fill: T.accent, color: T.ink),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        height: 40,
        child: Row(children: [
          Expanded(
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final r in w.layout.rules)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Center(
                    child: Tip(
                      message: 'Opens by itself: ${r.label}',
                      child: Container(
                        height: 28,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                            color: T.well.withValues(alpha: .6),
                            borderRadius: BorderRadius.circular(14)),
                        child: Row(children: [
                          Ic(_ruleIcon(r.kind), size: 15, color: T.accent),
                          const SizedBox(width: 7),
                          Text(r.label,
                              style: T.small.copyWith(color: T.text)),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          IconBtn(I.tune, 'When it opens by itself', _rules,
              fill: T.well.withValues(alpha: .6)),
          const SizedBox(width: 8),
          IconBtn(I.edit, 'Edit this layout', w.edit,
              fill: T.well.withValues(alpha: .6)),
          const SizedBox(width: 8),
          IconBtn(I.plus, 'New layout', () => setState(() => _naming = true),
              fill: T.well.withValues(alpha: .6)),
        ]),
      ),
    );
  }

  void _rules() => unawaited(showFDialog<void>(
      context: context,
      builder: (context, style, animation) => RulesDialog(app)));

  Widget _editHead() {
    final w = app.widgets;
    return SizedBox(
      height: 40,
      child: Row(children: [
        Expanded(child: Text(w.layout.name, style: T.title)),
        IconBtn(I.x, 'Cancel', w.cancel),
        const SizedBox(width: 8),
        IconBtn(I.check, 'Save layout', w.keep, fill: T.accent, color: T.ink),
      ]),
    );
  }

  Widget _editTools() {
    final w = app.widgets;
    final s = w.selected;
    final sizes = s == null ? const <(int, int)>[] : sizesOf(s.kind);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [
        if (s != null)
          ViewSwitch([
            for (final (ww, hh) in sizes)
              (
                hh > 1 ? I.large : (ww > 1 ? I.wide : I.small),
                hh > 1 ? 'Large' : (ww > 2 ? 'Full width' : ww > 1 ? 'Wide' : 'Small')
              ),
          ], sizes.indexOf((s.w, s.h)).clamp(0, sizes.length - 1),
              (i) => w.resize(s, sizes[i].$1, sizes[i].$2))
        else
          Text('Drag to move. Pick one to resize it.', style: T.small),
        const Spacer(),
        IconBtn(I.undo, 'Undo', w.canUndo ? w.undo : null,
            color: w.canUndo ? null : T.faint),
        const SizedBox(width: 8),
        IconBtn(I.again, 'Reset layout', w.reset),
        const SizedBox(width: 8),
        s == null
            ? IconBtn(I.trash, 'Delete this layout',
                w.layouts.length > 1 ? w.removeLayout : null)
            : IconBtn(I.trash, 'Remove widget', () => w.remove(s)),
      ]),
    );
  }
}

/// Floats under the panel while a layout is edited.
class AddTray extends StatelessWidget {
  const AddTray(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final k in addable)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: IconBtn(
                  widgetIcons[k]!, 'Add ${widgetNames[k]!.toLowerCase()}',
                  () => app.widgets.add(k),
                  bare: true, tipBelow: false),
            ),
        ],
      );
}

// --------------------------------------------------------------------- grid

const _gap = 12.0, _rowH = 104.0;

Rect _cell(WidgetItem i, double colW) => Rect.fromLTWH(
    i.x * (colW + _gap),
    i.y * (_rowH + _gap),
    i.w * colW + (i.w - 1) * _gap,
    i.h * _rowH + (i.h - 1) * _gap);

class WidgetGrid extends StatelessWidget {
  const WidgetGrid(this.app, this.stats, {super.key});
  final App app;
  final Map<dynamic, dynamic> stats;

  @override
  Widget build(BuildContext context) {
    final items = app.widgets.layout.items;
    if (items.isEmpty) {
      return Center(
          child: IconBtn(I.edit, 'Add widgets', app.widgets.edit, box: 56));
    }
    // A rail has room for two columns; the widgets keep their order.
    final cols = app.pill.side ? 2 : gridCols;
    final shown = cols == gridCols ? items : flow(items, cols);
    final rows = shown.fold(2, (m, i) => max(m, i.y + i.h));
    return LayoutBuilder(builder: (context, box) {
      final colW = (box.maxWidth - _gap * (cols - 1)) / cols;
      return SingleChildScrollView(
        child: SizedBox(
          height: rows * (_rowH + _gap) - _gap,
          child: Stack(children: [
            for (final i in shown)
              Positioned.fromRect(
                  rect: _cell(i, colW), child: WidgetTile(app, i, stats)),
          ]),
        ),
      );
    });
  }
}

class WidgetGridEditor extends StatefulWidget {
  const WidgetGridEditor(this.app, {super.key});
  final App app;

  @override
  State<WidgetGridEditor> createState() => _WidgetGridEditorState();
}

class _WidgetGridEditorState extends State<WidgetGridEditor> {
  WidgetItem? _drag;
  Offset _at = Offset.zero; // top left while dragging

  @override
  Widget build(BuildContext context) {
    final w = widget.app.widgets;
    return Container(
      decoration: BoxDecoration(
          color: T.well, borderRadius: BorderRadius.circular(16)),
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(builder: (context, box) {
        final colW = (box.maxWidth - _gap * (gridCols - 1)) / gridCols;
        final rows = max(
            3, w.items.fold(0, (m, i) => max(m, i.y + i.h)) + 1);
        (int, int) cellAt(Offset o, WidgetItem i) => (
              (o.dx / (colW + _gap)).round().clamp(0, gridCols - i.w),
              (o.dy / (_rowH + _gap)).round().clamp(0, maxRows - i.h),
            );
        return SingleChildScrollView(
          physics: _drag == null ? null : const NeverScrollableScrollPhysics(),
          child: SizedBox(
            height: min(rows, maxRows) * (_rowH + _gap),
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: CustomPaint(painter: _DotsPainter())),
              if (_drag != null)
                Builder(builder: (context) {
                  final (x, y) = cellAt(_at, _drag!);
                  return Positioned.fromRect(
                    rect: _cell(
                        WidgetItem(_drag!.kind, x, y, _drag!.w, _drag!.h),
                        colW),
                    child: DecoratedBox(
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                                color: T.dim, width: 2))),
                  );
                }),
              for (final i in [
                ...w.items.where((i) => i != _drag),
                ?_drag,
              ])
                Positioned.fromRect(
                  key: ObjectKey(i),
                  rect: i == _drag
                      ? _at & _cell(i, colW).size
                      : _cell(i, colW),
                  child: GestureDetector(
                    supportedDevices: dragDevices,
                    onTap: () => w.select(i),
                    onPanStart: (_) => setState(() {
                      _drag = i;
                      _at = _cell(i, colW).topLeft;
                      w.select(i);
                    }),
                    onPanUpdate: (d) => setState(() => _at += d.delta),
                    onPanEnd: (_) {
                      final (x, y) = cellAt(_at, i);
                      setState(() => _drag = null);
                      w.move(i, x, y);
                    },
                    onPanCancel: () => setState(() => _drag = null),
                    child: _EditTile(i, w.selected == i, () => w.remove(i),
                        lifted: i == _drag),
                  ),
                ),
            ]),
          ),
        );
      }),
    );
  }
}

class _EditTile extends StatelessWidget {
  const _EditTile(this.item, this.on, this.onRemove, {required this.lifted});
  final WidgetItem item;
  final bool on, lifted;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Transform.rotate(
          angle: lifted ? .04 : 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            decoration: BoxDecoration(
              color: T.raised,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: on ? T.accent : Colors.transparent, width: 2),
              boxShadow: lifted
                  ? [
                      BoxShadow(
                          color: T.shade,
                          blurRadius: 30,
                          offset: const Offset(0, 14))
                    ]
                  : null,
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widgetNames[item.kind]!,
                          style: T.strong,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      const Spacer(),
                      Ic(widgetIcons[item.kind]!, color: T.faint),
                    ]),
              ),
              if (on)
                IconBtn(I.x, 'Remove ${widgetNames[item.kind]}', onRemove,
                    bare: true, box: 28, size: 14),
            ]),
          ),
        ),
      );
}

class _DotsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = T.faint.withValues(alpha: .5);
    for (var y = 0.0; y < s.height; y += 24) {
      for (var x = 0.0; x < s.width; x += 24) {
        canvas.drawCircle(Offset(x, y), 1, p);
      }
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

// -------------------------------------------------------------------- tiles

class WidgetTile extends StatelessWidget {
  const WidgetTile(this.app, this.item, this.stats, {super.key});
  final App app;
  final WidgetItem item;
  final Map<dynamic, dynamic> stats;

  @override
  Widget build(BuildContext context) {
    final warm = item.kind == WidgetKind.banner ||
        (item.kind == WidgetKind.focus && item.w > 1);
    return Container(
      // Solid layers only: a tile is one shade up from the panel.
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        color: warm ? Color.lerp(T.accent, T.raised, .82) : T.raised,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        // Each tile repaints alone, and only when its own source changes: a
        // ticking timer used to rebuild and repaint every tile every second.
        child: RepaintBoundary(
          child: ListenableBuilder(
            listenable: Listenable.merge(_sources),
            builder: (context, _) => _body(context),
          ),
        ),
      ),
    );
  }

  List<Listenable> get _sources => switch (item.kind) {
        WidgetKind.playing => [app.media],
        WidgetKind.focus || WidgetKind.sessions || WidgetKind.pause => [app.timer],
        WidgetKind.ambient => [app.timer, app.media],
        WidgetKind.next || WidgetKind.todo || WidgetKind.calendar ||
        WidgetKind.habit || WidgetKind.banner || WidgetKind.leave => [app.planner],
        WidgetKind.shelf => [app.shelf],
        WidgetKind.notes => [app.notes],
        WidgetKind.clipboard => [app.clipboard],
        WidgetKind.mixer => [app.audio],
        // memory, cpu, battery, clock read the stats handed in by the panel
        _ => const [],
      };

  Widget _open(String panel, Widget child) => InkWell(
      onTap: () => app.openPanel(panel),
      hoverColor: T.veil,
      child: child);

  Widget _pad(Widget child) =>
      Padding(padding: const EdgeInsets.all(13), child: child);

  /// A label, a readout and a unit.
  Widget _number(String label, String value, String unit,
      {String panel = '', bool ticks = false}) {
    final body = _pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
          Expanded(
            child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: ticks
                    ? Ticking(value, 32)
                    : Text(value, style: T.digits(32))),
          ),
          if (unit.isNotEmpty)
            Text(unit,
                style: T.small.copyWith(color: T.accent),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
        ]));
    return panel.isEmpty ? body : _open(panel, body);
  }

  Widget _icon(IcData icon, String title, String sub, {String panel = ''}) {
    final body = _pad(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Ic(icon, color: T.accent, size: 22),
          const Spacer(),
          Text(title,
              style: T.strong, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(sub,
              style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]));
    return panel.isEmpty ? body : _open(panel, body);
  }

  Widget _body(BuildContext context) {
    final now = app.planner.now;
    switch (item.kind) {
      case WidgetKind.playing:
        if (!app.media.has) {
          return _icon(I.wave, 'Nothing playing', 'Start a song in any app',
              panel: 'media');
        }
        return _pad(_Playing(app, art: item.h > 1 ? 120 : 78));
      case WidgetKind.focus:
        final t = app.timer;
        final p = t.progress;
        return InkWell(
          onTap: () => app.openPanel('timer'),
          child: _pad(Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                      child: Text(t.active ? t.label : 'Focus',
                          style: T.small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                  IconBtn(t.running ? I.pause : I.play,
                      t.running ? 'Pause' : 'Start',
                      () => t.active ? t.pauseResume() : t.startPomodoro(),
                      bare: true, box: 24, size: 14),
                ]),
                Expanded(
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Ticking(t.active ? t.display : '25:00',
                          item.w > 1 ? 46 : 32)),
                ),
                Track(p ?? 0, height: 3),
              ])),
        );
      case WidgetKind.next:
        final l = app.planner.doc.next(now, count: 1);
        if (l.isEmpty) {
          return _icon(I.calendar, 'Free', 'Nothing coming up',
              panel: 'planner');
        }
        return _open(
            'planner',
            _pad(Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Up next', style: T.small),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Text('${l.first.item.emoji} ${l.first.item.title}',
                        style: T.strong.copyWith(height: 1.25),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ),
                  Text(untilText(l.first, now),
                      style: T.small.copyWith(color: T.accent)),
                ])));
      case WidgetKind.todo:
        return _Todo(app, item.h > 1 ? 7 : 2);
      case WidgetKind.memory:
        if (stats.isEmpty) return const SizedBox();
        return _number(
            'Memory',
            ((stats['ramUsed'] as double) / (1 << 30)).toStringAsFixed(1),
            'of ${((stats['ramTotal'] as double) / (1 << 30)).toStringAsFixed(1)} GB');
      case WidgetKind.cpu:
        final c = stats['cpu'] as double? ?? -1;
        return _number('CPU', c < 0 ? '…' : '${c.round()}%', '');
      case WidgetKind.shelf:
        final n = app.shelf.paths.length;
        return _number('Shelf', '$n', n == 1 ? 'file' : 'files',
            panel: 'shelf');
      case WidgetKind.clock:
        return _open('world', _pad(CityClock(app, item.arg)));
      case WidgetKind.battery:
        final b = stats['battery'] as int? ?? -1;
        return _icon(stats['charging'] == true ? I.plug : I.battery,
            b < 0 ? 'No battery' : '$b%',
            b < 0 ? 'Plugged in' : (stats['charging'] == true ? 'Charging' : 'On battery'));
      case WidgetKind.mixer:
        return _Mixer(app);
      case WidgetKind.notes:
        final l = app.notes.doc.notes;
        return l.isEmpty
            ? _icon(I.note, 'Notes', 'None yet', panel: 'notes')
            : InkWell(
                onTap: () {
                  app.pill.collapse();
                  app.notes.openWindow(l.first.id);
                },
                child: _icon(
                    I.note,
                    l.first.title,
                    l.first.preview.isEmpty
                        ? '${l.length} notes'
                        : l.first.preview),
              );
      case WidgetKind.clipboard:
        final l = app.clipboard.entries;
        return _open(
            'clipboard',
            _pad(Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Clipboard', style: T.small),
                  const SizedBox(height: 4),
                  Expanded(
                      child: Text(
                          l.isEmpty
                              ? 'Text you copy appears here.'
                              : l.first.label,
                          style: T.body,
                          maxLines: item.h > 1 ? 7 : 2,
                          overflow: TextOverflow.ellipsis)),
                ])));
      case WidgetKind.calendar:
        return _open('planner', _pad(MiniMonth(app)));
      case WidgetKind.habit:
        final h = app.planner.doc.habits;
        if (h.isEmpty) {
          return _icon(I.loop, 'No habits', 'Add one in Up next',
              panel: 'planner');
        }
        final today = dayOf(now);
        final done = h.where((i) => i.isDone(today)).length;
        return _pad(Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$done of ${h.length} today', style: T.small),
              const Spacer(),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final i in h.take(item.w > 1 ? 8 : 4))
                  Tip(
                    message: i.title,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => app.planner
                          .run({'op': 'tick', 'id': i.id, 'day': today}),
                      child: Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i.isDone(today)
                                ? Color.lerp(T.calm, T.smoke, .7)
                                : T.well.withValues(alpha: .2),
                            border: Border.all(
                                color: i.isDone(today)
                                    ? T.calm
                                    : Colors.transparent)),
                        child: Text(i.emoji,
                            style: const TextStyle(fontSize: 14)),
                      ),
                    ),
                  ),
              ]),
            ]));
      case WidgetKind.banner:
        final l = app.planner.doc.next(now, count: 1);
        if (l.isEmpty) {
          return _icon(I.star, 'Nothing planned', 'Add something in Up next',
              panel: 'planner');
        }
        final u = l.first;
        return InkWell(
          onTap: () => app.planner.openWindow(u.item.id),
          child: _pad(Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(u.item.emoji, style: const TextStyle(fontSize: 22)),
                const Spacer(),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (u.item.place.isNotEmpty)
                            Text(u.item.place,
                                style: T.small.copyWith(color: T.text),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          Text(u.item.title,
                              style: T.strong.copyWith(fontSize: 16),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ]),
                  ),
                  const SizedBox(width: 8),
                  Text(clock(u.item.start!), style: T.digits(30)),
                ]),
              ])),
        );
      case WidgetKind.leave:
        final l = app.planner.doc.next(now, count: 1);
        final m = l.isEmpty ? -1 : l.first.at.difference(now).inMinutes;
        return l.isEmpty || m < 0
            ? _icon(I.plane, l.isEmpty ? 'No plans' : 'Now',
                l.isEmpty ? '' : l.first.item.title,
                panel: 'planner')
            : _number('Leave in', m < 100 ? '$m' : '${(m / 60).round()}',
                m < 100 ? 'min' : 'hours',
                panel: 'planner');
      case WidgetKind.sessions:
        final n = app.timer.sessionsToday;
        return _number('Today', '$n', n == 1 ? 'session' : 'sessions',
            panel: 'timer');
      case WidgetKind.pause:
        return app.timer.focusing
            ? _number('Break in',
                '${(app.timer.remaining.inSeconds / 60).ceil()}', 'min',
                panel: 'timer')
            : _icon(I.cup, 'Break', app.timer.active ? app.timer.display : 'Not running',
                panel: 'timer');
      case WidgetKind.ambient:
        final s = app.timer.sounds;
        return InkWell(
          onTap: () => app.timer.toggleSound('rain'),
          child: _icon(I.rain,
              s.isEmpty ? 'Silent' : soundNames[s.first] ?? s.first,
              s.isEmpty
                  ? 'Click for rain'
                  : 'Volume ${(app.timer.soundVolume * 100).round()}'),
        );
    }
  }
}

const soundNames = {'rain': 'Rain', 'brown': 'Brown noise', 'cafe': 'Café'};

String untilText(Upcoming u, DateTime now) {
  final m = u.at.difference(now).inMinutes;
  if (m < 0) return 'now';
  if (m < 100) return 'in $m min';
  final d = dayOf(u.at) - dayOf(now);
  final t = clock(u.at.hour * 60 + u.at.minute);
  return d == 0 ? t : '${d == 1 ? 'Tomorrow' : dayNames[u.at.weekday - 1]} $t';
}

class _Playing extends StatelessWidget {
  const _Playing(this.app, {required this.art});
  final App app;
  final double art;

  @override
  Widget build(BuildContext context) {
    final m = app.media;
    return Row(children: [
      InkWell(
          onTap: () => app.openPanel('media'),
          borderRadius: BorderRadius.circular(14),
          child: Cover(m, art)),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(m.title,
                  style: T.strong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              Text(m.artist,
                  style: T.small,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              Row(children: [
                IconBtn(I.prev, 'Previous track', () => m.send('prev'),
                    bare: true, box: 34, size: 18),
                IconBtn(m.playing ? I.pause : I.play,
                    m.playing ? 'Pause' : 'Play', () => m.send('toggle'),
                    bare: true, box: 34, size: 20),
                IconBtn(I.next, 'Next track', () => m.send('next'),
                    bare: true, box: 34, size: 18),
              ]),
            ]),
      ),
    ]);
  }
}

class _Todo extends StatelessWidget {
  const _Todo(this.app, this.count);
  final App app;
  final int count;

  @override
  Widget build(BuildContext context) {
    final today = dayOf(app.planner.now);
    final doc = app.planner.doc;
    final list = [
      ...doc.on(today).where((i) => i.kind == PlanKind.task),
      ...doc.tray,
    ]..sort((a, b) => (a.isDone(today) ? 1 : 0) - (b.isDone(today) ? 1 : 0));
    if (list.isEmpty) {
      return InkWell(
        onTap: () => app.openPanel('planner'),
        child: Padding(
          padding: EdgeInsets.all(13),
          child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Nothing to do today.', style: T.small)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final i in list.take(count))
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                app.planner.run({'op': 'tick', 'id': i.id, 'day': today}),
            child: SizedBox(
              height: 38,
              child: Row(children: [
                Semantics(
                  checked: i.isDone(today),
                  label: i.title,
                  child: CheckMark(i.isDone(today)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ExcludeSemantics(
                    child: Text(i.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body.copyWith(
                            color: i.isDone(today) ? T.dim : T.text,
                            decoration: i.isDone(today)
                                ? TextDecoration.lineThrough
                                : null)),
                  ),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _Mixer extends StatelessWidget {
  const _Mixer(this.app);
  final App app;

  @override
  Widget build(BuildContext context) {
    final a = app.audio;
    Widget line(String name, double v, ValueChanged<double> set) => SizedBox(
          height: 34,
          child: Row(children: [
            SizedBox(
                width: 76,
                child: Text(name,
                    style: T.small.copyWith(color: T.text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            Expanded(child: Slider(value: v.clamp(0, 1), onChanged: set)),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        line('Volume', a.volume, a.setVolume),
        if (a.sessions.isNotEmpty)
          line(a.sessions.first.name.replaceAll('.exe', ''),
              a.sessions.first.volume,
              (v) => a.setSession(a.sessions.first, volume: v)),
      ]),
    );
  }
}

/// A city's time, or the local time.
class CityClock extends StatefulWidget {
  const CityClock(this.app, this.city, {super.key});
  final App app;
  final String city;

  @override
  State<CityClock> createState() => _CityClockState();
}

class _CityClockState extends State<CityClock> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    unawaited(widget.app.world.refresh());
    _arm();
  }

  void _arm() {
    final n = DateTime.now();
    _t = Timer(Duration(seconds: 61 - n.second), () {
      if (mounted) setState(_arm);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.app.world,
        builder: (context, _) {
          final w = widget.app.world;
          // "There" follows the world clock's chosen city.
          final name = widget.city == 'There' ? w.selected : widget.city;
          final t = name.isEmpty ? DateTime.now() : w.timeIn(name);
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.isEmpty ? 'Home' : name,
                    style: T.small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                Expanded(
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Ticking(
                            t == null ? '--:--' : clock(t.hour * 60 + t.minute),
                            32))),
                Text(t == null ? '' : dayNames[t.weekday - 1],
                    style: T.small.copyWith(color: T.accent)),
              ]);
        },
      );
}

class MiniMonth extends StatelessWidget {
  const MiniMonth(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final today = dayOf(app.planner.now);
    final start = monthStart(today), m = dateOf(today).month;
    final s = start - weekdayOf(start);
    return Column(children: [
      Row(children: [
        Text(monthNames[m - 1], style: T.strong),
        const Spacer(),
        Text('${dateOf(today).year}', style: T.digits(14, color: T.dim)),
      ]),
      const SizedBox(height: 4),
      for (var w = 0; w < 6; w++)
        Expanded(
          child: Row(children: [
            for (var d = s + w * 7; d < s + w * 7 + 7; d++)
              Expanded(
                child: Center(
                  child: Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: d == today
                        ? BoxDecoration(
                            shape: BoxShape.circle, color: T.accent)
                        : null,
                    child: Text('${dateOf(d).day}',
                        style: T.digits(13,
                            color: d == today
                                ? T.ink
                                : dateOf(d).month != m
                                    ? T.faint
                                    : app.planner.doc.on(d).any((i) =>
                                            i.kind != PlanKind.habit)
                                        ? T.accent
                                        : T.text)),
                  ),
                ),
              ),
          ]),
        ),
    ]);
  }
}

class CheckMark extends StatelessWidget {
  const CheckMark(this.on, {super.key});
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: on ? T.accent : T.well,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
                color: on ? Colors.transparent : T.faint, width: 1.5)),
        child: on ? Ic(I.check, size: 14, color: T.ink) : null,
      );
}

/// Chooses when a layout opens by itself.
class RulesDialog extends StatefulWidget {
  const RulesDialog(this.app, {super.key});
  final App app;

  @override
  State<RulesDialog> createState() => _RulesDialogState();
}

class _RulesDialogState extends State<RulesDialog> {
  late final List<LayoutRule> _rules = [...widget.app.widgets.layout.rules];

  LayoutRule? _of(String k) {
    for (final r in _rules) {
      if (r.kind == k) return r;
    }
    return null;
  }

  void _toggle(String k, LayoutRule make) => setState(() =>
      _of(k) == null ? _rules.add(make) : _rules.removeWhere((r) => r.kind == k));

  void _hours(LayoutRule r, {int from = 0, int to = 0, int? days}) =>
      setState(() => _rules[_rules.indexOf(r)] = LayoutRule('hours',
          from: (r.from + from) % 1440,
          to: (r.to + to) % 1440,
          days: days ?? r.days));

  @override
  Widget build(BuildContext context) {
    final w = widget.app.widgets;
    final hours = _of('hours');
    Widget row(String label, String k, LayoutRule make, [Widget? extra]) =>
        SizedBox(
          height: 48,
          child: Row(children: [
            Expanded(
                child: Text(label,
                    style: T.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            if (_of(k) != null && extra != null) extra,
            const SizedBox(width: 12),
            Sw(label, _of(k) != null, (_) => _toggle(k, make)),
          ]),
        );
    Widget step(String value, VoidCallback less, VoidCallback more,
            String label) =>
        Row(children: [
          IconBtn(I.min, '$label earlier', less, bare: true, box: 28, size: 14),
          Text(value, style: T.digits(16)),
          IconBtn(I.plus, '$label later', more, bare: true, box: 28, size: 14),
        ]);
    String t(int m) => clock(m);
    return Dialog(
      backgroundColor: T.raised,
      insetPadding: const EdgeInsets.symmetric(horizontal: 80, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                  child: Text('${w.layout.name} opens by itself',
                      style: T.title)),
              IconBtn(I.x, 'Cancel', () => Navigator.pop(context)),
              const SizedBox(width: 8),
              IconBtn(I.check, 'Save', () {
                w.setRules(_rules);
                Navigator.pop(context);
              }, fill: T.accent, color: T.ink),
            ]),
            row(
                'Between hours',
                'hours',
                const LayoutRule('hours',
                    from: 540, to: 1080, days: LayoutRule.weekdays),
                hours == null
                    ? null
                    : Row(children: [
                        step(t(hours.from), () => _hours(hours, from: 1410),
                            () => _hours(hours, from: 30), 'Start'),
                        step(t(hours.to), () => _hours(hours, to: 1410),
                            () => _hours(hours, to: 30), 'End'),
                        IconBtn(I.week,
                            hours.days == 127 ? 'Every day' : hours.days == LayoutRule.weekend ? 'Weekends' : 'Weekdays',
                            () => _hours(hours,
                                days: hours.days == 127
                                    ? LayoutRule.weekdays
                                    : hours.days == LayoutRule.weekdays
                                        ? LayoutRule.weekend
                                        : 127),
                            box: 32,
                            size: 16),
                      ])),
            row(
                w.wifi.isEmpty
                    ? 'On this network'
                    : 'On ${_of('wifi')?.text ?? w.wifi}',
                'wifi',
                LayoutRule('wifi', text: w.wifi)),
            row('Dinner or date, 2 h before', 'event',
                const LayoutRule('event', to: 120, text: 'dinner|date')),
            row('While a focus timer runs', 'focus', const LayoutRule('focus')),
            row('Away from home time zone', 'away', const LayoutRule('away')),
          ]),
        ),
      ),
    );
  }
}

/// Three first steps for someone new; it leaves once they are done or put
/// away, and Settings brings it back.
class StartHere extends StatelessWidget {
  const StartHere(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.configChanged, app.notes, app.planner]),
        builder: (context, _) {
          final g = app.config.guide;
          final steps = [
            (g.contains('apps'), 'Open your apps', 'Every part of Notch lives there.',
                'Open apps', 'more'),
            (app.notes.doc.notes.isNotEmpty, 'Write a note',
                'A sticky note stays on your desktop.', 'Write a note', 'notes'),
            (app.planner.doc.items.isNotEmpty, 'Plan your day',
                'Add one thing you want to do today.', 'Plan your day', 'planner'),
          ];
          if (g.contains('hidden') || steps.every((s) => s.$1)) {
            return const SizedBox.shrink();
          }
          // One step at a time: the next one, and its button.
          final at = steps.indexWhere((s) => !s.$1);
          final (_, title, why, act, panel) = steps[at];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Tile(
              pad: 0,
              child: SizedBox(
                height: 48,
                child: Row(children: [
                  const SizedBox(width: 14),
                  Text('Step ${at + 1} of 3', style: T.small),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '$title  ', style: T.strong),
                        TextSpan(text: why, style: T.small),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Btn(act, () => app.openPanel(panel), on: true),
                  IconBtn(I.x, 'Hide these steps (Settings brings them back)',
                      () => app.editConfig((c) => c.guide.add('hidden')),
                      bare: true, box: 36, size: 16),
                  const SizedBox(width: 4),
                ]),
              ),
            ),
          );
        },
      );
}
