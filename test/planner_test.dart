import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'finders.dart';
import 'package:notch_app/core/store.dart';
import 'package:notch_app/core/ui.dart';
import 'package:notch_app/core/window_link.dart';
import 'package:notch_app/modules/launcher.dart';
import 'package:notch_app/modules/media.dart';
import 'package:notch_app/modules/planner.dart';
import 'package:notch_app/modules/planner_doc.dart';
import 'package:notch_app/modules/units.dart';
import 'package:notch_app/planner/ctx.dart';
import 'package:notch_app/planner_window.dart';

import 'fake_bridge.dart';

void main() {
  // A Monday.
  final now = DateTime(2026, 11, 30, 13, 20);
  final today = dayOf(now);
  PlanItem p(String s) => parsePlan(s, now);

  test('the ticking timer does not rebuild the whole planner', () {
    final x = PlanCtx(WindowLink(), () => now);
    var whole = 0, clock = 0;
    x.addListener(() => whole++);
    x.clock.addListener(() => clock++);
    x.onMessage({'timer': {'active': true, 'display': '24:59'}});
    expect((whole, clock), (0, 1));
    expect(x.timer['display'], '24:59');
    x.onMessage({'doc': PlannerDoc().toJson(), 'timer': {'active': false}});
    expect((whole, clock), (1, 2));
  });

  group('quick add', () {
    test('days and times', () {
      final cases = <String, (String, int?, int?)>{
        'Dentist fri 3pm': ('Dentist', today + 4, 15 * 60),
        'Call mum tomorrow 18:30': ('Call mum', today + 1, 18 * 60 + 30),
        'Lunch with Sam today at 12:15pm': ('Lunch with Sam', today, 735),
        'Review monday': ('Review', today, null),
        'Review next monday': ('Review', today + 7, null),
        'Party 5 dec 8pm': ('Party', today + 5, 20 * 60),
        'Tax papers 2 jan': ('Tax papers', today + 33, null),
        'Retro in 2 weeks 10am': ('Retro', today + 14, 600),
        'Back up photos': ('Back up photos', null, null),
        'Pick up parcel 5pm': ('Pick up parcel', today, 17 * 60),
        'Stand up 9am': ('Stand up', today + 1, 9 * 60),
        'Monthly sunscreen order': ('Monthly sunscreen order', null, null),
        'Film tonight': ('Film', today, 20 * 60),
        'Midnight 12am': ('Midnight', today + 1, 0),
        'Meet 25:00': ('Meet 25:00', null, null),
      };
      cases.forEach((s, want) {
        final i = p(s);
        expect((i.title, i.day, i.start), want, reason: s);
      });
    });

    test('length, repeat, kind and emoji', () {
      expect(p('Workshop thu 10am for 3h').len, 180);
      expect(p('Call for 20 min fri 9am').len, 20);
      final gym = p('Gym every weekday 7am');
      expect((gym.repeat, gym.kind), (Repeat.weekdays, PlanKind.habit));
      expect(p('Standup every mon 9:30').repeat, Repeat.weekly);
      expect(p('Out of office fri').kind, PlanKind.ooo);
      expect(p('Out of office fri 9am').start, isNull);
      expect(p('Deep work tomorrow 9am').kind, PlanKind.focus);
      expect(p('🚀 Launch fri').emoji, '🚀');
      expect(p('🚀 Launch fri').title, 'Launch');
      expect(p('Dentist fri 3pm').bell, 10);
      expect(p('').title, 'Task');
    });
  });

  group('repeats', () {
    test('which days', () {
      final w = PlanItem(id: 'a', day: today, repeat: Repeat.weekdays);
      expect([for (var d = today - 1; d < today + 7; d++) w.on(d)],
          [false, true, true, true, true, true, false, false]);
      final k = PlanItem(id: 'b', day: today, repeat: Repeat.weekly);
      expect([k.on(today + 7), k.on(today + 8)], [true, false]);
    });

    test('streak skips days that do not count and survives today', () {
      final i = PlanItem(
          id: 'a', day: today - 10, repeat: Repeat.weekdays,
          done: {today - 3, today - 4, today - 5});
      expect(i.streak(today), 3); // Wed to Fri, over a weekend
      i.done.add(today);
      expect(i.streak(today), 4);
      i.done.remove(today - 4);
      expect(i.streak(today), 2);
    });
  });

  test('operations, round trip and damaged files', () {
    final d = PlannerDoc();
    expect(d.apply({'op': 'put', 'item': p('Dentist fri 3pm').toJson()}), isTrue);
    final id = d.items.single.id;
    d.apply({'op': 'move', 'id': id, 'day': today, 'start': 601, 'len': 5});
    expect((d.items.single.day, d.items.single.start, d.items.single.len),
        (today, 601, 15));
    d.apply({'op': 'set', 'id': id, 'kind': 'focus', 'bell': 7});
    expect((d.items.single.kind, d.items.single.bell), (PlanKind.focus, 10));
    d.apply({'op': 'tick', 'id': id, 'day': today});
    final back = PlannerDoc.fromJson(jsonDecode(jsonEncode(d.toJson())));
    expect(jsonEncode(back.toJson()), jsonEncode(d.toJson()));
    expect(d.apply({'op': 'move', 'id': 'zz'}), isFalse);
    expect(d.apply({'op': 'put', 'item': 4}), isFalse);
    expect(PlannerDoc.fromJson({'items': [1, {'id': 'x', 'start': -5, 'len': 1e9}]})
        .items.single.len, 1440);
    // Dragging one showing of a repeating item changes its time only.
    final r = PlanItem(id: 'r', day: today, start: 540, repeat: Repeat.daily);
    d.apply({'op': 'put', 'item': r.toJson()});
    d.apply({'op': 'move', 'id': 'r', 'day': today + 3, 'start': 600});
    expect((d.byId('r')!.day, d.byId('r')!.start), (today, 600));
  });

  test('lanes keep overlapping items apart', () {
    PlanItem at(String id, int s, int len) =>
        PlanItem(id: id, day: today, start: s, len: len);
    final a = at('a', 540, 120), b = at('b', 570, 30), c = at('c', 600, 60);
    final z = at('z', 700, 60);
    final l = lanes([z, c, b, a]);
    expect(l[a], (0, 2));
    expect(l[b], (1, 2));
    expect(l[c], (1, 2));
    expect(l[z], (0, 1));
  });

  test('next skips what is done or over, and keeps what is on', () {
    final d = PlannerDoc()
      ..items = [
        PlanItem(id: 'over', day: today, start: 540),
        PlanItem(id: 'on', day: today, start: 780),
        PlanItem(id: 'done', day: today, start: 900, done: {today}),
        PlanItem(id: 'soon', day: today, start: 960),
        PlanItem(id: 'allday', day: today),
        PlanItem(id: 'later', day: today + 2, start: 600),
      ];
    expect(d.next(now).map((u) => u.item.id), ['on', 'soon', 'later']);
  });

  group('reminders', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('notch_plan'));
    tearDown(() => tmp.deleteSync(recursive: true));

    void withModule(
        void Function(FakeAsync t, PlannerModule m, List<String> rang,
                void Function(Duration) jump)
            body) {
      fakeAsync((t) {
        var skew = Duration.zero;
        final rang = <String>[];
        final m = PlannerModule(
            FakeBridge(), JsonStore(File('${tmp.path}/p.json')),
            now: () => now.add(t.elapsed + skew),
            onBell: (u) => rang.add(u.item.id));
        m.enable();
        // File reads do not run in fake time; enable's tail is replaced here.
        t.flushMicrotasks();
        body(t, m, rang, (d) => skew += d);
        m.dispose();
      });
    }

    test('ring on time, once, and stop when ticked', () async {
      withModule((t, m, rang, jump) {
        m.ready(now);
        m.run({
          'op': 'put',
          'item': PlanItem(id: 'a', day: today, start: 840, bell: 10).toJson()
        });
        m.run({
          'op': 'put',
          'item': PlanItem(id: 'b', day: today, start: 840, bell: 10).toJson()
        });
        m.run({
          'op': 'put',
          'item': PlanItem(id: 'c', day: today, start: 900, bell: 10).toJson()
        });
        t.elapse(const Duration(minutes: 29));
        expect(rang, isEmpty);
        t.elapse(const Duration(minutes: 2));
        expect(rang..sort(), ['a', 'b']);
        m.run({'op': 'tick', 'id': 'c', 'day': today});
        t.elapse(const Duration(hours: 3));
        expect(rang, hasLength(2));
      });
    });

    test('waking late drops what is over but keeps what is on', () {
      withModule((t, m, rang, jump) {
        m.ready(now);
        m.run({
          'op': 'put',
          'item': PlanItem(id: 'over', day: today, start: 840, len: 30, bell: 5)
              .toJson()
        });
        m.run({
          'op': 'put',
          'item': PlanItem(id: 'on', day: today, start: 1020, len: 60, bell: 5)
              .toJson()
        });
        jump(const Duration(hours: 4)); // asleep until 17:20
        t.elapse(const Duration(hours: 1));
        expect(rang, ['on']);
      });
    });
  });

  test('units', () {
    String c(String q) {
      final u = convert(q);
      return u == null ? '-' : '${tidy(u.to)} ${u.toUnit}';
    }

    expect(c('12 in to cm'), '30.48 cm');
    expect(c('72f c'), '22.2222 °C');
    expect(c('100 c to f'), '212 °F');
    expect(c('0 c k'), '273.15 K');
    expect(c('5 gb mb'), '5000 MB');
    expect(c('1 mi in km'), '1.60934 km');
    expect(c('90 min to h'), '1.5 h');
    expect(c('3 cups ml'), '709.765 ml');
    expect(c('5 kg to km'), '-');
    expect(c('12 in to in'), '-');
    expect(c('hello world'), '-');
    expect(launcherResults('12 in to cm', const []).first.command, 'copy:30.48');
    expect(launcherResults('6*7', const []).first.command, 'copy:42');
  });

  test('media position follows the clock and seeks', () async {
    final b = FakeBridge();
    final m = MediaModule(b);
    await m.enable();
    m.onEvent('media', {
      'title': 'T', 'artist': '', 'playing': false, 'canSeek': true, //
      'position': 5000, 'duration': 60000,
      'art': Uint8List.fromList([1, 2]),
    });
    expect(m.position.inSeconds, 5);
    expect(m.art, hasLength(2));
    m.onEvent('media', {'title': 'T', 'playing': false, 'canSeek': true, 'duration': 60000});
    expect(m.art, hasLength(2));
    m.seek(const Duration(seconds: 90));
    expect(b.argsOf('mediaSeek').last, 60000);
    m.onEvent('media', const {});
    expect((m.art, m.has), (null, false));
    m.dispose();
  });

  group('window', () {
    late List<Object?> ops;
    Future<void> open(WidgetTester t, PlannerDoc doc,
        {Size size = const Size(1080, 720)}) async {
      ops = [];
      const ch = MethodChannel('notch/window');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
        if (c.method == 'send') {
          final m = jsonDecode(c.arguments as String) as Map;
          if (m['op'] != null) ops.add(m['op']);
        }
        return null;
      });
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(PlannerWindowApp(WindowLink(), now: () => now));
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          'notch/window',
          const StandardMethodCodec().encodeMethodCall(
              MethodCall('message', jsonEncode({'doc': doc.toJson()}))),
          (_) {});
      await t.pumpAndSettle();
    }

    PlannerDoc sample() => PlannerDoc()
      ..items = [
        PlanItem(id: 'a', kind: PlanKind.event, title: 'Design review', emoji: '🎨', day: today, start: 630),
        PlanItem(id: 'b', title: 'Overlap', emoji: '🎯', day: today, start: 645, len: 30),
        PlanItem(id: 'h', kind: PlanKind.habit, title: 'Water', emoji: '💧', day: today - 9, repeat: Repeat.daily),
        PlanItem(id: 'o', kind: PlanKind.ooo, title: 'Lisbon', emoji: '🌴', day: today + 1),
        PlanItem(id: 't', title: 'Reply to Sam', emoji: '💬'),
        for (var i = 0; i < 7; i++)
          PlanItem(id: 'x$i', title: 'Busy day number $i with a long name', emoji: '✨', day: today + 2),
      ];

    for (final size in [const Size(1080, 720), const Size(620, 400)]) {
      testWidgets('every view lays out at $size', (t) async {
        await open(t, sample(), size: size);
        for (final v in ['Day', 'Days', 'Week', 'Month', 'Year']) {
          await t.tap(findTip(v));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: v);
        }
        await t.pumpWidget(const SizedBox());
      });
    }

    testWidgets('typing adds, and opens the editor', (t) async {
      await open(t, sample());
      await t.enterText(find.byType(TextField), 'Dentist fri 3pm');
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      final op = ops.last! as Map;
      expect(op['op'], 'put');
      expect((op['item'] as Map)['title'], 'Dentist');
      expect(find.byType(PlanEditor), findsOneWidget);
      await t.tap(findTip('Close'));
      await t.pumpAndSettle();
      expect(find.byType(PlanEditor), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('dragging a block moves it by quarter hours and days',
        (t) async {
      await open(t, sample());
      final at = t.getCenter(find.text('🎨 Design review'));
      final col = (1080 - 40 - 44) / 4;
      final g = await t.startGesture(at, kind: PointerDeviceKind.mouse);
      await g.moveBy(const Offset(0, 20));
      await g.moveBy(Offset(col, 28 + 2));
      await g.up();
      await t.pumpAndSettle();
      final op = ops.last! as Map;
      expect((op['op'], op['id'], op['day']), ('move', 'a', today + 1));
      expect((op['start'] as int) > 630, isTrue);
      expect((op['start'] as int) % 15, 0);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('habit ticks, delete undoes, filters hide', (t) async {
      await open(t, sample());
      await t.tap(find.text('💧').first);
      await t.pumpAndSettle();
      expect(ops.last, {'op': 'tick', 'id': 'h', 'day': today});
      await t.tap(find.text('🎨 Design review'));
      await t.pumpAndSettle();
      await t.tap(findTip('Delete'));
      await t.pumpAndSettle();
      expect(find.text('🎨 Design review'), findsNothing);
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(find.text('🎨 Design review'), findsOneWidget);
      await t.tap(findTip('Hide event'));
      await t.pumpAndSettle();
      expect(find.text('🎨 Design review'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a tray item can be dropped on an hour', (t) async {
      await open(t, sample());
      final from = t.getCenter(find.text('💬 Reply to Sam'));
      final g = await t.startGesture(from);
      await g.moveBy(const Offset(0, -30));
      await t.pump();
      await g.moveTo(const Offset(150, 400));
      await t.pump();
      await g.up();
      await t.pumpAndSettle();
      final op = ops.last! as Map;
      expect((op['op'], op['id'], op['day']), ('move', 't', today));
      expect(op['start'], isA<int>());
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('keys change the view only outside text', (t) async {
      await open(t, sample());
      await t.sendKeyEvent(LogicalKeyboardKey.digit4, character: '4');
      await t.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      await t.tap(find.byType(TextField));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
      await t.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('ticking digits never change width', (t) async {
    double w(String s) {
      return t.getSize(find.byType(Ticking)).width;
    }

    final seen = <double>{};
    for (final s in ['11:11', '08:48', '23:59']) {
      await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr, child: Center(child: Ticking(s, 20))));
      seen.add(w(s));
    }
    expect(seen, hasLength(1));
  });
}
