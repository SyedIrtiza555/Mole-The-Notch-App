import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../panels.dart';
import '../live_panels.dart' show Cover;
import '../modules/timer.dart';
import '../widgets_panel.dart';
import 'app.dart';
import 'pill.dart';
import 'ui.dart';

class Shell extends StatefulWidget {
  const Shell(this.app, {super.key});
  final App app;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s.isCompleted) pill.settle();
    });
  late Rect _from = pill.bezel, _to = pill.bezel;
  Curve _curve = T.spring;
  PillMode _mode = PillMode.collapsed;

  PillController get pill => widget.app.pill;

  @override
  void initState() {
    super.initState();
    pill.addListener(_onPill);
  }

  @override
  void dispose() {
    pill.removeListener(_onPill);
    _anim.dispose();
    super.dispose();
  }

  Rect get _now => Rect.lerp(_from, _to, _curve.transform(_anim.value))!;

  // Starts from wherever it is, so any move can be reversed midway.
  void _onPill() {
    final changed = pill.bezel != _to || pill.mode != _mode;
    _mode = pill.mode;
    if (!changed) {
      if (!_anim.isAnimating) pill.settle();
    } else {
      _from = _now;
      _to = pill.bezel;
      final grow = _to.height * _to.width >= _from.height * _from.width;
      _curve = grow ? T.spring : Curves.easeOut;
      _anim.duration = MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : T.time(grow ? T.open : T.close);
      unawaited(_anim.forward(from: 0));
    }
    setState(() {});
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
      pill.escape();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final toast = pill.mode == PillMode.toast ? pill.currentToast : null;
    Widget view = switch (pill.mode) {
      PillMode.collapsed => CollapsedView(app),
      PillMode.peek => PeekView(app),
      PillMode.toast => ToastView(pill, toast!, key: ObjectKey(toast)),
      PillMode.expanded => ExpandedView(app),
    };
    final content = RepaintBoundary(
      child: SizedBox.fromSize(size: _to.size, child: view),
    );
    final tray = pill.tray;
    final hot = toast?.actionable == true;
    final stack = Focus(
      onKeyEvent: _onKey,
      child: Listener(
        onPointerDown: (e) {
          if (e.buttons == kPrimaryButton) {
            unawaited(app.bridge.call<void>('beginMove', false));
          }
        },
        child: SizedBox.expand(
          child: Stack(
            children: [
              AnimatedBuilder(
                animation: _anim,
                child: content,
                builder: (context, child) {
                  final r = _now;
                  final big = r.height > 100 && r.width > 100;
                  final round = big
                      ? T.skin.corner
                      : min(
                          pill.radius + (r.shortestSide > 60 ? 8 : 0),
                          r.shortestSide / 2,
                        );
                  final shape = BezelShape(
                    dock: pill.dock,
                    radius: round,
                    shoulder: pill.shoulder,
                  );
                  return Positioned.fromRect(
                    rect: r,
                    child: CustomPaint(
                      painter: BezelPainter(
                        shape: shape,
                        top: hot ? T.danger : T.shell,
                        bottom: hot ? T.danger : (big ? T.smoke : T.shell),
                        skin: T.skin,
                        accent: T.accent,
                      ),
                      child: ClipRRect(
                        borderRadius: shape.corners,
                        child: OverflowBox(
                          alignment: switch (pill.dock) {
                            Dock.left => Alignment.centerLeft,
                            Dock.right => Alignment.centerRight,
                            _ =>
                              pill.fromBottom
                                  ? Alignment.bottomCenter
                                  : Alignment.topCenter,
                          },
                          minWidth: 0,
                          minHeight: 0,
                          maxWidth: double.infinity,
                          maxHeight: double.infinity,
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (tray != Size.zero)
                Positioned.fromRect(
                  rect: pill.trayRect,
                  child: FadeTransition(
                    opacity: _anim,
                    child: Glass(
                      vertical: pill.side,
                      // One row in both states, so nothing moves under the
                      // pointer; only editing Home swaps in what can be added.
                      child:
                          pill.expanded &&
                              app.widgets.editing &&
                              pill.panel == 'home'
                          ? AddTray(app)
                          : PeekTray(app),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return pill.side
        ? TipSide(toRight: pill.dock == Dock.left, child: stack)
        : stack;
  }
}

/// The outline of the island for one edge.
@immutable
class BezelShape {
  const BezelShape({
    required this.dock,
    required this.radius,
    required this.shoulder,
  });
  final Dock dock;
  final double radius, shoulder;

  /// The corners that are round: all of them, or those away from the edge.
  BorderRadius get corners {
    final r = Radius.circular(radius);
    return switch (dock) {
      Dock.top => BorderRadius.vertical(bottom: r),
      Dock.bottom => BorderRadius.vertical(top: r),
      Dock.left => BorderRadius.horizontal(right: r),
      Dock.right => BorderRadius.horizontal(left: r),
      Dock.float => BorderRadius.all(r),
    };
  }

  /// Draws lying on a flat top edge, then turns it to where it belongs.
  Path path(Size s) {
    if (shoulder <= 0) {
      return Path()..addRRect(corners.toRRect(Offset.zero & s));
    }
    final side = dock == Dock.left || dock == Dock.right;
    final w = side ? s.height : s.width, h = side ? s.width : s.height;
    final r = min(radius, h / 2);
    final e = min(shoulder, max(0.0, h - r));
    final p = Path()
      ..moveTo(-e, 0)
      ..arcToPoint(Offset(0, e), radius: Radius.circular(e))
      ..lineTo(0, h - r)
      ..arcToPoint(Offset(r, h), radius: Radius.circular(r), clockwise: false)
      ..lineTo(w - r, h)
      ..arcToPoint(
        Offset(w, h - r),
        radius: Radius.circular(r),
        clockwise: false,
      )
      ..lineTo(w, e)
      ..arcToPoint(Offset(w + e, 0), radius: Radius.circular(e))
      ..close();
    // Column by column: where x, y and the origin go.
    final m = switch (dock) {
      Dock.bottom => [1.0, 0.0, 0.0, -1.0, 0.0, s.height],
      Dock.left => [0.0, 1.0, 1.0, 0.0, 0.0, 0.0],
      Dock.right => [0.0, 1.0, -1.0, 0.0, s.width, 0.0],
      _ => null,
    };
    if (m == null) return p;
    final f = Float64List(16);
    f[0] = m[0];
    f[1] = m[1];
    f[4] = m[2];
    f[5] = m[3];
    f[10] = 1;
    f[12] = m[4];
    f[13] = m[5];
    f[15] = 1;
    return p.transform(f);
  }

  @override
  bool operator ==(Object other) =>
      other is BezelShape &&
      other.dock == dock &&
      other.radius == radius &&
      other.shoulder == shoulder;
  @override
  int get hashCode => Object.hash(dock, radius, shoulder);
}

/// The island itself, in the skin's material.
class BezelPainter extends CustomPainter {
  const BezelPainter({
    required this.shape,
    required this.top,
    required this.bottom,
    required this.skin,
    required this.accent,
  });
  final BezelShape shape;
  final Color top, bottom, accent;
  final Skin skin;

  @override
  void paint(Canvas canvas, Size s) {
    final p = shape.path(s);
    final big = s.height > 100 && s.width > 100;
    final paint = Paint()..color = top;
    if (top != bottom) {
      final (a, b) = switch (shape.dock) {
        Dock.bottom => (Alignment.bottomCenter, Alignment.topCenter),
        Dock.left => (Alignment.centerLeft, Alignment.centerRight),
        Dock.right => (Alignment.centerRight, Alignment.centerLeft),
        _ => (Alignment.topCenter, Alignment.bottomCenter),
      };
      final deep = shape.dock == Dock.left || shape.dock == Dock.right
          ? s.width
          : s.height;
      paint.shader = LinearGradient(
        begin: a,
        end: b,
        colors: [top, bottom],
        stops: [0, min(1, 64 / deep)],
      ).createShader(Offset.zero & s);
    }
    canvas.drawPath(p, paint);
    if (skin.sheen > 0) {
      canvas.save();
      canvas.clipPath(p);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, s.width, min(s.height, 40)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(255, 255, 255, skin.sheen * .5),
              const Color(0x00FFFFFF),
            ],
          ).createShader(Rect.fromLTWH(0, 0, s.width, min(s.height, 40))),
      );
      canvas.restore();
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Color.fromRGBO(255, 255, 255, skin.sheen),
      );
    } else if (big || !skin.dark) {
      // The edge away from the screen's catches a little light.
      canvas.save();
      canvas.clipPath(p);
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = skin.lip,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(BezelPainter o) =>
      o.shape != shape ||
      o.top != top ||
      o.bottom != bottom ||
      o.skin != skin ||
      o.accent != accent;
}

/// The pill: what is true right now. One thing, the most pressing.
class CollapsedView extends StatelessWidget {
  const CollapsedView(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.media, app.timer, app.configChanged]),
    builder: (context, _) {
      final t = app.timer;
      if (app.pill.side) return _upright(t);
      final Widget child;
      if (t.active && !app.config.noPill.contains('timer')) {
        child = Row(
          children: [
            Ic(I.timer, size: 16, color: t.running ? T.text : T.dim),
            const SizedBox(width: T.gap),
            Ticking(t.display, 15),
            if (t.progress != null) ...[
              const SizedBox(width: 10),
              Expanded(child: Track(t.progress!, height: 4)),
            ] else
              const Spacer(),
            if (t.progress == null) Led(on: t.running),
          ],
        );
      } else if (app.media.has &&
          app.media.playing &&
          !app.config.noPill.contains('media')) {
        child = Row(
          children: [
            const Ic(I.wave, size: 16),
            const SizedBox(width: T.gap),
            Expanded(
              child: Text(
                app.media.title,
                style: T.small.copyWith(color: T.text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: T.gap),
            const Led(),
          ],
        );
      } else {
        child = app.config.pillCity.isEmpty
            ? const Row(children: [Spacer(), Led(on: false)])
            : PillCity(app);
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: child,
      );
    },
  );
}

/// Upright on a side edge: an icon over digits stacked a pair per line.
extension on CollapsedView {
  Widget _upright(TimerModule t) {
    final timer = t.active && !app.config.noPill.contains('timer');
    final media =
        !timer &&
        app.media.has &&
        app.media.playing &&
        !app.config.noPill.contains('media');
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (timer) ...[
            Ic(I.timer, size: 14, color: t.running ? T.text : T.dim),
            for (final part in t.display.split(':')) Ticking(part, 12),
          ] else if (media) ...[
            const Ic(I.wave, size: 14),
            const Led(),
          ] else
            const Led(on: false),
        ],
      ),
    );
  }
}

/// A pinned city's time. Wakes once a minute, only when a city is pinned.
class PillCity extends StatefulWidget {
  const PillCity(this.app, {super.key});
  final App app;

  @override
  State<PillCity> createState() => _PillCityState();
}

class _PillCityState extends State<PillCity> {
  Timer? _t;

  void _arm() {
    unawaited(widget.app.world.refresh());
    _t = Timer(Duration(seconds: 61 - DateTime.now().second), () {
      if (mounted) setState(_arm);
    });
  }

  @override
  void initState() {
    super.initState();
    _arm();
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
      final city = widget.app.config.pillCity;
      final t = widget.app.world.timeIn(city);
      String two(int v) => v.toString().padLeft(2, '0');
      return Row(
        children: [
          Expanded(
            child: Text(
              city,
              style: T.small,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Ticking(t == null ? '--:--' : '${two(t.hour)}:${two(t.minute)}', 15),
        ],
      );
    },
  );
}

/// Wakes once a minute, on the minute, and only while it is on show.
class Clock extends StatefulWidget {
  const Clock({super.key, this.stacked = false});

  /// Hours over minutes, as in a rail's narrow peek.
  final bool stacked;

  @override
  State<Clock> createState() => _ClockState();
}

class _ClockState extends State<Clock> {
  Timer? _t;

  void _arm() {
    final n = DateTime.now();
    _t = Timer(
      Duration(seconds: 60 - n.second) - Duration(milliseconds: n.millisecond),
      () {
        if (mounted) setState(_arm);
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    if (widget.stacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Ticking(two(n.hour), 36),
          Ticking(two(n.minute), 36),
          const SizedBox(height: 6),
          Text(_days[n.weekday - 1].substring(0, 3), style: T.strong),
          Text('${n.day} ${_months[n.month - 1].substring(0, 3)}',
              style: T.small),
        ],
      );
    }
    return Row(
      children: [
        Ticking('${two(n.hour)}:${two(n.minute)}', 44),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_days[n.weekday - 1], style: T.strong),
              Text('${n.day} ${_months[n.month - 1]}', style: T.small),
            ],
          ),
        ),
      ],
    );
  }
}

const _days = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', //
  'Friday', 'Saturday', 'Sunday',
];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

class PeekView extends StatelessWidget {
  const PeekView(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.media, app.timer]),
    builder: (context, _) {
      if (app.pill.side) return _column();
      final timer = app.timer.active;
      // While the bar is still growing there is no room for the track.
      final media = app.media.has && app.pill.size.width >= 560;
      final m = app.media;
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          hoverColor: Colors.transparent,
          onTap: () => app.pill.open('home'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                if (timer) ...[
                  TimerRing(app, size: 58),
                  if (app.timer.canExtend) ...[
                    const SizedBox(width: 10),
                    RoundText(
                      '+5',
                      'Add 5 minutes',
                      () => app.timer.extend(const Duration(minutes: 5)),
                    ),
                  ],
                  Container(
                    width: 1,
                    height: 44,
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    color: T.line,
                  ),
                ],
                Expanded(
                  child: media
                      ? Container(
                          height: 72,
                          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
                          decoration: BoxDecoration(
                            color: T.raised,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: T.line),
                          ),
                          child: MediaRow(m, seek: true, controls: false),
                        )
                      : const Clock(),
                ),
                if (media) ...[
                  const SizedBox(width: 12),
                  IconBtn(
                    I.prev,
                    'Previous track',
                    () => m.send('prev'),
                    box: 44,
                  ),
                  const SizedBox(width: 8),
                  IconBtn(
                    m.playing ? I.pause : I.play,
                    m.playing ? 'Pause' : 'Play',
                    () => m.send('toggle'),
                    box: 52,
                    size: 22,
                    fill: T.accent,
                    color: T.ink,
                  ),
                  const SizedBox(width: 8),
                  IconBtn(I.next, 'Next track', () => m.send('next'), box: 44),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// A rail's peek: time stacked, date, timer ring, cover with play.
extension on PeekView {
  Widget _column() {
    final m = app.media;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        hoverColor: Colors.transparent,
        onTap: () => app.pill.open('home'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              const Clock(stacked: true),
              if (app.timer.active) TimerRing(app, size: 58),
              if (m.has) ...[
                Cover(m, 52),
                IconBtn(
                  m.playing ? I.pause : I.play,
                  m.playing ? 'Pause' : 'Play',
                  () => m.send('toggle'),
                  box: 44,
                  fill: T.accent,
                  color: T.ink,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A round button that holds a few characters instead of an icon.
class RoundText extends StatelessWidget {
  const RoundText(this.text, this.label, this.onTap, {super.key});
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
      child: Material(
        color: T.key,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: T.veil,
          child: SizedBox.square(
            dimension: 44,
            child: Center(child: Text(text, style: T.digits(16))),
          ),
        ),
      ),
    ),
  );
}

/// The running timer as a ring: click to pause, scroll to add or take a minute.
class TimerRing extends StatelessWidget {
  const TimerRing(this.app, {super.key, this.size = 56});
  final App app;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = app.timer;
    final label = t.running ? 'Pause' : 'Resume';
    return ScrollStep(
      onStep: (d) {
        if (t.canExtend) t.extend(Duration(minutes: d));
      },
      child: Tip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: '$label ${t.label}, ${t.display}',
          child: InkWell(
            onTap: t.pauseResume,
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: size,
              child: CustomPaint(
                painter: RingPainter(
                  t.progress ?? 1,
                  T.accent,
                  width: size > 100 ? 8 : 3.5,
                ),
                child: Center(
                  child: ExcludeSemantics(
                    child: Ticking(
                      t.display,
                      size > 100 ? 40 : (t.display.length > 5 ? 11 : 15),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A person's own actions, floating under the peek bar.
class PeekTray extends StatelessWidget {
  const PeekTray(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app.audio,
      app.timer,
      app.configChanged,
      app.pill,
    ]),
    builder: (context, _) => GestureDetector(
      onSecondaryTap: () => app.openPanel('trayedit'),
      // The tray widens a frame after an action is added; shrink for that
      // frame rather than overflow.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Flex(
          direction: app.pill.side ? Axis.vertical : Axis.horizontal,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final t in app.tray)
              ScrollStep(
                onStep: (d) => t.step?.call(app, d),
                child: GestureDetector(
                  onLongPress: () => app.openPanel('trayedit'),
                  child: IconBtn(
                    t.icon(app),
                    t.label(app),
                    () => t.run(app),
                    on: t.on?.call(app) ?? false,
                    bare: true,
                    tipBelow: false,
                  ),
                ),
              ),
            IconBtn(
              I.apps,
              'Apps',
              () => app.openPanel('more'),
              on: app.pill.expanded && app.pill.panel == 'more',
              bare: true,
              tipBelow: false,
            ),
          ],
        ),
      ),
    ),
  );
}

class ToastView extends StatefulWidget {
  const ToastView(this.pill, this.toast, {super.key});
  final PillController pill;
  final Toast toast;

  @override
  State<ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<ToastView>
    with SingleTickerProviderStateMixin {
  AnimationController? _drain;

  Toast get t => widget.toast;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Readouts repeat often and messages with actions are worth a warning.
    if (!t.actionable &&
        t.actions.isNotEmpty &&
        _drain == null &&
        !MediaQuery.of(context).disableAnimations) {
      _drain = AnimationController(
        vsync: this,
        duration: PillController.ambientFor,
      )..forward();
      widget.pill.addListener(_hover);
    }
  }

  // Resting the pointer here restarts the wait, so the line refills.
  void _hover() {
    if (widget.pill.inside) {
      _drain?.reset();
    } else if (!_drain!.isAnimating) {
      unawaited(_drain!.forward(from: 0));
    }
  }

  @override
  void dispose() {
    if (_drain != null) widget.pill.removeListener(_hover);
    _drain?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fg = t.actionable ? T.dangerInk : T.text;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Stack(
        children: [
          Positioned.fill(
            left: 20,
            right: 12,
            child: Row(
              children: [
                if (t.icon != null) ...[
                  Ic(t.icon!, color: fg),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: t.value != null
                      ? Semantics(
                          label: t.text,
                          value: '${(t.value! * 100).round()}%',
                          child: Track(t.value!),
                        )
                      : Text(
                          t.text,
                          style: T.strong.copyWith(color: fg),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                if (t.value != null)
                  SizedBox(
                    width: 52,
                    child: ExcludeSemantics(
                      child: Text(
                        '${(t.value! * 100).round()}',
                        style: T.digits(20),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),
                for (final a in t.actions) ...[
                  const SizedBox(width: T.gap),
                  IconBtn(
                    a.icon,
                    a.label,
                    () {
                      widget.pill.settleToast(t);
                      a.run();
                    },
                    fill: t.actionable ? T.dangerInk : null,
                    color: t.actionable ? T.danger : null,
                  ),
                ],
                if (t.actionable) ...[
                  const SizedBox(width: T.gap),
                  IconBtn(
                    I.x,
                    'Dismiss',
                    () => widget.pill.settleToast(t),
                    bare: true,
                    color: T.dangerInk,
                  ),
                ],
                if (t.value != null) const SizedBox(width: T.gap),
              ],
            ),
          ),
          if (_drain != null)
            Positioned(
              left: 28,
              right: 28,
              bottom: 0,
              height: 2,
              child: AnimatedBuilder(
                animation: _drain!,
                builder: (context, _) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1 - _drain!.value,
                  child: ColoredBox(color: T.accent),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ExpandedView extends StatelessWidget {
  const ExpandedView(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => Focus(
    key: ValueKey(app.pill.panel),
    autofocus: true,
    child: app.pill.panel == 'home'
        ? buildPanel(app, 'home') // paints to its own edges
        : Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: buildPanel(app, app.pill.panel),
          ),
  );
}
