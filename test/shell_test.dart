import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'finders.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/core/pill.dart';
import 'package:notch_app/core/shell.dart';
import 'package:notch_app/core/tray.dart';
import 'package:notch_app/core/ui.dart';
import 'package:notch_app/main.dart';
import 'package:notch_app/prompter_panel.dart';
import 'package:notch_app/modules/widgets_doc.dart';

import 'fake_bridge.dart';

void main() {
  late FakeBridge bridge;
  late App app;
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('notch_shell');
    bridge = FakeBridge()
      ..replies.addAll({
        'stats': {
          'cpu': 12.0,
          'ramUsed': 4e9,
          'ramTotal': 8e9,
          'battery': 80,
          'charging': false,
        },
        'targetWindow': {
          'title': 'Notes',
          'exe': 'notepad.exe',
          'pid': 42,
          'pinned': false,
          'ghost': false,
        },
        'audioSessions': [
          {'pid': 1, 'name': 'player.exe', 'volume': .5, 'muted': false},
        ],
        'killTarget': true,
      });
    app = App(bridge, tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(780, 560);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(NotchApp(app));
  }

  for (final p in panels) {
    testWidgets('${p.id} panel lays out without overflow', (t) async {
      await pump(t);
      app.pill.toggle(p.id);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  // On a side edge the island is a rail; every view must fit it.
  for (final d in [Dock.left, Dock.right]) {
    for (final view in ['rest', 'peek', 'toast', for (final p in panels) p.id]) {
      testWidgets('rail on ${d.name}: $view lays out without overflow',
          (t) async {
        t.view.physicalSize = const Size(780, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(NotchApp(app));
        app.pill.place(d, {'pivot': 320.0});
        for (final busy in [false, true]) {
        if (busy) {
          // Playing, timing and pinned cities: the fullest each view gets.
          app.onEvent('media', {
            'title': 'A rather long song title that goes on',
            'artist': 'Sample artist', 'playing': true, 'canSeek': true,
            'shuffle': 0, 'repeat': 0, 'position': 1000, 'duration': 200000,
          });
          app.timer.startFocus(const Duration(minutes: 25));
        }
        switch (view) {
          case 'rest':
            app.pill.collapse();
          case 'peek':
            app.pill.hover(true);
          case 'toast':
            app.pill.toast(const Toast('Volume', value: .4));
          default:
            app.pill.toggle(view);
        }
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(t.takeException(), isNull, reason: 'busy: $busy');
        final b = app.pill.bezel;
        expect(b.width, lessThanOrEqualTo(PillController.railW));
        if (app.pill.tray != Size.zero) {
          expect(app.pill.trayRect.overlaps(b), isFalse);
          expect(app.pill.tray.height, greaterThan(app.pill.tray.width));
        }
        }
        app.timer.stop();
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 5));
      });
    }
  }

  testWidgets('the teleprompter opens where it was last, and reads', (t) async {
    await pump(t);
    app.openTool('teleprompter');
    app.onEvent('window', {
      'id': 'teleprompter',
      'data': jsonEncode({'cmd': 'save', 'text': 'word ' * 900, 'wpm': 300}),
    });
    app.onEvent('window', {
      'id': 'teleprompter',
      'data': jsonEncode({'cmd': 'island'}),
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect((app.pill.panel, app.config.prompterIn), ('prompter', 'island'));
    expect(bridge.argsOf('closeWindow'), contains('teleprompter'));
    final list = find.descendant(
        of: find.byType(PrompterPanel), matching: find.byType(Scrollable));
    final at = t.state<ScrollableState>(list).position.pixels;
    await t.tap(findTip('Start scrolling').hitTestable());
    await t.pump(const Duration(milliseconds: 150));
    await t.pump(const Duration(seconds: 1));
    expect(t.state<ScrollableState>(list).position.pixels, greaterThan(at));
    await t.tap(findTip('Pause scrolling').hitTestable());
    await t.pump(const Duration(milliseconds: 150));
    app.pill.collapse();
    app.openPrompter(); // the tray's button: the island again
    expect(app.pill.panel, 'prompter');
    app.editConfig((c) => c.dock = 'left');
    app.openPrompter();
    expect(app.config.prompterIn, 'island'); // a side edge does not forget it
    expect(app.pill.mode, isNot(PillMode.expanded));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1)); // the saves wait a moment
  });

  testWidgets('a resting pill schedules no frames', (t) async {
    await pump(t);
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('an open panel schedules no frames once settled', (t) async {
    await pump(t);
    app.pill.toggle('manual');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Esc closes a keyboard-opened panel', (t) async {
    await pump(t);
    app.pill.toggle('manual');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(app.pill.mode, PillMode.collapsed);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Esc works while typing in the launcher', (t) async {
    await pump(t);
    app.pill.toggle('launcher');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.enterText(find.byType(TextField), '6*7');
    await t.pump();
    expect(find.text('= 42'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(app.pill.mode, PillMode.collapsed);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('launcher runs the selected result on Enter', (t) async {
    await pump(t);
    app.pill.toggle('launcher');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.enterText(find.byType(TextField), '6*7');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(bridge.argsOf('setClipboard').single, '42');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('ending a process needs confirmation', (t) async {
    await pump(t);
    app.pill.toggle('windows');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('End process'));
    await t.pump();
    expect(bridge.argsOf('killTarget'), isEmpty);
    expect(find.text('End notepad.exe?'), findsOneWidget);
    await t.tap(find.text('End process'));
    await t.pump();
    expect(bridge.argsOf('killTarget').single, {'pid': 42});
    await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
      await t.pumpWidget(const SizedBox());
  });

  testWidgets('a disabled module loses its panel and shortcut', (t) async {
    app.config.disabledModules.add('shelf');
    await pump(t);
    app.onEvent('ui', {'id': 'shelf'});
    await t.pump();
    expect(app.pill.mode, PillMode.collapsed);
    app.onEvent('dragOver', {});
    expect(app.pill.mode, PillMode.collapsed);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('an unknown CPU reading is not shown as zero', (t) async {
    (bridge.replies['stats']! as Map)['cpu'] = -1.0;
    await pump(t);
    // Every layout, since the hour of the day picks which one shows.
    for (final l in app.widgets.layouts) {
      l.items = [WidgetItem(WidgetKind.cpu, 0, 0, 1, 1)];
    }
    app.pill.toggle('home');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('…'), findsOneWidget);
    expect(find.textContaining('1%'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('volume event shows a toast', (t) async {
    await pump(t);
    app.onEvent('volume', {'volume': .4, 'muted': false});
    await t.pump();
    expect(find.text('40'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    expect(app.pill.mode, PillMode.collapsed);
    await t.pumpWidget(const SizedBox());
  });

  test('every icon parses', () {
    for (final p in panels) {
      expect(parseIcon(p.icon.d).getBounds().isEmpty, isFalse);
    }
    for (final a in trayActions) {
      final b = parseIcon(a.icon(app).d).getBounds();
      expect(const Rect.fromLTWH(0, 0, 24, 24).contains(b.center), isTrue);
    }
  });

  for (final live in [false, true]) {
    testWidgets('peek lays out with${live ? '' : 'out'} live things',
        (t) async {
      await pump(t);
      if (live) {
        await app.media.enable();
        app.media.addListener(() {});
        app.onEvent('media', {
          'title': 'A very long track title that needs to be cut short',
          'artist': 'Sample artist',
          'playing': true,
        });
        app.timer.startCountdown(const Duration(hours: 2));
        app.pill.setLive(busy: true, rich: true);
      }
      app.pill.hover(true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(findTip('Apps'), findsOneWidget);
      app.timer.stop();
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a finished countdown is coral and can be repeated', (t) async {
    await pump(t);
    app.timer.startCountdown(const Duration(minutes: 1));
    app.timer.stop();
    app.timer.onDone('Timer finished');
    await t.pump();
    await t.pump(const Duration(seconds: 30));
    expect(find.text('Timer finished'), findsOneWidget);
    await t.tap(findTip('5 more min'));
    await t.pump();
    expect(app.timer.display, '5:00');
    expect(app.pill.mode, PillMode.collapsed);
    app.timer.stop();
    await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('tray choices stop at the limit and apply at once', (t) async {
    await pump(t);
    for (final a in trayActions) {
      app.editConfig((c) {
        if (!c.tray.contains(a.id) && c.tray.length < maxTray) {
          c.tray.add(a.id);
        }
      });
    }
    expect(app.tray.length, maxTray);
    app.editConfig((c) => c.accent = 2);
    await t.pump();
    expect(T.accent, T.accents[2].$2);
    app.editConfig((c) => c.accent = 0);
    await t.pump(const Duration(seconds: 1));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('low battery warns once and clears on charging', (t) async {
    await pump(t);
    app.onEvent('power', {'battery': 9, 'charging': false});
    app.onEvent('power', {'battery': 8, 'charging': false});
    await t.pump();
    expect(find.text('9% left, plug in'), findsOneWidget);
    app.onEvent('power', {'battery': 8, 'charging': true});
    await t.pump();
    await t.pump(const Duration(seconds: 5));
    expect(app.pill.mode, PillMode.collapsed);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('what is drawn matches the native window region', (t) async {
    await pump(t);
    for (final go in <void Function()>[
      app.pill.settle,
      () => app.pill.hover(true),
      () => app.pill.open('home'),
    ]) {
      go();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      final parts = [
        for (final p in bridge.lastPill['parts'] as List)
          Rect.fromLTWH(p[0] as double, p[1] as double, p[2] as double,
              p[3] as double),
      ];
      final bezel = t.getRect(find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is BezelPainter));
      if (app.pill.inside) {
        // The pointer is on it: one region with room for tooltips.
        expect(parts.single.expandToInclude(bezel), parts.single);
        expect(parts.single.expandToInclude(t.getRect(find.byType(Glass))),
            parts.single);
        continue;
      }
      expect(bezel, parts[1]);
      if (parts.length > 2) expect(t.getRect(find.byType(Glass)), parts[2]);
    }
    await t.pumpWidget(const SizedBox());
  });

  // Every tooltip the island can show must fall inside the native window
  // region, or Windows cuts it. A new button anywhere on the island is
  // checked here without a new test.
  testWidgets('the row under the island is the same peeking and open', (t) async {
    await pump(t);
    List<String> row() => [
          for (final b in t.widgetList<IconBtn>(find.descendant(
              of: find.byType(Glass), matching: find.byType(IconBtn))))
            b.label
        ];
    app.pill.hover(true);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    final peek = row();
    final peekAt = t.getCenter(findTip('Apps'));
    app.pill.open('notes');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(row(), peek);
    expect(t.getCenter(findTip('Apps')).dx, peekAt.dx); // it moves down with the panel, never sideways
    await t.tap(findTip('Apps'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(app.pill.panel, 'more');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1)); // the settings save it set off
    await t.pumpWidget(const SizedBox());
  });

  for (final (d, mode) in [
    for (final d in [Dock.top, Dock.left, Dock.right])
      for (final m in ['peek', 'home', 'notes', 'media', 'more']) (d, m),
  ]) {
    testWidgets('every tooltip fits the window region: $mode on ${d.name}',
        (t) async {
      await pump(t);
      if (d != Dock.top) {
        t.view.physicalSize = const Size(780, 640);
        app.pill.place(d, {'pivot': 320.0});
      }
      app.pill.hover(true);
      if (mode != 'peek') app.pill.open(mode);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      final p = bridge.lastPill['parts'] as List;
      final region = [
        for (final q in p)
          Rect.fromLTWH(q[0] as double, q[1] as double, q[2] as double,
              q[3] as double),
      ];
      final tips = find.byType(Tip).evaluate().toList();
      expect(tips, isNotEmpty);
      var checked = 0, beside = 0;
      for (final e in tips) {
        final tip = e.widget as Tip;
        final at = t.getRect(find.byElementPredicate((x) => x == e));
        if (at.isEmpty) continue;
        // Only what is on the island can be hovered.
        if (!region.any((r) => r.overlaps(at))) continue;
        final g = await t.createGesture(kind: PointerDeviceKind.mouse);
        await g.addPointer(location: at.center);
        await t.pump(const Duration(milliseconds: 400)); // the wait
        await t.pump(const Duration(milliseconds: 300)); // the tip fades in
        // forui draws the tip in a portal, outside the control's subtree.
        final shown = find.text(tip.message);
        if (shown.evaluate().isNotEmpty) {
          final box = t.getRect(shown.last).inflate(4);
          expect(region.any((r) => r.expandToInclude(box) == r), isTrue,
              reason: '"${tip.message}" at $box is outside $region');
          // The tip is the text forui draws in its portal; the same words
          // may show elsewhere (a worded button, a widget's label).
          final tipText = shown.evaluate().where((e) {
            var inTip = false;
            e.visitAncestorElements((x) =>
                !(inTip = '${x.widget.runtimeType}' == 'CompositedPortal'));
            return inTip;
          }).lastOrNull;
          if (tipText != null) {
            final box = t.getRect(find.byElementPredicate((x) => x == tipText));
            // Beside the control, level with it; forui flips a long tip
            // to the other side when it would not fit.
            if (d != Dock.top) {
              expect((box.center.dy - at.center.dy).abs(), lessThan(4),
                  reason: tip.message);
              // Unless it is too long for either side of its control.
              // (forui keeps a margin from the window's edge.)
              final fits = at.left - box.width - 48 >= 0 ||
                  at.right + box.width + 48 <= PillController.canvasW;
              if (fits) {
                expect(box.overlaps(at.deflate(1)), isFalse,
                    reason: '${tip.message} $at $box');
              }
              beside++;
            }
          }
          checked++;
        }
        await g.removePointer();
        await t.pump(const Duration(seconds: 1));
      }
      expect(checked, greaterThan(0));
      if (d != Dock.top) expect(beside, greaterThan(0));
      await t.pumpWidget(const SizedBox());
    });
  }
}
