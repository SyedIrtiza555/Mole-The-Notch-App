import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:forui/forui.dart' show FTheme;

import 'calendars_window.dart';
import 'editor_window.dart';
import 'core/app.dart';
import 'core/bridge.dart';
import 'core/shell.dart';
import 'core/store.dart';
import 'core/trace.dart';
import 'core/ui.dart';
import 'core/window_link.dart';
import 'notes_window.dart';
import 'planner_window.dart';
import 'settings_window.dart';
import 'setup_window.dart';
import 'teleprompter_window.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  // Nothing here shows large images; keep the cache from growing.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 4 << 20;
  final bridge = NativeBridge();
  final app = App(
      bridge,
      resolveDataDir(
          exeDir: File(Platform.resolvedExecutable).parent.path,
          env: Platform.environment));
  Trace.start(app.dataDir);
  bridge.listen(app.onEvent);
  runApp(NotchApp(app));
  // A shortcut can open straight into Notes: notch_app.exe --notes, --planner, --calendars,
  // --teleprompter, --settings, --setup; --sticky <file> puts a file on the desktop.
  unawaited(app.start().then((_) => app.onArgs(args)));
}

/// Runs in a tool window's own engine; see tool_window.cpp.
@pragma('vm:entry-point')
void windowMain(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 4 << 20;
  final link = WindowLink();
  Trace.sink = (e) => link.send({'trace': e}); // the island writes the file
  Trace.watch(args.firstOrNull ?? 'notes');
  runApp(switch (args.firstOrNull) {
    'planner' => PlannerWindowApp(link),
    'calendars' => CalendarsWindowApp(link),
    'teleprompter' => TeleprompterApp(link),
    'mini' => MiniPlayerApp(link),
    'settings' => SettingsWindowApp(link),
    'editor' => EditorWindowApp(link),
    'setup' => SetupWindowApp(link),
    _ => NotesWindowApp(link),
  });
}

class NotchApp extends StatelessWidget {
  const NotchApp(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: app.configChanged,
        builder: (context, _, child) => MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'Notch',
            theme: T.theme,
            themeAnimationDuration: Duration.zero,
            color: Colors.transparent,
            builder: (context, c) => FTheme(data: T.forui, child: c!),
            home: child),
        child: Scaffold(
            backgroundColor: Colors.transparent, body: Shell(app)),
      );
}
