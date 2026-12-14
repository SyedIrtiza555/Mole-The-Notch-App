import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'finders.dart';
import 'package:notch_app/calendars_window.dart';
import 'package:notch_app/core/window_host.dart';
import 'package:notch_app/core/window_link.dart';
import 'package:notch_app/modules/call_helper.dart';
import 'package:notch_app/modules/groq.dart';
import 'package:notch_app/modules/planner_doc.dart';
import 'package:notch_app/modules/voice.dart';
import 'package:notch_app/planner_window.dart';
import 'package:notch_app/core/ui.dart' show dragDevices, wordCount;
import 'package:notch_app/teleprompter_window.dart';

import 'fake_bridge.dart';
import 'groq_test.dart' show FakeNet, chat;

class _FakeSpeaker implements Speaker {
  final said = <String>[];
  int pos = 0;
  bool done = false;
  @override
  Future<bool> say(String text) async {
    said.add(text);
    pos = 0;
    done = false;
    return true;
  }

  @override
  Future<void> hush() async => done = true;
  @override
  Future<int> at() async => done ? -1 : pos;
}

class _FakeVoice implements Voice {
  void Function(String, bool)? onHeard;
  bool listening = false, works = true;

  @override
  Future<bool> listen(void Function(String, bool) f) async {
    onHeard = f;
    return listening = works;
  }

  @override
  Future<void> stopListening() async => listening = false;
}

void main() {
  late List<MethodCall> calls;
  late Map<String, Object?> replies;
  const channel = MethodChannel('notch/window');

  Future<void> say(WidgetTester t, String method, Object? arg) => t
      .binding.defaultBinaryMessenger
      .handlePlatformMessage('notch/window',
          const StandardMethodCodec().encodeMethodCall(MethodCall(method, arg)),
          (_) {});

  Future<void> open(WidgetTester t, Widget Function(WindowLink l) build,
      Map<String, Object?> message, Size size) async {
    calls = [];
    replies = {};
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (c) async {
      calls.add(c);
      return replies[c.method];
    });
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(build(WindowLink()));
    await say(t, 'message', jsonEncode(message));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  List<Object?> sent(String cmd) => [
        for (final c in calls)
          if (c.method == 'send')
            if (jsonDecode(c.arguments as String) case final Map<dynamic, dynamic> m
                when m['cmd'] == cmd)
              m,
      ];

  Map<String, Object?> cals({String error = ''}) => {
        'cals': [
          PlanCal(
                  id: 'f1',
                  name: 'A calendar with a very long name indeed, really',
                  kind: CalKind.file,
                  source: 'a.ics')
              .toJson(),
          PlanCal(id: 'l1', name: 'Team', kind: CalKind.link, error: 'No connection.')
              .toJson(),
        ],
        'lists': [PlanList(id: 'c1', name: 'Side project').toJson()],
        'counts': {'': 3, 'habits': 1},
        'hidden': <String>[],
        'busy': false,
        'error': error,
      };

  testWidgets('calendars fit the smallest window and answer', (t) async {
    await open(t, CalendarsWindowApp.new,
        {'state': cals(error: 'That file could not be read.')}, const Size(520, 440));
    expect(find.text('That file could not be read.'), findsOneWidget);
    await t.tap(findTip('Sync now'));
    expect(sent('sync'), hasLength(1));
    await say(t, 'drop', [r'C:\a.ics', r'C:\b.txt']);
    expect(sent('file'), [
      {'cmd': 'file', 'path': r'C:\a.ics'}
    ]);
    await t.tap(findTip('Subscribe to a link'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'https://x.test/a.ics');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(sent('link'), [
      {'cmd': 'link', 'value': 'https://x.test/a.ics'}
    ]);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('only a file calendar can become mine', (t) async {
    await open(t, CalendarsWindowApp.new, {'state': cals()}, const Size(760, 640));
    expect(findTip('Move into Personal, so it can change'), findsOneWidget);
    expect(findTip('Remove Inbox'), findsNothing);
    await t.tap(findTip('Remove Team'));
    expect(sent('remove'), [
      {'cmd': 'remove', 'id': 'l1'}
    ]);
    await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
    await t.pumpWidget(const SizedBox());
  });

  group('teleprompter', () {
    final script = {
      'text': List.filled(80, 'one two three four').join(' '),
      'wpm': 120,
    };

    test('words a minute set the speed', () {
      expect(promptSpeed(words: 100, height: 1000, perMinute: 100), closeTo(16.67, .01));
      expect(promptSpeed(words: 0, height: 1000, perMinute: 100), 0);
      expect(wordCount('  one  two\nthree '), 3);
    });

    testWidgets('moves, waits while the pointer is on it, and ends', (t) async {
      await open(t, TeleprompterApp.new, {'state': script}, const Size(420, 260));
      double at() => Scrollable.of(t.element(find.textContaining('one two').last))
          .position
          .pixels;
      await t.tap(findTip('Start scrolling'));
      await t.pump();
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final moved = at();
      expect(moved, greaterThan(10));
      final g = await t.createGesture(kind: PointerDeviceKind.mouse);
      await g.addPointer(location: Offset.zero);
      await g.moveTo(t.getCenter(find.byType(ListView)));
      await t.pump();
      final held = at();
      await t.pump(const Duration(seconds: 2));
      expect(at(), held);
      await g.moveTo(const Offset(5, 5));
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      await t.pump(const Duration(milliseconds: 200));
      expect(at(), greaterThan(held));
      // Runs to the end and stops asking for frames.
      for (var i = 0; i < 900 && t.binding.hasScheduledFrame; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(findTip('Start scrolling'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('starts hidden from screen sharing and remembers choices',
        (t) async {
      await open(t, TeleprompterApp.new, {'state': script}, const Size(680, 380));
      expect(calls.where((c) => c.method == 'hideFromCapture').single.arguments,
          true);
      await t.tap(findTip('Faster'));
      expect((sent('save').last! as Map)['wpm'], 130);
      await t.tap(findTip('Options'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('follows the voice down the script and stops listening', (t) async {
      final v = _FakeVoice();
      await open(t, (l) => TeleprompterApp(l, voice: v),
          {'state': {'text': List.generate(300, (i) => 'w$i').join(' ')}},
          const Size(420, 260));
      double at() => Scrollable.of(t.element(find.textContaining('w1 ').last))
          .position
          .pixels;
      await t.tap(findTip('Follow my voice'));
      await t.pump();
      expect(v.onHeard, isNotNull);
      v.onHeard!(List.generate(150, (i) => 'w$i').join(' '), false);
      await t.pumpAndSettle();
      expect(at(), greaterThan(100));
      await t.tap(findTip('Stop following my voice'));
      await t.pump();
      expect(v.listening, isFalse);
      await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a PC without a speech recognizer says what to do', (t) async {
      final v = _FakeVoice()..works = false;
      await open(t, (l) => TeleprompterApp(l, voice: v), {'state': script},
          const Size(680, 380));
      await t.tap(findTip('Follow my voice'));
      await t.pumpAndSettle();
      // In sight, not tucked in Options.
      expect(find.textContaining('Add a free Groq key in Options'), findsOneWidget);
      expect(findTip('Follow my voice'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('reads aloud without the marks, and the text keeps up',
        (t) async {
      final sp = _FakeSpeaker();
      final text = '# Title\n\n**Bold** words ${List.filled(300, 'and more').join(' ')}';
      await open(t, (l) => TeleprompterApp(l, speaker: sp),
          {'state': {'text': text}}, const Size(420, 260));
      double at() => Scrollable.of(t.element(find.textContaining('Bold').last))
          .position
          .pixels;
      await t.tap(findTip('Read aloud'));
      await t.pump();
      expect(sp.said.single, startsWith('  Title\n\n  Bold   words'));
      expect(sp.said.single.length, text.length);
      sp.pos = text.length ~/ 2;
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(at(), greaterThan(100));
      sp.done = true;
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 150));
      expect(findTip('Read aloud'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets("the helper's cue shows, and is said when chosen", (t) async {
      final v = _FakeVoice();
      final sp = _FakeSpeaker();
      final net = FakeNet((_) => chat('Say the price: 20 a month.'));
      await open(
          t,
          (l) => TeleprompterApp(l,
              voice: v, speaker: sp, helper: CallHelper(Groq(net, 'k'))),
          {'state': {...script, 'speak': true}},
          const Size(680, 380));
      await t.tap(findTip('Follow my voice'));
      await t.pump();
      v.onHeard!('how much is it', true);
      await t.pumpAndSettle();
      expect(find.text('Say the price: 20 a month.'), findsOneWidget);
      expect(sp.said, ['Say the price: 20 a month.']);
      // A typed question goes at once.
      await t.tap(findTip('Ask the helper'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'what is next');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(net.sent, hasLength(2));
      sp.done = true;
      await t.tap(findTip('Stop following my voice'));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 150));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the Groq key is kept sealed, never as text', (t) async {
      await open(t, TeleprompterApp.new,
          {'state': {...script, 'groq': base64Encode([1, 2, 3])}},
          const Size(680, 380));
      expect(calls.where((c) => c.method == 'unprotect'), hasLength(1));
      replies['protect'] = Uint8List.fromList([9, 9]);
      await t.tap(findTip('Options'));
      await t.pumpAndSettle();
      await t.enterText(
          find.widgetWithText(TextField, 'Groq key, for the call helper and '
              'hearing (free at console.groq.com)'),
          'gsk_secret');
      await t.pumpAndSettle();
      final saved = sent('save').last! as Map;
      expect(saved['groq'], base64Encode([9, 9]));
      expect(jsonEncode(saved), isNot(contains('gsk_secret')));
      expect(findTip('Ask the helper'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('an empty script opens ready to write', (t) async {
      await open(t, TeleprompterApp.new, {'state': {'text': ''}}, const Size(420, 260));
      expect(find.byType(TextField), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the small player fits and controls', (t) async {
    await open(
        t,
        MiniPlayerApp.new,
        {
          'state': {'title': 'A long title ' * 4, 'artist': 'x', 'playing': true, 'art': ''}
        },
        const Size(300, 96));
    await t.tap(findTip('Pause'));
    expect(sent('toggle'), hasLength(1));
    await t.pump(const Duration(milliseconds: 150)); // forui's press feedback
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('read-only plans cannot be changed, others can be moved',
      (t) async {
    final now = DateTime(2026, 11, 30, 13);
    final doc = PlannerDoc()
      ..cals.addAll([
        PlanCal(id: 'g', name: 'Work', kind: CalKind.google),
      ])
      ..lists.add(PlanList(id: 'c', name: 'Side'))
      ..items = [
        PlanItem(id: '1', title: 'Mine', day: dayOf(now), start: 600),
        PlanItem(id: '2', title: 'Theirs', day: dayOf(now), start: 800, cal: 'g', url: 'https://x.test'),
      ];
    Future<void> show(String id) => open(
        t,
        (l) => PlannerWindowApp(l, now: () => now),
        {'doc': doc.toJson(), 'select': id},
        const Size(1080, 720));
    await show('2');
    expect(findTip('Delete'), findsNothing);
    expect(find.text('Work, read only'), findsOneWidget);
    await t.tap(findTip('Join'));
    expect(sent('open'), hasLength(1));
    await t.pumpWidget(const SizedBox());
    await show('1');
    await t.tap(find.text('Inbox'));
    await t.pumpAndSettle();
    await t.tap(find.text('Side'));
    await t.pumpAndSettle();
    expect(find.text('Side'), findsOneWidget);
    await t.tap(findTip('Start focus on this'));
    expect(sent('focus'), hasLength(1));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('a trackpad scroll over the calendar adds nothing; a mouse drag does',
      (t) async {
    final now = DateTime(2026, 11, 30, 13);
    await open(t, (l) => PlannerWindowApp(l, now: () => now),
        {'doc': PlannerDoc().toJson(), 'tab': 'calendar'}, const Size(1080, 720));
    List<Object?> puts() => [
          for (final c in calls)
            if (c.method == 'send')
              if (jsonDecode(c.arguments as String)
                  case {'op': {'op': 'put'} && final op})
                op,
        ];
    final column = find.byWidgetPredicate((w) =>
        w is GestureDetector && w.onTapUp != null && w.supportedDevices == dragDevices);
    expect(column, findsWidgets);
    final at = t.getCenter(column.first);
    final pad = await t.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(at);
    for (var k = 0; k < 8; k++) {
      await pad.panZoomUpdate(at, pan: Offset(0, -20.0 * k));
    }
    await pad.panZoomEnd();
    await t.pumpAndSettle();
    expect(puts(), isEmpty);
    await t.dragFrom(at, const Offset(0, 90));
    await t.pumpAndSettle();
    expect(puts(), hasLength(1));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('a window asks again until the island answers', (t) async {
    final hellos = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (c) async => c.method == 'send' ? hellos.add(c) : null);
    final l = WindowLink()..listen((_) {});
    l.hello();
    await t.pump(const Duration(milliseconds: 900));
    expect(hellos, hasLength(3)); // the first two went nowhere
    await say(t, 'message', '{}');
    await t.pump(const Duration(seconds: 2));
    expect(hellos, hasLength(3));
  });

  test('a window host answers hello and stops when it is closed', () async {
    final b = FakeBridge();
    final got = <Object?>[];
    var n = 0;
    final h = WindowHost(b, 'x', 'X',
        w: 1, h: 1, state: () => {'n': n}, onCommand: got.add);
    h.push();
    expect(b.argsOf('postWindow'), isEmpty);
    h.show();
    h.onEvent('window', {'id': 'x', 'data': '{"hello":true}'});
    n = 2;
    h.push();
    expect((b.argsOf('postWindow').last! as Map)['data'], '{"state":{"n":2}}');
    h.onEvent('window', {'id': 'x', 'data': 'not json'});
    h.onEvent('window', {'id': 'y', 'data': '{"cmd":"a"}'});
    h.onEvent('window', {'id': 'x', 'data': '{"cmd":"a"}'});
    expect(got, [
      {'cmd': 'a'}
    ]);
    h.onEvent('window', {'id': 'x', 'event': 'closed'});
    final sentBefore = b.argsOf('postWindow').length;
    h.push();
    expect(b.argsOf('postWindow').length, sentBefore);
  });
}
