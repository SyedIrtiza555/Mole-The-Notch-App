import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/planner_doc.dart';
import 'modules/timer.dart';
import 'widgets_panel.dart' show soundNames, untilText;

/// A dial to set and run a focus period, beside the day and its sounds.
class FocusPanel extends StatefulWidget {
  const FocusPanel(this.app, {super.key});
  final App app;

  @override
  State<FocusPanel> createState() => _FocusPanelState();
}

class _FocusPanelState extends State<FocusPanel> {
  int _minutes = 25;

  App get app => widget.app;
  TimerModule get t => app.timer;

  void _set(int m) => setState(() => _minutes = m.clamp(5, 120));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([t, app.planner]),
        // On a rail the list goes under the dial.
        builder: (context, _) => app.pill.side
            ? Column(children: [
                _dial(),
                const SizedBox(height: 10),
                _buttons(),
                const SizedBox(height: 12),
                Expanded(child: SingleChildScrollView(child: _right())),
              ])
            : Row(children: [
          SizedBox(
            width: 252,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              _dial(),
              const SizedBox(height: 14),
              _buttons(),
            ]),
          ),
          const SizedBox(width: 28),
          Expanded(child: _right()),
        ]),
      );

  Widget _dial() {
    final running = t.active;
    final share = running ? (t.progress ?? 1) : _minutes / 60;
    final body = SizedBox.square(
      dimension: 232,
      child: CustomPaint(
        painter: DialPainter(share, T.accent),
        child: Center(
          child: Container(
            width: 168,
            height: 168,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                  center: const Alignment(0, -.6),
                  radius: .9,
                  colors: T.skin.dark
                      ? const [Color(0xFF3A3E48), Color(0xFF17191F)]
                      : [T.well, T.raised]),
              boxShadow: [
                BoxShadow(
                    color: T.skin.dark ? Colors.black : const Color(0x33000000),
                    blurRadius: 24,
                    offset: const Offset(0, 10))
              ],
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                  width: 4,
                  height: 16,
                  decoration: BoxDecoration(
                      color: T.accent, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 4),
              if (running)
                Ticking(t.display, t.display.length > 5 ? 32 : 44)
              else
                Text('$_minutes', style: T.digits(52)),
              Text(running ? t.label : 'min',
                  style: T.body.copyWith(color: T.dim),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      ),
    );
    return Semantics(
      slider: !running,
      label: running ? '${t.label}, ${t.display}' : 'Focus dial',
      value: running ? null : '$_minutes minutes',
      increasedValue: running ? null : '${min(120, _minutes + 5)} minutes',
      decreasedValue: running ? null : '${max(5, _minutes - 5)} minutes',
      onIncrease: running ? null : () => _set(_minutes + 5),
      onDecrease: running ? null : () => _set(_minutes - 5),
      excludeSemantics: true,
      child: ScrollStep(
        onStep: (d) => running
            ? (t.canExtend ? t.extend(Duration(minutes: d)) : null)
            : _set(_minutes + d * 5),
        child: GestureDetector(
          supportedDevices: dragDevices,
          onTap: running
              ? t.pauseResume
              : () => t.startFocus(Duration(minutes: _minutes)),
          onPanUpdate: running
              ? null
              : (e) {
                  // The ring is an hour, like a clock face.
                  final o = e.localPosition - const Offset(116, 116);
                  if (o.distance < 60) return;
                  final turn = (atan2(o.dy, o.dx) + pi / 2) / (2 * pi) % 1;
                  _set(max(1, (turn * 12).round()) * 5);
                },
          child: body,
        ),
      ),
    );
  }

  // One main action in words; the other ways to time, small and named.
  Widget _buttons() => !t.active
      ? Column(mainAxisSize: MainAxisSize.min, children: [
          worded(IconBtn(I.play, 'Start focus for $_minutes minutes',
              () => t.startFocus(Duration(minutes: _minutes)),
              word: 'Start focus', fill: T.accent, color: T.ink)),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _small(I.cup, 'Break', '5 min break', t.startBreak),
            _small(I.timer, 'Count down', 'Just count down $_minutes min',
                () => t.startCountdown(Duration(minutes: _minutes))),
            _small(I.clock, 'Stopwatch', 'Stopwatch', t.startStopwatch),
          ]),
        ])
      : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          worded(IconBtn(t.running ? I.pause : I.play,
              t.running ? 'Pause' : 'Resume', t.pauseResume,
              fill: T.accent, color: T.ink)),
          const SizedBox(width: 8),
          worded(IconBtn(I.stop, 'Stop', t.stop)),
          if (t.canExtend) ...[
            const SizedBox(width: 8),
            Btn('+5', () => t.extend(const Duration(minutes: 5))),
          ],
        ]);

  Widget _small(IcData icon, String word, String label, VoidCallback run) =>
      SizedBox(
        width: 76,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          IconBtn(icon, label, run, bare: true, box: 34, size: 18),
          Text(word,
              style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );

  Widget _right() {
    final now = app.planner.now;
    final list = app.planner.enabled
        ? app.planner.doc.next(now)
        : const <Upcoming>[];
    return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (list.isNotEmpty)
            Tile(
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${list.first.item.emoji} ${list.first.item.title}',
                            style: T.strong,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        Text(
                            '${clock(list.first.item.start!)} to ${clock((list.first.item.start! + list.first.item.len) % 1440)}',
                            style: T.small),
                      ]),
                ),
                Text(untilText(list.first, now),
                    style: T.digits(17, color: T.accent)),
                if (list.first.item.url.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  IconBtn(I.video, 'Join meeting', () {
                    app.pill.collapse();
                    app.bridge.open(list.first.item.url);
                  }, fill: T.accent, color: T.ink),
                ],
              ]),
            )
          else
            Text('Nothing coming up.', style: T.small),
          const SizedBox(height: 6),
          for (final u in list.skip(1))
            SizedBox(
              height: 36,
              child: Row(children: [
                SizedBox(
                    width: 52,
                    child: Text(clock(u.at.hour * 60 + u.at.minute),
                        style: T.digits(15, color: T.dim))),
                Expanded(
                    child: Text(u.item.title,
                        style: T.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
              ]),
            ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text('Ambient sound', style: T.strong)),
            SizedBox(
              width: 110,
              child: Slider(
                  value: t.soundVolume,
                  semanticFormatterCallback: (v) =>
                      'Sound volume ${(v * 100).round()}',
                  onChanged: t.sounds.isEmpty ? null : t.setSoundVolume),
            ),
          ]),
          const SizedBox(height: 6),
          for (final pair in [
            ['rain', 'brown'],
            ['cafe', ''],
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                for (final s in pair)
                  Expanded(
                    child: s.isEmpty
                        ? _switch('Keep awake', t.keepAwake, t.setKeepAwake)
                        : _switch(soundNames[s]!, t.sounds.contains(s),
                            (_) => t.toggleSound(s)),
                  ),
              ]),
            ),
        ]);
  }

  Widget _switch(String label, bool on, ValueChanged<bool> set) =>
      Row(children: [
        Sw(label, on, set),
        const SizedBox(width: 10),
        Expanded(
            child: Text(label,
                style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]);
}

class DialPainter extends CustomPainter {
  const DialPainter(this.share, this.color);
  final double share;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final lit = (share.clamp(0, 2) * 60).round();
    for (var i = 0; i < 60; i++) {
      final a = -pi / 2 + i * pi / 30;
      final dir = Offset(cos(a), sin(a));
      canvas.drawLine(
          c + dir * 103,
          c + dir * 113,
          Paint()
            ..strokeWidth = 2.6
            ..color = i < lit ? color : T.faint.withValues(alpha: .5));
    }
  }

  @override
  bool shouldRepaint(DialPainter o) => o.share != share || o.color != color;
}

// --------------------------------------------------------------------- snap

/// Layouts for the last used window, with a preview on the desktop.
class SnapPanel extends StatefulWidget {
  const SnapPanel(this.app, {super.key});
  final App app;

  @override
  State<SnapPanel> createState() => _SnapPanelState();
}

/// Zones in thousandths of the work area: x, y, width, height.
const snapLayouts = <List<(String, String)>>[
  [('Full screen', '0,0,1000,1000')],
  [('Left half', '0,0,500,1000'), ('Right half', '500,0,500,1000')],
  [('Top half', '0,0,1000,500'), ('Bottom half', '0,500,1000,500')],
  [
    ('Left third', '0,0,333,1000'),
    ('Middle third', '333,0,334,1000'),
    ('Right third', '667,0,333,1000')
  ],
  [('Left two thirds', '0,0,667,1000'), ('Right third', '667,0,333,1000')],
  [('Left third', '0,0,333,1000'), ('Right two thirds', '333,0,667,1000')],
  [
    ('Top left quarter', '0,0,500,500'),
    ('Top right quarter', '500,0,500,500'),
    ('Bottom left quarter', '0,500,500,500'),
    ('Bottom right quarter', '500,500,500,500')
  ],
  [('Centre', '200,150,600,700')],
];

class _SnapPanelState extends State<SnapPanel> {
  Map<dynamic, dynamic>? _w;
  bool _confirm = false, _asked = false;
  String _error = '', _hot = '';

  App get app => widget.app;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _preview('');
    super.dispose();
  }

  Future<void> _read() async {
    final w = await app.bridge.call<Map<dynamic, dynamic>>('targetWindow');
    if (mounted) {
      setState(() {
        _w = w;
        _asked = true;
      });
    }
  }

  void _preview(String zone) {
    if (zone == _hot) return;
    _hot = zone;
    unawaited(app.bridge.call<void>('snapPreview',
        {'zone': zone, 'color': T.accent.toARGB32() & 0xFFFFFF}));
  }

  Future<void> _do(String op) async {
    _preview('');
    app.bridge.action('window:$op');
    await Future<void>.delayed(const Duration(milliseconds: 80));
    if (mounted) await _read();
  }

  // Acts on the process named in the prompt, even if focus has since moved.
  Future<void> _kill(int pid) async {
    final ok =
        await app.bridge.call<bool>('killTarget', {'pid': pid}) ?? false;
    if (!mounted) return;
    setState(() {
      _confirm = false;
      _error = ok ? '' : 'Windows did not allow that process to be ended.';
    });
    if (ok) app.pill.collapse();
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    if (w == null) {
      return _asked
          ? const Empty('Use a window first, then come back.')
          : const SizedBox();
    }
    final exe = w['exe'] as String;
    final title = w['title'] as String;
    if (_confirm) {
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('End $exe?', style: T.title),
        const SizedBox(height: T.gap),
        Text('Unsaved work in it will be lost.', style: T.body),
        const SizedBox(height: T.pad),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Btn('Keep it', () => setState(() => _confirm = false)),
          const SizedBox(width: T.gap),
          Btn('End process', () => unawaited(_kill(w['pid'] as int)),
              danger: true),
        ]),
      ]);
    }
    final app1 = exe.replaceAll('.exe', '');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title.isEmpty ? app1 : title,
                style: T.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(_error.isEmpty ? 'Pick a spot for this window' : _error,
                style: T.small
                    .copyWith(color: _error.isEmpty ? T.dim : T.danger)),
          ]),
        ),
        IconBtn(I.pin, 'Keep on top', () => unawaited(_do('pin')),
            on: w['pinned'] == true),
        const SizedBox(width: 8),
        IconBtn(I.drop, 'See-through', () => unawaited(_do('ghost')),
            on: w['ghost'] == true),
      ]),
      const SizedBox(height: 14),
      Expanded(
        child: MouseRegion(
          onExit: (_) => _preview(''),
          child: Column(children: [
            for (final row in [
              for (var i = 0; i < snapLayouts.length; i += _per)
                snapLayouts.skip(i).take(_per),
            ]) ...[
              Expanded(
                child: Row(children: [
                  for (final (i, l) in row.indexed) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: _layout(l)),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
            ],
          ]),
        ),
      ),
      ..._bottom(),
    ]);
  }

  /// Four layouts a row, or two on a narrow rail.
  int get _per => app.pill.side ? 2 : 4;

  // Desktops, then this window; on a rail one under the other.
  List<Widget> _bottom() {
    final desktop = [
      Text('Desktop', style: T.strong),
      const SizedBox(width: 14),
      IconBtn(I.prevDay, 'Previous desktop',
          () => app.bridge.action('desktop:prev')),
      const SizedBox(width: 8),
      IconBtn(I.taskview, 'Task view',
          () => app.bridge.action('desktop:taskview')),
      const SizedBox(width: 8),
      IconBtn(I.nextDay, 'Next desktop',
          () => app.bridge.action('desktop:next')),
    ];
    final window = [
      IconBtn(I.min, 'Minimise', () => unawaited(_do('min'))),
      const SizedBox(width: 8),
      IconBtn(I.x, 'Close', () => unawaited(_do('close'))),
      const SizedBox(width: 8),
      Btn('End process', () => setState(() => _confirm = true),
          icon: I.ban, danger: true),
    ];
    return app.pill.side
        ? [
            Row(children: desktop),
            const SizedBox(height: 8),
            Row(children: window),
          ]
        : [
            Row(children: [...desktop, const Spacer(), ...window]),
          ];
  }

  Widget _layout(List<(String, String)> zones) => Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: T.well,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: T.line)),
        child: LayoutBuilder(builder: (context, box) {
          return Stack(children: [
            for (final (label, z) in zones)
              () {
                final [x, y, w, h] = [for (final s in z.split(',')) int.parse(s)];
                return Positioned(
                  left: x / 1000 * box.maxWidth,
                  top: y / 1000 * box.maxHeight,
                  width: w / 1000 * box.maxWidth,
                  height: h / 1000 * box.maxHeight,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Tip(
                      message: label,
                      excludeFromSemantics: true,
                      child: Semantics(
                        button: true,
                        label: label,
                        child: Material(
                          color: T.key,
                          borderRadius: BorderRadius.circular(8),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            hoverColor: T.accent,
                            onHover: (v) => v ? _preview(z) : null,
                            onFocusChange: (v) => v ? _preview(z) : null,
                            onTap: () => unawaited(_do(z == '0,0,1000,1000'
                                ? 'max'
                                : 'zone:$z')),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }(),
          ]);
        }),
      );
}
