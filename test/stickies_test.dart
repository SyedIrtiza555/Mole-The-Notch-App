import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/store.dart';
import 'package:notch_app/modules/item_sticky.dart';
import 'package:notch_app/modules/notes.dart';
import 'package:notch_app/modules/notes_doc.dart';
import 'package:notch_app/modules/planner_doc.dart';
import 'package:notch_app/modules/stickies_format.dart';

import 'fake_bridge.dart';

void main() {
  group('Stickies format', () {
    final notes = [
      Note(id: 'a', text: 'Ship\n☐ spec\n☑ post', hue: 3, state: 'progress'),
      Note(id: 'b', text: 'Peach', hue: 1),
      Note(id: 'c', text: 'Sky', hue: 4, state: 'done'),
      for (var i = 0; i < 3; i++) Note(id: 'x$i', text: 'more $i'),
    ];

    test('writes a valid document in a grid', () {
      final d = toStickies(notes, now: DateTime.utc(2026, 12, 10));
      expect(d['stickies'], '0.1');
      final nodes = (d['nodes'] as List).cast<Map>();
      expect(nodes, hasLength(6));
      expect(nodes[0]['text'], 'Ship\n- [ ] spec\n- [x] post');
      expect(nodes[0]['colorName'], 'purple');
      expect(nodes[0]['color'], '#ede3fb');
      expect(nodes[0]['state'], 'progress');
      expect(nodes[1].containsKey('state'), isFalse);
      expect(nodes[4]['x'], 0); // fifth note starts row two
      expect(nodes[4]['y'], noteH + gap);
      expect(nodes[3]['x'], 3 * (noteW + gap));
      expect(nodes[0]['createdAt'], '2026-12-10T00:00:00Z');
      // Survives JSON.
      expect(jsonDecode(jsonEncode(d)), isA<Map>());
    });

    test('reads back what it wrote', () {
      final back = fromStickies(jsonEncode(toStickies(notes)), group: 'G');
      expect(back.map((n) => n.text), notes.map((n) => n.text));
      expect(back.map((n) => n.hue), [3, 1, 4, 0, 0, 0]);
      expect(back.map((n) => n.state), ['progress', '', 'done', '', '', '']);
      expect(back.map((n) => n.group).toSet(), {'G'});
      expect(back.map((n) => n.id).toSet(), hasLength(6));
      expect(back.first.id, isNot('a'));
    });

    test('reads plain JSON Canvas and other apps', () {
      final back = fromStickies({
        'nodes': [
          {'id': '1', 'type': 'text', 'text': 'B', 'x': 300, 'y': 0, 'color': '4'},
          {'id': '2', 'type': 'text', 'text': 'A', 'x': 0, 'y': 0, 'colorName': 'pink'},
          {'id': '3', 'type': 'file', 'file': 'x.png', 'x': 0, 'y': 0},
          {'id': '4', 'type': 'text', 'text': 'C', 'x': 0, 'y': 200, 'state': 'odd'},
        ],
      });
      expect(back.map((n) => n.text), ['A', 'B', 'C']);
      expect(back.map((n) => n.hue), [2, 5, 0]);
      expect(back.last.state, '');
      expect(fromStickies('not json'), isEmpty);
      expect(fromStickies({'nodes': 3}), isEmpty);
    });

    test('HTML carries the whole document', () {
      final d = toStickies([Note(id: 'q', text: 'a "quote" & <tag>')]);
      final html = stickiesHtml(d);
      expect(html, isNot(contains('<tag>')));
      final back = fromStickies(stickiesInHtml(html));
      expect(back.single.text, 'a "quote" & <tag>');
      expect(stickiesText(toStickies(notes.take(2).toList())),
          'Ship\n- [ ] spec\n- [x] post\n\nPeach');
    });
  });

  group('notes', () {
    test('state steps open, progress, done', () {
      final d = NotesDoc()..notes.add(Note(id: 'a'));
      final seen = <String>[];
      for (var i = 0; i < 3; i++) {
        d.apply({'op': 'state', 'id': 'a'});
        seen.add(d.byId('a')!.state);
      }
      expect(seen, ['progress', 'done', '']);
      expect(d.apply({'op': 'state', 'id': 'a', 'v': 'nope'}), isFalse);
      expect(Note.fromJson(Note(id: 'z', state: 'done', item: 'p').toJson())!
          .toJson(), containsPair('item', 'p'));
    });

    test('absolute paths', () {
      expect(isAbsFile(r'C:\notes\a.txt'), isTrue);
      expect(isAbsFile(r'\\server\share\a.md'), isTrue);
      expect(isAbsFile(r'Work\a.md'), isFalse);
    });
  });

  group('planner stickies', () {
    const today = 20800;
    test('a task reads, ticks and edits back', () {
      final i = PlanItem(
          id: 't', title: 'Pay rent', emoji: '🏠', day: today + 2, start: 9 * 60,
          desc: 'by transfer', place: 'Bank');
      final text = itemStickyText(i, today);
      final lines = text.split('\n');
      expect(lines[0], '☐ 🏠 Pay rent');
      expect(lines[1], startsWith('Due '));
      expect(lines[1], endsWith('09:00 · Bank'));
      expect(lines[2], 'by transfer');
      final e = itemStickyEdit(
          i, '☐ 🏠 Pay the rent\n${lines[1]}\nby transfer\nsoon', today);
      expect(e.title, 'Pay the rent');
      expect(e.desc, 'by transfer\nsoon');
      i.doneAt = 1;
      expect(itemStickyText(i, today), startsWith('☑ '));
    });

    test('an event has a mark and a span, no box', () {
      final i = PlanItem(
          id: 'e', kind: PlanKind.event, title: 'Standup', day: today,
          start: 600, len: 30);
      expect(itemStickyText(i, today), '📅 Standup\n${dayLabel(today)} · 10:00–10:30');
      expect(itemStickyEdit(i, '📅 Daily\nchanged meta', today).desc,
          'changed meta');
    });
  });

  group('module', () {
    late Directory tmp;
    late NotesModule m;
    setUp(() async {
      tmp = Directory.systemTemp.createTempSync('notch_stickies');
      final bridge = FakeBridge()
        ..replies['stickyArea'] = {
          'x': 0.0, 'y': 0.0, 'w': 1920.0, 'h': 1040.0, 'scale': 1.0, //
        };
      m = NotesModule(bridge, JsonStore(File('${tmp.path}/notes.json')));
      await m.enable();
    });
    tearDown(() async {
      await m.disable();
      m.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('a planner sticky reports ticks and edits, follows and leaves', () {
      final got = <String>[];
      m.onItemWrite = (id, t, op) => got.add('$id:${op['op']}');
      expect(m.toggleItem('p1', '☐ Task\nDue x'), isTrue);
      final n = m.itemNote('p1')!;
      m.onEvent('sticky', {'id': n.id, 'event': 'check', 'line': 0});
      m.onEvent('sticky', {'id': n.id, 'event': 'text', 'text': 'Edited'});
      expect(got, ['p1:check', 'p1:text']);
      m.itemChanged('p1', '☑ Task');
      expect(m.itemNote('p1')!.text, '☑ Task');
      expect(got, hasLength(2)); // no echo
      m.itemChanged('p1', null);
      expect(m.doc.notes, isEmpty);
    });

    test('file stickies match absolute paths without case', () {
      expect(m.toggleFile(r'C:\Notes\A.txt', 'hi'), isTrue);
      expect(m.fileNote(r'c:\notes\a.txt'), isNotNull);
      expect(m.toggleFile(r'c:\notes\a.txt', ''), isTrue); // takes it off
      expect(m.doc.notes, isEmpty);
    });
  });
}
