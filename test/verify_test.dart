import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/core/pill.dart';
import 'package:notch_app/core/skin.dart';
import 'package:notch_app/core/trace.dart';
import 'package:notch_app/main.dart';

import 'fake_bridge.dart';

/// Checks for what was built on 2 and 3 December and had no test of its own.
void main() {
  late Directory tmp;
  late FakeBridge bridge;
  late App app;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('notch_verify');
    bridge = FakeBridge()..replies['documentsDir'] = '${tmp.path}/Docs';
    app = App(bridge, tmp);
  });
  tearDown(() {
    Trace.on = false;
    Trace.sink = null;
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // a file still open on a slow PC; the OS clears temp
    }
  });

  // Real file work: wait for it, not for a fixed time.
  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 750 && !done(); i++) { // up to 15 s on a busy PC
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  group('tray icon', () {
    test('a click opens Home', () {
      app.onEvent('tray', {'cmd': 'open'});
      expect((app.pill.mode, app.pill.panel), (PillMode.expanded, 'home'));
    });

    test('Settings opens the Settings window', () {
      app.onEvent('tray', {'cmd': 'settings'});
      expect((bridge.argsOf('openWindow').last! as Map)['id'], 'settings');
    });

    test('Quit saves the settings first, then quits', () async {
      app.onEvent('tray', {'cmd': 'quit'});
      await until(() => bridge.calls.any((c) => c.$1 == 'quit'));
      expect(bridge.calls.any((c) => c.$1 == 'quit'), isTrue);
      expect(File('${tmp.path}/config.json').existsSync(), isTrue);
    });
  });

  group('Apps grid', () {
    Future<void> openApps(WidgetTester t) async {
      t.view.physicalSize = const Size(780, 560);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(NotchApp(app));
      app.pill.open('more');
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }

    testWidgets('a card opens its app where it starts', (t) async {
      await openApps(t);
      await t.tap(find.text('Plan'));
      await t.pump();
      expect(app.pill.panel, 'planner');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('an app\'s other views and windows open from its card', (t) async {
      await openApps(t);
      await t.tap(find.text('Time zones'));
      await t.pump();
      expect(app.pill.panel, 'world');
      app.pill.open('more');
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text('Notes editor'));
      await t.pump();
      expect((bridge.argsOf('openWindow').last! as Map)['id'], 'editor');
      await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('an app with every view switched off is not shown', (t) async {
      app.config.disabledModules.addAll(['clipboard', 'snippets', 'shelf']);
      await openApps(t);
      expect(find.text('Clipboard'), findsNothing);
      expect(find.text('Plan'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('notes become files', () {
    Future<Map<String, Object?>> notesJson() async =>
        jsonDecode(await File('${tmp.path}/notes.json').readAsString()) as Map<String, Object?>;

    void seed() => File('${tmp.path}/notes.json').writeAsStringSync(jsonEncode({
          'v': 1,
          'groups': ['Notes'],
          'notes': [
            {'id': 'a', 'text': 'Shopping\nmilk', 'group': 'Notes', 'color': -1},
            {'id': 'b', 'text': 'Ideas\nfly', 'group': 'Notes', 'color': 2},
            {'id': 'quick', 'text': 'scratch', 'group': 'Notes', 'color': -1},
          ],
        }));
    final dir = '${'Docs'}/Notchy App - Profiles/Work/Notes';

    test('each plain note is written to Notes, a sticky stays on its file', () async {
      seed();
      await app.start();
      await until(() => File('${tmp.path}/$dir/Ideas.md').existsSync() &&
          app.notes.doc.byId('a') == null);
      expect(File('${tmp.path}/$dir/Shopping.md').readAsStringSync(), 'Shopping\nmilk');
      expect(File('${tmp.path}/$dir/Ideas.md').readAsStringSync(), 'Ideas\nfly');
      expect(app.notes.doc.byId('a'), isNull); // plain note: now only a file
      expect(app.notes.doc.byId('b')!.file, r'Work\Notes\Ideas.md');
      expect(app.notes.doc.byId('quick'), isNotNull); // Quick note keeps its place
      await app.notes.flush();
      expect((await notesJson())['notes'], hasLength(2));
    });

    test('if a later note cannot be written, the earlier files are removed and nothing changes',
        () async {
      seed();
      // Shopping.md writes; a folder named Ideas.md makes the second write fail.
      Directory('${tmp.path}/$dir/Ideas.md').createSync(recursive: true);
      await app.start();
      await Future<void>.delayed(const Duration(seconds: 3)); // saves retry for ~0.7 s first
      expect(File('${tmp.path}/$dir/Shopping.md').existsSync(), isFalse);
      expect(app.notes.doc.byId('a'), isNotNull);
      expect(app.notes.doc.byId('b')!.file, '');
    });
  });

  group('editor stickies', () {
    void cmd(Map<String, Object?> m) =>
        app.onEvent('window', {'id': 'editor', 'data': jsonEncode(m)});

    test('a file goes on the desktop, its sticky writes back, and comes off', () async {
      await app.notes.enable();
      app.openEditor();
      await until(() => app.workspace != null);
      cmd({'cmd': 'create', 'folder': '', 'name': 'Plan'});
      final plan = File('${tmp.path}/Docs/Notchy App - Profiles/Work/Plan.md');
      // The editor opens the new file before anything is typed into it.
      bool open() {
        app.onEvent('window', {'id': 'editor', 'data': '{"hello":true}'});
        final d = bridge.argsOf('postWindow').whereType<Map>().lastWhere((m) => m['id'] == 'editor')['data'];
        return (jsonDecode(d as String)['state'] as Map)['active'] == 'Plan.md';
      }
      await until(open);
      cmd({'cmd': 'write', 'path': 'Plan.md', 'text': '# Plan'});
      cmd({'cmd': 'sticky', 'path': 'Plan.md'});
      final n = app.notes.fileNote(r'Work\Plan.md');
      expect(n?.text, '# Plan');
      expect(n!.pinned, isTrue);
      app.onEvent('sticky', {'id': n.id, 'event': 'text', 'text': '# Plan\nfrom the sticky'});
      // The app may be swapping the file in at the moment this reads it.
      bool says(String t) {
        try {
          return plan.readAsStringSync() == t;
        } on FileSystemException {
          return false;
        }
      }
      await until(() => says('# Plan\nfrom the sticky'));
      expect(plan.readAsStringSync(), '# Plan\nfrom the sticky');
      cmd({'cmd': 'sticky', 'path': 'Plan.md'});
      expect(app.notes.fileNote(r'Work\Plan.md'), isNull);
      expect(plan.existsSync(), isTrue); // taking it off never deletes the file
    });
  });

  group('recorder', () {
    test('a session file gets one JSON line per event', () async {
      Trace.on = true;
      Trace.start(tmp);
      Trace.tap('Open Notes');
      final dir = Directory('${tmp.path}/sessions');
      File f() => dir.listSync().whereType<File>().single;
      await until(() => dir.existsSync() && f().readAsStringSync().contains('Open Notes'));
      final e = jsonDecode(f().readAsLinesSync().last) as Map;
      expect((e['k'], e['l']), ('tap', 'Open Notes'));
    });

    test('a tool window\'s line reaches the session file', () {
      final got = <Map<String, Object?>>[];
      Trace.on = true;
      Trace.sink = got.add;
      app.onEvent('window', {
        'id': 'planner',
        'data': jsonEncode({
          'trace': {'k': 'tap', 'l': 'Matrix', 't': 'x'}
        }),
      });
      expect(got.single['l'], 'Matrix');
    });
  });

  test('saved looks that were removed open as their nearest one', () {
    expect(
        [for (final id in ['slate', 'paper', 'outline', 'glass', 'nope']) Skin.of(id).id],
        ['graphite', 'warm', 'bezel', 'day', 'bezel']);
  });
}
