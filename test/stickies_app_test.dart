import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/modules/launcher.dart';
import 'package:notch_app/modules/planner_doc.dart';
import 'package:notch_app/modules/shelf.dart';
import 'package:notch_app/modules/stickies_format.dart';

import 'fake_bridge.dart';

/// The whole app, real files on disk, a fake Windows: every way onto the
/// desktop and back that CR/PLAN-stickies.md promises.
void main() {
  late Directory tmp;
  late FakeBridge bridge;
  late App app;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('notch_stickies_app');
    bridge = FakeBridge()..replies['documentsDir'] = '${tmp.path}/Docs';
    app = App(bridge, tmp);
    await app.notes.enable();
    await app.planner.enable();
    await app.shelf.enable();
  });
  tearDown(() async {
    for (final m in [app.notes, app.planner, app.shelf]) {
      if (m.enabled) await m.disable();
    }
    try {
      tmp.deleteSync(recursive: true);
    } on FileSystemException {
      // a watch still letting go; the OS clears temp
    }
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 400 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  String said() => app.pill.currentToast?.text ?? '';
  File file(String name, List<int> bytes) =>
      File('${tmp.path}/$name')..writeAsBytesSync(bytes);

  group('any text file', () {
    test('shows with \\n, saves back with its own CRLF and BOM', () async {
      final f = file('todo.txt', [0xEF, 0xBB, 0xBF, ...utf8.encode('One\r\nTwo\r\n')]);
      await app.stickFiles([f.path]);
      final n = app.notes.fileNote(f.path)!;
      expect(n.text, 'One\nTwo\n');
      expect(n.pinned, isTrue);
      app.onEvent('sticky', {'id': n.id, 'event': 'text', 'text': 'One\nTwo\nThree'});
      final want = [0xEF, 0xBB, 0xBF, ...utf8.encode('One\r\nTwo\r\nThree')];
      await until(() => _same(f.readAsBytesSync(), want));
      expect(f.readAsBytesSync(), want);
    });

    test('an edit made elsewhere reaches the sticky', () async {
      final f = file('log.md', utf8.encode('first'));
      await app.stickFiles([f.path]);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      f.writeAsStringSync('changed outside');
      await until(() => app.notes.fileNote(f.path)?.text == 'changed outside');
      expect(app.notes.fileNote(f.path)!.text, 'changed outside');
    });

    test('refuses what it must not rewrite, and says why', () async {
      await app.stickFiles([file('photo.png', [1, 2, 3]).path]);
      expect(said(), 'Only text files can be stickies');
      await app.stickFiles([file('old.txt', [0x93, 0x41, 0x94]).path]); // ANSI quotes
      expect(said(), 'old.txt is not UTF-8 text');
      await app.stickFiles([file('big.log', List.filled((1 << 20) + 1, 65)).path]);
      expect(said(), 'big.log is too long for a sticky');
      expect(app.notes.doc.notes, isEmpty);
    });

    test('a second click takes it off and leaves the file', () async {
      final f = file('a.txt', utf8.encode('x'));
      await app.stickFiles([f.path]);
      await app.stickFiles([f.path.toUpperCase()]); // Windows ignores case
      expect(app.notes.doc.notes, isEmpty);
      expect(said(), 'A.TXT is off the desktop');
      expect(f.readAsStringSync(), 'x');
    });

    test('stops at twelve and says so', () async {
      final paths = [for (var i = 0; i < 13; i++) file('n$i.txt', utf8.encode('$i')).path];
      await app.stickFiles(paths);
      expect(app.notes.doc.stickies, hasLength(12));
      expect(said(), 'The desktop holds 12 stickies at most');
    });

    test('from the Shelf, the launcher and a second launch (Explorer)', () async {
      final a = file('shelf.txt', utf8.encode('s')).path;
      final b = file('launch.md', utf8.encode('l')).path;
      final c = file('explorer.txt', utf8.encode('e')).path;
      expect(ShelfAction.stick.fits([a]), isTrue);
      expect(ShelfAction.stick.fits(['${tmp.path}/x.png']), isFalse);
      await app.shelf.run(ShelfAction.stick, [a]);
      await until(() => app.notes.fileNote(a) != null);
      final hit = launcherResults('"$b"', const [])
          .firstWhere((i) => i.command.startsWith('stick:'));
      expect(hit.title, 'Stick launch.md to the desktop');
      app.runLaunch(hit);
      await until(() => app.notes.fileNote(b) != null);
      app.onEvent('args', {'args': ['--sticky', c]});
      await until(() => app.notes.fileNote(c) != null);
      expect([a, b, c].map(app.notes.fileNote), everyElement(isNotNull));
    });

    test('the launcher picker offers text files only', () async {
      bridge.replies['pickFiles'] = <Object>[];
      app.runLaunch(const LaunchItem('Stick a file to the desktop', 'stick:'));
      await until(() => bridge.argsOf('pickFiles').isNotEmpty);
      final pattern = (bridge.argsOf('pickFiles').last! as Map)['pattern'] as String;
      expect(pattern, contains('*.md'));
      expect(pattern, isNot(contains('*.png')));
    });
  });

  group('planner items', () {
    PlanItem add(String text) => app.planner.add(text);

    test('a task ticks, renames and leaves with its item', () {
      final i = add('Pay the bank');
      app.onEvent('window', {
        'id': 'planner',
        'data': jsonEncode({'cmd': 'stick', 'id': i.id}),
      });
      final n = app.notes.itemNote(i.id)!;
      expect(n.text, startsWith('☐ '));
      expect(n.text.split('\n').first, endsWith('Pay the bank'));
      app.onEvent('sticky', {'id': n.id, 'event': 'check', 'line': 0});
      expect(app.planner.doc.byId(i.id)!.closed, isTrue);
      expect(app.notes.itemNote(i.id)!.text, startsWith('☑ '));
      final lines = app.notes.itemNote(i.id)!.text.split('\n');
      app.onEvent('sticky', {
        'id': n.id,
        'event': 'text',
        'text': [lines.first.replaceFirst('Pay the bank', 'Pay the bank today'), ...lines.skip(1), 'ask about fees'].join('\n'),
      });
      final item = app.planner.doc.byId(i.id)!;
      expect(item.title, 'Pay the bank today');
      expect(item.desc, 'ask about fees');
      app.planner.run({'op': 'trash', 'id': i.id});
      expect(app.notes.itemNote(i.id), isNull);
    });

    test('an event shows its time and follows a move', () {
      final i = add('Standup tomorrow 10am');
      app.stickItem(i.id);
      final before = app.notes.itemNote(i.id)!.text;
      expect(before, contains('10:00'));
      app.planner.run({'op': 'move', 'id': i.id, 'start': 11 * 60});
      expect(app.notes.itemNote(i.id)!.text, contains('11:00'));
    });
  });

  group('Stickies in the Notes window', () {
    void win(Map<String, Object?> m) =>
        app.onEvent('window', {'id': 'notes', 'data': jsonEncode(m)});
    String? lastSaid() {
      for (final a in bridge.argsOf('postWindow').toList().reversed) {
        final m = a as Map;
        if (m['id'] != 'notes') continue;
        final d = jsonDecode(m['data'] as String) as Map;
        if (d['said'] is String) return d['said'] as String;
      }
      return null;
    }

    test('copy writes three formats; paste and import add notes; export saves', () async {
      app.notes.add('☐ one');
      app.notes.add('two');
      win({'stickies': 'copy'});
      await until(() => bridge.argsOf('setClipboardStickies').isNotEmpty);
      final clip = bridge.argsOf('setClipboardStickies').last! as Map;
      final doc = jsonDecode(clip['json'] as String) as Map;
      expect((doc['nodes'] as List).map((n) => n['text']), ['two', '- [ ] one']);
      expect(stickiesInHtml(clip['html'] as String), doc);
      expect(clip['text'], 'two\n\n- [ ] one');
      await until(() => lastSaid() != null);
      expect(lastSaid(), 'Copied 2 notes as Stickies');

      bridge.replies['readStickies'] = {'json': '', 'html': clip['html'], 'text': ''};
      win({'stickies': 'paste', 'group': 'Notes'});
      await until(() => app.notes.doc.notes.length == 4);
      expect(app.notes.doc.notes.map((n) => n.text), containsAll(['☐ one', 'two']));

      final out = '${tmp.path}/out.canvas';
      bridge.replies['saveAs'] = out;
      win({'stickies': 'export'});
      await until(() => File(out).existsSync());
      final saved = jsonDecode(File(out).readAsStringSync()) as Map;
      expect(saved['stickies'], '0.1');
      expect(saved['nodes'], hasLength(4));

      bridge.replies['pickFiles'] = [out];
      win({'stickies': 'import', 'group': 'Notes'});
      await until(() => app.notes.doc.notes.length == 8);
      expect(app.notes.doc.notes, hasLength(8));
    });

    test('nothing to paste says so', () async {
      bridge.replies['readStickies'] = {'json': '', 'html': '', 'text': 'just words'};
      win({'stickies': 'paste'});
      await until(() => lastSaid() != null);
      expect(lastSaid(), 'No Stickies on the clipboard');
    });
  });
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
