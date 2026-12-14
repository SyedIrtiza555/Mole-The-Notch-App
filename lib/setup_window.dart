import 'package:flutter/material.dart';

import 'core/config.dart';
import 'core/ui.dart';
import 'core/window_link.dart';
import 'settings/parts.dart';

class SetupWindowApp extends StatelessWidget {
  const SetupWindowApp(this.link, {super.key});
  final WindowLink link;

  @override
  Widget build(BuildContext context) =>
      ToolApp(link, title: 'Welcome to Notch', child: SetupWindow(link));
}

/// The first run: one look, then three short steps.
class SetupWindow extends StatefulWidget {
  const SetupWindow(this.link, {super.key});
  final WindowLink link;

  @override
  State<SetupWindow> createState() => _SetupWindowState();
}

class _SetupWindowState extends State<SetupWindow> {
  Map<dynamic, dynamic> _s = const {};
  AppConfig _c = AppConfig();
  int _step = 0;

  @override
  void initState() {
    super.initState();
    widget.link.listen((m) {
      final s = m['state'];
      if (s is! Map) return;
      setState(() {
        _s = s;
        _c = AppConfig.fromJson(s['config']);
      });
    });
    widget.link.hello();
  }

  void _send(String cmd, [String k = '', Object? v]) =>
      widget.link.send({'cmd': cmd, 'k': k, 'v': v});

  @override
  Widget build(BuildContext context) {
    if (_s.isEmpty) return const SizedBox();
    final (title, sub, body) = switch (_step) {
      0 => (
          'This is your notch',
          'Rest the pointer on it to look inside. Move away and it gets out '
              'of your way.',
          _first()
        ),
      1 => (
          'Drag it where you like',
          'Drop on an edge to dock it, or anywhere else to let it float.',
          _place()
        ),
      2 => (
          'Turn on what you will use',
          'Anything off uses no memory. Change it later in Settings.',
          _features()
        ),
      _ => (
          'Try these now',
          'They are live. Each one lights up when you get it.',
          _try()
        ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(44, 34, 44, 26),
      child: Column(children: [
        Text(title, style: T.title.copyWith(fontSize: 26)),
        const SizedBox(height: 6),
        Text(sub,
            style: T.body.copyWith(color: T.dim), textAlign: TextAlign.center),
        const SizedBox(height: 18),
        Expanded(child: body),
        const SizedBox(height: 18),
        Row(children: [
          if (_step > 0)
            IconBtn(I.back, 'Back', () => setState(() => _step--))
          else
            Btn('Skip setup', () => _send('finish')),
          Expanded(
            child: Text(
                _step == 0
                    ? 'Three short steps. You can replay this from Settings.'
                    : '$_step of 3',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.small),
          ),
          Btn(_step == 3 ? 'Done' : 'Next', () {
            if (_step == 3) return _send('finish');
            setState(() => _step++);
          }, on: true),
        ]),
      ]),
    );
  }

  Widget _first() => ListView(children: [
        const LookPreview(),
        const SizedBox(height: 14),
        SkinRow(_c.skin, (id) => _send('set', 'skin', id)),
      ]);

  Widget _place() => ListView(children: [
        DockPicker(
          config: _c,
          onPick: (d, along, fx, fy) => _send('many', '',
              {'dock': d, 'along': along, 'fx': fx, 'fy': fy}),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
              'Hold Alt and drag the notch itself to move it at any time.',
              style: T.small),
        ),
      ]);

  static const _what = {
    'media': 'Controls for whatever is playing',
    'clipboard': 'Stays on this PC, skips passwords',
    'shelf': 'Park files while you move around',
    'timer': 'Focus sessions and ambient sound',
    'planner': 'Tasks, events, habits and countdowns',
    'notes': 'Notes, and stickies on the desktop',
    'launcher': 'Apps, files, sums and commands',
    'snippets': 'Text you paste often',
    'world': 'Other cities at a glance',
    'widgets': 'A home you arrange yourself',
  };

  Widget _features() => ListView(children: [
        Group([
          for (final m in _s['modules'] as List? ?? const [])
            SetRow(
                '${m['label']}',
                Sw('${m['label']}', m['on'] == true,
                    (v) => _send('module', '${m['id']}', v)),
                sub: _what[m['id']] ?? ''),
          for (final (k, label, sub) in const [
            ('capsLayer', 'Caps Lock layer', 'Hold Caps Lock for quick actions'),
            ('gestures', 'Mouse gestures', 'Right-drag shapes run actions'),
          ])
            SetRow(label,
                Sw(label, _c.switches[k] == true, (v) => _send('tune', k, v)),
                sub: sub),
        ]),
      ]);

  Widget _try() {
    final did = strings(_s['tried']);
    return ListView(children: [
      Group([
        for (final (id, what, does) in const [
          ('palette', 'Ctrl + Alt + K', 'Opens the palette'),
          ('volume', 'Hold right, scroll', 'Changes the volume'),
          ('hover', 'Rest on the notch', 'Shows what is running'),
        ])
          SetRow(
            what,
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (did.contains(id)) ...[
                Text('Got it', style: T.strong.copyWith(color: T.accent)),
                const SizedBox(width: 10),
              ],
              Led(on: did.contains(id)),
            ]),
            sub: does,
          ),
      ]),
    ]);
  }
}
