import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'core/config.dart';
import 'core/sys.dart';
import 'core/tray.dart' show maxTray;
import 'core/ui.dart';
import 'core/window_link.dart';
import 'modules/plan_model.dart' show PlanPrefs, bellText;
import 'modules/plan_rule.dart' show clock;
import 'planner/parts.dart' show askText, box, pickTime;
import 'settings/bindings.dart';
import 'settings/parts.dart';

class SettingsWindowApp extends StatelessWidget {
  const SettingsWindowApp(this.link, {super.key});
  final WindowLink link;

  @override
  Widget build(BuildContext context) =>
      ToolApp(link, title: 'Notch settings', child: SettingsWindow(link));
}

const settingsSections = <(String, IcData, String)>[
  ('look', I.palette, 'Appearance'),
  ('place', I.dockTop, 'Placement and size'),
  ('features', I.grid, 'Features'),
  ('widgets', I.apps, 'Widgets'),
  ('status', I.bell, 'Statuses and urgency'),
  ('bindings', I.keys, 'Bindings'),
  ('tuning', I.tune, 'Mouse and timing'),
  ('packs', I.puzzle, 'Extensions'),
  ('privacy', I.shield, 'Privacy'),
  ('data', I.folder, 'Data and backup'),
  ('about', I.about, 'About'),
];

/// What can be found by name, and where it is.
final _index = <(String, String)>[
  for (final s in const [
    'Skin', 'Accent colour', 'Use Windows accent', 'Follow light and dark', //
    'Glow', 'Row height', 'Motion', 'Text contrast', 'Import or save a theme',
  ])
    ('look', s),
  for (final s in const [
    'Edge or floating', 'Along the edge', 'Screen', 'Width', 'Height', //
    'Corner radius', 'Hide in full screen', 'Hide from screen sharing',
    'Start with Windows',
  ])
    ('place', s),
  for (final s in const [
    'Media', 'Clipboard history', 'File shelf', 'Focus timer', 'Notes', //
    'Planner', 'World clock', 'Show in menu', 'Show in pill', 'Peek actions',
  ])
    ('features', s),
  for (final s in const ['Profile', 'Widget layouts', 'Home', 'Start here guide'])
    ('widgets', s),
  for (final s in const [
    'Volume message', 'Microphone message', 'Caps Lock message', //
    'Power message', 'Daily summary', 'Reminders', 'Roll over tasks',
  ])
    ('status', s),
  for (final s in const [
    'Shortcuts', 'New binding', 'Programs', 'Pause bindings', 'Cheat sheet', //
    'Import bindings', 'Export bindings',
  ])
    ('bindings', s),
  for (final s in switchLabels.values) ('tuning', s),
  for (final s in tuningSpecs.values) ('tuning', s.label),
  ('tuning', 'Programs left alone'),
  ('packs', 'Extension packs'),
  for (final s in const [
    'Screen capture', 'Currency rates', 'Lyrics', 'Clipboard exceptions', //
  ])
    ('privacy', s),
  for (final s in const [
    'Back up', 'Restore', 'Data folder', 'Reset settings', //
  ])
    ('data', s),
  for (final s in const ['Version', 'Replay setup', 'Quit Notch']) ('about', s),
];

class SettingsWindow extends StatefulWidget {
  const SettingsWindow(this.link, {super.key});
  final WindowLink link;

  @override
  State<SettingsWindow> createState() => _SettingsWindowState();
}

class _SettingsWindowState extends State<SettingsWindow> {
  Map<dynamic, dynamic> _s = const {};
  AppConfig _c = AppConfig();
  String _at = 'look', _find = '', _note = '';

  /// Sections showing their advanced settings, this time the window is open.
  final _adv = <String>{};
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _trigger = ValueNotifier('');

  Sys get _sys => Sys(widget.link.call);

  @override
  void initState() {
    super.initState();
    widget.link.listen((m) {
      if (m['section'] is String) setState(() => _at = m['section'] as String);
      final s = m['state'];
      if (s is! Map) return;
      setState(() {
        _s = s;
        _c = AppConfig.fromJson(s['config']);
        if (s['note'] is String && s['note'] != '') _note = s['note'] as String;
      });
      if (s['trigger'] is String && s['trigger'] != '') {
        _trigger.value = s['trigger'] as String;
      }
    });
    widget.link.hello();
    widget.link.send({'cmd': 'ready'});
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    _trigger.dispose();
    super.dispose();
  }

  void _send(String cmd, [String k = '', Object? v]) =>
      widget.link.send({'cmd': cmd, 'k': k, 'v': v});
  void _set(String k, Object? v) => _send('set', k, v);
  void _toggle(String k, String v, bool on) =>
      widget.link.send({'cmd': 'toggle', 'k': k, 'v': v, 'on': on});

  void _go(String id, {bool all = false}) {
    setState(() {
      _at = id;
      if (all) _adv.add(id); // a found setting may be an advanced one
      _find = '';
      _note = '';
      _text.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    if (_s.isEmpty) return const SizedBox();
    return Row(
      children: [
        _nav(),
        Expanded(
          child: _find.isNotEmpty
              ? _results()
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 20, 28, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              settingsSections
                                  .firstWhere(
                                    (s) => s.$1 == _at,
                                    orElse: () => settingsSections.first,
                                  )
                                  .$3,
                              style: T.title.copyWith(fontSize: 22),
                            ),
                          ),
                          if (_note.isNotEmpty)
                            Flexible(
                              child: Text(
                                _note,
                                style: T.small,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const SizedBox(width: 8),
                          IconBtn(
                            I.undo,
                            'Undo the last change',
                            _s['canUndo'] == true ? () => _send('undo') : null,
                            color: _s['canUndo'] == true ? T.text : T.faint,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _at == 'bindings'
                          ? BindingsView(
                              config: _c,
                              paused: _s['paused'] == true,
                              snippets: strings(_s['snippets']),
                              trigger: _trigger,
                              sys: _sys,
                              send: widget.link.send,
                            )
                          : ListView(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(28, 4, 28, 32),
                              children: [
                                for (final w in _section())
                                  Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 760,
                                      ),
                                      child: SizedBox(
                                        width: double.infinity,
                                        child: w,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _nav() => Container(
    width: 236,
    decoration: BoxDecoration(
      color: T.raised.withValues(alpha: T.raised.a * .5),
      border: Border(right: BorderSide(color: T.line)),
    ),
    padding: const EdgeInsets.all(14),
    child: Column(
      children: [
        Field(
          _text,
          'Find a setting',
          onChanged: (v) => setState(() => _find = v.trim()),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView(
            children: [
              for (final (id, icon, label) in settingsSections)
                NavLine(icon, label, _find.isEmpty && _at == id, () => _go(id)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _results() {
    final q = _find.toLowerCase();
    final hits = [
      for (final (id, label) in _index)
        if (label.toLowerCase().contains(q)) (id, label),
    ];
    if (hits.isEmpty) return const Empty('No setting has that name.');
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        for (final (id, label) in hits)
          Line(
            title: label,
            subtitle: settingsSections.firstWhere((s) => s.$1 == id).$3,
            onTap: () => _go(id, all: true),
          ),
      ],
    );
  }

  List<Widget> _section() => switch (_at) {
    'place' => _place(),
    'features' => _features(),
    'widgets' => _widgets(),
    'status' => _status(),
    'tuning' => _tuning(),
    'packs' => _packs(),
    'privacy' => _privacy(),
    'data' => _data(),
    'about' => _about(),
    _ => _look(),
  };

  // ------------------------------------------------------------- appearance

  List<Widget> _look() => [
    const SizedBox(height: 8),
    const LookPreview(),
    const SizedBox(height: 16),
    SkinRow(_c.skin, (id) => _set('skin', id)),
    Group([
      SetRow(
        'Accent colour',
        Wrap(
          spacing: 2,
          children: [
            for (final (i, (name, color)) in T.accents.indexed)
              Dot(
                name,
                color,
                !_c.winAccent && _c.custom == 0 && i == _c.accent,
                () => _many({'accent': i, 'custom': 0, 'winAccent': false}),
              ),
            Dot(
              'Another colour',
              _c.custom == 0 ? null : Color(0xFF000000 | _c.custom),
              !_c.winAccent && _c.custom != 0,
              () async {
                final v = await pickColour(
                  context,
                  Color(0xFF000000 | (_c.custom == 0 ? 0xFF9F45 : _c.custom)),
                );
                if (v != null) {
                  _many({
                    'custom': v.toARGB32() & 0xFFFFFF,
                    'winAccent': false,
                  });
                }
              },
            ),
          ],
        ),
      ),
      SetRow(
        'Use Windows accent',
        Sw('Use Windows accent', _c.winAccent, (v) => _set('winAccent', v)),
      ),
      SetRow(
        'Follow light and dark',
        Sw(
          'Follow light and dark',
          _c.followTheme,
          (v) => _set('followTheme', v),
        ),
        sub: 'Day while Windows apps are light',
      ),
    ]),
    ..._advanced([
      Group([
        SetRow('Text contrast', _contrast()),
        SliderRow('Glow', _c.glow, 0, 100, '%', (v) => _set('glow', v)),
        SetRow(
          'Row height',
          Seg(
            const ['Compact', 'Standard', 'Roomy', 'Tiles'],
            _c.density,
            (i) => _set('density', i),
          ),
        ),
        SetRow(
          'Motion',
          Seg(
            const ['Springy', 'Quick', 'Off'],
            const ['springy', 'quick', 'off'].indexOf(_c.motion),
            (i) => _set('motion', const ['springy', 'quick', 'off'][i]),
          ),
          sub: 'Follows Windows when animations are off',
        ),
      ]),
      Group([
        SetRow(
          'Theme file',
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              IconBtn(I.import_, 'Import a theme', _importTheme),
              IconBtn(I.export_, 'Save this theme', _saveTheme),
            ],
          ),
        ),
      ]),
    ]),
  ];

  void _many(Map<String, Object?> v) => _send('many', '', v);

  /// Basic first: the rest of a section waits behind "Show advanced".
  List<Widget> _advanced(List<Widget> more) => _adv.contains(_at)
      ? [const Head2('Advanced'), ...more]
      : [
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Btn('Show advanced', () => setState(() => _adv.add(_at))),
            ),
          ),
        ];

  Widget _contrast() {
    final t = contrast(T.text, T.smoke.withAlpha(255));
    final a = contrast(T.accent, T.smoke.withAlpha(255));
    final ok = t >= 4.5 && a >= 3;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Ic(ok ? I.check : I.warn, size: 16, color: ok ? T.calm : T.danger),
        const SizedBox(width: 6),
        Text(ok ? 'Readable' : 'Hard to read', style: T.body),
        const SizedBox(width: 10),
        Text('${t.toStringAsFixed(1)}:1', style: T.digits(15, color: T.dim)),
      ],
    );
  }

  static const _themeKeys = [
    'skin', 'accent', 'custom', 'motion', 'glow', 'density', 'pillW', //
    'pillH', 'radius',
  ];

  Future<void> _saveTheme() async {
    final p = await _sys.saveAs(
      'Save this theme',
      'Theme',
      '*.json',
      'Notch theme.json',
    );
    if (p.isEmpty) return;
    final j = _c.toJson();
    try {
      await File(p).writeAsString(
        const JsonEncoder.withIndent(
          '  ',
        ).convert({for (final k in _themeKeys) k: j[k]}),
      );
      if (mounted) setState(() => _note = 'Theme saved');
    } on FileSystemException {
      if (mounted) setState(() => _note = 'It could not be saved there.');
    }
  }

  Future<void> _importTheme() async {
    final l = await _sys.pickFiles('Import a theme', 'Theme', '*.json');
    if (l.isEmpty) return;
    final m = await readJson(l.first);
    if (!mounted) return;
    if (m == null || !m.containsKey('skin')) {
      return setState(() => _note = 'That is not a theme.');
    }
    _many({
      for (final k in _themeKeys)
        if (m[k] != null) k: m[k],
    });
    setState(() => _note = 'Theme imported');
  }

  // -------------------------------------------------------------- placement

  List<Widget> _place() {
    final monitors = _s['monitors'] as List? ?? const [];
    final float = _c.dock == 'float';
    return [
      const SizedBox(height: 8),
      DockPicker(
        config: _c,
        onPick: (d, along, fx, fy) =>
            _many({'dock': d, 'along': along, 'fx': fx, 'fy': fy}),
      ),
      const SizedBox(height: 10),
      Center(
        child: Text(
          'Drag the notch to an edge, or anywhere else to let it float. '
          'Corners stay free for hot corners. Alt-dragging the notch itself '
          'does the same.',
          textAlign: TextAlign.center,
          style: T.small,
        ),
      ),
      const SizedBox(height: 12),
      Center(
        child: ViewSwitch(
          const [
            (I.dockTop, 'Top edge'),
            (I.dockBottom, 'Bottom edge'),
            (I.dockLeft, 'Left edge'),
            (I.dockRight, 'Right edge'),
            (I.float, 'Floating'),
          ],
          docks.indexOf(_c.dock),
          (i) => _set('dock', docks[i]),
        ),
      ),
      Group([
        if (!float)
          SliderRow(
            'Along the edge',
            (_c.along * 100).round(),
            0,
            100,
            '%',
            (v) => _set('along', v / 100),
          ),
        SetRow(
          'Screen',
          Pick(
            value: _c.monitor,
            items: [
              ('primary', 'Main screen'),
              ('follow', 'Where the active window is'),
              for (final (i, m) in monitors.indexed)
                if (m is Map)
                  ('${i + 1}', 'Screen ${i + 1}, ${m['w']} × ${m['h']}'),
            ],
            onPick: (v) => _set('monitor', v),
          ),
        ),
      ]),
      Group([
        SetRow(
          'Hide in full screen',
          Sw('Hide in full screen', _c.hideFull, (v) => _set('hideFull', v)),
        ),
        SetRow(
          'Start with Windows',
          Sw(
            'Start with Windows',
            _s['autoStart'] == true,
            (v) => _send('autoStart', '', v),
          ),
        ),
      ]),
      ..._advanced([
        Group([
          SliderRow('Width', _c.pillW, 96, 260, 'px', (v) => _set('pillW', v)),
          SliderRow('Height', _c.pillH, 22, 48, 'px', (v) => _set('pillH', v)),
          SliderRow(
            'Corner radius',
            _c.radius,
            4,
            24,
            'px',
            (v) => _set('radius', v),
          ),
        ]),
        Group([
          SetRow(
            'Hide from screen sharing',
            Sw(
              'Hide from screen sharing',
              _c.hideFromCapture,
              (v) => _set('hideFromCapture', v),
            ),
          ),
          SetRow(
            '“Stick to desktop” in Explorer (Show more options)',
            Sw(
              'Stick to desktop in Explorer',
              _s['stickyVerb'] == true,
              (v) => _send('stickyVerb', '', v),
            ),
          ),
        ]),
      ]),
    ];
  }

  // --------------------------------------------------------------- features

  List<Widget> _features() => [
    Text('Anything off uses no memory.', style: T.small),
    Group([
      for (final m in _s['modules'] as List? ?? const [])
        SetRow(
          '${m['label']}',
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_hasPanel('${m['id']}'))
                IconBtn(
                  I.lines,
                  _c.noMenu.contains(m['id'])
                      ? 'Show in the menu'
                      : 'Leave out of the menu',
                  m['on'] == true
                      ? () => _toggle(
                          'noMenu',
                          '${m['id']}',
                          !_c.noMenu.contains(m['id']),
                        )
                      : null,
                  bare: true,
                  color: m['on'] == true && !_c.noMenu.contains(m['id'])
                      ? T.accent
                      : T.faint,
                ),
              if (const {'media', 'timer'}.contains(m['id']))
                IconBtn(
                  I.notch,
                  _c.noPill.contains(m['id'])
                      ? 'Show in the resting pill'
                      : 'Leave out of the resting pill',
                  m['on'] == true
                      ? () => _toggle(
                          'noPill',
                          '${m['id']}',
                          !_c.noPill.contains(m['id']),
                        )
                      : null,
                  bare: true,
                  color: m['on'] == true && !_c.noPill.contains(m['id'])
                      ? T.accent
                      : T.faint,
                ),
              const SizedBox(width: 10),
              Sw(
                '${m['label']}',
                m['on'] == true,
                (v) => _send('module', '${m['id']}', v),
              ),
            ],
          ),
          sub: _shortcutFor('${m['id']}'),
        ),
    ]),
    ..._advanced([
      Head2('Actions under the peek bar', '${_c.tray.length}/$maxTray'),
      Group([
        for (final t in _s['tray'] as List? ?? const [])
          SetRow(
            '${t['label']}',
            Sw('${t['label']}', _c.tray.contains(t['id']), (v) {
              final l = [..._c.tray]..remove(t['id']);
              if (v && l.length >= maxTray) {
                setState(
                  () =>
                      _note = 'There is room for $maxTray. Turn one off first.',
                );
                return;
              }
              _set('tray', [...l, if (v) t['id']]);
            }),
          ),
      ]),
    ]),
  ];

  bool _hasPanel(String id) =>
      (_s['panels'] as List? ?? const []).any((p) => p is Map && p['id'] == id);

  String _shortcutFor(String id) {
    final hit = _c.effectiveBindings.entries
        .where((e) => e.value == 'ui:$id')
        .firstOrNull;
    return hit == null ? '' : describeTrigger(hit.key);
  }

  // ---------------------------------------------------------------- widgets

  List<Widget> _widgets() => [
    Group([
      SetRow(
        'Profile',
        Pick(
          value: _c.profile,
          items: [for (final p in strings(_s['profiles'])) (p, p)],
          onPick: (v) => _send('useProfile', '', v),
        ),
        sub: 'Each keeps its look, features, Home layout and notes folder',
      ),
    ]),
    Text('Layouts for the open notch. Edit them in place.', style: T.small),
    Group([
      for (final l in _s['layouts'] as List? ?? const [])
        SetRow(
          '${l['name']}',
          Btn('Edit', () => _send('layout', '${l['id']}')),
          sub: ['${l['n']} widgets', ...strings(l['rules'])].join(', '),
        ),
    ]),
    Group([
      SetRow(
        'Start here guide',
        Sw(
          'Start here guide',
          !_c.guide.contains('hidden'),
          (v) => _toggle('guide', 'hidden', !v),
        ),
        sub: 'Three first steps on Home, for anyone new to Notch',
      ),
    ]),
  ];

  // ----------------------------------------------------------------- status

  PlanPrefs get _prefs => PlanPrefs.fromJson(_s['prefs']);
  void _pref(Map<String, Object?> v) =>
      _send('prefs', '', {..._prefs.toJson(), ...v});

  List<Widget> _status() {
    final p = _prefs;
    return [
      Text(
        'Quiet messages leave by themselves. Coral ones wait until you '
        'settle them.',
        style: T.small,
      ),
      Group([
        for (final (id, label) in const [
          ('volume', 'Volume'),
          ('mic', 'Microphone'),
          ('caps', 'Caps Lock'),
          ('power', 'Charging and low battery'),
        ])
          SetRow(
            label,
            Sw(label, !_c.quiet.contains(id), (v) => _toggle('quiet', id, !v)),
          ),
      ]),
      ..._advanced([
        const Head2('Planner'),
        Group([
          SetRow(
            'Daily summary',
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (p.dailyAt >= 0)
                  Btn(clock(p.dailyAt), () async {
                    final t = await pickTime(context, p.dailyAt);
                    if (t != null) _pref({'dailyAt': t});
                  }),
                Sw(
                  'Daily summary',
                  p.dailyAt >= 0,
                  (v) => _pref({'dailyAt': v ? 540 : -1}),
                ),
              ],
            ),
            sub: 'What today holds, once a day',
          ),
          SetRow(
            'All-day reminders ring at',
            Btn(clock(p.allDayAt), () async {
              final t = await pickTime(context, p.allDayAt);
              if (t != null) _pref({'allDayAt': t});
            }),
          ),
          SetRow(
            'New items remind',
            Pick(
              value: p.bells.isEmpty ? '-' : '${p.bells.first}',
              items: [
                ('-', 'Never'),
                for (final b in const [0, 5, 10, 15, 30, 60, 1440])
                  ('$b', bellText(b)),
              ],
              onPick: (v) => _pref({
                'bells': v == '-' ? <int>[] : [int.parse(v)],
              }),
            ),
          ),
          SetRow(
            'Move what is left undone to today',
            Sw(
              'Move what is left undone to today',
              p.rollOver,
              (v) => _pref({'rollOver': v}),
            ),
          ),
        ]),
      ]),
    ];
  }

  // ----------------------------------------------------------------- tuning

  List<Widget> _tuning() => [
    Group([
      for (final s in switchLabels.entries)
        SetRow(
          s.value,
          Sw(s.value, _c.switches[s.key]!, (v) => _send('tune', s.key, v)),
        ),
    ]),
    ..._advanced([
      Group([
        for (final s in tuningSpecs.entries)
          SliderRow(
            s.value.label,
            _c.tuning[s.key]!,
            s.value.min,
            s.value.max,
            s.value.unit,
            (v) => _send('tune', s.key, v),
          ),
      ]),
      const Head2('Programs left alone'),
      _apps(
        'excludedApps',
        _c.excludedApps,
        'No bindings work while one of these is in front.',
      ),
    ]),
  ];

  Widget _apps(String k, Set<String> apps, String sub) => Group([
    for (final a in apps)
      SetRow(
        a,
        IconBtn(
          I.x,
          'Remove $a',
          () => _toggle(k, a, false),
          bare: true,
          color: T.dim,
        ),
      ),
    SetRow(
      sub,
      IconBtn(I.plus, 'Add a program', () async {
        final v = await pickProgram(context, _sys);
        if (v != null) _toggle(k, v, true);
      }),
      quiet: true,
    ),
  ]);

  // ------------------------------------------------------------------ packs

  List<Widget> _packs() => [
    Text(
      'Packs add commands to the palette. They cannot run programs.',
      style: T.small,
    ),
    Group([
      for (final p in _s['packs'] as List? ?? const [])
        SetRow(
          '${p['name']}',
          p['error'] != ''
              ? Text('${p['error']}', style: T.small.copyWith(color: T.danger))
              : Sw('${p['name']}', p['on'] == true, (v) {
                  final l = {..._c.extensions};
                  v ? l.add('${p['id']}') : l.remove('${p['id']}');
                  _set('extensions', l.toList());
                }),
          sub: '${p['n']} commands',
        ),
    ]),
    Row(
      spacing: 8,
      children: [
        Btn('Add a pack', () async {
          final l = await _sys.pickFiles(
            'Add a pack',
            'Extension packs',
            '*.json',
          );
          if (l.isNotEmpty) _send('addPack', '', l.first);
        }, icon: I.plus),
        IconBtn(I.again, 'Read the packs again', () => _send('reloadPacks')),
      ],
    ),
  ];

  // ---------------------------------------------------------------- privacy

  List<Widget> _privacy() => [
    Text(
      'Everything stays on this PC. Nothing is sent anywhere unless it '
      'is turned on here.',
      style: T.small,
    ),
    Group([
      SetRow(
        'Hide from screen capture',
        Sw(
          'Hide from screen capture',
          _c.hideFromCapture,
          (v) => _set('hideFromCapture', v),
        ),
      ),
    ]),
    const Head2('May use the internet'),
    Group([
      for (final (id, label, host) in const [
        ('rates', 'Currency rates', 'open.er-api.com'),
        ('lyrics', 'Lyrics', 'lrclib.net'),
      ])
        SetRow(
          label,
          Sw(label, _c.online.contains(id), (v) => _toggle('online', id, v)),
          sub: host,
        ),
    ]),
    ..._advanced([
      const Head2('Clipboard never keeps copies from'),
      _apps(
        'clipboardExcludedApps',
        _c.clipboardExcludedApps,
        'Passwords marked as private are always skipped.',
      ),
    ]),
  ];

  // ------------------------------------------------------------------- data

  List<Widget> _data() => [
    Group([
      SetRow(
        'Back up',
        Btn('Save a copy', () async {
          final p = await _sys.saveAs(
            'Back up',
            'Backup',
            '*.zip',
            'Notch backup.zip',
          );
          if (p.isNotEmpty) _send('backup', '', p);
        }, icon: I.export_),
        sub: 'Settings, planner, notes, clipboard text and layouts',
      ),
      SetRow(
        'Restore',
        Btn('Choose a backup', () async {
          final l = await _sys.pickFiles('Restore', 'Backup', '*.zip');
          if (l.isEmpty || !mounted) return;
          final ok = await box<bool>(
            context,
            'Replace what is here?',
            Text(
              'Everything in Notch is replaced by the backup. Notch '
              'then closes, and reads it at the next start.',
              style: T.body,
            ),
            actions: [
              Btn('Keep mine', () => Navigator.pop(context)),
              Btn('Replace', () => Navigator.pop(context, true), danger: true),
            ],
          );
          if (ok == true) _send('restore', '', l.first);
        }, icon: I.import_),
      ),
    ]),
    ..._advanced([
      Group([
        SetRow(
          'Data folder',
          IconBtn(I.folder, 'Open the data folder', () => _send('folder')),
          sub: '${_s['dataDir']}',
        ),
        SetRow(
          'Reset settings',
          Btn('Reset', () async {
            final ok = await box<bool>(
              context,
              'Reset settings?',
              Text(
                'Look, placement, bindings and timing go back to how '
                'they came. Notes, plans and files stay. You can undo '
                'this.',
                style: T.body,
              ),
              actions: [
                Btn('Keep', () => Navigator.pop(context)),
                Btn('Reset', () => Navigator.pop(context, true), danger: true),
              ],
            );
            if (ok == true) _send('resetAll');
          }, danger: true),
        ),
      ]),
    ]),
  ];

  List<Widget> _about() => [
    Group([
      const SetRow('Version', Text('2.0')),
      SetRow(
        'Replay setup',
        Btn('Start', () => _send('tool', 'setup'), icon: I.again),
      ),
      SetRow('Shortcut list', Btn('Open', () => _send('panel', 'manual'))),
      SetRow('Quit Notch', IconBtn(I.power, 'Quit Notch', () => _send('quit'))),
    ]),
  ];
}

/// Asks for a program, by name or by pointing at it.
Future<String?> pickProgram(BuildContext context, Sys sys) async {
  final v = await askText(
    context,
    'Which program?',
    hint: 'figma.exe, or leave empty to look for it',
  );
  if (v == null) return null;
  if (v.isNotEmpty) {
    final n = v.toLowerCase();
    return n.endsWith('.exe') ? n : '$n.exe';
  }
  final l = await sys.pickFiles('Choose a program', 'Programs', '*.exe');
  return l.isEmpty ? null : l.first.split(RegExp(r'[\\/]')).last.toLowerCase();
}
