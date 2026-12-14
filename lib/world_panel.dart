import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/planner_doc.dart';
import 'modules/world.dart';

class WorldPanel extends StatefulWidget {
  const WorldPanel(this.app, {super.key});
  final App app;

  @override
  State<WorldPanel> createState() => _WorldPanelState();
}

class _WorldPanelState extends State<WorldPanel> {
  WorldData? _data;
  double _off = 0; // hours from now
  bool _choosing = false;
  final _find = TextEditingController();
  Timer? _minute;

  App get app => widget.app;
  WorldModule get w => app.world;
  DateTime get _at =>
      DateTime.now().add(Duration(minutes: (_off * 60).round()));

  @override
  void initState() {
    super.initState();
    unawaited(WorldData.load().then((d) {
      if (mounted) setState(() => _data = d);
    }));
    unawaited(w.refresh());
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _minute?.cancel();
    _find.dispose();
    super.dispose();
  }

  void _move(double v) {
    // Whole three-hour marks pull from close by; half hours stay reachable.
    final m = (v / 3).round() * 3.0;
    final to = (v - m).abs() < .5 ? m : (v * 2).round() / 2;
    if (to == _off) return;
    setState(() => _off = to);
    unawaited(w.refresh(_at));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: w,
        builder: (context, _) {
          final d = _data;
          final t = w.timeIn(w.selected, _at);
          return Column(children: [
            SizedBox(
              height: 44,
              child: Row(children: [
                Ticking(t == null ? '--:--' : clock(t.hour * 60 + t.minute), 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: w.selected, style: T.strong),
                        if (t != null)
                          TextSpan(
                              text:
                                  '  ${_longDay(t)}',
                              style: T.small),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
                if (app.planner.enabled)
                  IconBtn(I.calendar, 'Plan a meeting', _plan),
                const SizedBox(width: 8),
                IconBtn(I.pin, 'Pin to the pill', () {
                  app.editConfig((c) =>
                      c.pillCity = c.pillCity == w.selected ? '' : w.selected);
                  setState(() {});
                }, on: app.config.pillCity == w.selected),
                const SizedBox(width: 8),
                IconBtn(_choosing ? I.check : I.plus,
                    _choosing ? 'Done' : 'Choose cities',
                    () => setState(() => _choosing = !_choosing),
                    fill: T.accent, color: T.ink),
              ]),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: d == null
                  ? const SizedBox()
                  : _choosing
                      ? _picker(d)
                      // A rail has no room for a map: the cities as a list.
                      : app.pill.side
                      ? Column(children: [
                          Expanded(child: _list()),
                          const SizedBox(height: 6),
                          _slider(),
                        ])
                      : Column(children: [
                          Expanded(child: _map(d)),
                          const SizedBox(height: 6),
                          _slider(),
                          const SizedBox(height: 6),
                          SizedBox(height: 132, child: _cards(d)),
                        ]),
            ),
          ]);
        },
      );

  static String _longDay(DateTime t) =>
      '${const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][t.weekday - 1]} '
      '${t.day} ${monthNames[t.month - 1]}';

  void _plan() {
    final at = _at;
    final i = PlanItem(
        id: newPlanId(),
        kind: PlanKind.event,
        title: 'Meeting, ${w.selected}',
        emoji: '👥',
        day: dayOf(at),
        start: (at.hour * 60 + at.minute) ~/ 15 * 15,
        bell: 10);
    app.planner.run({'op': 'put', 'item': i.toJson()});
    app.pill.collapse();
    app.planner.openWindow(i.id);
  }

  Widget _map(WorldData d) {
    final at = _at.toUtc();
    final by = {for (final c in d.cities) c.name: c};
    return LayoutBuilder(builder: (context, box) {
      Offset place(City c) => Offset((c.lon + 180) / 360 * box.maxWidth,
          (78 - c.lat) / 134 * box.maxHeight);
      return ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                  painter: _MapPainter(
                      d, at.difference(DateTime.utc(at.year)).inMinutes, {...w.pins}),
                  isComplex: true),
            ),
          ),
          for (final n in w.pins)
            if (by[n] case final c?) _pin(c, place(c), at, box.maxWidth),
        ]),
      );
    });
  }

  Widget _pin(City c, Offset o, DateTime at, double width) {
    final night = sunHeight(at, c.lon, c.lat) <= 0;
    final t = w.timeIn(c.name, at);
    final label = t == null ? '--:--' : clock(t.hour * 60 + t.minute);
    final on = c.name == w.selected;
    return Positioned(
      left: (o.dx - 28).clamp(0, width - 56),
      top: max(0, o.dy - 32),
      width: 56,
      height: 44,
      child: Semantics(
        button: true,
        label: '${c.name}, $label, ${night ? 'night' : 'day'}',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => w.select(c.name),
          child: Column(children: [
            Container(
              height: 20,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                  color: const Color(0xD1050506),
                  borderRadius: BorderRadius.circular(7)),
              child: Text(label, style: T.digits(13, color: T.light)),
            ),
            const SizedBox(height: 7),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: night ? T.accent : T.light,
                border: on ? Border.all(color: T.shell, width: 2) : null,
                boxShadow: [
                  BoxShadow(
                      color: on || night
                          ? T.accent
                          : const Color(0x8C050506),
                      spreadRadius: on ? 2 : 1,
                      blurRadius: night && !on ? 8 : 0)
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  static String _dur(double v) {
    if (v == 0) return 'Now';
    final a = v.abs(), h = a.floor(), m = ((a - h) * 60).round();
    return '${v > 0 ? '+' : '−'}${h > 0 ? '$h h' : ''}${m > 0 ? '${h > 0 ? ' ' : ''}$m min' : ''}';
  }

  Widget _slider() => Row(children: [
        Expanded(
          child: SizedBox(
            height: 44,
            child: LayoutBuilder(builder: (context, box) {
              double at(num v) => 8 + (box.maxWidth - 16) * (v + 12) / 24;
              return Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 24,
                  child: Semantics(
                    value: _dur(_off),
                    child: Slider(
                        min: -12,
                        max: 12,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        value: _off,
                        label: _dur(_off),
                        onChanged: _move),
                  ),
                ),
                for (var v = -12; v <= 12; v++)
                  if (v % 3 == 0)
                    Positioned(
                      left: at(v) - 20,
                      top: 20,
                      width: 40,
                      child: InkWell(
                        onTap: () => _move(v.toDouble()),
                        child: Column(children: [
                          Container(
                              width: 2,
                              height: 5,
                              color: v == _off ? T.accent : T.faint),
                          Text(v == 0 ? 'Now' : '${v > 0 ? '+' : '−'}${v.abs()}h',
                              style: T.digits(12,
                                  color: v == _off ? T.accent : T.dim)),
                        ]),
                      ),
                    )
                  else
                    Positioned(
                        left: at(v) - .5,
                        top: 21,
                        child: Container(
                            width: 1, height: 3, color: T.key)),
              ]);
            }),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
            width: 64,
            child: Text(_dur(_off),
                style: T.digits(15, color: T.accent),
                textAlign: TextAlign.center)),
        IconBtn(I.clock, 'Back to now', () => _move(0)),
      ]);

  Widget _cards(WorldData d) {
    final at = _at;
    final home = w.offsetOf(w.selected) ?? 0;
    return Row(children: [
      for (final n in w.pins)
        for (final c in d.cities)
          if (c.name == n)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _Card(
                  c,
                  w.timeIn(n, at),
                  n == w.selected,
                  ((w.offsetOf(n) ?? 0) - home) / 60,
                  sunHeight(at.toUtc(), c.lon, c.lat),
                  w.timeIn(w.selected, at),
                  () => w.select(n),
                ),
              ),
            ),
    ]);
  }

  Widget _list() {
    final home = w.offsetOf(w.selected) ?? 0;
    return ListView(children: [
      for (final n in w.pins)
        () {
          final t = w.timeIn(n, _at);
          final h = ((w.offsetOf(n) ?? 0) - home) / 60;
          final diff = h == 0
              ? 'Here'
              : '${h > 0 ? '+' : '−'}${h.abs() == h.abs().roundToDouble() ? h.abs().round() : h.abs()} h';
          return Line(
            title: n,
            subtitle: diff,
            selected: n == w.selected,
            onTap: () => w.select(n),
            trailing: [
              Text(t == null ? '--:--' : clock(t.hour * 60 + t.minute),
                  style: T.digits(20)),
            ],
          );
        }(),
    ]);
  }

  Widget _picker(WorldData d) {
    final q = _find.text.trim().toLowerCase();
    final lon = {for (final c in d.cities) c.name: c.lon};
    final list =
        d.cities.where((c) => c.name.toLowerCase().contains(q)).toList();
    return Column(children: [
      Row(children: [
        Expanded(
            child: Field(_find, 'Find a city',
                autofocus: true, onChanged: (_) => setState(() {}))),
        SizedBox(
            width: 56,
            child: Text('${w.pins.length}/${WorldModule.maxPins}',
                style: T.digits(16, color: T.dim),
                textAlign: TextAlign.center)),
      ]),
      const SizedBox(height: 12),
      Expanded(
        child: list.isEmpty
            ? const Empty('No city matches.')
            : GridView.count(
                crossAxisCount: app.pill.side ? 3 : 6,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: .88,
                children: [
                  for (final c in list)
                    Builder(builder: (context) {
                      final on = w.pins.contains(c.name);
                      return Semantics(
                        button: true,
                        selected: on,
                        child: Material(
                          color: on ? T.accent : const Color(0xFFEFE9DD),
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => w.toggle(c.name, lon),
                            hoverColor: const Color(0x33FFFFFF),
                            child: Column(children: [
                              Expanded(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(10, 8, 10, 2),
                                  child: CustomPaint(
                                      size: Size.infinite,
                                      painter: SketchPainter(
                                          c, const Color(0xFF23272F))),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.small.copyWith(
                                        color: T.ink, fontSize: 12)),
                              ),
                            ]),
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    ]);
  }
}

/// Ink on paper by day, warm paper near sunrise and sunset, chalk at night.
class _Card extends StatelessWidget {
  const _Card(this.city, this.time, this.on, this.diff, this.sun, this.here,
      this.onTap);
  final City city;
  final DateTime? time, here;
  final bool on;
  final double diff, sun;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gold = sun > -.12 && sun < .17, night = !gold && sun <= 0;
    final paper = gold
        ? const Color(0xFFF3CF9C)
        : night
            ? const Color(0xFF131A2A)
            : const Color(0xFFEFE9DD);
    final ink = night ? T.light : const Color(0xFF17181B);
    final pen = gold
        ? const Color(0xFF4A2412)
        : night
            ? const Color(0xFFF1E2C6)
            : const Color(0xFF23272F);
    final t = time;
    final h = diff.abs();
    var note = on
        ? 'Here'
        : '${diff >= 0 ? '+' : '−'}${h == h.roundToDouble() ? h.round() : h} h';
    if (t != null && here != null && !on && t.day != here!.day) {
      note += ', ${dayNames[t.weekday - 1]}';
    }
    return Semantics(
      button: true,
      selected: on,
      label: city.name,
      child: Material(
        color: paper,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: on
                ? BorderSide(color: T.accent, width: 3)
                : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            Positioned(
              right: 4,
              bottom: 4,
              width: 72,
              height: 72,
              child: CustomPaint(painter: SketchPainter(city, pen)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text(city.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.small.copyWith(color: ink))),
                      Ic(sun > 0 ? I.sun : I.moon, size: 15, color: ink),
                    ]),
                    Text(t == null ? '--:--' : clock(t.hour * 60 + t.minute),
                        style: T.digits(26, color: ink)),
                    Text(note, style: T.small.copyWith(color: ink)),
                  ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class SketchPainter extends CustomPainter {
  const SketchPainter(this.city, this.pen);
  final City city;
  final Color pen;

  @override
  void paint(Canvas canvas, Size s) {
    final k = min(s.width / 100, s.height / 102);
    canvas.translate((s.width - 100 * k) / 2, s.height - 102 * k);
    canvas.scale(k);
    Paint p(double w, double a) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w / k
      ..color = pen.withValues(alpha: a);
    canvas.drawPath(city.outline, p(1.4, 1));
    if (city.soft.isNotEmpty) {
      canvas.drawPath(city.detail, p(.9, .5));
    }
  }

  @override
  bool shouldRepaint(SketchPainter o) =>
      o.city.name != city.name || o.pen != pen;
}

class _MapPainter extends CustomPainter {
  const _MapPainter(this.data, this.minuteOfYear, this.pins);
  final WorldData data;
  final int minuteOfYear;
  final Set<String> pins;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF10273D), Color(0xFF0C1A2A)])
              .createShader(Offset.zero & s));
    final kx = s.width / data.w, ky = s.height / data.h;
    final dot = Paint()..color = const Color(0xFF8FB3C9);
    for (final (y, bits) in data.rows) {
      for (var i = 0; i < bits.length; i++) {
        if (bits.codeUnitAt(i) == 49) {
          canvas.drawCircle(
              Offset((data.x0 + i * data.step) * kx, y * ky), 1.8, dot);
        }
      }
    }
    final at = DateTime.utc(DateTime.now().toUtc().year)
        .add(Duration(minutes: minuteOfYear));
    final sun = sunAt(at);
    double px(double lon) => (lon + 180) / 360 * s.width;
    double py(double lat) => (78 - lat) / 134 * s.height;
    // A warm band where it is noon.
    final noon = ((sun.lon + 540) % 360) - 180;
    final band = Rect.fromCenter(
        center: Offset(px(noon), s.height / 2), width: 120, height: s.height);
    canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.transparent,
            T.accent.withValues(alpha: .16),
            Colors.transparent
          ]).createShader(band));
    // Night: the side of the terminator away from the sun.
    const r = pi / 180;
    final edge = sun.dec < 0 ? -10.0 : s.height + 10;
    final night = Path();
    for (var lon = -180.0; lon <= 180; lon += 3) {
      final lat =
          atan(-cos((lon - sun.lon) * r) / tan(sun.dec == 0 ? 1e-6 : sun.dec)) /
              r;
      final o = Offset(px(lon), py(lat).clamp(-8, s.height + 8));
      lon == -180 ? night.moveTo(o.dx, o.dy) : night.lineTo(o.dx, o.dy);
    }
    night
      ..lineTo(s.width, edge)
      ..lineTo(0, edge)
      ..close();
    canvas.drawPath(night, Paint()..color = const Color(0xBD040509));
    final light = Paint()..color = const Color(0xBFFFCB94);
    for (final c in data.cities) {
      if (!pins.contains(c.name)) {
        canvas.drawCircle(Offset(px(c.lon), py(c.lat)), 1.8, light);
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) =>
      o.minuteOfYear != minuteOfYear ||
      o.pins.length != pins.length ||
      !o.pins.containsAll(pins);
}
