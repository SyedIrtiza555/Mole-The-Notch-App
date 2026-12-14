import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app.dart';
import 'core/apps.dart';
import 'core/tray.dart';
import 'core/ui.dart';

/// Changes to the list of tray actions; never more than [maxTray].
abstract final class TrayEdit {
  /// Puts [id] at [at]: moves it when it is already there, adds it when there
  /// is room, and otherwise leaves the list as it was.
  static List<String> put(List<String> l, String id, int at) {
    final out = [...l];
    final was = out.indexOf(id);
    if (was < 0 && out.length >= maxTray) return out;
    if (was >= 0) {
      out.removeAt(was);
      if (was < at) at--;
    }
    out.insert(at.clamp(0, out.length), id);
    return out;
  }

  static List<String> remove(List<String> l, String id) =>
      [...l]..remove(id);
}

/// Each action under the app it belongs to, for finding it in the drawer.
final trayGroups = <String, List<String>>{
  for (final a in apps) a.name: a.actions,
  'Notch': notchActions,
};

/// Names that do not change with the state, unlike the tray's own tips.
const _names = {'volume': 'Volume', 'mic': 'Microphone'};

/// The tray, opened for editing: drag actions in, between keys, or out.
class TrayEditPanel extends StatefulWidget {
  const TrayEditPanel(this.app, {super.key});
  final App app;

  @override
  State<TrayEditPanel> createState() => _TrayEditPanelState();
}

class _TrayEditPanelState extends State<TrayEditPanel> {
  String _group = 'All';
  int? _gap; // where a dragged action would land
  int? _picked; // a key lifted with the keyboard
  final _keys = <String, FocusNode>{};

  App get app => widget.app;
  List<String> get _tray => app.config.tray;

  List<TrayAction> get _all => [
        for (final t in trayActions)
          if (!app.config.disabledModules.contains(t.module)) t,
      ];

  @override
  void dispose() {
    for (final f in _keys.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _set(List<String> l) {
    app.editConfig((c) => c.tray
      ..clear()
      ..addAll(l));
    setState(() => _gap = null);
  }

  TrayAction _of(String id) => trayActions.firstWhere((t) => t.id == id);

  // Space lifts a key, arrows carry it, Enter sets it down, Delete removes.
  KeyEventResult _onKey(int i, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final id = _tray[i];
    if (k == LogicalKeyboardKey.space) {
      setState(() => _picked = _picked == i ? null : i);
    } else if (k == LogicalKeyboardKey.enter) {
      setState(() => _picked = null);
    } else if (k == LogicalKeyboardKey.delete ||
        k == LogicalKeyboardKey.backspace) {
      _set(TrayEdit.remove(_tray, id));
      setState(() => _picked = null);
    } else if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowRight) {
      final d = k == LogicalKeyboardKey.arrowLeft ? -1 : 1;
      final to = (i + d).clamp(0, _tray.length - 1);
      if (_picked == i) {
        _set(TrayEdit.put(_tray, id, d > 0 ? to + 1 : to));
        setState(() => _picked = to);
      }
      _keys[_tray[to]]?.requestFocus();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.configChanged,
        builder: (context, _) {
          final tray = _tray;
          final shown = [
            for (final t in _all)
              if (_group == 'All' || (trayGroups[_group]?.contains(t.id) ?? false))
                t,
          ];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('Your actions', style: T.title)),
              Text('${tray.length}/$maxTray', style: T.digits(16, color: T.dim)),
              const SizedBox(width: 10),
              IconBtn(I.again, 'Put back as it came',
                  () => _set([...defaultTray])),
              const SizedBox(width: T.gap),
              IconBtn(I.check, 'Done', app.pill.collapse, on: true),
            ]),
            const SizedBox(height: 10),
            _trayRow(tray),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(spacing: 4, children: [
                for (final g in ['All', ...trayGroups.keys])
                  _chip(g, g == _group, () => setState(() => _group = g)),
              ]),
            ),
            const SizedBox(height: 10),
            Expanded(
              // Dropping a key back here takes it out of the tray.
              child: DragTarget<String>(
                onWillAcceptWithDetails: (d) => tray.contains(d.data),
                onAcceptWithDetails: (d) => _set(TrayEdit.remove(tray, d.data)),
                builder: (context, over, _) => GridView.extent(
                  maxCrossAxisExtent: 86,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.15,
                  children: [for (final t in shown) _tile(t, tray)],
                ),
              ),
            ),
            Text(
                'Drag an action up, between keys, or off the tray. Space lifts '
                'a key, arrows move it, Enter sets it down, Delete takes it out.',
                style: T.small),
          ]);
        },
      );

  Widget _trayRow(List<String> tray) => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
            color: T.raised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: T.line)),
        // A rail is narrower than a full row of keys.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(children: [
            for (final (i, id) in tray.indexed) ...[
              _slot(i, tray),
              _key(i, id),
            ],
            _slot(tray.length, tray, last: true),
          ]),
        ),
      );

  // A place a dragged action can land; it opens while one is over it.
  Widget _slot(int i, List<String> tray, {bool last = false}) =>
      DragTarget<String>(
        onWillAcceptWithDetails: (d) =>
            tray.contains(d.data) || tray.length < maxTray,
        onMove: (_) => _gap == i ? null : setState(() => _gap = i),
        onLeave: (_) => setState(() => _gap = null),
        onAcceptWithDetails: (d) => _set(TrayEdit.put(tray, d.data, i)),
        builder: (context, over, _) {
          final open = _gap == i && over.isNotEmpty;
          final w = open ? 44.0 : (last ? 40.0 : 6.0);
          // Always a finite width: animating from an open-ended one fails.
          return AnimatedContainer(
            duration: T.time(T.close),
            width: w,
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: open
                ? BoxDecoration(
                    color: T.accent.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: T.accent, width: 1.5))
                : null,
          );
        },
      );

  Widget _key(int i, String id) {
    final t = _of(id);
    final focus = _keys.putIfAbsent(id, FocusNode.new);
    final lifted = _picked == i;
    final key = Container(
      width: 42,
      height: 40,
      decoration: BoxDecoration(
          color: lifted ? T.accent : T.key,
          borderRadius: BorderRadius.circular(12)),
      child: Center(
          child: Ic(t.icon(app), size: 20, color: lifted ? T.ink : T.text)),
    );
    // Keyed by action, so focus stays with a key while it moves.
    return Focus(
      key: ValueKey(id),
      focusNode: focus,
      onKeyEvent: (_, e) => _onKey(i, e),
      child: Builder(builder: (context) {
        final ring = Focus.of(context).hasFocus;
        return Semantics(
          button: true,
          label: '${t.label(app)}, place ${i + 1} of ${_tray.length}'
              '${lifted ? ', lifted' : ''}',
          child: Draggable<String>(
            data: id,
            feedback: Material(
                color: Colors.transparent,
                child: Transform.scale(scale: 1.08, child: key)),
            childWhenDragging: Opacity(opacity: .3, child: key),
            // Let go anywhere but the tray, and the key leaves it.
            onDraggableCanceled: (_, _) => _set(TrayEdit.remove(_tray, id)),
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                decoration: ring
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: T.accent, width: 2))
                    : null,
                child: key,
              ),
              Positioned(
                right: -6,
                top: -6,
                child: Tip(
                  message: 'Remove ${t.label(app)}',
                  excludeFromSemantics: true,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _set(TrayEdit.remove(_tray, id)),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                          color: T.faint, shape: BoxShape.circle),
                      child: Center(child: Ic(I.x, size: 12, color: T.light)),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Widget _tile(TrayAction t, List<String> tray) {
    final inTray = tray.contains(t.id);
    final full = tray.length >= maxTray && !inTray;
    final body = Container(
      decoration: BoxDecoration(
          color: inTray ? Colors.transparent : T.raised,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: T.line)),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Ic(t.icon(app), size: 20, color: inTray || full ? T.faint : T.text),
        const SizedBox(height: 6),
        Text(_names[t.id] ?? t.label(app),
            style: T.small.copyWith(
                fontSize: 11.5, color: inTray || full ? T.faint : T.dim),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ]),
    );
    return Semantics(
      button: true,
      label: '${_names[t.id] ?? t.label(app)}${inTray ? ', in the tray' : full ? ', the tray is full' : ''}',
      excludeSemantics: true,
      onTap: inTray || full ? null : () => _set(TrayEdit.put(tray, t.id, tray.length)),
      child: Draggable<String>(
        data: t.id,
        maxSimultaneousDrags: inTray || full ? 0 : 1,
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            width: 44,
            height: 40,
            decoration: BoxDecoration(
                color: T.accent, borderRadius: BorderRadius.circular(12)),
            child: Center(child: Ic(t.icon(app), size: 20, color: T.ink)),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            hoverColor: T.veil,
            onTap: inTray || full
                ? null
                : () => _set(TrayEdit.put(tray, t.id, tray.length)),
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _chip(String g, bool on, VoidCallback tap) => Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? T.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(15),
          child: InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: tap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(g,
                  style: T.small.copyWith(color: on ? T.text : T.dim)),
            ),
          ),
        ),
      );
}
