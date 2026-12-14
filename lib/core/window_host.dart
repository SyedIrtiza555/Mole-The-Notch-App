import 'dart:async';

import 'bridge.dart';

/// The island's end of a tool window that only needs a state and commands.
class WindowHost {
  WindowHost(
    this._bridge,
    this.id,
    this.title, {
    required this.w,
    required this.h,
    this.minW = 520,
    this.minH = 360,
    this.borderless = false,
    this.top = false,
    required this.state,
    required this.onCommand,
    this.look,
  });

  final Bridge _bridge;
  final String id, title;
  final double w, h, minW, minH;
  final bool borderless, top;

  /// Everything the window shows.
  final Map<String, Object?> Function() state;
  final void Function(Map<dynamic, dynamic> command) onCommand;
  final Map<String, Object?> Function()? look;
  bool open = false;

  void show() {
    open = true;
    unawaited(
      _bridge.call<void>('openWindow', {
        'id': id,
        'title': title,
        'w': w,
        'h': h,
        'minW': minW,
        'minH': minH,
        'borderless': borderless,
        'top': top,
      }),
    );
  }

  void close() {
    if (open) unawaited(_bridge.call<void>('closeWindow', id));
    open = false;
  }

  /// Sends the state again after a change.
  void push() {
    if (open) _bridge.post(id, {'state': state(), 'look': ?look?.call()});
  }

  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (name != 'window' || data['id'] != id) return;
    if (data['event'] == 'closed') {
      open = false;
      return;
    }
    final m = Bridge.message(data);
    if (m == null) return;
    if (m['hello'] == true) {
      open = true;
      push();
    } else {
      onCommand(m);
    }
  }
}
