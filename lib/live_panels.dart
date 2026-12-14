import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/lyrics.dart';
import 'modules/media.dart';
import 'modules/planner_doc.dart';

// ------------------------------------------------------------------- playing

class Cover extends StatelessWidget {
  const Cover(this.media, this.size, {super.key});
  final MediaModule media;
  final double size;

  @override
  Widget build(BuildContext context) {
    final art = media.art;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          color: T.well,
          borderRadius: BorderRadius.circular(size > 100 ? 18 : 14)),
      child: art == null
          ? Ic(I.wave,
              size: size * .45, color: media.playing ? T.accent : T.faint)
          : Image.memory(art,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              // Decoded at the size shown, so large covers stay cheap.
              cacheWidth:
                  (size * MediaQuery.devicePixelRatioOf(context)).round(),
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  Ic(I.wave, size: size * .45, color: T.faint)),
    );
  }
}

String trackTime(Duration d) {
  final s = d.inSeconds;
  final ss = (s % 60).toString().padLeft(2, '0');
  return s >= 3600
      ? '${s ~/ 3600}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:$ss'
      : '${s ~/ 60}:$ss';
}

/// The track's position. Ticks once a second, only while shown and playing.
class SeekBar extends StatefulWidget {
  const SeekBar(this.media, {super.key, this.times = true});
  final MediaModule media;
  final bool times;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  Timer? _t;
  double? _drag;

  MediaModule get m => widget.media;

  @override
  void initState() {
    super.initState();
    m.addListener(_arm);
    _arm();
  }

  @override
  void dispose() {
    m.removeListener(_arm);
    _t?.cancel();
    super.dispose();
  }

  void _arm() {
    _t?.cancel();
    _t = m.playing && m.duration > Duration.zero
        ? Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}))
        : null;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final total = m.duration.inMilliseconds.toDouble();
    if (total <= 0) return const SizedBox(height: 20);
    final at = _drag ?? m.position.inMilliseconds.toDouble().clamp(0, total);
    void seek(double v) => m.seek(Duration(milliseconds: v.round()));
    return ScrollStep(
      onStep: (d) => seek((m.position.inMilliseconds + d * 5000.0)
          .clamp(0, total)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          height: 20,
          child: Slider(
            value: at,
            max: total,
            padding: EdgeInsets.zero,
            semanticFormatterCallback: (v) =>
                '${trackTime(Duration(milliseconds: v.round()))} of '
                '${trackTime(m.duration)}',
            onChanged: m.canSeek ? (v) => setState(() => _drag = v) : null,
            onChangeEnd: (v) {
              seek(v);
              setState(() => _drag = null);
            },
          ),
        ),
        if (widget.times)
          Row(children: [
            Text(trackTime(Duration(milliseconds: at.round())),
                style: T.digits(14, color: T.dim)),
            const Spacer(),
            Text(trackTime(m.duration), style: T.digits(14, color: T.dim)),
          ]),
      ]),
    );
  }
}

class PlayingPanel extends StatefulWidget {
  const PlayingPanel(this.app, {super.key});
  final App app;

  @override
  State<PlayingPanel> createState() => _PlayingPanelState();
}

class _PlayingPanelState extends State<PlayingPanel> {
  Timer? _tick;
  App get app => widget.app;
  MediaModule get m => app.media;

  @override
  void initState() {
    super.initState();
    unawaited(app.audio.refresh());
    // Keeps the sung line in step, only while lyrics are on show.
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (app.lyrics.shown && app.lyrics.lines.isNotEmpty && m.playing) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable:
            Listenable.merge([m, app.audio, app.lyrics, app.configChanged]),
        builder: (context, _) {
          if (!m.has) {
            return const Empty('Play something in any app to control it here.');
          }
          void jump(int s) => m.seek(m.position + Duration(seconds: s));
          return Column(children: [
            if (app.pill.side) _railTop(jump) else
            SizedBox(
              height: 176,
              child: Row(children: [
                Cover(m, 176),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.title,
                            style: T.title.copyWith(fontSize: 22),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        Text(
                            [m.artist, m.album]
                                .where((s) => s.isNotEmpty)
                                .join(', '),
                            style: T.body.copyWith(color: T.dim),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        const Spacer(),
                        SeekBar(m),
                        const Spacer(),
                        Center(child: _controls(jump)),
                      ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            Expanded(child: app.lyrics.shown ? _lyrics() : _mixer()),
            const SizedBox(height: 12),
            Row(children: [
              IconBtn(I.headphones, 'Sound output',
                  () => app.bridge.open('ms-settings:sound'),
                  box: 48),
              const SizedBox(width: 10),
              IconBtn(I.lyrics, app.lyrics.shown ? 'Lyrics, on' : 'Lyrics, off',
                  () => app.lyrics.show(!app.lyrics.shown),
                  box: 48,
                  color: app.lyrics.shown ? T.accent : null),
              const Spacer(),
              IconBtn(app.audio.muted ? I.volumeOff : I.volume,
                  app.audio.muted ? 'Unmute' : 'Mute', app.audio.toggleMute),
              const SizedBox(width: 8),
              IconBtn(
                  I.moon,
                  m.sleepAt == null
                      ? 'Sleep timer'
                      : 'Pauses at ${clock(m.sleepAt!.hour * 60 + m.sleepAt!.minute)}',
                  _sleep,
                  on: m.sleepAt != null),
              const SizedBox(width: 8),
              IconBtn(I.mini, 'Mini player', () {
                app.pill.collapse();
                app.openTool('mini');
              }),
              const SizedBox(width: 8),
              IconBtn(I.open, 'Open the player app', () {
                app.pill.collapse();
                m.openPlayer();
              }),
            ]),
          ]);
        },
      );

  // On a rail: a smaller cover beside the names, the buttons under them.
  Widget _railTop(void Function(int) jump) => Column(children: [
        Row(children: [
          Cover(m, 88),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.title,
                  style: T.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              Text(m.artist,
                  style: T.body.copyWith(color: T.dim),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        SeekBar(m),
        const SizedBox(height: 8),
        FittedBox(fit: BoxFit.scaleDown, child: _controls(jump)),
      ]);

  // The player's buttons in one glass strip.
  Widget _controls(void Function(int) jump) => Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: ShapeDecoration(
                              shape: StadiumBorder(
                                  side: BorderSide(color: T.skin.glassEdge)),
                              gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [T.skin.glass.$1, T.skin.glass.$2]),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (m.shuffle >= 0)
                                IconBtn(I.shuffle,
                                    'Shuffle, ${m.shuffle == 1 ? 'on' : 'off'}',
                                    () => m.command('shuffle'),
                                    bare: true,
                                    color: m.shuffle == 1 ? T.accent : null),
                              IconBtn(I.prev, 'Previous track',
                                  () => m.send('prev'),
                                  bare: true),
                              if (m.canSeek)
                                _Jump('−10', 'Back 10 seconds', () => jump(-10)),
                              const SizedBox(width: 4),
                              IconBtn(m.playing ? I.pause : I.play,
                                  m.playing ? 'Pause' : 'Play',
                                  () => m.send('toggle'),
                                  box: 52, size: 26, fill: T.accent, color: T.ink),
                              const SizedBox(width: 4),
                              if (m.canSeek)
                                _Jump('+10', 'Forward 10 seconds', () => jump(10)),
                              IconBtn(I.next, 'Next track', () => m.send('next'),
                                  bare: true),
                              if (m.repeat >= 0)
                                IconBtn(I.repeat,
                                    'Repeat, ${const ['off', 'this track', 'all'][m.repeat.clamp(0, 2)]}',
                                    () => m.command('repeat'),
                                    bare: true,
                                    color: m.repeat > 0 ? T.accent : null),
                            ]),
                          );

  // Steps through the useful lengths, then off.
  void _sleep() {
    const steps = [15, 30, 45, 60, 90];
    final left = m.sleepAt == null
        ? 0
        : (m.sleepAt!.difference(DateTime.now()).inSeconds / 60).ceil();
    m.sleep(steps.firstWhere((s) => s > left, orElse: () => 0));
  }

  Widget _mixer() {
    final list = app.audio.sessions;
    if (list.isEmpty) return const Empty('No app is playing sound.');
    return Tile(
      pad: 6,
      child: ListView(children: [
        for (final s in list)
          Row(children: [
            const SizedBox(width: 8),
            SizedBox(
                width: 110,
                child: Text(s.name.replaceAll('.exe', ''),
                    style: T.strong,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            Expanded(
                child: Slider(
                    value: s.volume.clamp(0, 1),
                    onChanged: (v) => app.audio.setSession(s, volume: v))),
            SizedBox(
                width: 34,
                child: Text('${(s.volume * 100).round()}',
                    style: T.digits(16), textAlign: TextAlign.right)),
            IconBtn(s.muted ? I.volumeOff : I.volume,
                '${s.muted ? 'Unmute' : 'Mute'} ${s.name}',
                () => app.audio.setSession(s, muted: !s.muted),
                bare: true, size: 18),
          ]),
      ]),
    );
  }

  Widget _lyrics() {
    final l = app.lyrics;
    Widget box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
            color: T.well, borderRadius: BorderRadius.circular(16)),
        child: child);
    if (!l.allowed) {
      return box(Row(children: [
        Expanded(
          child: Text(
              'Lyrics come from lrclib.net. The song and artist names are '
              'sent there.',
              style: T.body),
        ),
        IconBtn(I.x, 'Not now', () => l.show(false)),
        const SizedBox(width: 8),
        IconBtn(I.check, 'Allow lyrics', () {
          app.editConfig((c) => c.online.add('lyrics'));
          l.show(true);
        }, fill: T.accent, color: T.ink),
      ]));
    }
    if (l.lines.isEmpty) {
      return box(Center(
          child: Text(l.loading ? 'Looking for lyrics…' : l.note,
              style: T.body.copyWith(color: T.dim))));
    }
    final i = lineAt(l.lines, m.position);
    Text line(int k, {bool on = false}) => Text(
        k >= 0 && k < l.lines.length ? l.lines[k].text : '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: on
            ? T.strong.copyWith(fontSize: 17)
            : T.body.copyWith(color: T.dim));
    return box(Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(i - 1),
          const SizedBox(height: 4),
          line(i, on: true),
          const SizedBox(height: 4),
          line(i + 1),
        ]));
  }
}

class _Jump extends StatelessWidget {
  const _Jump(this.text, this.label, this.onTap);
  final String text, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox.square(
                dimension: 40,
                child: Center(child: Text(text, style: T.digits(15)))),
          ),
        ),
      );
}

// ------------------------------------------------------------------- up next

class UpNextPanel extends StatefulWidget {
  const UpNextPanel(this.app, {super.key});
  final App app;

  @override
  State<UpNextPanel> createState() => _UpNextPanelState();
}

class _UpNextPanelState extends State<UpNextPanel> {
  final _text = TextEditingController();
  Timer? _t;

  App get app => widget.app;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 20), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _t?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _add() {
    if (_text.text.trim().isEmpty) return;
    app.planner.add(_text.text);
    _text.clear();
  }

  void _note() {
    if (_text.text.trim().isEmpty) return;
    app.notes.add(_text.text.trim());
    _text.clear();
  }

  static String _when(DateTime at, DateTime now) {
    final d = dayOf(at) - dayOf(now);
    final t = clock(at.hour * 60 + at.minute);
    return d == 0 ? t : '${d == 1 ? 'Tomorrow' : dayNames[at.weekday - 1]} $t';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.planner,
        builder: (context, _) {
          final now = app.planner.now;
          final list = app.planner.doc.next(now);
          return Column(children: [
            Expanded(
              child: list.isEmpty
                  ? const Empty('Nothing coming up this week.')
                  : Row(children: [
                      _ring(list.first, now),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: InkWell(
                                onTap: () => _open(list.first.item),
                                borderRadius: BorderRadius.circular(10),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(_name(list.first.item),
                                            style: T.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                        Text(
                                            '${_when(list.first.at, now)} to '
                                            '${clock((list.first.item.start! + list.first.item.len) % 1440)}',
                                            style: T.small),
                                      ]),
                                ),
                                  ),
                                ),
                                if (list.first.item.url.isNotEmpty)
                                  IconBtn(I.video, 'Join', () {
                                    app.pill.collapse();
                                    app.bridge.open(list.first.item.url);
                                  }, fill: T.accent, color: T.ink),
                              ]),
                              const SizedBox(height: 8),
                              for (final u in list.skip(1))
                                InkWell(
                                  onTap: () => _open(u.item),
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    height: 40,
                                    child: Row(children: [
                                      const SizedBox(width: 4),
                                      SizedBox(
                                          width: 120,
                                          child: Text(_when(u.at, now),
                                              style: T.digits(15,
                                                  color: T.dim))),
                                      Expanded(
                                          child: Text(_name(u.item),
                                              style: T.body,
                                              maxLines: 1,
                                              overflow:
                                                  TextOverflow.ellipsis)),
                                      IconBtn(I.check, 'Mark done',
                                          () => app.planner.run({
                                                'op': 'tick',
                                                'id': u.item.id,
                                                'day': u.day,
                                              }),
                                          bare: true,
                                          size: 16,
                                          color: T.dim),
                                    ]),
                                  ),
                                ),
                            ]),
                      ),
                    ]),
            ),
            Row(children: [
              Expanded(
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.enter): _add,
                  },
                  child: Field(_text, 'Dentist fri 3pm', autofocus: true),
                ),
              ),
              const SizedBox(width: 8),
              if (app.notes.enabled)
                IconBtn(I.note, 'Save as a note', _note),
              const SizedBox(width: 8),
              IconBtn(I.plus, 'Add to the plan', _add,
                  fill: T.accent, color: T.ink),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              for (final (i, (label, id, paint)) in <(String, String, CustomPainter)>[
                ('Planner', 'planner', _MiniPlanner()),
                if (app.notes.enabled) ('Notes', 'notes', _MiniNotes()),
                ('Teleprompter', 'teleprompter', _MiniPrompter()),
                ('Shortcuts', 'manual', _MiniKeys()),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                    child: _WindowTile(label, paint, () {
                  if (id == 'manual') {
                    app.openPanel('manual');
                  } else {
                    app.pill.collapse();
                    app.openTool(id);
                  }
                })),
              ],
            ]),
          ]);
        },
      );

  String _name(PlanItem i) => '${i.emoji} ${i.title}'.trim();

  void _open(PlanItem i) {
    app.pill.collapse();
    app.planner.openWindow(i.id);
  }

  /// Minutes to the start, or left in what is on now.
  Widget _ring(Upcoming u, DateTime now) {
    final wait = u.at.difference(now);
    final on = wait.isNegative;
    final left = on
        ? u.at.add(Duration(minutes: u.item.len)).difference(now)
        : wait;
    final mins = (left.inSeconds / 60).ceil();
    final (value, unit) = mins < 100
        ? ('$mins', on ? 'min left' : 'min')
        : mins < 48 * 60
            ? ('${(mins / 60).round()}', on ? 'h left' : 'hours')
            : ('${(mins / 1440).round()}', 'days');
    final share = on
        ? left.inSeconds / (u.item.len * 60)
        : 1 - min(left.inSeconds / 3600, 1).toDouble();
    return SizedBox.square(
      dimension: 140,
      child: CustomPaint(
        painter: RingPainter(share, T.accent, width: 8),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(value, style: T.digits(44)),
          Text(unit, style: T.small),
        ]),
      ),
    );
  }
}

class _WindowTile extends StatelessWidget {
  const _WindowTile(this.label, this.painter, this.onTap);
  final String label;
  final CustomPainter painter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Open $label',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Column(children: [
            Container(
              height: 50,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  color: T.raised,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: T.line)),
              child: CustomPaint(painter: painter),
            ),
            const SizedBox(height: 4),
            Text(label,
                style: T.small.copyWith(color: T.text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ]),
        ),
      );
}

void _rects(Canvas c, Size s, List<(double, double, double, double, Color)> l) {
  for (final (x, y, w, h, color) in l) {
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(
                x * s.width, y * s.height, w * s.width, h * s.height),
            const Radius.circular(2)),
        Paint()..color = color);
  }
}

class _MiniPlanner extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) => _rects(canvas, s, [
        (0, 0, 1, .16, T.shell),
        (.08, .3, .18, .4, T.accent),
        (.31, .46, .18, .3, const Color(0xFF2F6A94)),
        (.54, .34, .18, .26, const Color(0xFF1F6B5E)),
        (.77, .52, .15, .32, const Color(0xFF8C2F45)),
      ]);
  @override
  bool shouldRepaint(_) => false;
}

class _MiniNotes extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) => _rects(canvas, s, [
        (0, 0, 1, .16, T.shell),
        (0, .16, .32, .84, const Color(0xFF0A0C10)),
        for (final (i, w) in [.48, .4, .5, .28].indexed)
          (.4, .32 + i * .15, w, .06, T.dim),
      ]);
  @override
  bool shouldRepaint(_) => false;
}

class _MiniPrompter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) => _rects(canvas, s, [
        (0, 0, 1, .16, T.shell),
        (.2, .3, .6, .07, T.faint),
        (.14, .46, .72, .07, T.text),
        (.24, .62, .52, .07, T.faint),
        (.18, .78, .64, .07, T.faint),
      ]);
  @override
  bool shouldRepaint(_) => false;
}

class _MiniKeys extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) => _rects(canvas, s, [
        (0, 0, 1, .16, T.shell),
        for (var y = 0; y < 3; y++)
          for (var x = 0; x < 3; x++)
            (.1 + x * .18, .28 + y * .22, .14, .15, const Color(0xFF3A3D45)),
        (.7, .32, .2, .1, T.accent),
      ]);
  @override
  bool shouldRepaint(_) => false;
}
