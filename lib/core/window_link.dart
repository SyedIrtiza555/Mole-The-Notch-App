import 'dart:async';
import 'dart:convert';

import 'package:forui/forui.dart' show FTheme;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui.dart';

/// A tool window's line to the island, which owns the data.
class WindowLink {
  static const _channel = MethodChannel('notch/window');

  /// Files dropped on this window.
  void Function(List<String> paths)? onDrop;

  Future<R?> call<R>(String method, [Object? args]) =>
      _channel.invokeMethod<R>(method, args);

  /// Counts changes of skin, accent and motion made in Settings.
  final look = ValueNotifier(0);

  void listen(void Function(Map<dynamic, dynamic> message) onMessage) {
    _channel.setMethodCallHandler((c) async {
      if (c.method == 'drop' && c.arguments is List) {
        onDrop?.call([...(c.arguments as List).whereType<String>()]);
        return;
      }
      if (c.method != 'message') return;
      _asking?.cancel();
      final m = jsonDecode(c.arguments as String);
      if (m is! Map) return;
      final l = m['look'];
      if (l is Map &&
          l['accent'] is int &&
          T.look(
            '${l['skin']}',
            Color(l['accent'] as int),
            motion: (l['pace'] as num?)?.toDouble() ?? 1,
          )) {
        look.value++;
        redrawAll();
      }
      onMessage(m);
    });
  }

  Timer? _asking;

  /// Asks the island for everything, again until it answers. The engine runs
  /// before the window wires up its channel, so a first hello can be lost,
  /// and the window would stay empty (it did, for the teleprompter).
  void hello([int tries = 25]) {
    send({'hello': true});
    _asking?.cancel();
    if (tries > 1) {
      _asking = Timer(const Duration(milliseconds: 400), () => hello(tries - 1));
    }
  }

  void send(Map<String, Object?> message) =>
      unawaited(_channel.invokeMethod<void>('send', jsonEncode(message)));

  void keepOnTop(bool on) =>
      unawaited(_channel.invokeMethod<void>('keepOnTop', on));
  void hideFromCapture(bool on) =>
      unawaited(_channel.invokeMethod<void>('hideFromCapture', on));

  /// Starts moving the window, as its own title bar would.
  void drag() => unawaited(_channel.invokeMethod<void>('drag'));
  void close() => unawaited(_channel.invokeMethod<void>('close'));
}

/// The frame every tool window shares.
class ToolApp extends StatelessWidget {
  const ToolApp(
    this.link, {
    super.key,
    required this.title,
    required this.child,
    this.messenger,
  });
  final WindowLink link;
  final String title;
  final Widget child;
  final GlobalKey<ScaffoldMessengerState>? messenger;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: link.look,
    builder: (context, _, child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messenger,
      title: title,
      theme: T.theme,
      themeAnimationDuration: Duration.zero,
      builder: (context, c) => FTheme(data: T.forui, child: c!),
      home: Scaffold(backgroundColor: T.smoke.withAlpha(255), body: this.child),
    ),
  );
}

/// Pins the window above others.
class OnTopBtn extends StatefulWidget {
  const OnTopBtn(this.link, {super.key});
  final WindowLink link;

  @override
  State<OnTopBtn> createState() => _OnTopBtnState();
}

class _OnTopBtnState extends State<OnTopBtn> {
  bool _on = false;

  @override
  Widget build(BuildContext context) =>
      IconBtn(I.pin, 'Keep this window on top', () {
        setState(() => _on = !_on);
        widget.link.keepOnTop(_on);
      }, on: _on);
}

void showUndo(
  BuildContext context,
  String text,
  VoidCallback undo, {
  ScaffoldMessengerState? messenger,
}) => (messenger ?? ScaffoldMessenger.of(context))
  ..clearSnackBars()
  ..showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 320,
      backgroundColor: T.hover.withAlpha(255),
      content: Text(
        text,
        style: T.body,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      action: SnackBarAction(
        label: 'Undo',
        textColor: T.accent,
        onPressed: undo,
      ),
    ),
  );

/// Covers travel to a tool window as text.
Uint8List decodeArt(String s) =>
    _art.$1 == s ? _art.$2 : (_art = (s, base64Decode(s))).$2;
(String, Uint8List) _art = ('', Uint8List(0));
