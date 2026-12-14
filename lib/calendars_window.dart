import 'dart:async';

import 'package:flutter/material.dart';

import 'core/sys.dart';
import 'core/ui.dart';
import 'core/window_link.dart';
import 'modules/planner_doc.dart';

class CalendarsWindowApp extends StatelessWidget {
  const CalendarsWindowApp(this.link, {super.key});
  final WindowLink link;

  @override
  Widget build(BuildContext context) =>
      ToolApp(link, title: 'Calendars', child: CalendarsWindow(link));
}

class CalendarsWindow extends StatefulWidget {
  const CalendarsWindow(this.link, {super.key});
  final WindowLink link;

  @override
  State<CalendarsWindow> createState() => _CalendarsWindowState();
}

class _CalendarsWindowState extends State<CalendarsWindow> {
  Map<dynamic, dynamic> _s = const {};
  String _asking = ''; // link, new
  bool _over = false;
  final _text = TextEditingController();

  Sys get _sys => Sys(widget.link.call);

  @override
  void initState() {
    super.initState();
    widget.link.listen((m) {
      if (m['state'] is Map) setState(() => _s = m['state'] as Map);
    });
    widget.link.onDrop = (paths) {
      for (final p in paths) {
        if (p.toLowerCase().endsWith('.ics')) _send({'cmd': 'file', 'path': p});
      }
    };
    widget.link.hello();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send(Map<String, Object?> m) => widget.link.send(m);

  Future<void> _pick() async {
    final l = await _sys.pickFiles('Open a calendar', 'Calendars', '*.ics',
        many: true);
    for (final p in l) {
      _send({'cmd': 'file', 'path': p});
    }
  }

  Future<void> _export() async {
    final p = await _sys.saveAs(
        'Export your calendar', 'Calendar', '*.ics', 'Notch.ics');
    if (p.isNotEmpty) _send({'cmd': 'export', 'path': p});
  }

  void _submit() {
    final v = _text.text;
    _send({'cmd': _asking == 'link' ? 'link' : 'new', 'value': v});
    setState(() => _asking = '');
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (_s.isEmpty) return const SizedBox();
    final cals = [
      for (final c in (_s['cals'] as List? ?? const []))
        ?PlanCal.fromJson(c),
    ];
    final lists = [
      for (final l in (_s['lists'] as List? ?? const [])) ?PlanList.fromJson(l),
    ];
    final counts = _s['counts'] as Map? ?? const {};
    final hidden = [...(_s['hidden'] as List? ?? const [])];
    final busy = _s['busy'] == true;
    final error = _s['error'] as String? ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
      child: Column(children: [
        Head('${cals.length + lists.length + 2} calendars', actions: [
          IconBtn(I.again, busy ? 'Syncing' : 'Sync now',
              busy ? null : () => _send({'cmd': 'sync'}),
              color: busy ? T.faint : null),
          IconBtn(I.export_, 'Export as .ics', () => unawaited(_export())),
          IconBtn(I.plus, 'New list', () => setState(() => _asking = 'new'),
              fill: T.accent, color: T.ink),
        ]),
        if (_asking.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CallbackShortcuts(
              bindings: const {},
              child: Row(children: [
                Expanded(
                    child: TextField(
                  controller: _text,
                  autofocus: true,
                  onSubmitted: (_) => _submit(),
                  style: T.body,
                  cursorColor: T.accent,
                  decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: T.well,
                      hintText: _asking == 'link'
                          ? 'Paste a calendar link'
                          : 'Name the list',
                      hintStyle: T.small,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none)),
                )),
                const SizedBox(width: 8),
                IconBtn(I.x, 'Cancel', () => setState(() => _asking = '')),
                const SizedBox(width: 8),
                IconBtn(I.check, _asking == 'link' ? 'Subscribe' : 'Add',
                    _submit,
                    fill: T.accent, color: T.ink),
              ]),
            ),
          ),
        if (_s['waiting'] == true)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Ic(I.open, size: 16, color: T.accent),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('Finish in your browser.', style: T.body)),
              IconBtn(I.x, 'Cancel sign-in', () => _send({'cmd': 'cancel'}),
                  box: 32, size: 15),
            ]),
          )
        else if (error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Ic(I.warn, size: 16, color: T.danger),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(error,
                      style: T.body.copyWith(color: T.danger))),
            ]),
          ),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            final list = ListView(children: [
              _group(I.pc, 'On this PC'),
              _row('🏠', 'Inbox', '${counts['']  ?? 0} items', personalCal,
                  !hidden.contains(personalCal)),
              _row('💧', 'Habits', '${counts[habitsCal] ?? 0} habits', habitsCal,
                  !hidden.contains(habitsCal)),
              for (final l in lists)
                _row(l.emoji.isEmpty ? '🗂️' : l.emoji, l.name,
                    '${counts[l.id] ?? 0} items', l.id, l.shown),
              if (cals.any(_outside)) _group(I.link, 'Links and files'),
              for (final c in cals)
                if (_outside(c)) _cal(c, counts[c.id] ?? 0),
              if (cals.any(_account)) _group(I.person, 'Accounts'),
              for (final c in cals)
                if (_account(c)) _cal(c, counts[c.id] ?? 0),
            ]);
            final side = _side(cals);
            return box.maxWidth < 560
                ? Column(children: [
                    Expanded(child: list),
                    const SizedBox(height: 10),
                    side,
                  ])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: list),
                    const SizedBox(width: 24),
                    SizedBox(width: 240, child: side),
                  ]);
          }),
        ),
      ]),
    );
  }

  static bool _outside(PlanCal c) =>
      c.kind == CalKind.file || c.kind == CalKind.link;
  static bool _account(PlanCal c) =>
      c.kind == CalKind.google || c.kind == CalKind.outlook;

  Widget _group(IcData icon, String label) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 2),
        child: Row(children: [
          Ic(icon, size: 15, color: T.dim),
          const SizedBox(width: 8),
          Text(label, style: T.small),
        ]),
      );

  Widget _cal(PlanCal c, Object count) {
    final when = DateTime.fromMillisecondsSinceEpoch(c.checked);
    final at = clock(when.hour * 60 + when.minute);
    final sub = c.error.isNotEmpty
        ? c.error
        : switch (c.kind) {
            CalKind.local => '$count items',
            CalKind.file => 'From ${c.source}',
            CalKind.link => 'Link, checked $at',
            CalKind.google => 'Google, synced $at',
            CalKind.outlook => 'Outlook, synced $at',
          };
    return _row(c.emoji, c.name, sub, c.id, c.shown,
        bad: c.error.isNotEmpty,
        readOnly: c.readOnly,
        extra: [
          if (c.kind == CalKind.file)
            IconBtn(I.import_, 'Move into Personal, so it can change',
                () => _send({'cmd': 'keep', 'id': c.id}),
                bare: true, box: 32, size: 16),
          IconBtn(I.trash, 'Remove ${c.name}',
              () => _send({'cmd': 'remove', 'id': c.id}),
              bare: true, box: 32, size: 15, color: T.dim),
        ]);
  }

  Widget _row(String emoji, String name, String sub, String id, bool on,
          {bool readOnly = false,
          bool bad = false,
          List<Widget> extra = const []}) =>
      SizedBox(
        height: 54,
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: T.raised, borderRadius: BorderRadius.circular(10)),
            child: Text(emoji, style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: T.strong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Text(sub,
                      style: T.small.copyWith(color: bad ? T.danger : T.dim),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ]),
          ),
          if (readOnly)
            Tip(
                message: 'Read only',
                child: Padding(
                    padding: EdgeInsets.all(8),
                    child: Ic(I.eye, size: 16, color: T.dim))),
          ...extra,
          const SizedBox(width: 6),
          Sw('Show $name', on,
              (v) => _send({'cmd': 'show', 'id': id, 'v': v})),
        ]),
      );

  Widget _side(List<PlanCal> cals) {
    bool has(CalKind k) => cals.any((c) => c.kind == k);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      MouseRegion(
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = false),
        child: Semantics(
          button: true,
          label: 'Open an .ics file',
          child: GestureDetector(
            onTap: () => unawaited(_pick()),
            child: Container(
              height: 120,
              width: double.infinity,
              decoration: BoxDecoration(
                  color: _over ? T.raised : T.well,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: T.accent, width: 2)),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Ic(I.import_, size: 28, color: T.accent),
                    const SizedBox(height: 8),
                    Text('Drop an .ics file', style: T.strong),
                    Text('Or click to choose one', style: T.small),
                  ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        for (final (icon, label, on, run) in <(IcData, String, bool, VoidCallback)>[
          (I.link, 'Subscribe to a link', false,
              () => setState(() => _asking = 'link')),
          (I.google, has(CalKind.google) ? 'Google, connected' : 'Connect Google',
              has(CalKind.google), () => _send({'cmd': 'connect', 'to': 'google'})),
          (I.microsoft, has(CalKind.outlook) ? 'Outlook, connected' : 'Connect Outlook',
              has(CalKind.outlook), () => _send({'cmd': 'connect', 'to': 'outlook'})),
        ])
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: icon == I.link ? 0 : 8),
              child: ProviderButton(icon, label, run, on: on),
            ),
          ),
      ]),
    ]);
  }
}

class ProviderButton extends StatelessWidget {
  const ProviderButton(this.icon, this.label, this.onTap,
      {super.key, this.on = false, this.height = 60});
  final IcData icon;
  final String label;
  final VoidCallback? onTap;
  final bool on;
  final double height;

  @override
  Widget build(BuildContext context) => Tip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: label,
          child: Material(
            color: T.raised,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              hoverColor: T.hover,
              child: SizedBox(
                height: height,
                child: Stack(children: [
                  Center(
                      child: Ic(icon,
                          size: 24, color: onTap == null ? T.faint : T.text)),
                  if (on)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        width: 16,
                        height: 16,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: T.accent, shape: BoxShape.circle),
                        child: Ic(I.check, size: 11, color: T.ink),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}
