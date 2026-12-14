// ignore_for_file: avoid_print
// Draws the planner, settings, setup and the island on every edge to
// build/renders, without touching the desktop:
//   flutter test --update-goldens tool/render_test.dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/core/pill.dart';
import 'package:notch_app/core/window_link.dart';
import 'package:notch_app/main.dart';
import 'package:notch_app/modules/planner_doc.dart';
import 'package:notch_app/planner/ctx.dart' show PlanTab, tabLook;
import 'package:notch_app/planner_window.dart';
import 'package:notch_app/editor_window.dart';
import 'package:notch_app/settings_window.dart';
import 'package:notch_app/setup_window.dart';
import '../test/fake_bridge.dart';
import '../test/finders.dart';

Future<void> font(String fam, List<String> paths) async {
  final l = FontLoader(fam);
  for (final p in paths) { l.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync()))); }
  await l.load();
}
final out = '${Directory.current.path}/build/renders';

void main() {
  setUpAll(() async {
    await font('Instrument Sans', ['assets/fonts/InstrumentSans.ttf']);
    await font('Segoe UI Emoji', [r'C:\Windows\Fonts\seguiemj.ttf']);
    await font('Saira Semi Condensed', [for (final w in ['Light', 'Regular', 'Medium']) 'assets/fonts/SairaSemiCondensed-$w.ttf']);
  });
  final now = DateTime(2026, 11, 30, 10, 20);
  final t0 = dayOf(now);
  PlannerDoc doc() {
    PlanItem p(String id, String title, {int? day, int? start, int len = 60, String list = '', String section = '', int pri = 0, Set<String> tags = const {}, PlanKind kind = PlanKind.task, String emoji = '', String parent = '', String desc = '', List<CheckItem>? checks, int days = 1, Rule? rule, List<int>? bells}) =>
        PlanItem(id: id, title: title, day: day, start: start, len: len, list: list, section: section, priority: pri, tags: {...tags}, kind: kind, emoji: emoji, parent: parent, desc: desc, days: days, bells: bells ?? []);
    final d = PlannerDoc()
      ..lists = [
        PlanList(id: 'w', name: 'Work', emoji: '💼', hue: 1, sections: [PlanSection('s', 'This sprint'), PlanSection('r', 'In review')]),
        PlanList(id: 'h', name: 'Home', emoji: '🏡', hue: 3),
        PlanList(id: 'g', name: 'Groceries', emoji: '🥕', hue: 2),
      ]
      ..tags = [PlanTag('deep', hue: 4), PlanTag('calls', hue: 6)]
      ..items = [
        p('1', 'Write the launch post', day: t0, start: 660, list: 'w', section: 's', pri: 3, tags: {'deep'}, emoji: '✍️', desc: 'Two screenshots, one short clip.', bells: [10]),
        p('2', 'Collect quotes', parent: '1', list: 'w', section: 's'),
        p('3', 'Pick the screenshots', parent: '1', list: 'w', section: 's', pri: 1),
        p('4', 'Send invoice', day: t0 - 2, list: 'w', section: 'r', pri: 2),
        p('5', 'Call the landlord', day: t0, start: 930, list: 'h', tags: {'calls'}),
        p('6', 'Book the dentist', day: t0 + 1, list: 'h'),
        p('7', 'Oat milk, rice, lemons', list: 'g'),
        p('8', 'Plan the trip', day: t0 + 4, list: 'h', pri: 1, emoji: '🗺️'),
        p('9', 'Quarterly review notes', day: t0 + 2, list: 'w', section: 's', pri: 2, days: 3),
        p('e', 'Design review', day: t0, start: 690, len: 45, kind: PlanKind.event, emoji: '🎨', list: 'w'),
        p('f', 'Lunch with Sam', day: t0 + 1, start: 750, kind: PlanKind.event, emoji: '🍜'),
        p('o', 'Lisbon', day: t0 + 5, days: 3, kind: PlanKind.ooo, emoji: '🌴'),
        p('c', 'Trip to Lisbon', day: t0 + 41, kind: PlanKind.countdown, emoji: '✈️'),
        p('c2', 'Started running', day: t0 - 100, kind: PlanKind.countdown, emoji: '🏃'),
        PlanItem(id: 'h1', kind: PlanKind.habit, title: 'Water', emoji: '💧', day: t0 - 30, repeat: Repeat.daily, done: {for (var k = 1; k < 26; k++) if (k % 5 != 0) t0 - k}),
        PlanItem(id: 'h2', kind: PlanKind.habit, title: 'Read 20 pages', emoji: '📚', day: t0 - 30, repeat: Repeat.daily, done: {for (var k = 0; k < 12; k++) t0 - k * 2}),
        for (var k = 0; k < 14; k++) PlanItem(id: 'd$k', title: 'Done thing $k', day: t0 - k, list: k.isEven ? 'w' : 'h', doneAt: now.subtract(Duration(days: k)).millisecondsSinceEpoch),
      ]
      ..focus = [for (var k = 0; k < 18; k++) FocusRecord(id: 'f$k', start: now.subtract(Duration(days: k ~/ 2, hours: k % 5)).millisecondsSinceEpoch, minutes: 20 + (k * 13) % 50, item: k.isEven ? '1' : '9', title: 'Write the launch post', watch: false)];
    return d;
  }

  Future<void> say(WidgetTester t, Map<String, Object?> m) => t.binding.defaultBinaryMessenger.handlePlatformMessage('notch/window', const StandardMethodCodec().encodeMethodCall(MethodCall('message', jsonEncode(m))), (_) {});
  Future<void> win(WidgetTester t, Widget w, Map<String, Object?> m, Size size, String name, {Future<void> Function()? then}) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('notch/window'), (c) async => null);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(child: w));
    await say(t, m);
    await t.pumpAndSettle();
    if (then != null) { try { await then(); } catch (e) { print('AFTER $name $e'); } await t.pumpAndSettle(); }
    final e = t.takeException();
    if (e != null) print('EXC $name ${'$e'.split('\n').first}');
    await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('$out/$name.png'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  }

  Map<String, Object?> look(String s) => {'skin': s, 'accent': 0xFFFF9F45, 'pace': 0};
  final skinOf = {'tasks': 'bezel', 'calendar': 'graphite', 'matrix': 'glass', 'habits': 'warm', 'focus': 'day', 'counts': 'bezel', 'stats': 'warm'};
  for (final tab in PlanTab.values) {
    testWidgets('plan ${tab.name}', (t) => win(t, PlannerWindowApp(WindowLink(), now: () => now), {'doc': doc().toJson(), 'look': look(skinOf[tab.name]!)}, const Size(1180, 760), 'plan_${tab.name}', then: () async {
      await t.tap(findTip(tabLook[tab]!.$2).first);
      await t.pumpAndSettle();
      if (tab == PlanTab.tasks) { await say(t, {'tab': 'tasks', 'select': '1'}); }
    }));
  }
  for (final s in ['warm', 'glass', 'graphite']) {
    testWidgets('plan tasks $s', (t) => win(t, PlannerWindowApp(WindowLink(), now: () => now), {'doc': doc().toJson(), 'look': look(s), 'tab': 'tasks', 'select': '1'}, const Size(1180, 760), 'plan_tasks_$s'));
  }

  App make() => App(FakeBridge(), Directory.systemTemp.createTempSync('look'));
  Map<String, Object?> state(App a, FakeBridge b, String id) {
    a.openTool(id);
    a.onEvent('window', {'id': id, 'data': '{"hello":true}'});
    return (jsonDecode(b.argsOf('postWindow').whereType<Map>().lastWhere((m) => m['id'] == id)['data'] as String) as Map).cast<String, Object?>();
  }
  for (final (i, (id, _, _)) in settingsSections.indexed) {
    testWidgets('set $id', (t) async {
      final a = make();
      a.editConfig((c) => c..skin = ['bezel', 'graphite', 'warm', 'glass', 'terminal'][i % 5]..dock = i == 1 ? 'left' : 'top'..profiles['figma.exe'] = {'caps:v': 'keys:ctrl+d'});
      final s = state(a, a.bridge as FakeBridge, 'settings');
      await win(t, SettingsWindowApp(WindowLink()), {...s, 'section': id}, const Size(1080, 720), 'set_$id');
    });
  }
  testWidgets('recorder', (t) async {
    final a = make();
    final s = state(a, a.bridge as FakeBridge, 'settings');
    await win(t, SettingsWindowApp(WindowLink()), {...s, 'section': 'bindings'}, const Size(1080, 720), 'recorder', then: () async {
      await t.tap(findTip('New binding'));
      await t.pumpAndSettle();
      await say(t, {'state': {...s['state']! as Map, 'trigger': 'gesture:D'}});
      await t.pumpAndSettle();
    });
  });
  for (var k = 0; k < 4; k++) {
    testWidgets('setup $k', (t) async {
      final a = make();
      final s = state(a, a.bridge as FakeBridge, 'setup');
      await win(t, SetupWindowApp(WindowLink()), s, const Size(760, 540), 'setup_$k', then: () async {
        for (var j = 0; j < k; j++) { await t.tap(find.text('Next')); await t.pumpAndSettle(); }
      });
    });
  }
  for (final (d, skin) in [(Dock.top, 'bezel'), (Dock.bottom, 'graphite'), (Dock.left, 'bezel'), (Dock.right, 'warm'), (Dock.float, 'glass'), (Dock.float, 'terminal'), (Dock.top, 'warm'), (Dock.left, 'day')]) {
    for (final m in ['rest', 'peek', 'home', 'apps', if (d == Dock.left || d == Dock.right) ...['media', 'world', 'timer', 'clipboard', 'notes', 'prompter']]) {
      testWidgets('dock ${d.name} $skin $m', (t) async {
        late App a;
        final b = FakeBridge()..replies.addAll({'stats': {'cpu': 12.0, 'ramUsed': 6.9e9, 'ramTotal': 8.2e9, 'battery': 80, 'charging': false}, 'audioState': {'volume': .48, 'muted': false, 'micMuted': false}});
        await t.runAsync(() async { a = App(b, Directory.systemTemp.createTempSync('look')); for (final m in [a.media, a.timer, a.planner, a.widgets, a.notes]) { await m.enable(); } });
        a.editConfig((c) => c.skin = skin);
        a.onEvent('media', {'title': 'Night Drive', 'artist': 'Sample artist', 'album': 'Roads', 'app': 'Player', 'playing': m != 'rest' || d == Dock.float, 'canSeek': true, 'position': 128000, 'duration': 237000});
        t.view.physicalSize = Size(PillController.canvasW, d == Dock.left || d == Dock.right ? 640 : 560);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(RepaintBoundary(child: ColoredBox(color: const Color(0xFF56708C), child: NotchApp(a))));
        a.pill.place(d, {'pivot': d == Dock.left || d == Dock.right ? 320.0 : 360.0, 'cross': d == Dock.float ? 20.0 : 0.0});
        if (m == 'peek') a.pill.hover(true);
        if (m == 'home') a.pill.open('home');
        if (m == 'apps') a.pill.open('more');
        if (!const {'rest', 'peek', 'home', 'apps'}.contains(m)) a.pill.open(m);
        await t.pump(); await t.pump(const Duration(milliseconds: 500)); await t.pump(const Duration(milliseconds: 400));
        final e = t.takeException();
        if (e != null) print('EXC $d $skin $m ${'$e'.split('\n').first}');
        await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('$out/dock_${d.name}_${skin}_$m.png'));
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 6));
      });
    }
  }
  for (final s in ['bezel', 'day']) {
    testWidgets('editor $s', (t) => win(t, EditorWindowApp(WindowLink()), {
          'look': look(s),
          'state': {
            'root': r'C:\Users\you\Documents\Notchy App - Profiles\Work', 'profile': 'Work', 'profiles': ['Personal', 'Work'],
            'tree': [
              {'p': 'Journal', 'd': true, 'n': 0}, {'p': 'Projects', 'd': true, 'n': 0},
              {'p': r'Projects\Launch plan.md', 'd': false, 'n': 1}, {'p': r'Projects\Brief.pdf', 'd': false, 'n': 1},
              {'p': r'Projects\cover.png', 'd': false, 'n': 1}, {'p': 'Reading list.md', 'd': false, 'n': 0},
            ],
            'tabs': [r'Projects\Launch plan.md', 'Reading list.md'], 'active': r'Projects\Launch plan.md', 'rev': 1,
            'text': '# Launch plan\n#launch #q1\n\nThe beta goes to two customers first. The [[Brief]] has the story.\n\n## Timeline\n- [x] Freeze the feature list\n- [ ] **Ship the beta** on ==Friday==\n- [ ] Collect feedback from [[Priya]]\n\n> Keep the first version small enough to explain in one sentence.\n\n## Risks\nMemory per window.',
            'kind': 'md', 'abs': '', 'results': [], 'backlinks': [r'Meetings\Weekly sync.md'],
          },
        }, const Size(1180, 760), 'editor_$s'));
  }
}
