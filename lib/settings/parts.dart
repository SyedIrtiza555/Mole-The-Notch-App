import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/ui.dart';
import '../planner/parts.dart' show MenuLine, SoftMenu, box;

const docks = ['top', 'bottom', 'left', 'right', 'float'];

List<String> strings(Object? v) =>
    v is List ? [...v.whereType<String>()] : const [];

/// A small JSON object from disk, or null.
Future<Map<String, Object?>?> readJson(String path) async {
  try {
    final f = File(path);
    if (await f.length() > 512 * 1024) return null;
    final m = jsonDecode(await f.readAsString());
    return m is Map ? m.cast<String, Object?>() : null;
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  }
}

class NavLine extends StatelessWidget {
  const NavLine(this.icon, this.label, this.on, this.onTap, {super.key});
  final IcData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? T.hover : Colors.transparent,
          borderRadius: BorderRadius.circular(T.radius),
          child: InkWell(
            borderRadius: BorderRadius.circular(T.radius),
            hoverColor: T.veil,
            onTap: onTap,
            child: SizedBox(
              height: 40,
              child: Row(children: [
                const SizedBox(width: 12),
                Ic(icon, size: 18, color: on ? T.accent : T.dim),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(label,
                        style: on ? T.strong : T.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
              ]),
            ),
          ),
        ),
      );
}

/// Rows that belong together.
class Group extends StatelessWidget {
  const Group(this.rows, {super.key});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        decoration: BoxDecoration(
            color: T.raised, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) Divider(height: 1, color: T.line),
            r,
          ],
        ]),
      );
}

class Head2 extends StatelessWidget {
  const Head2(this.text, [this.trailing = '']) : super(key: null);
  final String text, trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
        child: Row(children: [
          Expanded(child: Text(text, style: T.strong)),
          Text(trailing, style: T.digits(15, color: T.dim)),
        ]),
      );
}

class SetRow extends StatelessWidget {
  const SetRow(this.label, this.child,
      {super.key, this.sub = '', this.quiet = false});
  final String label, sub;
  final Widget child;
  final bool quiet;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: quiet ? T.small : T.body),
                    if (sub.isNotEmpty)
                      Text(sub,
                          style: T.small,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                  ]),
            ),
            const SizedBox(width: 12),
            DefaultTextStyle(style: T.body, child: child),
          ]),
        ),
      );
}

class SliderRow extends StatefulWidget {
  const SliderRow(this.label, this.value, this.min, this.max, this.unit,
      this.onSet,
      {super.key});
  final String label, unit;
  final int value, min, max;
  final ValueChanged<int> onSet;

  @override
  State<SliderRow> createState() => _SliderRowState();
}

class _SliderRowState extends State<SliderRow> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final v = _drag ?? w.value.clamp(w.min, w.max).toDouble();
    return SizedBox(
      height: 52,
      child: Row(children: [
        SizedBox(width: 170, child: Text(w.label, style: T.body)),
        Expanded(
          child: Slider(
            min: w.min.toDouble(),
            max: w.max.toDouble(),
            label: w.label,
            value: v,
            onChanged: (x) => setState(() => _drag = x),
            // One settled value, so that undo takes back one step.
            onChangeEnd: (x) {
              setState(() => _drag = null);
              w.onSet(x.round());
            },
          ),
        ),
        SizedBox(
            width: 72,
            child: Text('${v.round()} ${w.unit}',
                style: T.digits(15), textAlign: TextAlign.right)),
      ]),
    );
  }
}

/// A few worded choices side by side.
class Seg extends StatelessWidget {
  const Seg(this.items, this.index, this.onPick, {super.key});
  final List<String> items;
  final int index;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: T.well,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: T.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, s) in items.indexed)
            Semantics(
              button: true,
              selected: i == index,
              child: Material(
                color: i == index ? T.key : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onPick(i),
                  hoverColor: T.veil,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    child: Text(s,
                        style: T.body.copyWith(
                            color: i == index ? T.accent : T.dim,
                            fontWeight: i == index ? FontWeight.w600 : null)),
                  ),
                ),
              ),
            ),
        ]),
      );
}

/// One of a list, in a menu.
class Pick extends StatelessWidget {
  const Pick(
      {super.key,
      required this.value,
      required this.items,
      required this.onPick});
  final String value;
  final List<(String, String)> items;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final at = items.where((i) => i.$1 == value).firstOrNull;
    return SoftMenu<String>(
      tip: at?.$2 ?? value,
      items: () => [
        for (final (v, l) in items) MenuLine(v, l, on: v == value),
      ],
      onPick: onPick,
      child: Container(
        height: 36,
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
            color: T.well,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: T.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
              child: Text(at?.$2 ?? value,
                  style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 8),
          Ic(I.chev, size: 16, color: T.dim),
        ]),
      ),
    );
  }
}

class Dot extends StatelessWidget {
  const Dot(this.name, this.color, this.on, this.onTap, {super.key});
  final String name;
  final Color? color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tip(
        message: name,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          selected: on,
          label: name,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Container(
              width: 36,
              height: 36,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      width: 2, color: on ? T.text : Colors.transparent)),
              child: DecoratedBox(
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: color ?? T.well),
                child: color == null
                    ? Center(child: Ic(I.plus, size: 14, color: T.dim))
                    : null,
              ),
            ),
          ),
        ),
      );
}

/// Any colour, by hue, strength and light, or by its number.
Future<Color?> pickColour(BuildContext context, Color from) {
  var c = HSVColor.fromColor(from);
  String hexOf(HSVColor c) => (c.toColor().toARGB32() & 0xFFFFFF)
      .toRadixString(16)
      .padLeft(6, '0');
  final hex = TextEditingController(text: hexOf(c));
  return box<Color>(
    context,
    'Colour',
    StatefulBuilder(builder: (context, set) {
      void to(HSVColor v) => set(() {
            c = v;
            hex.text = hexOf(v);
          });
      Widget slide(String name, double v, double hi, HSVColor Function(double) f) =>
          Row(children: [
            SizedBox(width: 80, child: Text(name, style: T.body)),
            Expanded(
                child: Slider(
                    max: hi, value: v, label: name, onChanged: (x) => to(f(x)))),
          ]);
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
            height: 56,
            decoration: BoxDecoration(
                color: c.toColor(), borderRadius: BorderRadius.circular(16))),
        const SizedBox(height: 12),
        slide('Hue', c.hue, 359, c.withHue),
        slide('Strength', c.saturation, 1, c.withSaturation),
        slide('Light', c.value, 1, c.withValue),
        const SizedBox(height: 8),
        Field(hex, 'ff9f45', onChanged: (t) {
          final v = int.tryParse(t.replaceAll('#', ''), radix: 16);
          if (v != null && t.replaceAll('#', '').length == 6) {
            set(() => c = HSVColor.fromColor(Color(0xFF000000 | v)));
          }
        }),
      ]);
    }),
    actions: [
      IconBtn(I.check, 'Use this colour',
          () => Navigator.pop(context, c.toColor()),
          fill: T.accent, color: T.ink),
    ],
  );
}

/// A skin, shown on itself.
class SkinCard extends StatelessWidget {
  const SkinCard(this.skin, this.accent, this.on, this.onTap, {super.key});
  final Skin skin;
  final Color accent;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = readable(accent, skin);
    final ground = skin.dark ? const Color(0xFF6C7B91) : const Color(0xFF8DA0B5);
    return Semantics(
      button: true,
      selected: on,
      label: '${skin.name} skin',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: ground,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
                color: on ? T.accent : T.line, width: on ? 2.5 : 1)),
        child: InkWell(
          onTap: onTap,
          child: Column(children: [
            Container(
              height: skin.ears ? 64 : 58,
              margin: EdgeInsets.fromLTRB(14, skin.ears ? 0 : 6, 14, 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Color.alphaBlend(skin.smoke, ground),
                border: Border.all(color: skin.line),
                borderRadius: skin.ears
                    ? BorderRadius.vertical(
                        bottom: Radius.circular(skin.corner / 2))
                    : BorderRadius.circular(skin.corner / 2),
              ),
              child: Row(children: [
                Container(
                    width: 22,
                    height: 22,
                    decoration:
                        BoxDecoration(color: a, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        _bar(skin.text, 1),
                        _bar(skin.dim, .6),
                      ]),
                ),
              ]),
            ),
            Container(
              width: double.infinity,
              color: T.smoke.withAlpha(255),
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Text(skin.name,
                  textAlign: TextAlign.center,
                  style: on ? T.strong : T.body),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bar(Color c, double w) => FractionallySizedBox(
      widthFactor: w,
      child: Container(
          height: 5,
          decoration:
              BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))));
}

/// All skins, in as many columns as fit.
class SkinRow extends StatelessWidget {
  const SkinRow(this.chosen, this.onPick, {super.key});
  final String chosen;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final n = box.maxWidth >= 560 ? skins.length : 3;
        final w = (box.maxWidth - (n - 1) * 10) / n;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final s in skins)
            SizedBox(
                width: w.floorToDouble(),
                child: SkinCard(s, T.accent, chosen == s.id, () => onPick(s.id))),
        ]);
      });
}

/// The notch as it looks now.
class LookPreview extends StatelessWidget {
  const LookPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final s = T.skin;
    final ground = s.dark ? const Color(0xFF5E6D84) : const Color(0xFF8DA0B5);
    return Container(
      height: 148,
      alignment: Alignment.topCenter,
      decoration:
          BoxDecoration(color: ground, borderRadius: BorderRadius.circular(18)),
      child: Container(
        width: 360,
        height: 104,
        margin: EdgeInsets.only(top: s.ears ? 0 : 10),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Color.alphaBlend(T.smoke, ground),
          borderRadius: s.ears
              ? BorderRadius.vertical(bottom: Radius.circular(s.corner))
              : BorderRadius.circular(s.corner),
        ),
        child: Row(children: [
          Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                  color: T.key, borderRadius: BorderRadius.circular(14)),
              child: Center(child: Ic(I.wave, size: 24, color: T.accent))),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Night Drive', style: T.strong),
                  Text('2:08 left', style: T.small),
                  const SizedBox(height: 8),
                  const Track(.42),
                ]),
          ),
          const SizedBox(width: 16),
          Container(
              width: 40,
              height: 40,
              decoration:
                  BoxDecoration(color: T.accent, shape: BoxShape.circle),
              child: Center(child: Ic(I.pause, size: 18, color: T.ink))),
        ]),
      ),
    );
  }
}

/// A screen on which the notch can be put.
class DockPicker extends StatefulWidget {
  const DockPicker({super.key, required this.config, required this.onPick});
  final AppConfig config;
  final void Function(String dock, double along, double fx, double fy) onPick;

  @override
  State<DockPicker> createState() => _DockPickerState();

  /// The same rule the real drag uses: near an edge docks, elsewhere floats.
  static (String, double, double, double) spot(Offset p, Size s) {
    final fx = (p.dx / s.width).clamp(0.0, 1.0);
    final fy = (p.dy / s.height).clamp(0.0, 1.0);
    final l = p.dx, r = s.width - p.dx, t = p.dy, b = s.height - p.dy;
    final best = [l, r, t, b].reduce(min);
    if (best > 34) return ('float', .5, fx, fy);
    double along(double v, double len) {
      const gap = 44.0;
      final a = ((v - gap) / (len - 2 * gap)).clamp(0.0, 1.0);
      return a > .46 && a < .54 ? .5 : a;
    }

    if (best == t) return ('top', along(l, s.width), fx, fy);
    if (best == b) return ('bottom', along(l, s.width), fx, fy);
    if (best == l) return ('left', along(t, s.height), fx, fy);
    return ('right', along(t, s.height), fx, fy);
  }
}

class _DockPickerState extends State<DockPicker> {
  (String, double, double, double)? _drag;

  @override
  Widget build(BuildContext context) {
    final c = widget.config;
    const size = Size(440, 248);
    final (dock, along, fx, fy) = _drag ?? (c.dock, c.along, c.fx, c.fy);
    final long = 24 + c.pillW * .22, thin = 8 + c.pillH * .22;
    final flat = dock != 'left' && dock != 'right';
    final pill = flat ? Size(long, thin) : Size(thin, long);
    const gap = 18.0;
    double on(double len, double p) =>
        gap + (len - 2 * gap - p) * along;
    final at = switch (dock) {
      'top' => Offset(on(size.width, pill.width), 0),
      'bottom' => Offset(on(size.width, pill.width), size.height - pill.height),
      'left' => Offset(0, on(size.height, pill.height)),
      'right' => Offset(size.width - pill.width, on(size.height, pill.height)),
      _ => Offset(
          (fx * size.width - pill.width / 2).clamp(6, size.width - pill.width - 6),
          (fy * size.height - pill.height / 2)
              .clamp(6, size.height - pill.height - 6)),
    };
    void to(Offset p) => setState(() => _drag = DockPicker.spot(p, size));
    void done() {
      final d = _drag;
      if (d == null) return;
      setState(() => _drag = null);
      widget.onPick(d.$1, d.$2, d.$3, d.$4);
    }

    return Center(
      child: Semantics(
        label: 'Where the notch sits: $dock',
        child: GestureDetector(
          supportedDevices: dragDevices,
          onTapDown: (d) => to(d.localPosition),
          onTapUp: (_) => done(),
          onPanStart: (d) => to(d.localPosition),
          onPanUpdate: (d) => to(d.localPosition),
          onPanEnd: (_) => done(),
          child: Container(
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(
                color: T.cell,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: T.line)),
            child: Stack(clipBehavior: Clip.none, children: [
              for (final a in const [
                Alignment.topLeft,
                Alignment.topRight,
                Alignment.bottomLeft,
                Alignment.bottomRight,
              ])
                Align(
                  alignment: a,
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: T.faint))),
                  ),
                ),
              AnimatedPositioned(
                duration: T.time(_drag == null ? T.close : Duration.zero),
                left: at.dx,
                top: at.dy,
                width: pill.width,
                height: pill.height,
                child: Container(
                  decoration: BoxDecoration(
                    color: T.accent,
                    borderRadius: BorderRadius.only(
                      topLeft: _r(dock == 'top' || dock == 'left'),
                      topRight: _r(dock == 'top' || dock == 'right'),
                      bottomLeft: _r(dock == 'bottom' || dock == 'left'),
                      bottomRight: _r(dock == 'bottom' || dock == 'right'),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Radius _r(bool square) => Radius.circular(square ? 0 : 6);
}
