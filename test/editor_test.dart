import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/modules/markdown.dart';
import 'package:notch_app/modules/workspace.dart';
import 'package:notch_app/core/app.dart';
import 'package:notch_app/editor_window.dart';
import 'package:notch_app/core/window_link.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'fake_bridge.dart';

void main() {
  group('markdown', () {
    test('headings, links and tags, not inside code', () {
      final r = parseMd('# Plan\nSee [[Brief]] and [[budget|money]].\n#launch #q1 #12\n```\n# not a heading\n```\n## Timeline');
      expect([for (final h in r.headings) (h.level, h.title)], [(1, 'Plan'), (2, 'Timeline')]);
      expect(r.headings.last.at, greaterThan(40));
      expect(r.links, {'Brief', 'budget'});
      expect(r.tags, {'launch', 'q1'});
    });

    String visible(MdController c, int caret) {
      c.selection = TextSelection.collapsed(offset: caret);
      final span = c.buildTextSpan(
          context: _FakeContext(), style: const TextStyle(fontSize: 15), withComposing: false);
      final b = StringBuffer();
      span.visitChildren((s) {
        if (s is TextSpan && s.text != null && (s.style?.fontSize ?? 15) > 1) b.write(s.text);
        return true;
      });
      return b.toString();
    }

    test('marks hide away from the caret, and the text never changes', () {
      final c = MdController(text: 'Ship **the beta** on ==Friday==\n## Next');
      expect(visible(c, 38), 'Ship the beta on Friday\n## Next');
      expect(visible(c, 0), 'Ship **the beta** on ==Friday==\nNext');
      c.view = MdView.source;
      expect(visible(c, 38), c.text);
      final span = c.buildTextSpan(context: _FakeContext(), withComposing: false);
      expect(span.toPlainText(), c.text);
    });

    test('formatting wraps, unwraps, prefixes and ticks', () {
      final c = MdController(text: 'one two')
        ..selection = const TextSelection(baseOffset: 4, extentOffset: 7);
      c.wrap('**');
      expect(c.text, 'one **two**');
      c.wrap('**');
      expect(c.text, 'one two');
      c.selection = const TextSelection.collapsed(offset: 2);
      c.toggleTask();
      expect(c.text, '- [ ] one two');
      c.toggleTask();
      expect(c.text, '- [x] one two');
      c.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
      c.prefixLines('> ');
      expect(c.text, '> - [x] one two');
    });
  });

  group('workspace', () {
    late Directory tmp;
    late Workspace w;
    setUp(() async {
      tmp = Directory.systemTemp.createTempSync('notch_ws');
      w = Workspace(tmp);
      await w.prepare();
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    test('makes profiles, writes safely, lists folders first', () async {
      expect(await w.profiles(), ['Home', 'Vibe Coding', 'Work']);
      await w.write('Projects\\Launch plan.md', '# Launch\nSee [[Brief]]');
      await w.write('Projects\\Brief.md', 'brief');
      await w.write('Projects\\Brief.md', 'brief, again');
      await w.write('Inbox.md', '');
      await File('${w.root.path}\\Projects\\.hidden').writeAsString('x');
      expect([for (final e in await w.tree()) (e.path, e.dir, e.depth)], [
        ('Projects', true, 0),
        ('Projects\\Brief.md', false, 1),
        ('Projects\\Launch plan.md', false, 1),
        ('Inbox.md', false, 0),
      ]);
      w.forget('Projects\\Brief.md');
      expect(await w.read('Projects\\Brief.md'), 'brief, again');
      expect(Directory(w.root.path).listSync(recursive: true).where((e) => e.path.endsWith('.tmp')), isEmpty);
    });

    test('never leaves the profile', () async {
      for (final bad in ['..\\x.md', 'C:\\x.md', '\\x.md', 'a\\..\\..\\x.md', '']) {
        expect(w.resolve(bad), isNull, reason: bad);
        expect(() => w.write(bad, 'x'), throwsA(isA<FileSystemException>()));
      }
    });

    test('new notes never replace one; renames refuse a taken name', () async {
      expect(await w.create('', 'Idea'), 'Idea.md');
      expect(await w.create('', 'Idea'), 'Idea 2.md');
      expect(await w.create('', 'a/b'), 'a-b.md');
      expect(await w.rename('Idea.md', 'Idea 2.md'), isFalse);
      expect(await w.rename('Idea.md', 'Thought.md'), isTrue);
    });

    test('two quick saves of one file land in order, the last one wins', () async {
      // The editor and a sticky can save the same file at the same moment.
      final first = w.write('race.md', 'from the editor');
      final second = w.write('race.md', 'from the sticky');
      await Future.wait([first, second]);
      expect(File(w.resolve('race.md')!).readAsStringSync(), 'from the sticky');
    });

    test('a checked write reads back; delete forgets, and a missing file is fine', () async {
      await w.writeChecked('Notes\\a.md', 'one\r\ntwo');
      expect(await w.read('Notes\\a.md'), 'one\ntwo');
      await w.delete('Notes\\a.md');
      expect(File(w.resolve('Notes\\a.md')!).existsSync(), isFalse);
      expect(w.recent, isNot(contains('Notes\\a.md')));
      await w.delete('Notes\\a.md');
      await w.delete('..\\x.md');
    });

    test('profiles do not share cached text', () async {
      await w.write('a.md', 'work');
      w.profile = 'Home';
      await w.write('a.md', 'home');
      w.profile = 'Work';
      expect(await w.read('a.md'), 'work');
    });

    test('search, backlinks and links by name', () async {
      await w.write('Notes\\A.md', 'Talk to [[B]] about frost');
      await w.write('B.md', 'plain');
      await File('${w.root.path}\\cover.png').writeAsBytes([1, 2, 3]);
      expect([for (final r in await w.search('frost')) r.path], ['Notes\\A.md']);
      expect((await w.search('frost')).single.line, 'Talk to [[B]] about frost');
      expect(await w.backlinks('B.md'), ['Notes\\A.md']);
      expect(await w.find('b'), 'B.md');
      expect(Workspace.kindOf('cover.png'), 'image');
      expect(Workspace.kindOf('x.JSON'), 'text');
    });

    test('reads old encodings and keeps a small recent cache', () async {
      await File('${w.root.path}\\bom.md').writeAsBytes([0xEF, 0xBB, 0xBF, ...'hi\r\nthere'.codeUnits]);
      await File('${w.root.path}\\latin.txt').writeAsBytes([0x63, 0x61, 0x66, 0xE9]);
      expect(await w.read('bom.md'), 'hi\nthere');
      expect(await w.read('latin.txt'), 'café');
      for (var i = 0; i < 25; i++) {
        await w.write('n$i.md', '$i');
      }
      expect(w.recent.length, Workspace.cacheFiles);
      expect(w.recent.first, 'n24.md');
    });
  });

  group('editor window', () {
    late Directory tmp;
    late FakeBridge bridge;
    late App app;
    setUp(() async {
      tmp = Directory.systemTemp.createTempSync('notch_ed');
      bridge = FakeBridge()..replies['documentsDir'] = '${tmp.path}/Docs';
      app = App(bridge, tmp);
    });
    tearDown(() => tmp.deleteSync(recursive: true));

    Map<String, Object?> state() {
      app.onEvent('window', {'id': 'editor', 'data': '{"hello":true}'});
      final d = bridge.argsOf('postWindow').whereType<Map>().lastWhere((m) => m['id'] == 'editor')['data'] as String;
      return (jsonDecode(d) as Map).cast<String, Object?>();
    }

    void cmd(Map<String, Object?> m) => app.onEvent('window', {'id': 'editor', 'data': jsonEncode(m)});

    test('the island makes the profiles, opens, writes and searches', () async {
      // Real file work: wait for it to finish, not a fixed time a busy PC misses.
      Future<void> until(bool Function() done) async {
        for (var i = 0; i < 750 && !done(); i++) { // up to 15 s on a busy PC
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }

      Map<dynamic, dynamic> s() => state()['state']! as Map;
      final plan = File('${tmp.path}/Docs/Notchy App - Profiles/Work/Plan.md');
      app.openEditor();
      await until(() => app.workspace != null);
      expect(Directory('${tmp.path}/Docs/Notchy App - Profiles/Work').existsSync(), isTrue);
      cmd({'cmd': 'create', 'folder': '', 'name': 'Plan'});
      await until(() => s()['active'] == 'Plan.md');
      expect(s()['active'], 'Plan.md');
      expect(s()['kind'], 'md');
      const text = '# Plan\nfrost';
      cmd({'cmd': 'write', 'path': 'Plan.md', 'text': text});
      await until(() => plan.existsSync() && plan.readAsStringSync() == text);
      expect(plan.readAsStringSync(), text);
      cmd({'cmd': 'search', 'q': 'frost'});
      await until(() => (s()['results'] as List).isNotEmpty);
      expect((s()['results'] as List).single['path'], 'Plan.md');
      cmd({'cmd': 'write', 'path': r'..\escape.md', 'text': 'x'});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(File('${tmp.path}/Docs/Notchy App - Profiles/escape.md').existsSync(), isFalse);
    });

    for (final size in const [Size(1180, 760), Size(720, 420)]) {
      testWidgets('the window lays out at $size and saves what is typed', (t) async {
        final sent = <Map<dynamic, dynamic>>[];
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('notch/window'), (c) async {
          if (c.method == 'send') sent.add(jsonDecode(c.arguments as String) as Map);
          return null;
        });
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(EditorWindowApp(WindowLink()));
        final st = {
          'root': r'C:\Docs\Work', 'profile': 'Work', 'profiles': ['Personal', 'Work'],
          'tree': [{'p': 'Projects', 'd': true, 'n': 0}, {'p': r'Projects\Plan.md', 'd': false, 'n': 1}],
          'tabs': [r'Projects\Plan.md'], 'active': r'Projects\Plan.md', 'rev': 1,
          'text': '# Plan\nShip **the beta** on ==Friday==\n- [ ] Notes\nSee [[Brief]]',
          'kind': 'md', 'abs': '', 'results': [], 'backlinks': ['Weekly.md'],
        };
        await t.binding.defaultBinaryMessenger.handlePlatformMessage('notch/window',
            const StandardMethodCodec().encodeMethodCall(MethodCall('message', jsonEncode({'state': st}))), (_) {});
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.text('Brief'), findsOneWidget); // links in this note
        await t.enterText(find.byType(TextField).last, '# Plan\nchanged');
        await t.pump(const Duration(seconds: 1));
        expect(sent.where((m) => m['cmd'] == 'write').last['text'], '# Plan\nchanged');
        await t.pumpWidget(const SizedBox());
      });
    }
  });
}

class _FakeContext extends Fake implements BuildContext {}
