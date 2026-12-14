import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// A testing session's record: what the person pressed, which panels opened,
/// errors, slow frames and memory, one JSON line each. Built in only with
/// `--dart-define=NOTCH_TRACE=1`; otherwise every call is a no-op.
/// Records control names, never typed text, and stays on this PC.
class Trace {
  // bool.fromEnvironment reads only "true"; the docs say NOTCH_TRACE=1.
  static bool on = const {
    '1',
    'true',
  }.contains(const String.fromEnvironment('NOTCH_TRACE')); // tests set it

  /// Where events go: a file in the island, the island in a tool window.
  static void Function(Map<String, Object?> e)? sink;

  static void tap(String label) => emit({'k': 'tap', 'l': label});

  static void emit(Map<String, Object?> e) {
    if (on) sink?.call({'t': DateTime.now().toUtc().toIso8601String(), ...e});
  }

  /// Errors and slow frames of this engine go to [sink]; [where] names it.
  static void watch(String where) {
    if (!on) return;
    final shown = FlutterError.onError;
    FlutterError.onError = (d) {
      emit({
        'k': 'error',
        'w': where,
        'm': d.exceptionAsString(),
        'd': _short(d.toString()),
      });
      shown?.call(d);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      emit({'k': 'error', 'w': where, 'm': '$e', 'd': _short('$s')});
      return false; // still reported as usual
    };
    SchedulerBinding.instance.addTimingsCallback((frames) {
      for (final f in frames) {
        final ms = f.totalSpan.inMilliseconds;
        if (ms > 50) emit({'k': 'slow', 'w': where, 'ms': ms});
      }
    });
  }

  /// The island's file: `<data>\sessions\<start>.jsonl`, plus memory every 10 s.
  static void start(Directory data) {
    if (!on) return;
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    final f = File(
      '${data.path}${Platform.pathSeparator}sessions'
      '${Platform.pathSeparator}$stamp.jsonl',
    )..createSync(recursive: true);
    final out = f.openWrite(mode: FileMode.append);
    sink = (e) => out.writeln(jsonEncode(e));
    Timer.periodic(
      const Duration(seconds: 10),
      (_) => emit({'k': 'mem', 'mb': ProcessInfo.currentRss >> 20}),
    );
    watch('island');
  }

  // Enough to find the widget and the line; not the whole tree.
  static String _short(String s) => s.length > 1500 ? s.substring(0, 1500) : s;
}
