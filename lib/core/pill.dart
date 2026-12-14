import 'dart:async';

import 'package:flutter/widgets.dart';

import 'bridge.dart';
import 'trace.dart';
import 'ui.dart';

enum PillMode { collapsed, peek, toast, expanded }

/// Every edge, or floating. Corners belong to hot corners.
enum Dock { top, bottom, left, right, float }

@immutable
class ToastAction {
  const ToastAction(this.icon, this.label, this.run);
  final IcData icon;
  final String label;
  final VoidCallback run;
}

/// What just happened. Ambient toasts leave by themselves; an actionable one
/// (coral) waits until the person settles it.
@immutable
class Toast {
  const Toast(
    this.text, {
    this.icon,
    this.value,
    this.actions = const [],
    this.actionable = false,
    this.key = '',
  });
  final String text;
  final IcData? icon;
  final double? value;
  final List<ToastAction> actions;
  final bool actionable;

  /// Actionable toasts with the same key replace each other.
  final String key;

  bool get touchable => actionable || actions.isNotEmpty;
}

/// Owns the island's state and keeps the native window in step with it.
class PillController extends ChangeNotifier {
  PillController(this._bridge);

  static const canvasW = 780.0;
  double get canvasH => side ? 640 : 560;
  static const ear = 14.0;

  /// The resting pill as it lies on a flat edge.
  Size rest = const Size(132, 28);
  double radius = 14;
  Dock dock = Dock.top;

  /// The pill's centre along its edge, and a floating pill's distance from the
  /// side it opens away from; both inside the canvas.
  double pivot = canvasW / 2, cross = 0;
  bool up = false;

  bool get side => dock == Dock.left || dock == Dock.right;
  bool get fromBottom => dock == Dock.bottom || (dock == Dock.float && up);

  /// The concave shoulders, when the skin has them.
  double get shoulder => T.skin.ears && dock != Dock.float ? ear : 0;
  Size get liveSize => Size(rest.width + 52, rest.height + 8);
  static const peekSize = Size(420, 100);
  static const peekLiveSize = Size(716, 100);
  static const toastSize = Size(380, 60);
  static const panelW = 716.0, panelH = 384.0;

  /// On a side edge the island is a rail: tall and narrow, reading from the
  /// edge inward, with its row as a column beside it (CR/PLAN-simplify.md).
  static const railPeek = Size(120, 420);
  static const railToast = Size(300, 64);
  static const railW = 420.0, railMaxH = 600.0;

  /// Panels that need more room than [panelH].
  static const heights = {
    'home': 448.0, // room for the Start here step
    'media': 440.0,
    'timer': 400.0,
    'world': 484.0,
    'launcher': 440.0,
    'clipboard': 440.0,
    'shelf': 424.0,
    'extensions': 440.0,
    'quicknote': 232.0,
    'trayedit': 470.0,
  };
  static const trayGap = 8.0, trayH = 48.0;

  static double trayWidth(int items) => items * 44 + 4;

  static const _leaveGrace = Duration(milliseconds: 350);
  static const ambientFor = Duration(seconds: 4);

  final Bridge _bridge;
  PillMode _mode = PillMode.collapsed;
  String _panel = 'home';
  bool _focused = false;
  bool _direct = false; // opened by shortcut: Esc closes rather than steps back
  bool _busy = false, _rich = false;
  bool _inside = false;
  Toast? _ambient;
  final List<Toast> _held = [];
  Timer? _leave, _toastTimer;
  Rect _applied = Rect.zero;

  /// How many controls each tray holds; set by the app.
  int peekItems = 8, navItems = 10;

  PillMode get mode => _mode;
  String get panel => _panel;
  bool get focused => _focused;
  bool get inside => _inside;
  bool get expanded => _mode == PillMode.expanded;
  Toast? get currentToast => _ambient ?? _held.lastOrNull;

  /// The bezel itself.
  Size get size => switch (_mode) {
    PillMode.collapsed => _lie(_busy ? liveSize : rest),
    PillMode.peek when side => railPeek,
    PillMode.peek => _rich ? peekLiveSize : peekSize,
    PillMode.toast => side ? railToast : toastSize,
    // Narrower, so taller: lists suit a rail best.
    PillMode.expanded when side => Size(
      railW,
      ((heights[_panel] ?? panelH) * 1.25).clamp(0, railMaxH),
    ),
    PillMode.expanded => Size(panelW, heights[_panel] ?? panelH),
  };

  Size _lie(Size s) => side ? s.flipped : s;

  /// The floating tray under the bezel, or zero.
  Size get tray => switch (_mode) {
    PillMode.peek => _lie(Size(trayWidth(peekItems), trayH)),
    PillMode.expanded => _lie(Size(trayWidth(navItems), trayH)),
    _ => Size.zero,
  };

  /// [busy] widens the resting pill; [rich] widens the peek bar.
  void setLive({required bool busy, required bool rich}) {
    if (busy == _busy && rich == _rich) return;
    _busy = busy;
    _rich = rich;
    _push();
  }

  void trayChanged() => _push();

  void hover(bool inside) {
    final before = _mode;
    _hover(inside);
    // Same shape, but tooltips now need room (or no longer do).
    if (_mode == before && !_moving) settle();
  }

  void _hover(bool inside) {
    _inside = inside;
    _leave?.cancel();
    if (inside) {
      if (_mode == PillMode.toast && currentToast!.touchable) {
        _toastTimer?.cancel(); // reading, or reaching for a button
        notifyListeners();
      } else if (_mode == PillMode.collapsed || _mode == PillMode.toast) {
        _ambient = null;
        _toastTimer?.cancel();
        _set(PillMode.peek);
      }
    } else if (_mode == PillMode.toast) {
      if (_ambient != null) _armToast();
      notifyListeners();
    } else if (!_focused &&
        (_mode == PillMode.peek || _mode == PillMode.expanded)) {
      _leave = Timer(_leaveGrace, collapse);
    }
  }

  void open(String id, {bool focus = false}) {
    _leave?.cancel();
    _panel = id;
    _direct = false;
    _focused = _focused || focus;
    _set(PillMode.expanded);
  }

  /// Shortcut entry: opens with the keyboard, or closes what it opened.
  void toggle(String id) {
    if (expanded && _panel == id) {
      collapse();
      return;
    }
    open(id, focus: true);
    _direct = true;
  }

  void escape() {
    if (!expanded || _direct || _panel == 'home') {
      collapse();
    } else {
      _panel = 'home';
      _push();
    }
  }

  void collapse() {
    _leave?.cancel();
    _focused = false;
    _direct = false;
    _rest();
  }

  /// Shows an actionable toast that is still waiting, or rests.
  void _rest() =>
      _set(currentToast == null ? PillMode.collapsed : PillMode.toast);

  void toast(Toast t) {
    if (t.actionable) {
      _held
        ..removeWhere((o) => o.key == t.key)
        ..add(t);
    }
    if (_mode == PillMode.peek || _mode == PillMode.expanded) return;
    if (!t.actionable) {
      _ambient = t;
      _armToast();
    }
    _set(PillMode.toast);
  }

  void _armToast() {
    _toastTimer?.cancel();
    _toastTimer = Timer(ambientFor, dismissAmbient);
  }

  void dismissAmbient() {
    _toastTimer?.cancel();
    _ambient = null;
    if (_mode == PillMode.toast) _rest();
  }

  /// Ends the toast on show, by its button or because it no longer applies.
  void settleToast(Toast t) {
    if (identical(t, _ambient)) {
      dismissAmbient();
    } else {
      clearHeld(t.key);
    }
  }

  void clearHeld(String key) {
    final n = _held.length;
    _held.removeWhere((o) => o.key == key);
    if (_held.length != n && _mode == PillMode.toast) _rest();
  }

  void _set(PillMode m) {
    if (m != _mode) Trace.emit({'k': 'pill', 'm': m.name, 'p': _panel});
    _mode = m;
    _push();
  }

  // ------------------------------------------------------------ native window

  /// Moves to another place on the screen.
  void place(Dock d, Map<dynamic, dynamic>? at) {
    dock = d;
    pivot =
        (at?['pivot'] as num?)?.toDouble() ??
        (side ? canvasH / 2 : canvasW / 2);
    cross = (at?['cross'] as num?)?.toDouble() ?? 0;
    up = at?['up'] == true;
    _applied = Rect.zero;
    notifyListeners();
    settle();
  }

  static double _keep(double v, double lo, double hi) =>
      hi < lo ? (lo + hi) / 2 : v.clamp(lo, hi);

  /// Where the bezel is inside the canvas.
  Rect get bezel => bezelFor(size, tray);

  Rect bezelFor(Size s, Size t) {
    final e = shoulder;
    final below = t == Size.zero ? 0.0 : trayGap + t.height;
    if (side) {
      // The row stands beside a rail, so it takes no height from it.
      final y = _keep(pivot - s.height / 2, e, canvasH - s.height - e);
      return Rect.fromLTWH(
        dock == Dock.left ? 0 : canvasW - s.width,
        y,
        s.width,
        s.height,
      );
    }
    final x = _keep(pivot - s.width / 2, e, canvasW - s.width - e);
    final room = canvasH - s.height - below;
    final away = dock == Dock.float ? _keep(cross, 0, room) : 0.0;
    return Rect.fromLTWH(
      x,
      fromBottom ? canvasH - s.height - away : away,
      s.width,
      s.height,
    );
  }

  /// Where the tray floats, on the side away from the edge.
  Rect get trayRect {
    final t = tray, b = bezel;
    if (t == Size.zero) return Rect.zero;
    if (side) {
      // A column beside the rail, away from the edge, centred on the pin.
      final y = _keep(pivot - t.height / 2, 8, canvasH - t.height - 8);
      return Rect.fromLTWH(
        dock == Dock.left ? b.right + trayGap : b.left - trayGap - t.width,
        y,
        t.width,
        t.height,
      );
    }
    // Centred on the pin point, not the bezel: a wide panel is nudged near
    // the sides, and the row must not move sideways between peek and panel.
    final cx = side ? b.center.dx : pivot;
    final x = _keep(cx - t.width / 2, 8, canvasW - t.width - 8);
    return Rect.fromLTWH(
      x,
      fromBottom ? b.top - trayGap - t.height : b.bottom + trayGap,
      t.width,
      t.height,
    );
  }

  Rect get _ears {
    final b = bezel, e = shoulder;
    return switch (dock) {
      Dock.top => Rect.fromLTWH(b.left - e, 0, b.width + 2 * e, e),
      Dock.bottom => Rect.fromLTWH(b.left - e, canvasH - e, b.width + 2 * e, e),
      Dock.left => Rect.fromLTWH(0, b.top - e, e, b.height + 2 * e),
      Dock.right => Rect.fromLTWH(canvasW - e, b.top - e, e, b.height + 2 * e),
      Dock.float => b,
    };
  }

  Rect _bounds() {
    var r = bezel.expandToInclude(_ears);
    if (tray != Size.zero) r = r.expandToInclude(trayRect);
    return r;
  }

  /// Room around the island for a tooltip, which may fall in the gap above the
  /// tray or past either edge: Flutter draws it, but only inside the region.
  static const tipRoom = 48.0;
  bool _moving = false;

  // Cover both shapes, and the spring's overshoot, while animating.
  void _push() {
    _moving = true;
    final b = _bounds();
    final r = _applied == Rect.zero ? b : b.expandToInclude(_applied);
    _send(r.inflate(8).intersect(Rect.fromLTWH(0, 0, canvasW, canvasH)), null);
    notifyListeners();
  }

  /// Called when the size animation ends. While the pointer is on the island
  /// the window keeps [tipRoom] around it, so no tooltip is ever cut; once
  /// it leaves, the window is trimmed to what shows, so clicks between the
  /// bezel and the tray reach the desktop.
  void settle() {
    _moving = false;
    if (_inside && _mode != PillMode.collapsed) {
      // A tooltip is as wide as its words, so the band spans the canvas; the
      // pointer still counts as on the island only inside its bounds.
      final b = _bounds();
      _send(b, [
        Rect.fromLTRB(
          0,
          b.top - tipRoom,
          canvasW,
          b.bottom + tipRoom,
        ).intersect(Rect.fromLTWH(0, 0, canvasW, canvasH)),
      ]);
    } else {
      _send(_bounds(), [_ears, bezel, if (tray != Size.zero) trayRect]);
    }
  }

  void _send(Rect r, List<Rect>? parts) {
    _applied = r;
    unawaited(
      _bridge.call<void>('setPill', {
        'x': r.left,
        'y': r.top,
        'w': r.width,
        'h': r.height,
        'parts': [
          for (final p in parts ?? [r]) [p.left, p.top, p.width, p.height],
        ],
        'clickThrough':
            _mode == PillMode.collapsed ||
            (_mode == PillMode.toast && !currentToast!.touchable),
        'focus': _focused,
      }),
    );
  }

  @override
  void dispose() {
    _leave?.cancel();
    _toastTimer?.cancel();
    super.dispose();
  }
}
