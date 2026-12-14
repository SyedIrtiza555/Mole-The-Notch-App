import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'finders.dart';
import 'package:notch_app/core/store.dart';
import 'package:notch_app/core/window_link.dart';
import 'package:notch_app/modules/notes.dart';
import 'package:notch_app/modules/notes_doc.dart';
import 'package:notch_app/notes_window.dart';

import 'fake_bridge.dart';

Note note(String id, {String text = 'A', String group = 'Notes'}) =>
    Note(id: id, text: text, group: group);

NotesDoc docOf(int n, {bool pinned = true}) {
  final d = NotesDoc();
  for (var i = 0; i < n; i++) {
    d.notes.add(note('$i', text: 'Note $i'));
    if (pinned) d.apply({'op': 'pin', 'id': '$i', 'x': i * 10, 'y': i * 10});
  }
  return d;
}

void main() {
  const area = Rect.fromLTWH(0, 0, 1920, 1040);

  group('text', () {
    test('emoji and title', () {
      expect(leadingEmoji('🚀 Go'), '🚀');
      expect(leadingEmoji('👨‍👩‍👧 Family'), '👨‍👩‍👧');
      expect(leadingEmoji('🇧🇩 Dhaka'), '🇧🇩');
      expect(leadingEmoji('✈️ Trip'), '✈️');
      expect(leadingEmoji('Plain'), '');
      expect(leadingEmoji('☐ Task'), '');
      expect(leadingEmoji(''), '');
      final n = note('a', text: '🚀 Launch\n\n  first line\nx');
      expect((n.title, n.preview), ('Launch', 'first line'));
      expect(note('b', text: '').title, 'Untitled');
    });

    test('checklist on, tick, off', () {
      final d = NotesDoc()..notes.add(note('a', text: 'T\none\n\ntwo'));
      d.apply({'op': 'list', 'id': 'a'});
      expect(d.notes.first.text, 'T\n☐ one\n\n☐ two');
      d.apply({'op': 'check', 'id': 'a', 'line': 1});
      expect(d.notes.first.text, 'T\n☑ one\n\n☐ two');
      expect(d.apply({'op': 'check', 'id': 'a', 'line': 0}), isFalse);
      expect(d.apply({'op': 'check', 'id': 'a', 'line': 99}), isFalse);
      d.apply({'op': 'list', 'id': 'a'});
      expect(d.notes.first.text, 'T\none\n\ntwo');
    });
  });

  group('operations', () {
    test('pin keeps the hue across unpin', () {
      final d = NotesDoc()..notes.add(note('a'));
      d.apply({'op': 'color', 'id': 'a', 'c': 3});
      expect(d.notes.first.pinned, isFalse);
      d.apply({'op': 'pin', 'id': 'a', 'x': 5, 'y': 6});
      expect(d.notes.first.color, 3);
      expect(d.apply({'op': 'pin', 'id': 'a'}), isFalse);
      d.apply({'op': 'unpin', 'id': 'a'});
      expect((d.notes.first.color, d.notes.first.hue), (-1, 3));
    });

    test('bad input changes nothing', () {
      final d = docOf(1);
      for (final op in [
        {'op': 'nope'},
        {'op': 'text', 'id': 'zzz', 'text': 'x'},
        {'op': 'color', 'id': '0', 'c': 99},
        {'op': 'move', 'id': '0', 'group': 'Missing'},
        {'op': 'delGroup', 'group': 'Notes'},
        {'op': 'put', 'note': 'x'},
        {'op': 'put', 'note': d.notes.first.toJson()},
      ]) {
        expect(d.apply(op), isFalse, reason: '$op');
      }
    });

    test('move within and across groups', () {
      final d = docOf(3, pinned: false)
        ..apply({'op': 'addGroup', 'group': 'Later'});
      d.apply({'op': 'move', 'id': '2', 'group': 'Notes', 'before': '0'});
      expect(d.inGroup('Notes').map((n) => n.id), ['2', '0', '1']);
      d.apply({'op': 'move', 'id': '0', 'group': 'Later'});
      expect(d.inGroup('Later').single.id, '0');
      expect(d.apply({'op': 'delGroup', 'group': 'Later'}), isFalse);
    });

    test('json round trip and damaged files', () {
      final d = docOf(2)
        ..apply({'op': 'palette', 'i': 1})
        ..apply({'op': 'shut', 'group': 'Notes'});
      final back = NotesDoc.fromJson(jsonDecode(jsonEncode(d.toJson())));
      expect(jsonEncode(back.toJson()), jsonEncode(d.toJson()));
      expect(NotesDoc.fromJson(null).notes, isEmpty);
      final odd = NotesDoc.fromJson({
        'groups': [1, ''],
        'notes': [
          5,
          {'id': 'a', 'color': 44, 'w': 1e9, 'x': double.nan, 'group': 'gone'},
          {'id': 'a'},
        ],
      });
      expect(odd.notes.single.color, 5);
      expect(odd.notes.single.w, 900);
      expect(odd.notes.single.group, 'Notes');
    });
  });

  group('arrange', () {
    test('grid and edge never overlap and stay on screen', () {
      for (final mode in [Arrange.grid, Arrange.edge]) {
        for (final scale in [1.0, 1.5]) {
          final d = docOf(12)..mode = mode;
          final at = d.layout(area, scale);
          final rects = [
            for (final n in d.stickies)
              Rect.fromLTWH(
                  at[n.id]!.x,
                  at[n.id]!.y,
                  n.w * scale,
                  (at[n.id]!.folded ? stickyFoldedH : n.h) * scale),
          ];
          for (var i = 0; i < rects.length; i++) {
            expect(area.contains(rects[i].topLeft), isTrue);
            expect(rects[i].bottom <= area.bottom, isTrue,
                reason: '$mode $scale $i');
            for (var j = 0; j < i; j++) {
              expect(rects[i].overlaps(rects[j]), isFalse);
            }
          }
        }
      }
    });

    test('stack opens only the front card', () {
      final d = docOf(4)..mode = Arrange.stack;
      bool open(String id) => !d.layout(area, 1)[id]!.folded;
      expect(open('3'), isTrue);
      d.apply({'op': 'front', 'id': '1'});
      expect([open('3'), open('1')], [false, true]);
      expect(d.notes.map((n) => n.id), ['0', '1', '2', '3']);
    });

    test('bake keeps what is on screen', () {
      final d = docOf(3)..mode = Arrange.grid;
      final before = d.layout(area, 1);
      d.bake(area, 1);
      final after = d.layout(area, 1);
      expect(d.mode, Arrange.free);
      for (final k in before.keys) {
        expect((after[k]!.x, after[k]!.y), (before[k]!.x, before[k]!.y));
      }
    });
  });

  group('module', () {
    late Directory tmp;
    late FakeBridge bridge;
    late NotesModule m;
    setUp(() async {
      tmp = Directory.systemTemp.createTempSync('notch_notes');
      bridge = FakeBridge()
        ..replies['stickyArea'] = {
          'x': 0.0,
          'y': 0.0,
          'w': 1920.0,
          'h': 1040.0,
          'scale': 1.0,
        };
      m = NotesModule(bridge, JsonStore(File('${tmp.path}/notes.json')));
      await m.enable();
    });
    tearDown(() async {
      if (m.enabled) await m.disable();
      m.dispose();
      tmp.deleteSync(recursive: true);
    });
    List<Object?> items() =>
        (bridge.argsOf('syncStickies').last! as Map)['items'] as List;
    Map<String, Object?> lastPost() => jsonDecode(
            (bridge.argsOf('postWindow').last! as Map)['data'] as String)
        as Map<String, Object?>;

    test('new sticky shows, edits, hides and saves', () async {
      m.newSticky();
      expect(items(), hasLength(1));
      final id = m.doc.notes.single.id;
      expect(bridge.argsOf('editSticky'), [id]);
      m.onEvent('sticky', {'id': id, 'event': 'text', 'text': 'Hi\nthere'});
      m.setHidden(true);
      expect(items(), isEmpty);
      m.setHidden(false);
      expect(bridge.calls.last.$1, 'raiseStickies');
      await m.disable();
      await m.enable();
      expect(m.doc.notes.single.text, 'Hi\nthere');
    });

    test('a file sticky writes to its file, follows it, and leaves with it', () {
      final saved = <String>[];
      m.onFileWrite = (f, t) => saved.add('$f=$t');
      m.toggleFile(r'Work\a.md', '# A');
      final id = m.fileNote(r'Work\a.md')!.id;
      expect(items(), hasLength(1));
      m.onEvent('sticky', {'id': id, 'event': 'text', 'text': '# A\nmore'});
      expect(saved, [r'Work\a.md=# A' '\nmore']);
      m.fileChanged(r'Work\a.md', 'from editor');
      expect(m.doc.byId(id)!.text, 'from editor');
      expect(saved, hasLength(1)); // no echo back to the file
      m.onEvent('sticky', {'id': id, 'event': 'unpin'});
      expect(m.doc.notes, isEmpty);
    });

    test('never more than the limit', () {
      for (var i = 0; i < 20; i++) {
        m.newSticky();
      }
      expect(m.doc.stickies, hasLength(NotesModule.maxStickies));
    });

    test('dragging out of an arrangement frees the rest in place', () async {
      m
        ..newSticky()
        ..newSticky();
      await m.arrange(Arrange.grid);
      final [a, b] = m.doc.stickies;
      final bx = m.doc.layout(area, 1)[b.id]!.x;
      m.onEvent('sticky', {
        'id': a.id, 'event': 'place', 'x': 700.0, 'y': 300.0, //
        'w': 300.0, 'h': 200.0,
      });
      expect(m.doc.mode, Arrange.free);
      expect((a.x, a.w, b.x), (700, 300, bx));
    });

    test('unfolding an edge strip brings it to the top', () async {
      for (var i = 0; i < 12; i++) {
        m.newSticky();
      }
      await m.arrange(Arrange.edge);
      final last = m.doc.stickies.last;
      expect(m.doc.layout(area, 1)[last.id]!.folded, isTrue);
      m.onEvent('sticky', {'id': last.id, 'event': 'fold'});
      expect(m.doc.layout(area, 1)[last.id]!.folded, isFalse);
      expect(m.doc.stickies.first, last);
    });

    test('window and island stay the same', () {
      m.add('One');
      m.openWindow(m.doc.notes.single.id);
      void fromWindow(Map<String, Object?> d) => m.onEvent('window',
          {'id': 'notes', 'event': 'message', 'data': jsonEncode(d)});
      fromWindow({'hello': true});
      final mirror = NotesDoc.fromJson(lastPost()['doc']);
      final id = m.doc.notes.single.id;
      // A window edit is not echoed back; a pin is, with its position.
      final posts = bridge.argsOf('postWindow').length;
      final edit = {'op': 'text', 'id': id, 'text': 'Two'};
      mirror.apply(edit);
      fromWindow({'op': edit});
      expect(bridge.argsOf('postWindow').length, posts);
      fromWindow({
        'op': {'op': 'pin', 'id': id}
      });
      mirror.apply(lastPost()['op'] as Map);
      m.onEvent('sticky', {'id': id, 'event': 'color', 'c': 4});
      mirror.apply(lastPost()['op'] as Map);
      expect(jsonEncode(mirror.toJson()), jsonEncode(m.doc.toJson()));
      m.onEvent('window', {'id': 'notes', 'event': 'closed'});
      final quiet = bridge.argsOf('postWindow').length;
      m.run({'op': 'palette', 'i': 1});
      expect(bridge.argsOf('postWindow').length, quiet);
    });

    test('a malformed window message is ignored', () {
      m.onEvent('window', {'id': 'notes', 'event': 'message', 'data': '{'});
      m.onEvent('window', {'id': 'notes', 'event': 'message', 'data': '[]'});
      expect(m.doc.notes, isEmpty);
    });
  });

  group('window', () {
    late List<Map<String, Object?>> sent;
    Future<void> open(WidgetTester t, NotesDoc doc,
        {Size size = const Size(860, 560)}) async {
      sent = [];
      const ch = MethodChannel('notch/window');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
        if (c.method == 'send') {
          sent.add(jsonDecode(c.arguments as String) as Map<String, Object?>);
        }
        return null;
      });
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(NotesWindowApp(WindowLink()));
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          'notch/window',
          const StandardMethodCodec().encodeMethodCall(MethodCall(
              'message', jsonEncode({'doc': doc.toJson()}))),
          (_) {});
      await t.pumpAndSettle();
    }

    Iterable<Object?> ops() =>
        sent.where((m) => m['op'] != null).map((m) => m['op']);

    NotesDoc sample() => NotesDoc()
      ..groups = ['This week', 'Someday']
      ..notes = [
        note('a', text: '🚀 Launch post\nShort demo', group: 'This week'),
        note('b', text: 'Call the printer', group: 'This week'),
        note('c', text: '💡 Ideas\nA long line ' * 9, group: 'Someday'),
      ]
      ..apply({'op': 'pin', 'id': 'a'});

    testWidgets('sidebar folds and opens, at any size', (t) async {
      await open(t, sample(), size: const Size(520, 360));
      expect(t.takeException(), isNull);
      await t.tap(findTip('Fold the sidebar'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(findTip('Open the sidebar'), findsOneWidget);
      await t.tap(findTip('Open the sidebar'));
      await t.pumpAndSettle();
      expect(find.text('Call the printer'), findsOneWidget);
    });

    testWidgets('groups fold, notes open and edit', (t) async {
      await open(t, sample());
      await t.tap(find.text('Someday'));
      await t.pumpAndSettle();
      expect(find.text('Ideas'), findsNothing);
      await t.tap(find.text('Call the printer'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'before noon');
      expect(ops().last, {
        'op': 'text',
        'id': 'b',
        'text': 'Call the printer\nbefore noon',
      });
    });

    testWidgets('dragging moves a note to another group', (t) async {
      await open(t, sample());
      final grip = find.byKey(const Key('grip')).at(1);
      final g = await t.startGesture(t.getCenter(grip));
      for (var i = 0; i < 16; i++) {
        await g.moveBy(const Offset(0, 10));
        await t.pump(const Duration(milliseconds: 30));
      }
      await g.up();
      await t.pumpAndSettle();
      final op = ops().last! as Map;
      expect((op['op'], op['id'], op['group']), ('move', 'b', 'Someday'));
    });

    testWidgets('pin waits for the island; delete can be undone', (t) async {
      await open(t, sample());
      await t.tap(find.text('Call the printer'));
      await t.pumpAndSettle();
      await t.tap(findTip('Put on desktop').last);
      await t.pumpAndSettle();
      expect(ops().last, {'op': 'pin', 'id': 'b'});
      await t.tap(findTip('Delete'));
      await t.pumpAndSettle();
      expect(find.text('Call the printer'), findsNothing);
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(find.text('Call the printer'), findsWidgets);
    });

    testWidgets('an outside change to the open note shows up', (t) async {
      await open(t, sample());
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          'notch/window',
          const StandardMethodCodec().encodeMethodCall(MethodCall(
              'message',
              jsonEncode({
                'op': {'op': 'text', 'id': 'a', 'text': 'New\nbody'}
              }))),
          (_) {});
      await t.pumpAndSettle();
      expect(find.text('body'), findsWidgets);
    });
  });
}
