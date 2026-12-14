import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

/// The only path to the native side. See contracts/native-bridge.md.
abstract class Bridge {
  Future<T?> call<T>(String method, [Object? args]);

  void action(String id) => unawaited(call<void>('runAction', id));
  void open(String target) => unawaited(call<void>('open', {'target': target}));

  /// Sends [message] to the tool window [id], as JSON.
  void post(String id, Map<String, Object?> message) => unawaited(
    call<void>('postWindow', {'id': id, 'data': jsonEncode(message)}),
  );

  /// What a tool window sent in a `window` event, or null when it is not a
  /// JSON object (a window can send anything; it must never stop the island).
  static Map<dynamic, dynamic>? message(Map<dynamic, dynamic> event) {
    try {
      final m = jsonDecode(event['data'] as String? ?? '');
      return m is Map ? m : null;
    } on FormatException {
      return null;
    }
  }
}

typedef BridgeEvent = void Function(String name, Map<dynamic, dynamic> data);

class NativeBridge extends Bridge {
  static const _channel = MethodChannel('notch/core');

  void listen(BridgeEvent onEvent) {
    _channel.setMethodCallHandler((c) async {
      final a = c.arguments;
      onEvent(c.method, a is Map ? a : const {});
    });
  }

  @override
  Future<T?> call<T>(String method, [Object? args]) =>
      _channel.invokeMethod<T>(method, args);
}
