import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'finders.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/core/config.dart';
import 'package:notch_app/core/pill.dart';
import 'package:notch_app/core/ui.dart';
import 'package:notch_app/core/window_link.dart';
import 'package:notch_app/main.dart';
import 'package:notch_app/modules/planner_doc.dart';
import 'package:notch_app/modules/timer.dart';
import 'package:notch_app/planner/ctx.dart' show PlanTab, tabLook;
import 'package:notch_app/planner_window.dart';
import 'package:notch_app/settings/parts.dart';
import 'package:notch_app/settings_window.dart';
import 'package:notch_app/setup_window.dart';

import 'fake_bridge.dart';

void main() {
  late Directory tmp;
  late FakeBridge bridge;
  late App app;
  late List<MethodCall> calls;

  setUp(() {
    T.look('bezel', T.accents.first.$2);
    tmp = Directory.systemTemp.createTempSync('notch_settings');
    bridge = FakeBridge();
    app = App(bridge, tmp);
  });
  tearDown(() {
    T.look('bezel', T.accents.first.$2);
    tmp.deleteSync(recursive: true);
  });

  Map<String, Object?> state(String id) {
    bridge.calls.clear();
    app.openTool(id);
    app.onEvent('window', {'id': id, 'data': '{"hello":true}'});
    final d = bridge
        .argsOf('postWindow')
        .whereType<Map<dynamic, dynamic>>()
        .lastWhere((m) => m['id'] == id)['data'] as String;
    return (jsonDecode(d) as Map).cast<String, Object?>();
  }

  void command(Map<String, Object?> m, [String id = 'settings']) =>
      app.onEvent('window', {'id': id, 'data': jsonEncode(m)});

  Future<void> say(WidgetTester t, Map<String, Object?> m) => t
      .binding.defaultBinaryMessenger
      .handlePlatformMessage(
          'notch/window',
          const StandardMethodCodec()
              .encodeMethodCall(MethodCall('message', jsonEncode(m))),
          (_) {});

  Future<void> open(WidgetTester t, Widget w, Map<String, Object?> m,
      Size size) async {
    calls = [];
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('notch/window'), (c) async {
      calls.add(c);
      return null;
    });
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(w);
    await say(t, m);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  List<Map<dynamic, dynamic>> sent(String cmd) => [
        for (final c in calls)
          if (c.method == 'send')
            if (jsonDecode(c.arguments as String)
                case final Map<dynamic, dynamic> m when m['cmd'] == cmd)
              m,
      ];

  group('skins', () {
    test('five, each readable with every accent', () {
      expect(skins, hasLength(5));
      expect({for (final s in skins) s.id}, hasLength(5));
      for (final s in skins) {
        // Over the lightest or darkest wallpaper a skin can let through.
        for (final g in const [Color(0xFF000000), Color(0xFFFFFFFF)]) {
          final ground = Color.alphaBlend(s.smoke, g);
          final tile = Color.alphaBlend(s.raised, ground);
          expect(contrast(s.text, ground), greaterThan(4.5), reason: s.id);
          expect(contrast(s.text, tile), greaterThan(4.5), reason: s.id);
          expect(contrast(s.dim, ground), greaterThan(4.5), reason: s.id);
          expect(contrast(s.dim, tile), greaterThan(4.4), reason: s.id);
        }
        for (final (name, c) in T.accents) {
          T.look(s.id, c);
          expect(contrast(T.accent, s.smoke.withAlpha(255)), greaterThan(3),
              reason: '${s.id} $name');
          expect(contrast(T.ink, T.accent), greaterThan(4.5),
              reason: '${s.id} $name');
        }
      }
    });

    test('a look only changes when something did', () {
      expect(T.look('graphite', T.accents.first.$2), isTrue);
      expect(T.look('graphite', T.accents.first.$2), isFalse);
      expect(T.look('nonsense', T.accents.first.$2), isTrue);
      expect(T.skin.id, 'bezel');
    });
  });

  group('placement', () {
    test('the picker docks near an edge and floats elsewhere', () {
      const s = Size(440, 248);
      expect(DockPicker.spot(const Offset(220, 4), s).$1, 'top');
      expect(DockPicker.spot(const Offset(220, 4), s).$2, .5);
      expect(DockPicker.spot(const Offset(220, 244), s).$1, 'bottom');
      expect(DockPicker.spot(const Offset(3, 124), s).$1, 'left');
      expect(DockPicker.spot(const Offset(437, 124), s).$1, 'right');
      final f = DockPicker.spot(const Offset(110, 124), s);
      expect((f.$1, f.$3, f.$4), ('float', .25, .5));
      expect(DockPicker.spot(const Offset(0, 0), s).$2, 0);
    });

    test('the island stays inside its canvas on every edge', () {
      final p = PillController(bridge);
      addTearDown(p.dispose);
      final canvas = [
        for (final d in Dock.values)
          for (final at in const [0.0, 60.0, 360.0, 700.0]) (d, at),
      ];
      for (final (d, at) in canvas) {
        p.place(d, {'pivot': at, 'cross': 0.0, 'up': at > 400});
        for (final m in ['rest', 'peek', 'home', 'clipboard']) {
          switch (m) {
            case 'rest':
              p.collapse();
            case 'peek':
              p.hover(true);
            default:
              p.open(m);
          }
          final all = Rect.fromLTWH(0, 0, PillController.canvasW, p.canvasH);
          final b = p.bezel, t = p.trayRect;
          expect(all.contains(b.topLeft) && b.right <= all.right + .01, isTrue,
              reason: '$d $at $m $b');
          expect(b.bottom, lessThanOrEqualTo(all.bottom + .01));
          if (t != Rect.zero) {
            expect(t.top >= 0 && t.bottom <= all.bottom + .01, isTrue,
                reason: '$d $at $m tray $t');
            expect(t.overlaps(b), isFalse, reason: '$d $at $m');
          }
          if (d == Dock.bottom) expect(b.bottom, closeTo(p.canvasH, .01));
          if (d == Dock.right) {
            expect(b.right, closeTo(PillController.canvasW, .01));
          }
          p.hover(false);
        }
      }
    });

    for (final d in Dock.values) {
      testWidgets('the island draws on $d', (t) async {
        t.view.physicalSize = const Size(720, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(NotchApp(app));
        app.pill.place(d, {'pivot': 300.0, 'cross': 20.0});
        for (final f in <VoidCallback>[
          () {},
          () => app.pill.hover(true),
          () => app.pill.open('home'),
          () => app.pill.collapse(),
        ]) {
          f();
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 5));
      });
    }

    test('moving the notch is remembered, and settings move it', () {
      app.onEvent('moved', {'dock': 'left', 'along': .25, 'fx': .1, 'fy': .9});
      expect((app.config.dock, app.config.along), ('left', .25));
      bridge.calls.clear();
      command({'cmd': 'set', 'k': 'dock', 'v': 'bottom'});
      expect((bridge.argsOf('setDock').last! as Map)['dock'], 'bottom');
      bridge.calls.clear();
      command({'cmd': 'set', 'k': 'glow', 'v': 10});
      expect(bridge.argsOf('setDock'), isEmpty);
    });
  });

  group('settings', () {
    test('keep nonsense out of the file', () {
      final c = AppConfig.fromJson({
        'dock': 'corner',
        'pillW': 1e9,
        'pillH': 'x',
        'along': double.maxFinite,
        'motion': 4,
        'profiles': {'A.EXE': {'caps:v': 'ui:notes', 'x': 3}, 'b': 1},
        'off': ['caps:v', 2],
      });
      expect((c.dock, c.pillW, c.pillH, c.along, c.motion),
          ('top', 260, 28, 1.0, 'springy'));
      expect(c.profiles, {
        'a.exe': {'caps:v': 'ui:notes'}
      });
      expect(c.effectiveBindings.containsKey('caps:v'), isFalse);
      final again = AppConfig.fromJson(jsonDecode(jsonEncode(c.toJson())));
      expect(jsonEncode(again.toJson()), jsonEncode(c.toJson()));
    });

    test('commands change the config, and undo takes them back', () {
      command({'cmd': 'set', 'k': 'skin', 'v': 'warm'});
      expect((app.config.skin, T.skin.id), ('warm', 'warm'));
      command({'cmd': 'many', 'v': {'skin': 'glass', 'pillW': 180}});
      expect((app.config.skin, app.pill.rest.width), ('glass', 180));
      command({'cmd': 'toggle', 'k': 'noMenu', 'v': 'media', 'on': true});
      expect(app.menuPanels.any((p) => p.id == 'media'), isFalse);
      expect(app.visiblePanels.any((p) => p.id == 'media'), isTrue);
      command({'cmd': 'undo'});
      command({'cmd': 'undo'});
      expect(app.config.skin, 'warm');
      expect(app.config.noMenu, isEmpty);
      expect(T.skin.id, 'warm');
      command({'cmd': 'set', 'k': 'nonsense', 'v': 1});
      command({'cmd': 'tune', 'k': 'gesturePx', 'v': 60});
      expect(app.config.tuning['gesturePx'], 60);
      command({'cmd': 'resetAll'});
      expect((app.config.skin, app.config.setupDone), ('bezel', true));
    });

    test('bindings: change, switch off, per program, pause', () {
      Map<dynamic, dynamic> last() => bridge.argsOf('configure').last! as Map;
      command({'cmd': 'bind', 'k': 'gesture:L', 'v': 'ui:notes', 'profile': ''});
      expect((last()['bindings'] as Map)['gesture:L'], 'ui:notes');
      command({'cmd': 'toggle', 'k': 'off', 'v': 'gesture:L', 'on': true});
      expect((last()['bindings'] as Map).containsKey('gesture:L'), isFalse);
      command({'cmd': 'bind', 'k': 'gesture:L', 'v': null, 'profile': ''});
      expect((last()['bindings'] as Map)['gesture:L'], 'keys:alt+left');
      command({'cmd': 'profile', 'k': 'Figma.exe', 'v': 'figma.exe'});
      command({
        'cmd': 'bind',
        'k': 'caps:v',
        'v': 'keys:ctrl+d',
        'profile': 'figma.exe'
      });
      expect(last()['profiles'], {
        'figma.exe': {'caps:v': 'keys:ctrl+d'}
      });
      command({'cmd': 'pause', 'v': true});
      expect((last()['tuning'] as Map)['gestures'], false);
      command({'cmd': 'pause', 'v': false});
      expect((last()['tuning'] as Map)['gestures'], true);
      command({'cmd': 'profile', 'k': 'figma.exe', 'v': null});
      expect(app.config.profiles, isEmpty);
      command({'cmd': 'importBindings', 'v': {'gesture:U': 'sys:lock', 'x': 1}});
      expect(app.config.effectiveBindings['gesture:U'], 'sys:lock');
    });

    test('windows bindings can open, and the recorder hears triggers', () {
      app.onEvent('ui', {'id': 'win-settings'});
      expect((bridge.argsOf('openWindow').last! as Map)['id'], 'settings');
      state('settings');
      bridge.calls.clear();
      app.onEvent('trigger', {'id': 'gesture:UR'});
      final s = jsonDecode((bridge.argsOf('postWindow').last! as Map)['data']
          as String) as Map;
      expect((s['state'] as Map)['trigger'], 'gesture:UR');
      app.openSettingsWindow('bindings');
      command({'cmd': 'ready'});
      expect(
          bridge.argsOf('postWindow').any((m) =>
              m is Map && m['data'] == '{"section":"bindings"}'),
          isTrue);
    });

    test('every trigger and action has a name of its own', () {
      for (final e in defaultBindings.entries) {
        expect(triggerGroups, contains(triggerGroup(e.key)));
        expect(describeTrigger(e.key), isNot(e.key));
        expect(describeAction(e.value), isNot(contains(':')));
      }
      for (final a in actionChoices) {
        expect(describeAction(a), isNot(contains(':')), reason: a);
      }
      expect({for (final a in actionChoices) describeAction(a)},
          hasLength(actionChoices.length));
    });

    for (final size in const [Size(1080, 720), Size(720, 480)]) {
      testWidgets('every section lays out at $size', (t) async {
        final s = state('settings');
        await open(t, SettingsWindowApp(WindowLink()), s, size);
        for (final (id, _, _) in settingsSections) {
          await say(t, {'section': id});
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: id);
        }
        await t.pumpWidget(const SizedBox());
      });
    }

    for (final skin in skins) {
      testWidgets('appearance in ${skin.name}', (t) async {
        app.editConfig((c) => c.skin = skin.id);
        final s = state('settings');
        await open(
            t, SettingsWindowApp(WindowLink()), s, const Size(1080, 720));
        expect(T.skin.id, skin.id);
        await t.tap(find.byWidgetPredicate(
            (w) => w is SkinCard && w.skin.id == 'warm'));
        expect(sent('set').last, {'cmd': 'set', 'k': 'skin', 'v': 'warm'});
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 2));
      });
    }

    testWidgets('advanced settings wait behind Show advanced', (t) async {
      await open(t, SettingsWindowApp(WindowLink()), state('settings'),
          const Size(1080, 1400));
      expect(find.text('Glow'), findsNothing);
      await t.tap(find.text('Show advanced'));
      await t.pumpAndSettle();
      expect(find.text('Glow'), findsOneWidget);
      await say(t, {'section': 'place'}); // each section asks on its own
      await t.pumpAndSettle();
      expect(find.text('Corner radius'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    test('a profile keeps its look, features and Home layout', () async {
      command({'cmd': 'set', 'k': 'skin', 'v': 'warm'});
      await app.setModule(app.world, false);
      command({'cmd': 'useProfile', 'v': 'Vibe Coding'});
      expect(app.config.profile, 'Vibe Coding');
      expect(app.widgets.current, 'vibe');
      expect(app.config.skin, 'warm'); // a new profile starts as the last one
      command({'cmd': 'set', 'k': 'skin', 'v': 'terminal'});
      command({'cmd': 'module', 'k': 'world', 'v': true});
      command({'cmd': 'useProfile', 'v': 'Work'});
      expect((app.config.skin, T.skin.id), ('warm', 'warm'));
      expect(app.config.disabledModules, contains('world'));
      expect(app.widgets.current, 'work');
      command({'cmd': 'useProfile', 'v': 'Vibe Coding'});
      expect(app.config.skin, 'terminal');
      expect(app.config.disabledModules, isNot(contains('world')));
      final back = AppConfig.fromJson(jsonDecode(jsonEncode(app.config.toJson())));
      expect(back.kept['Work']?['skin'], 'warm');
    });

    testWidgets('a setting is found by name', (t) async {
      await open(t, SettingsWindowApp(WindowLink()), state('settings'),
          const Size(1080, 1400));
      await t.enterText(find.byType(TextField), 'full screen');
      await t.pump();
      await t.tap(find.text('Hide in full screen'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byWidgetPredicate(
          (w) => w is Sw && w.label == 'Hide in full screen'));
      await t.pump();
      await t.tap(find.byWidgetPredicate(
          (w) => w is Sw && w.label == 'Hide in full screen'));
      expect(sent('set').last['k'], 'hideFull');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a binding is recorded, and a clash is said', (t) async {
      final s = state('settings');
      await open(
          t, SettingsWindowApp(WindowLink()), s, const Size(1080, 720));
      await say(t, {'section': 'bindings'});
      await t.pumpAndSettle();
      await t.tap(findTip('New binding'));
      await t.pumpAndSettle();
      expect(sent('listen').last['v'], true);
      await say(t, {
        'state': {...s['state']! as Map, 'trigger': 'gesture:L'}
      });
      await t.pumpAndSettle();
      expect(find.text('Already used for: Back'), findsOneWidget);
      await t.tap(find.text('Choose'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'lock');
      await t.pump();
      await t.tap(find.text('Lock screen').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Replace it'));
      await t.pumpAndSettle();
      expect(sent('bind').last,
          {'cmd': 'bind', 'k': 'gesture:L', 'v': 'sys:lock', 'profile': ''});
      expect(sent('listen').last['v'], false);
      await t.pumpWidget(const SizedBox());
    });
  });

  group('setup', () {
    testWidgets('four steps, back, and done', (t) async {
      await open(t, SetupWindowApp(WindowLink()), state('setup'),
          const Size(760, 540));
      for (final title in const [
        'This is your notch',
        'Drag it where you like',
        'Turn on what you will use',
        'Try these now',
      ]) {
        expect(find.text(title), findsOneWidget);
        expect(t.takeException(), isNull);
        if (title != 'Try these now') {
          await t.tap(find.text('Next'));
          await t.pumpAndSettle();
        }
      }
      await t.tap(findTip('Back'));
      await t.pumpAndSettle();
      expect(find.text('Turn on what you will use'), findsOneWidget);
      await t.tap(find.text('Next'));
      await t.pumpAndSettle();
      await t.tap(find.text('Done'));
      expect(sent('finish'), hasLength(1));
      await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
      await t.pumpWidget(const SizedBox());
    });

    test('what was tried lights up, and finishing closes it', () {
      state('setup');
      app.onEvent('hover', {'inside': true});
      app.onEvent('ui', {'id': 'launcher'});
      expect((state('setup')['state']! as Map)['tried'],
          containsAll(['hover', 'palette']));
      command({'cmd': 'finish'}, 'setup');
      expect(app.config.setupDone, isTrue);
      expect(bridge.argsOf('closeWindow'), contains('setup'));
      app.pill.collapse();
    });
  });

  group('focus is put on record', () {
    test('finished, stopped early, and by stopwatch', () {
      var now = DateTime(2026, 11, 30, 9);
      final got = <(int, String, bool)>[];
      final m = TimerModule(bridge, onDone: (_) {}, now: () => now)
        ..onFocus = (_, min, title, item, watch) => got.add((min, item, watch));
      m.startFocus(const Duration(minutes: 25), title: 'A', item: 'a');
      now = now.add(const Duration(minutes: 10));
      m.pauseResume();
      now = now.add(const Duration(minutes: 30));
      m.pauseResume();
      now = now.add(const Duration(minutes: 5));
      m.stop();
      expect(got.single, (15, 'a', false));
      m.startFocus(const Duration(minutes: 25));
      now = now.add(const Duration(seconds: 20));
      m.stop(); // too short to count
      expect(got, hasLength(1));
      m.startStopwatch(title: 'B', item: 'b');
      now = now.add(const Duration(minutes: 7));
      m.stop();
      expect(got.last, (7, 'b', true));
      m.startStopwatch();
      now = now.add(const Duration(minutes: 7));
      m.stop(); // a bare stopwatch
      expect(got, hasLength(2));
      m.dispose();
    });

    test('commands of the planner window reach the timer', () async {
      await app.planner.enable();
      await app.notes.enable();
      app.planner.run({
        'op': 'put',
        'item': PlanItem(id: 'a', title: 'Draft').toJson(),
      });
      app.planner.openWindow();
      app.onEvent('window', {'id': 'planner', 'data': '{"hello":true}'});
      bridge.calls.clear();
      command({'cmd': 'focus', 'id': 'a', 'min': 15}, 'planner');
      expect((app.timer.label, app.timer.item), ('Draft', 'a'));
      expect(
          bridge.argsOf('postWindow').any(
              (m) => m is Map && '${m['data']}'.contains('"timer"')),
          isTrue);
      command({'cmd': 'stop'}, 'planner');
      expect(app.timer.active, isFalse);
      command({'cmd': 'open', 'url': 'file:///C:/x.exe'}, 'planner');
      expect(bridge.argsOf('open'), isEmpty);
      command({'cmd': 'keepNote', 'text': 'kept'}, 'planner');
      expect(app.notes.doc.notes.last.text, 'kept');
    });
  });

  group('planner views', () {
    final now = DateTime(2026, 11, 30, 13);
    final today = dayOf(now);
    PlannerDoc doc() => PlannerDoc()
      ..lists = [
        PlanList(id: 'w', name: 'Work with a long name', sections: [
          PlanSection('s', 'Doing'),
          PlanSection('r', 'Review'),
        ]),
      ]
      ..tags = [PlanTag('deep')]
      ..items = [
        for (var i = 0; i < 14; i++)
          PlanItem(
              id: 't$i',
              title: 'Task $i with a title that is rather long for a row',
              list: i.isEven ? 'w' : '',
              section: i % 4 == 0 ? 's' : '',
              parent: i == 3 ? 't1' : '',
              tags: {if (i % 3 == 0) 'deep'},
              priority: i % 4,
              desc: 'A note\n- [ ] one',
              day: i == 5 ? null : today + i - 3,
              start: i % 3 == 0 ? 540 + i * 30 : null),
        PlanItem(id: 'e', kind: PlanKind.event, title: 'Review', day: today, start: 600),
        PlanItem(id: 'h', kind: PlanKind.habit, title: 'Water', emoji: '💧', day: today - 20, repeat: Repeat.daily),
        PlanItem(id: 'c', kind: PlanKind.countdown, title: 'Trip', emoji: '🏝️', day: today + 40),
      ];

    for (final size in const [Size(1180, 760), Size(640, 420)]) {
      for (final s in ['bezel', 'warm', 'glass']) {
        testWidgets('every tab lays out at $size in $s', (t) async {
          await open(
              t,
              PlannerWindowApp(WindowLink(), now: () => now),
              {
                'doc': doc().toJson(),
                'look': {'skin': s, 'accent': 0xFFFF9F45, 'pace': 0},
              },
              size);
          for (final tab in PlanTab.values) {
            await t.tap(findTip(tabLook[tab]!.$2).first);
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: '$tab');
          }
          await say(t, {'tab': 'tasks', 'select': 't0'});
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 2));
        });
      }
    }

    test('the daily summary counts today', () {
      final d = doc();
      expect(d.countOf(const Scope('smart', 'today'), today), greaterThan(3));
    });
  });
}
