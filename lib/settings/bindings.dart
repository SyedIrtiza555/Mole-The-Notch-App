import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/sys.dart';
import '../core/ui.dart';
import '../planner/parts.dart' show askText, box;
import '../settings_window.dart' show pickProgram;
import 'parts.dart';

/// Every binding, everywhere or only in one program.
class BindingsView extends StatefulWidget {
  const BindingsView(
      {super.key,
      required this.config,
      required this.paused,
      required this.snippets,
      required this.trigger,
      required this.sys,
      required this.send});
  final AppConfig config;
  final bool paused;
  final List<String> snippets;

  /// What was just done, while recording.
  final ValueNotifier<String> trigger;
  final Sys sys;
  final void Function(Map<String, Object?> m) send;

  @override
  State<BindingsView> createState() => _BindingsViewState();
}

class _BindingsViewState extends State<BindingsView> {
  String _group = triggerGroups.first, _profile = '';

  AppConfig get c => widget.config;

  void _bind(String trigger, String? action) => widget.send({
        'cmd': 'bind',
        'k': trigger,
        'v': action,
        'profile': _profile,
      });

  /// trigger, action, whether it is on, and whether it was changed.
  List<(String, String, bool, bool)> get _rows {
    if (_profile.isNotEmpty) {
      return [
        for (final e in (c.profiles[_profile] ?? const {}).entries)
          if (triggerGroup(e.key) == _group)
            (e.key, e.value, true, true),
      ];
    }
    final all = {...defaultBindings, ...c.bindings};
    return [
      for (final e in all.entries)
        if (triggerGroup(e.key) == _group &&
            (e.value.isNotEmpty || defaultBindings.containsKey(e.key)))
          (
            e.key,
            e.value,
            e.value.isNotEmpty && !c.off.contains(e.key),
            c.bindings.containsKey(e.key) || c.off.contains(e.key),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Seg(triggerGroups, triggerGroups.indexOf(_group),
                  (i) => setState(() => _group = triggerGroups[i])),
            ),
          ),
          const SizedBox(width: 8),
          IconBtn(I.plus, 'New binding', () => _record(), on: true),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Row(children: [
          Flexible(child: Pick(
            value: _profile,
            items: [
              ('', 'Everywhere'),
              for (final p in c.profiles.keys) (p, 'Only in $p'),
              ('+', 'Add a program…'),
            ],
            onPick: (v) async {
              if (v != '+') return setState(() => _profile = v);
              final p = await pickProgram(context, widget.sys);
              if (p == null || !mounted) return;
              widget.send({'cmd': 'profile', 'k': p, 'v': p});
              setState(() => _profile = p);
            },
          )),
          if (_profile.isNotEmpty)
            IconBtn(I.trash, 'Remove this program', () {
              widget.send({'cmd': 'profile', 'k': _profile, 'v': null});
              setState(() => _profile = '');
            }, bare: true, color: T.dim),
            ]),
          ),
          IconBtn(
              widget.paused ? I.play : I.pause,
              widget.paused ? 'Turn bindings on again' : 'Pause all bindings',
              () => widget.send({'cmd': 'pause', 'v': !widget.paused}),
              on: widget.paused),
          const SizedBox(width: 4),
          IconBtn(I.print, 'Cheat sheet', _sheet, bare: true),
          IconBtn(I.copy, 'Copy as text', () {
            widget.send({'cmd': 'copy', 'v': _asText()});
          }, bare: true),
          IconBtn(I.import_, 'Import bindings', _import, bare: true),
          IconBtn(I.export_, 'Export bindings', _export, bare: true),
          IconBtn(I.undo, 'Put every binding back', _resetAll, bare: true),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: rows.isEmpty
              ? Empty(_profile.isEmpty
                  ? 'Nothing here yet.'
                  : 'Nothing is different in $_profile yet.')
              : ListView.builder(
                  itemCount: rows.length,
                  itemExtent: 52,
                  itemBuilder: (_, i) => _row(rows[i]),
                ),
        ),
      ]),
    );
  }

  Widget _row((String, String, bool, bool) r) {
    final (t, a, on, changed) = r;
    return DecoratedBox(
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: T.line))),
      child: Row(children: [
        Expanded(
            flex: 5,
            child: Text(describeTrigger(t),
                style: on ? T.body : T.body.copyWith(color: T.dim),
                maxLines: 1,
                overflow: TextOverflow.ellipsis)),
        Expanded(
            flex: 5,
            child: Text(a.isEmpty ? 'Nothing' : describeAction(a),
                style: on ? T.strong : T.body.copyWith(color: T.dim),
                maxLines: 1,
                overflow: TextOverflow.ellipsis)),
        if (changed)
          IconBtn(I.undo,
              _profile.isEmpty ? 'Put back as it came' : 'Remove from here',
              () => _bind(t, null),
              bare: true, color: T.dim, size: 18),
        IconBtn(I.edit, 'Change what it does', () async {
          final to = await _choose();
          if (to != null) _bind(t, to);
        }, bare: true, color: T.dim, size: 18),
        if (_profile.isEmpty) ...[
          const SizedBox(width: 6),
          Sw(describeTrigger(t), on, (v) {
            if (v && a.isEmpty) return _bind(t, null);
            widget.send({'cmd': 'toggle', 'k': 'off', 'v': t, 'on': !v});
          }),
        ],
      ]),
    );
  }

  // --------------------------------------------------------------- recorder

  Future<void> _record() async {
    widget.trigger.value = '';
    widget.send({'cmd': 'listen', 'v': true});
    final r = await box<(String, String)>(
      context,
      'New binding',
      Recorder(
        trigger: widget.trigger,
        taken: {
          ...c.effectiveBindings,
          ...?c.profiles[_profile],
        },
        choose: _choose,
      ),
      width: 460,
    );
    widget.send({'cmd': 'listen', 'v': false});
    if (r == null || !mounted) return;
    _bind(r.$1, r.$2);
    final g = triggerGroup(r.$1);
    if (triggerGroups.contains(g)) setState(() => _group = g);
  }

  Future<String?> _choose() => box<String>(
        context,
        'What it does',
        ActionPicker(snippets: widget.snippets, sys: widget.sys),
        width: 460,
      );

  // ------------------------------------------------------------------ files

  String _asText() => [
        for (final g in triggerGroups) ...[
          g,
          for (final e in c.effectiveBindings.entries)
            if (triggerGroup(e.key) == g)
              '  ${describeTrigger(e.key)}: ${describeAction(e.value)}',
        ],
      ].join('\n');

  Future<void> _sheet() => box<void>(
        context,
        'Cheat sheet',
        SingleChildScrollView(
          child: Wrap(spacing: 28, runSpacing: 18, children: [
            for (final g in triggerGroups)
              SizedBox(
                width: 330,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g, style: T.strong.copyWith(color: T.accent)),
                      const SizedBox(height: 4),
                      for (final e in c.effectiveBindings.entries)
                        if (triggerGroup(e.key) == g)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(children: [
                              Expanded(
                                  child: Text(describeTrigger(e.key),
                                      style: T.small)),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(describeAction(e.value),
                                      style: T.body.copyWith(fontSize: 13))),
                            ]),
                          ),
                    ]),
              ),
          ]),
        ),
        width: 780,
      );

  Future<void> _export() async {
    final p = await widget.sys.saveAs(
        'Export bindings', 'Bindings', '*.json', 'Notch bindings.json');
    if (p.isEmpty) return;
    try {
      await File(p).writeAsString(const JsonEncoder.withIndent('  ')
          .convert({'bindings': c.effectiveBindings}));
    } on FileSystemException {
      // The save dialog already checked the place; nothing else can be done.
    }
  }

  Future<void> _import() async {
    final l =
        await widget.sys.pickFiles('Import bindings', 'Bindings', '*.json');
    if (l.isEmpty) return;
    final m = await readJson(l.first);
    if (m?['bindings'] is Map) {
      widget.send({'cmd': 'importBindings', 'v': m!['bindings']});
    }
  }

  Future<void> _resetAll() async {
    final ok = await box<bool>(
        context,
        'Put every binding back?',
        Text('All bindings become as they came. You can undo this.',
            style: T.body),
        actions: [
          Btn('Keep mine', () => Navigator.pop(context)),
          Btn('Put back', () => Navigator.pop(context, true), danger: true),
        ]);
    if (ok == true) widget.send({'cmd': 'resetBindings'});
  }
}

/// Watches for something to be done, then asks what it should do.
class Recorder extends StatefulWidget {
  const Recorder(
      {super.key,
      required this.trigger,
      required this.taken,
      required this.choose});
  final ValueNotifier<String> trigger;
  final Map<String, String> taken;
  final Future<String?> Function() choose;

  @override
  State<Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<Recorder> {
  String _action = '';

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: widget.trigger,
        builder: (context, t, _) {
          final other = widget.taken[t] ?? '';
          final clash = other.isNotEmpty && other != _action;
          return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('1. Do it once', style: T.strong),
                const SizedBox(height: 8),
                Container(
                  height: 76,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: T.well,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: t.isEmpty ? T.line : T.accent, width: 1.5)),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Ic(t.isEmpty ? I.record : I.check,
                            size: 18, color: t.isEmpty ? T.danger : T.accent),
                        const SizedBox(width: 10),
                        Text(t.isEmpty ? 'Watching' : describeTrigger(t),
                            style: t.isEmpty
                                ? T.body.copyWith(color: T.dim)
                                : T.title),
                      ]),
                ),
                const SizedBox(height: 6),
                Text(
                    'Hold Caps Lock and press a key, hold the right button and '
                    'scroll, draw a shape with it, scroll at an edge, or rest '
                    'in a corner.',
                    style: T.small),
                const SizedBox(height: 16),
                Text('2. Choose what it does', style: T.strong),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: Text(
                        _action.isEmpty
                            ? 'Nothing chosen'
                            : describeAction(_action),
                        style: _action.isEmpty
                            ? T.body.copyWith(color: T.dim)
                            : T.body),
                  ),
                  Btn(_action.isEmpty ? 'Choose' : 'Change', () async {
                    final a = await widget.choose();
                    if (a != null && mounted) setState(() => _action = a);
                  }),
                ]),
                if (clash) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    Ic(I.warn, size: 18, color: T.danger),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text('Already used for: ${describeAction(other)}',
                            style: T.body)),
                  ]),
                ],
                const SizedBox(height: 16),
                Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: [
                      if (t.isNotEmpty)
                        Btn('Again', () => widget.trigger.value = ''),
                      if (t.isNotEmpty && _action.isNotEmpty)
                        Btn(clash ? 'Replace it' : 'Save',
                            () => Navigator.pop(context, (t, _action)),
                            on: true),
                    ]),
              ]);
        },
      );
}

/// Everything a binding can do.
class ActionPicker extends StatefulWidget {
  const ActionPicker({super.key, required this.snippets, required this.sys});
  final List<String> snippets;
  final Sys sys;

  @override
  State<ActionPicker> createState() => _ActionPickerState();
}

class _ActionPickerState extends State<ActionPicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final all = [
      ...actionChoices,
      for (final s in widget.snippets) 'ui:snippet:$s',
    ].where((a) => describeAction(a).toLowerCase().contains(q)).toList();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Field(_q, 'Find an action',
          autofocus: true, onChanged: (_) => setState(() {})),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Btn('Send keys', () async {
          final v = await askText(context, 'Which keys?', hint: 'ctrl+shift+p');
          final k = v?.toLowerCase().replaceAll(' ', '') ?? '';
          if (k.isNotEmpty && context.mounted) Navigator.pop(context, 'keys:$k');
        }, icon: I.keys),
        Btn('Open an app or file', () async {
          final l =
              await widget.sys.pickFiles('Open an app or file', 'All', '*.*');
          if (l.isNotEmpty && context.mounted) {
            Navigator.pop(context, 'ui:open:${l.first}');
          }
        }, icon: I.apps),
      ]),
      const SizedBox(height: 8),
      Flexible(
        child: SizedBox(
          height: 300,
          child: all.isEmpty
              ? const Empty('Nothing has that name.')
              : ListView.builder(
                  itemCount: all.length,
                  itemBuilder: (context, i) => Line(
                      title: describeAction(all[i]),
                      onTap: () => Navigator.pop(context, all[i])),
                ),
        ),
      ),
    ]);
  }
}
