import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/launcher.dart';
import 'modules/rates.dart';
import 'modules/units.dart';

typedef _Rate = ({double amount, String from, String? to});

class LauncherPanel extends StatefulWidget {
  const LauncherPanel(this.app, {super.key});
  final App app;

  @override
  State<LauncherPanel> createState() => _LauncherPanelState();
}

class _LauncherPanelState extends State<LauncherPanel> {
  static List<LaunchItem> _apps = const [];
  final _text = TextEditingController();
  List<LaunchItem> _results = const [];
  Converted? _unit;
  _Rate? _rate;
  int _sel = 0;
  bool _actions = false;

  App get app => widget.app;
  RatesModule get rates => app.rates;

  @override
  void initState() {
    super.initState();
    _fill('');
    rates.addListener(_refill);
    // Show the last list at once; refresh it in the background.
    unawaited(findApps(Platform.environment).then((a) {
      _apps = a;
      if (mounted) _refill();
    }));
  }

  @override
  void dispose() {
    rates.removeListener(_refill);
    _text.dispose();
    super.dispose();
  }

  void _refill() => setState(() => _fill(_text.text));

  void _fill(String q) {
    _unit = convert(q);
    _rate = _unit == null ? askedRate(q, rates.known) : null;
    final extra = [
      ...app.extensions.items,
      for (final s in app.snippets.items)
        LaunchItem(s.title, 'snippet:${app.snippets.items.indexOf(s)}',
            hint: 'Snippet'),
    ];
    _results = [
      ..._money(),
      ...launcherResults(q, _apps, extra: extra),
    ];
    _sel = _sel.clamp(0, max(0, _results.length - 1));
  }

  void _search(String q) => setState(() {
        _sel = 0;
        _actions = false;
        _fill(q);
      });

  // The asked currency first, then the pinned ones.
  List<LaunchItem> _money() {
    final r = _rate;
    if (r == null) return const [];
    final targets = [
      ?r.to,
      for (final c in rates.pins)
        if (c != r.to && c != r.from) c,
    ];
    if (!rates.on && targets.any((c) => !rates.fixed(r.from, c))) {
      return [
        const LaunchItem('Turn on currency rates', 'online:rates',
            hint: 'Internet'),
        for (final c in targets)
          if (rates.fixed(r.from, c)) _moneyItem(r, c),
      ];
    }
    rates.used(r.from, r.to);
    unawaited(rates.refresh());
    return [
      for (final c in targets)
        if (rates.convert(r.amount, r.from, c) != null) _moneyItem(r, c),
    ];
  }

  LaunchItem _moneyItem(_Rate r, String c) {
    final v = money(rates.convert(r.amount, r.from, c)!);
    return LaunchItem('$v $c', 'copy:$v', hint: rates.age(r.from, c));
  }

  void _move(int d) => setState(() => _sel =
      (_sel + d).clamp(0, max(0, _results.length - 1)));

  void _run(int i) {
    if (i >= _results.length) return;
    final c = _results[i].command;
    if (c == 'online:rates') {
      app.editConfig((c) => c.online.add('rates'));
      unawaited(rates.refresh(force: true));
      _refill();
    } else if (c.startsWith('snippet:')) {
      final n = int.parse(c.substring(8));
      app.pill.collapse();
      app.snippets.paste(app.snippets.items[n]);
    } else {
      app.runLaunch(_results[i]);
    }
  }

  /// What else can be done with the chosen result.
  List<(IcData, String, VoidCallback)> _more(LaunchItem i) {
    void copy(String s) {
      unawaited(app.bridge.call<void>('setClipboard', s));
      app.pill.collapse();
    }

    final c = i.command;
    final target = c.startsWith('open:') ? c.substring(5) : '';
    return [
      (I.enter, 'Run', () => _run(_sel)),
      (I.copy, 'Copy title', () => copy(i.title)),
      if (target.isNotEmpty)
        (I.link, target.contains('://') ? 'Copy address' : 'Copy path',
            () => copy(target)),
      if (target.toLowerCase().endsWith('.lnk'))
        (I.dir, 'Show in folder', () {
          app.pill.collapse();
          app.shelf.showInFolder(target);
        }),
      if (c.startsWith('copy:') && _rate != null)
        (
          I.pin,
          rates.pins.contains(i.title.split(' ').last)
              ? 'Unpin currency'
              : 'Pin currency',
          () {
            rates.togglePin(i.title.split(' ').last);
            setState(() => _actions = false);
          }
        ),
    ];
  }

  void _density(int d) => app.editConfig((c) => c.density = d);

  @override
  Widget build(BuildContext context) {
    final d = app.config.density;
    const digits = [
      LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, //
      LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5, LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7, LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _move(d == 3 ? 5 : 1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _move(d == 3 ? -5 : -1),
        const SingleActivator(LogicalKeyboardKey.tab): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.enter): () => _run(_sel),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            setState(() => _actions = !_actions),
        for (final (n, k) in digits.indexed)
          SingleActivator(k, alt: true): () => _run(n),
        for (final (n, k) in digits.take(4).indexed)
          SingleActivator(k, control: true): () => _density(n),
      },
      child: ListenableBuilder(
        listenable: app.configChanged,
        builder: (context, _) => Column(children: [
          Field(_text, 'Search apps, calculate, convert, or type a web address',
              autofocus: true, onChanged: _search),
          const SizedBox(height: T.gap),
          Expanded(
            child: Stack(children: [
              Positioned.fill(child: _list(app.config.density)),
              if (_actions && _results.isNotEmpty)
                Positioned(right: 0, bottom: 0, child: _actionSheet()),
            ]),
          ),
          const SizedBox(height: 6),
          _footer(app.config.density),
        ]),
      ),
    );
  }

  bool get _hasHero =>
      _results.isNotEmpty && _results.first.command.startsWith('copy:');

  Widget _list(int d) {
    if (d == 3) {
      return CustomScrollView(slivers: [
        if (_hasHero) SliverToBoxAdapter(child: _hero()),
        SliverGrid.count(
          crossAxisCount: 5,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: .9,
          children: [
            for (var i = _hasHero ? 1 : 0; i < _results.length; i++)
              _Tile(_results[i], _sel == i, () => _run(i)),
          ],
        ),
      ]);
    }
    return ListView.builder(
      itemCount: _results.length,
      itemBuilder: (context, i) => i == 0 && _hasHero
          ? _hero()
          : _Row(_results[i], i, _sel == i, d, () => _run(i)),
    );
  }

  Widget _hero() {
    final r = _rate;
    final to = _results.first.title.split(' ').last;
    return _Answer(
      _results.first,
      selected: _sel == 0,
      compact: app.config.density == 0,
      onTap: () => _run(0),
      over: _unit != null
          ? '${tidy(_unit!.from)} ${_unit!.fromUnit}'
          : r != null
              ? '${tidy(r.amount)} ${r.from}'
              : '',
      about: r != null && !rates.fixed(r.from, to),
      middle: _unit?.ratio != null
          ? CustomPaint(
              size: const Size.fromHeight(44), painter: _RulerPainter(_unit!))
          : r != null && rates.trail(r.from, to).length > 2
              ? CustomPaint(
                  size: const Size.fromHeight(40),
                  painter: _TrailPainter(rates.trail(r.from, to)))
              : null,
      side: r == null
          ? null
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                  if (rates.offline)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Ic(I.offline, size: 16),
                      SizedBox(width: 6),
                      Text('Offline', style: T.small),
                    ]),
                  Text(
                      rates.fixed(r.from, to)
                          ? 'Fixed rate'
                          : rates.loading
                              ? 'Updating…'
                              : 'Rate from ${rates.age(r.from, to)}',
                      style: T.small),
                  if (!rates.fixed(r.from, to))
                    Text('Rates by Exchange Rate API',
                        style: T.small.copyWith(fontSize: 10.5)),
                ]),
    );
  }

  Widget _actionSheet() => Container(
        width: 220,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: T.key,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: T.shade, blurRadius: 30)
            ]),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (icon, label, run) in _more(_results[_sel]))
            InkWell(
              onTap: run,
              borderRadius: BorderRadius.circular(10),
              hoverColor: T.veil,
              child: SizedBox(
                height: 38,
                child: Row(children: [
                  const SizedBox(width: 10),
                  Ic(icon, size: 16, color: T.dim),
                  const SizedBox(width: 12),
                  Text(label, style: T.body),
                ]),
              ),
            ),
        ]),
      );

  Widget _footer(int d) => Row(children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
              color: T.well, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            for (final (i, (icon, label)) in const [
              (I.d0, 'Compact, Ctrl 1'),
              (I.d1, 'Standard, Ctrl 2'),
              (I.d2, 'Roomy, Ctrl 3'),
              (I.d3, 'Tiles, Ctrl 4'),
            ].indexed)
              Tip(
                message: label,
                child: InkWell(
                  onTap: () => _density(i),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 28,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: i == d ? T.key : null,
                        borderRadius: BorderRadius.circular(8)),
                    child: Ic(icon,
                        size: 14, color: i == d ? T.accent : T.dim),
                  ),
                ),
              ),
          ]),
        ),
        const Spacer(),
        const KeyCap('↑'),
        const SizedBox(width: 4),
        const KeyCap('↓'),
        const SizedBox(width: 18),
        InkWell(
          onTap: () => setState(() => _actions = !_actions),
          borderRadius: BorderRadius.circular(8),
          child: Semantics(
            button: true,
            label: 'Actions, Ctrl K',
            excludeSemantics: true,
            child: Row(children: [
              Ic(I.tune, size: 16, color: T.dim),
              SizedBox(width: 8),
              KeyCap('Ctrl'),
              SizedBox(width: 4),
              KeyCap('K'),
            ]),
          ),
        ),
      ]);
}

class _Answer extends StatelessWidget {
  const _Answer(this.item,
      {required this.selected,
      required this.compact,
      required this.onTap,
      required this.over,
      this.about = false,
      this.middle,
      this.side});
  final LaunchItem item;
  final bool selected, compact, about;
  final String over;
  final VoidCallback onTap;
  final Widget? middle, side;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: Color.lerp(T.raised, T.accent, .13),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: selected
                  ? BorderSide(color: T.accent, width: 2)
                  : BorderSide.none),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: compact ? 52 : 80,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (over.isNotEmpty && !compact)
                          Text(over, style: T.small),
                        Text('${about ? '≈ ' : ''}${item.title}',
                            style: T.digits(compact ? 22 : 28)),
                      ]),
                  const SizedBox(width: 20),
                  Expanded(
                      child: compact || middle == null
                          ? const SizedBox()
                          : ExcludeSemantics(child: middle)),
                  const SizedBox(width: 16),
                  if (side != null && !compact)
                    side!
                  else ...[
                    Ic(I.copy, size: 16, color: T.dim),
                    const SizedBox(width: 8),
                    const KeyCap('Enter'),
                  ],
                ]),
              ),
            ),
          ),
        ),
      );
}

/// The two units against each other, over the asked length.
class _RulerPainter extends CustomPainter {
  const _RulerPainter(this.u);
  final Converted u;

  static int _ticks(double n) {
    var t = n.abs();
    if (t < 1) t = 10;
    while (t > 40) {
      t /= 10;
    }
    return max(4, t.round());
  }

  @override
  void paint(Canvas canvas, Size s) {
    void side(int n, double y, double dir, Color c) {
      final p = Paint()
        ..color = c
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i <= n; i++) {
        final x = 2 + (s.width - 4) * i / n;
        canvas.drawLine(
            Offset(x, y), Offset(x, y + dir * (i % 5 == 0 ? 12 : 6)), p);
      }
    }

    side(_ticks(u.from), s.height / 2 - 4, -1, T.dim);
    side(_ticks(u.to), s.height / 2 + 4, 1, T.accent);
  }

  @override
  bool shouldRepaint(_RulerPainter o) => o.u != u;
}

class _TrailPainter extends CustomPainter {
  const _TrailPainter(this.v);
  final List<double> v;

  @override
  void paint(Canvas canvas, Size s) {
    final lo = v.reduce(min), hi = v.reduce(max);
    final p = Path();
    for (final (i, x) in v.indexed) {
      final o = Offset(s.width * i / (v.length - 1),
          hi == lo ? s.height / 2 : s.height - (x - lo) / (hi - lo) * s.height);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = T.accent);
  }

  @override
  bool shouldRepaint(_TrailPainter o) => o.v != v;
}

(IcData, Color, String) _look(LaunchItem i) => switch (i.hint) {
      'App' => (I.max, const Color(0xFF2B313B), 'App on this PC'),
      'Notch' => (I.notch, const Color(0xFF17463C), 'In the notch'),
      'Window' => (I.snap, const Color(0xFF17324F), 'Opens a window'),
      'Browser' => (I.globe, const Color(0xFF17324F), 'Opens your browser'),
      'Snippet' => (I.snippet, const Color(0xFF3A3222), 'Pastes into your app'),
      'Media' || 'Audio' => (I.wave, const Color(0xFF4A2412), 'Sound'),
      'System' => (I.settings, const Color(0xFF463B5E), 'Windows'),
      'Internet' => (I.globe, const Color(0xFF4A2412), 'Asks open.er-api.com for rates'),
      'Colour' => (I.colour, const Color(0xFF4A2412), 'Copies the colour'),
      _ => i.command.startsWith('copy:')
          ? (I.copy, const Color(0xFF24466A), 'Copies the amount')
          : (I.puzzle, const Color(0xFF17463C), i.hint),
    };

class _Mark extends StatelessWidget {
  const _Mark(this.item, this.size);
  final LaunchItem item;
  final double size;

  @override
  Widget build(BuildContext context) {
    var (icon, tint, _) = _look(item);
    Widget child = Ic(icon, size: size * .58, color: T.light);
    if (item.command.startsWith('copy:')) {
      final code = item.title.split(' ').last;
      for (final c in currencies) {
        if (c.code == code) {
          tint = Color(c.tint);
          child = Text(c.sign, style: T.digits(size * .5, color: T.light));
        }
      }
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: tint, borderRadius: BorderRadius.circular(size * .28)),
      child: child,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.item, this.index, this.selected, this.density, this.onTap);
  final LaunchItem item;
  final int index, density;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final h = const [34.0, 42.0, 58.0][density.clamp(0, 2)];
    return Material(
      color: selected ? T.hover : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: T.raised,
        child: SizedBox(
          height: h,
          child: Row(children: [
            const SizedBox(width: 10),
            _Mark(item, const [20.0, 28.0, 40.0][density.clamp(0, 2)]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        style: T.body.copyWith(height: 1.25),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    if (density == 2)
                      Text(_look(item).$3,
                          style: T.small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                  ]),
            ),
            if (selected)
              const KeyCap('Enter')
            else if (index < 9) ...[
              const KeyCap('Alt'),
              const SizedBox(width: 4),
              KeyCap('${index + 1}'),
            ],
            SizedBox(
                width: 92,
                child: Text(item.hint,
                    style: T.small,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1)),
            const SizedBox(width: 10),
          ]),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.item, this.selected, this.onTap);
  final LaunchItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? T.hover : T.raised,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: selected
                ? BorderSide(color: T.accent, width: 2)
                : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: T.hover,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              _Mark(item, 52),
              const SizedBox(height: 8),
              Text(item.title,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: T.small.copyWith(color: T.text, height: 1.2)),
            ]),
          ),
        ),
      );
}

class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 24),
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: T.veil)),
        child: label == 'Enter'
            ? Ic(I.enter, size: 14, color: T.dim)
            : Text(label,
                style: TextStyle(
                    fontFamily: 'Cascadia Mono',
                    fontFamilyFallback: const ['Consolas'],
                    fontSize: 11.5,
                    height: 1,
                    color: T.dim)),
      );
}
