import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:forui/forui.dart';

import 'icons.dart';
import 'skin.dart';
import 'trace.dart';

export 'icons.dart';
export 'skin.dart';

/// Every visual value lives here. Colours come from the skin.
abstract final class T {
  static Skin skin = skins.first;

  static Color get shell => skin.shell; // the island itself
  static Color get smoke => skin.smoke; // where a panel settles
  static Color get raised => skin.raised; // tiles
  static Color get hover => skin.hover;
  static Color get key => skin.key; // resting icon buttons
  static Color get well => skin.well; // anything you type, drop or drag
  static Color get line => skin.line;
  static Color get faint => skin.faint;
  static Color get text => skin.text;
  static Color get dim => skin.dim;
  static Color get veil => skin.veil; // over anything under the pointer
  static Color get cell => skin.cell;
  static Color get cellOut => skin.cellOut;
  static Color get track => skin.track;
  static Color get danger => skin.danger; // coral: you are needed
  static Color get dangerInk => skin.dangerInk;
  static Color get calm => skin.calm;

  /// Under anything that floats.
  static Color get shade =>
      skin.dark ? const Color(0xB3000000) : const Color(0x2E000000);

  /// Text on something that is dark in every skin.
  static const light = Color(0xFFF5F3EF);

  static const accents = <(String, Color)>[
    ('Blue', Color(0xFF2563EB)),
    ('Ember', Color(0xFFFF9F45)),
    ('Mint', Color(0xFF6FD6B4)),
    ('Rose', Color(0xFFFF8FB3)),
    ('Silver', Color(0xFFD9DCE3)),
  ];

  /// Chosen in Settings; set before a frame is built.
  static Color accent = accents.first.$2;
  static Color ink = const Color(0xFFFFFFFF); // on the accent

  /// True when something changed and everything must be drawn again.
  static bool look(String skinId, Color pure, {double motion = 1}) {
    final s = Skin.of(skinId);
    final a = readable(pure, s);
    if (identical(s, skin) && a == accent && motion == pace) return false;
    skin = s;
    accent = a;
    // White reads on the default blue; the warm dark ink on warm accents.
    ink = contrast(const Color(0xFFFFFFFF), a) >= 4.5
        ? const Color(0xFFFFFFFF)
        : s.dark && contrast(const Color(0xFF1C0F02), a) >= 4.5
        ? const Color(0xFF1C0F02)
        : inkOn(a);
    pace = motion;
    return true;
  }

  /// Strength of lamps, 0 to 1.
  static double glow = .6;

  /// 1 springs, .6 is quick, 0 does not move.
  static double pace = 1;
  static Duration time(Duration d) => d * pace;

  static const gap = 8.0;
  static const pad = 24.0;
  static const radius = 12.0;

  /// The only two motions. Opening springs, closing eases out.
  static const open = Duration(milliseconds: 220);
  static const close = Duration(milliseconds: 150);
  static const spring = Cubic(.2, 1.1, .3, 1);

  static const _face = 'Instrument Sans';
  static const _fall = ['Segoe UI Variable', 'Segoe UI Emoji'];
  static TextStyle get body => TextStyle(
    color: text,
    fontSize: 14,
    height: 1.4,
    fontFamily: _face,
    fontFamilyFallback: _fall,
  );
  static TextStyle get small => TextStyle(
    color: dim,
    fontSize: 12.5,
    height: 1.4,
    fontFamily: _face,
    fontFamilyFallback: _fall,
  );
  static TextStyle get strong => TextStyle(
    color: text,
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w600,
    fontFamily: _face,
    fontFamilyFallback: _fall,
  );
  static TextStyle get title => TextStyle(
    color: text,
    fontSize: 18,
    height: 1.25,
    fontWeight: FontWeight.w600,
    fontFamily: _face,
    fontFamilyFallback: _fall,
  );

  /// Readouts: a narrow face whose digits keep their width.
  static TextStyle digits(double size, {Color? color}) => TextStyle(
    color: color ?? text,
    fontSize: size,
    height: 1.1,
    // A skin may bring its own figures (Terminal); words always stay in
    // Instrument Sans so no row grows.
    fontFamily: skin.face ?? 'Saira Semi Condensed',
    fontFamilyFallback: const ['Saira Semi Condensed', 'Bahnschrift'],
    fontWeight: size >= 28 ? FontWeight.w300 : FontWeight.w400,
  );

  /// The same tokens for forui, so its controls wear the skin and accent.
  static FThemeData get forui {
    final colors = FColors(
      brightness: skin.dark ? Brightness.dark : Brightness.light,
      systemOverlayStyle: skin.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      barrier: const Color(0x66000000),
      background: smoke.withAlpha(255),
      foreground: text,
      primary: accent,
      primaryForeground: ink,
      secondary: key,
      secondaryForeground: text,
      muted: well,
      mutedForeground: dim,
      destructive: danger,
      destructiveForeground: dangerInk,
      error: danger,
      errorForeground: dangerInk,
      card: raised,
      border: line,
    );
    // Notch's own face, so forui controls read like the rest of the app.
    final face = FTypeface.inherit(
      colors: colors,
      touch: false,
      fontFamily: _face,
      fontFamilyFallback: _fall,
    );
    return FThemeData(
      touch: false,
      colors: colors,
      typography: FTypography(display: face, body: face),
      // Press shows at once: a delay reads as lag, and leaves a timer per click.
      tappableStyle: FTappableStyle(pressedEnterDuration: Duration.zero),
    );
  }

  static ThemeData get theme => ThemeData(
    brightness: skin.dark ? Brightness.dark : Brightness.light,
    useMaterial3: true,
    fontFamily: _face,
    fontFamilyFallback: _fall,
    scaffoldBackgroundColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    focusColor: accent.withValues(alpha: .28),
    colorScheme:
        (skin.dark ? const ColorScheme.dark() : const ColorScheme.light())
            .copyWith(
              primary: accent,
              onPrimary: ink,
              surface: skin.dark ? smoke.withAlpha(255) : smoke,
              onSurface: text,
              error: danger,
            ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionColor: accent.withValues(alpha: .35),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 250),
      decoration: BoxDecoration(
        color: text,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(
        color: skin.dark ? const Color(0xFF17181B) : smoke,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        fontFamily: _face,
        fontFamilyFallback: _fall,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      verticalOffset: 24,
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 6,
      activeTrackColor: accent,
      inactiveTrackColor: well,
      thumbColor: text,
      overlayColor: accent.withValues(alpha: .2),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
    ),
  );
}

/// A control's name on hover, drawn by forui. Every tooltip in Notch is this
/// one, so they look and behave the same. Notch decides when it shows: a
/// click hides it with no timer, and only resting on a control starts one.
/// Sends the tooltips under it beside their control, away from a side edge:
/// to the right when [toRight], else to the left.
class TipSide extends InheritedWidget {
  const TipSide({super.key, required this.toRight, required super.child});
  final bool toRight;

  static bool? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TipSide>()?.toRight;

  @override
  bool updateShouldNotify(TipSide old) => old.toRight != toRight;
}

class Tip extends StatefulWidget {
  const Tip({
    super.key,
    required this.message,
    required this.child,
    this.preferBelow = true,
    this.excludeFromSemantics = false,
  });
  final String message;
  final Widget child;
  final bool preferBelow, excludeFromSemantics;

  static const wait = Duration(milliseconds: 250);

  @override
  State<Tip> createState() => _TipState();
}

class _TipState extends State<Tip> {
  bool _shown = false;
  Timer? _wait;

  void _show(bool v) {
    _wait?.cancel();
    if (mounted && v != _shown) setState(() => _shown = v);
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final below = widget.preferBelow;
    final beside = TipSide.of(context);
    final (Alignment tipAt, Alignment childAt) = switch (beside) {
      true => (Alignment.centerLeft, Alignment.centerRight),
      false => (Alignment.centerRight, Alignment.centerLeft),
      null when below => (Alignment.topCenter, Alignment.bottomCenter),
      null => (Alignment.bottomCenter, Alignment.topCenter),
    };
    final tip = MouseRegion(
      onEnter: (_) => _wait = Timer(Tip.wait, () => _show(true)),
      onExit: (_) => _show(false),
      child: Listener(
        onPointerDown: (_) => _show(false),
        child: FTooltip(
          control: FTooltipControl.lifted(shown: _shown, onChange: _show),
          hover: false,
          longPress: false,
          tipAnchor: tipAt,
          childAnchor: childAt,
          tipBuilder: (context, _) => Text(widget.message),
          child: widget.child,
        ),
      ),
    );
    return widget.excludeFromSemantics
        ? tip
        : Semantics(tooltip: widget.message, child: tip);
  }
}

/// Words as a person counts them: runs of anything but space.
int wordCount(String s) => RegExp(r'\S+').allMatches(s).length;

/// An icon action. Its name shows on hover and keyboard focus.
class IconBtn extends StatelessWidget {
  const IconBtn(
    this.icon,
    this.label,
    this.onTap, {
    super.key,
    this.on = false,
    this.bare = false,
    this.box = 40,
    this.size = 20,
    this.color,
    this.fill,
    this.tipBelow = true,
    this.word,
  });
  final IcData icon;
  final String label;
  final VoidCallback? onTap;

  /// The short word shown when the action is [worded] (a panel's header).
  /// Without it the [label] is shown.
  final String? word;

  /// [bare] buttons have no disc until hovered, as inside glass or a row.
  final bool on, bare, tipBelow;
  final double box, size;
  final Color? color, fill;

  @override
  Widget build(BuildContext context) => Tip(
    message: label,
    preferBelow: tipBelow,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: label,
      toggled: on ? true : null,
      child: FTappable.static(
        excludeSemantics: true,
        onPress: onTap == null
            ? null
            : () {
                Trace.tap(label);
                onTap!();
              },
        builder: (context, states, _) {
          final base =
              fill ?? (on ? T.accent : (bare ? Colors.transparent : T.key));
          final hot =
              states.contains(FTappableVariant.hovered) ||
              states.contains(FTappableVariant.pressed);
          return Container(
            width: box,
            height: box,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hot
                  ? Color.alphaBlend(on ? Colors.white24 : T.veil, base)
                  : base,
              boxShadow: base == T.accent
                  ? [
                      BoxShadow(
                        color: T.accent.withValues(alpha: .45),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: Ic(
                icon,
                size: size,
                color: color ?? (on ? T.ink : T.text),
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// A readout that changes while you look: every digit gets the same cell, so
/// nothing shifts as it ticks.
class Ticking extends StatelessWidget {
  const Ticking(this.value, this.size, {super.key, this.color});
  final String value;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: value,
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in value.characters)
          SizedBox(
            width: size * (RegExp(r'\d').hasMatch(c) ? .59 : .24),
            child: Text(
              c,
              textAlign: TextAlign.center,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: T.digits(size, color: color),
            ),
          ),
      ],
    ),
  );
}

/// A worded choice. Actions use [IconBtn]; words are for values and warnings.
class Btn extends StatelessWidget {
  const Btn(
    this.label,
    this.onTap, {
    super.key,
    this.icon,
    this.on = false,
    this.danger = false,
  });
  final String label;
  final VoidCallback onTap;
  final IcData? icon;
  final bool on, danger;

  @override
  Widget build(BuildContext context) {
    final fg = danger ? T.dangerInk : (on ? T.ink : T.text);
    return Semantics(
      toggled: on ? true : null,
      child: FButton(
        variant: danger
            ? FButtonVariant.destructive
            : on
            ? FButtonVariant.primary
            : FButtonVariant.secondary,
        onPress: () {
          Trace.tap(label);
          onTap();
        },
        prefix: icon == null ? null : Ic(icon!, size: 18, color: fg),
        child: Text(label),
      ),
    );
  }
}

/// A raised group of content.
class Tile extends StatelessWidget {
  const Tile({super.key, required this.child, this.pad = 14});
  final Widget child;
  final double pad;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(pad),
    decoration: BoxDecoration(
      color: T.raised,
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}

/// A floating tray of controls: a solid strip of the shell, lifted by a soft
/// shadow. Nothing is blurred; the desktop cannot be, behind part of a window.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.vertical = false});
  final Widget child;

  /// A column, as beside a rail on a side edge.
  final bool vertical;

  @override
  Widget build(BuildContext context) => Container(
    height: vertical ? null : 48,
    width: vertical ? 48 : null,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: T.shell.withAlpha(255),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: T.skin.glassEdge),
      boxShadow: [
        BoxShadow(color: T.shade, blurRadius: 18, offset: const Offset(0, 6)),
      ],
    ),
    child: child,
  );
}

/// Icon-only view switcher: equal cells, the chosen one in the accent.
class ViewSwitch extends StatelessWidget {
  const ViewSwitch(
    this.items,
    this.index,
    this.onPick, {
    super.key,
    this.words = false,
  });
  final List<(IcData, String)> items;
  final int index;
  final ValueChanged<int> onPick;

  /// Each choice also shows its name: where a person should read, not guess.
  /// Where the names do not fit (a rail, a small window) only icons show.
  final bool words;

  @override
  Widget build(BuildContext context) => words
      ? LayoutBuilder(
          builder: (context, box) =>
              _build(Head.width(this) <= box.maxWidth),
        )
      : _build(false);

  Widget _build(bool words) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: T.well,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: T.line),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, (icon, label)) in items.indexed)
          Tip(
            message: label,
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              selected: i == index,
              label: label,
              child: FTappable.static(
                excludeSemantics: true,
                onPress: () {
                  Trace.tap(label);
                  onPick(i);
                },
                builder: (context, states, _) => Container(
                  width: words ? null : 48,
                  height: 34,
                  padding: words
                      ? const EdgeInsets.symmetric(horizontal: 12)
                      : null,
                  decoration: BoxDecoration(
                    color: i == index
                        ? T.key
                        : states.contains(FTappableVariant.hovered)
                        ? T.hover
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Center(
                    child: words
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Ic(
                                icon,
                                size: 18,
                                color: i == index ? T.accent : T.dim,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                label,
                                style: T.body.copyWith(
                                  color: i == index ? T.text : T.dim,
                                ),
                              ),
                            ],
                          )
                        : Ic(icon, color: i == index ? T.accent : T.dim),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// A lamp set into a dark slot.
class Sw extends StatelessWidget {
  const Sw(this.label, this.on, this.onChanged, {super.key});
  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => FSwitch(
    value: on,
    semanticsLabel: label,
    onChange: (v) {
      Trace.tap(label);
      onChanged(v);
    },
  );
}

class Led extends StatelessWidget {
  const Led({super.key, this.on = true, this.color});
  final bool on;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? T.accent;
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? c : (T.skin.dark ? const Color(0xFF3A3128) : T.track),
        boxShadow: on && T.skin.dark
            ? [BoxShadow(color: c.withValues(alpha: T.glow), blurRadius: 8)]
            : null,
      ),
    );
  }
}

/// A thin filled track; not draggable.
class Track extends StatelessWidget {
  const Track(this.value, {super.key, this.height = 6});
  final double value, height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: T.track,
      borderRadius: BorderRadius.circular(height / 2),
    ),
    child: FractionallySizedBox(
      widthFactor: value.clamp(0, 1).toDouble(),
      child: Container(
        decoration: BoxDecoration(
          color: T.accent,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    ),
  );
}

class RingPainter extends CustomPainter {
  const RingPainter(this.value, this.color, {this.width = 3});
  final double value, width;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTWH(0, 0, s.width, s.height).deflate(width / 2 + 1);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 2 * pi, false, p..color = T.track);
    if (value > 0) {
      canvas.drawArc(
        r,
        -pi / 2,
        2 * pi * value.clamp(0, 1),
        false,
        p..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(RingPainter o) => o.value != value || o.color != color;
}

/// Devices whose drags move, draw or resize things. Not the trackpad:
/// Flutter turns a two-finger scroll into a drag, so a scroll over a
/// calendar column would draw an event and over a block would move it.
const dragDevices = {
  PointerDeviceKind.mouse,
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
};

/// Runs [onStep] with +1 or -1 for each wheel notch over [child].
class ScrollStep extends StatelessWidget {
  const ScrollStep({super.key, required this.onStep, required this.child});
  final ValueChanged<int> onStep;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (e) {
      if (e is PointerScrollEvent && e.scrollDelta.dy != 0) {
        onStep(e.scrollDelta.dy < 0 ? 1 : -1);
      }
    },
    child: child,
  );
}

/// A list line: one tap target with optional trailing controls.
class Line extends StatelessWidget {
  const Line({
    super.key,
    required this.title,
    this.subtitle = '',
    this.onTap,
    this.selected = false,
    this.trailing = const [],
    this.maxLines = 1,
  });
  final String title, subtitle;
  final VoidCallback? onTap;
  final bool selected;
  final List<Widget> trailing;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? T.hover : Colors.transparent,
    borderRadius: BorderRadius.circular(T.radius),
    child: InkWell(
      borderRadius: BorderRadius.circular(T.radius),
      hoverColor: T.raised,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: T.body,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(width: T.gap),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    subtitle,
                    style: T.small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              ...trailing,
            ],
          ),
        ),
      ),
    ),
  );
}

class Field extends StatelessWidget {
  const Field(
    this.controller,
    this.hint, {
    super.key,
    this.onChanged,
    this.autofocus = false,
    this.lines = 1,
    this.focusNode,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final int lines;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    autofocus: autofocus,
    maxLines: lines,
    onChanged: onChanged,
    style: T.body,
    cursorColor: T.accent,
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: T.body.copyWith(color: T.dim),
      hintMaxLines: 1,
      isDense: true,
      filled: true,
      fillColor: T.well,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: T.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: T.accent, width: 1.5),
      ),
    ),
  );
}

/// An empty view says what it is for, and offers the first step.
class Empty extends StatelessWidget {
  const Empty(this.text, {super.key, this.first});
  final String text;

  /// The first thing to do here, said in words.
  final Widget? first;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: T.body.copyWith(color: T.dim),
          textAlign: TextAlign.center,
        ),
        if (first != null) ...[
          const SizedBox(height: 14),
          IntrinsicWidth(
            child: worded(first!),
          ), // forui buttons fill their room
        ],
      ],
    ),
  );
}

/// An icon action said in words, for where a person should read what it does
/// (a header, an empty view): an [IconBtn] becomes a [Btn] with its icon and
/// its short word; its full name stays on hover. Anything else is unchanged.
Widget worded(Widget a) => a is IconBtn
    ? Tip(
        message: a.label,
        excludeFromSemantics: true,
        child: Btn(
          a.word ?? a.label,
          a.onTap ?? () {},
          icon: a.icon,
          on: a.on || a.fill == T.accent,
        ),
      )
    : a;

/// The first row of a panel: what this is, and what can be done to all of it.
/// Actions show their words; one main and up to five more show, as room
/// allows, and the rest wait under More.
class Head extends StatelessWidget {
  const Head(this.title, {super.key, this.actions = const []});
  final String title;
  final List<Widget> actions;

  static const most = 6; // one main and five more
  static const _titleRoom = 150.0; // the title stays readable
  static const _moreRoom = 110.0; // the More button
  static const _chrome = 64.0; // a worded button's icon, gap and padding

  static double _text(String s) => (TextPainter(
    text: TextSpan(text: s, style: T.body),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout()).width;

  /// Room an action needs once worded, for deciding what fits.
  static double width(Widget w) => switch (w) {
    IconBtn b => _chrome + _text(b.word ?? b.label),
    ViewSwitch v when v.words =>
      8 + v.items.fold(0.0, (w, i) => w + 48 + _text(i.$2)),
    ViewSwitch v => v.items.length * 48.0 + 8,
    _ => 48, // a palette swatch and other small pickers
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: SizedBox(
      height: 40,
      child: LayoutBuilder(
        builder: (context, box) {
          var room =
              box.maxWidth - _titleRoom - (actions.length > 1 ? _moreRoom : 0);
          final shown = <Widget>[], more = <Widget>[];
          for (final a in actions) {
            final w = width(a) + T.gap;
            if (shown.length < most && w <= room) {
              shown.add(a);
              room -= w;
            } else {
              more.add(a);
            }
          }
          return Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: T.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (final a in shown) ...[
                const SizedBox(width: T.gap),
                worded(a),
              ],
              if (more.isNotEmpty) ...[
                const SizedBox(width: T.gap),
                _More(more),
              ],
            ],
          );
        },
      ),
    ),
  );
}

/// What did not fit in a header, one per line in words.
class _More extends StatelessWidget {
  const _More(this.items);
  final List<Widget> items;

  @override
  Widget build(BuildContext context) => FPopover(
    popoverAnchor: Alignment.topRight,
    childAnchor: Alignment.bottomRight,
    popoverBuilder: (context, c) => Padding(
      padding: const EdgeInsets.all(6),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [for (final a in items) worded(a)],
        ),
      ),
    ),
    builder: (context, c, _) => Btn('More', c.toggle, icon: I.more),
  );
}

/// Draws everything again after the look changed, keeping all state.
void redrawAll() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}
