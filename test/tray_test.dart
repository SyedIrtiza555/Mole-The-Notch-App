import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'finders.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/core/apps.dart';
import 'package:notch_app/core/tray.dart';
import 'package:notch_app/main.dart';
import 'package:notch_app/tray_panel.dart';

import 'fake_bridge.dart';

void main() {
  test('put moves, adds, and keeps to the limit', () {
    final l = ['a', 'b', 'c'];
    expect(TrayEdit.put(l, 'd', 1), ['a', 'd', 'b', 'c']);
    expect(TrayEdit.put(l, 'a', 3), ['b', 'c', 'a']);
    expect(TrayEdit.put(l, 'c', 0), ['c', 'a', 'b']);
    expect(TrayEdit.put(l, 'b', 2), ['a', 'b', 'c']);
    final full = [for (var i = 0; i < maxTray; i++) '$i'];
    expect(TrayEdit.put(full, 'x', 0), full);
    expect(TrayEdit.put(full, '3', 0).first, '3');
    expect(TrayEdit.remove(l, 'b'), ['a', 'c']);
    expect(l, ['a', 'b', 'c']);
  });

  test('every panel belongs to an app, except Notch tools', () {
    for (final p in panels) {
      if (const {'launcher', 'manual', 'extensions', 'more'}.contains(p.id)) continue;
      expect(appOfPanel(p.id), isNotNull, reason: p.id);
    }
    final ids = {for (final t in trayActions) t.id};
    for (final a in apps) {
      expect(ids.containsAll(a.actions), isTrue, reason: a.id);
    }
  });

  test('every action has a group', () {
    final grouped = {for (final g in trayGroups.values) ...g};
    for (final t in trayActions) {
      expect(grouped, contains(t.id), reason: t.id);
    }
  });

  group('panel', () {
    late Directory tmp;
    late App app;
    setUp(() {
      tmp = Directory.systemTemp.createTempSync('notch_tray');
      app = App(FakeBridge(), tmp);
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    Future<void> open(WidgetTester t) async {
      t.view.physicalSize = const Size(780, 560);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(NotchApp(app));
      app.openPanel('trayedit');
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    }

    testWidgets('a tap adds, the badge removes, reset puts back', (t) async {
      await open(t);
      expect(app.config.tray, defaultTray);
      await t.tap(find.bySemanticsLabel('File shelf'));
      await t.pump();
      expect(app.config.tray.last, 'shelf');
      await t.tap(findTip('Remove File shelf'));
      await t.pump();
      expect(app.config.tray.contains('shelf'), isFalse);
      app.editConfig((c) => c.tray.clear());
      await t.pump();
      await t.tap(findTip('Put back as it came'));
      await t.pump();
      expect(app.config.tray, defaultTray);
      await close(t);
    });

    testWidgets('a full tray takes nothing more', (t) async {
      await open(t);
      app.editConfig((c) => c.tray
        ..clear()
        ..addAll(['volume', 'mic', 'awake', 'quicknote', 'clipboard', 'windows', 'launcher', 'timer']));
      await t.pump();
      expect(find.bySemanticsLabel('File shelf, the tray is full'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('File shelf, the tray is full'));
      await t.pump();
      expect(app.config.tray.length, maxTray);
      await close(t);
    });

    testWidgets('keyboard lifts, moves and removes', (t) async {
      await open(t);
      app.editConfig((c) => c.tray
        ..clear()
        ..addAll(['volume', 'mic', 'awake', 'quicknote', 'clipboard', 'windows', 'launcher']));
      await t.pump();
      final first = find.bySemanticsLabel(RegExp(r'^Mute, scroll for volume, place 1'));
      t.widget<Focus>(find.ancestor(of: first, matching: find.byType(Focus)).first)
          .focusNode!
          .requestFocus();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(app.config.tray.take(2), ['mic', 'volume']);
      await t.sendKeyEvent(LogicalKeyboardKey.delete);
      await t.pump();
      expect(app.config.tray.contains('volume'), isFalse);
      await close(t);
    });

    testWidgets('an action dragged onto the tray lands where it is let go',
        (t) async {
      await open(t);
      app.editConfig((c) => c.tray
        ..clear()
        ..addAll(['volume', 'mic', 'awake', 'quicknote', 'clipboard', 'windows', 'launcher']));
      await t.pump();
      final tile = t.getCenter(find.bySemanticsLabel('File shelf'));
      final second = t.getCenter(find.bySemanticsLabel(RegExp(r'^Mute microphone, place 2')));
      final g = await t.startGesture(tile);
      await t.pump(const Duration(milliseconds: 50));
      await g.moveTo(second - const Offset(24, 0));
      await t.pump();
      await g.moveTo(second - const Offset(23, 0));
      await t.pump();
      await g.up();
      await t.pump();
      expect(app.config.tray.indexOf('shelf'), 1);
      await close(t);
    });

    testWidgets('dragging over the end of the tray animates and lands last',
        (t) async {
      await open(t);
      final n = app.config.tray.length;
      final lastKey = t.getRect(find.bySemanticsLabel(RegExp(', place $n of $n')));
      final tile = t.getCenter(find.bySemanticsLabel('File shelf'));
      final g = await t.startGesture(tile);
      await t.pump(const Duration(milliseconds: 50));
      final end = Offset(lastKey.right + 20, lastKey.center.dy);
      await g.moveTo(end);
      await t.pump();
      await g.moveTo(end + const Offset(1, 0));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 50)); // mid-animation frames
      }
      expect(t.takeException(), isNull);
      await g.up();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(app.config.tray.last, 'shelf');
      await close(t);
    });
  });
}
