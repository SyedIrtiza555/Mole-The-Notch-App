import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/store.dart';
import 'package:notch_app/modules/clipboard.dart';
import 'package:notch_app/modules/launcher.dart';
import 'package:notch_app/modules/shelf.dart';
import 'package:notch_app/modules/snippets.dart';
import 'package:notch_app/modules/timer.dart';
import 'package:notch_app/modules/widgets_doc.dart';

import 'fake_bridge.dart';

void main() {
  late Directory tmp;
  late FakeBridge bridge;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('notch_mod');
    bridge = FakeBridge();
  });
  tearDown(() => tmp.deleteSync(recursive: true));
  JsonStore store(String n) => JsonStore(File('${tmp.path}/$n.json'));

  test('a rail shows Home on two columns, in reading order', () {
    for (final l in defaultLayouts()) {
      final two = flow(l.items, 2);
      expect(two.map((i) => i.kind), [
        for (final i in [...l.items]
          ..sort((a, b) => a.y != b.y ? a.y - b.y : a.x - b.x))
          i.kind,
      ]);
      final cells = <(int, int)>{};
      for (final i in two) {
        expect(i.x + i.w, lessThanOrEqualTo(2), reason: l.name);
        for (var x = i.x; x < i.x + i.w; x++) {
          for (var y = i.y; y < i.y + i.h; y++) {
            expect(cells.add((x, y)), isTrue, reason: '${l.name} overlap');
          }
        }
      }
    }
    expect(flow([WidgetItem(WidgetKind.focus, 0, 0, 4, 1)], 2).single.w, 2);
  });

  group('clipboard', () {
    late ClipboardModule clip;
    setUp(() => clip = ClipboardModule(bridge, store('clip'),
        excludedApps: () => {'bitwarden.exe'}));
    tearDown(() => clip.dispose());

    test('newest first, duplicates move to the front', () {
      clip.add('a', 'x.exe');
      clip.add('b', 'x.exe');
      clip.add('a', 'x.exe');
      expect(clip.entries.map((e) => e.text), ['a', 'b']);
    });

    test('re-copying a pinned clip keeps it pinned', () {
      clip.add('a', 'x.exe');
      clip.togglePin(clip.entries.first);
      clip.add('a', 'x.exe');
      expect(clip.entries.single.pinned, isTrue);
    });

    test('ignores excluded apps and blank text', () {
      clip.add('secret', 'Bitwarden.exe');
      clip.add('  \n ', 'x.exe');
      expect(clip.entries, isEmpty);
    });

    test('caps unpinned at 500 and never drops pinned', () {
      clip.add('keep', 'x.exe');
      clip.togglePin(clip.entries.first);
      for (var i = 0; i < 600; i++) {
        clip.add('n$i', 'x.exe');
      }
      expect(clip.entries.where((e) => !e.pinned).length, 500);
      expect(clip.entries.any((e) => e.text == 'keep'), isTrue);
    });

    test('clear keeps pinned', () {
      clip.add('keep', 'x.exe');
      clip.togglePin(clip.entries.first);
      clip.add('drop', 'x.exe');
      clip.clear();
      expect(clip.entries.single.text, 'keep');
    });

    test('search is case-insensitive and fast over 500 entries', () {
      for (var i = 0; i < 500; i++) {
        clip.add('Entry $i ${'lorem ipsum ' * 20}', 'x.exe');
      }
      // Best of ten, so other work on the machine does not decide the result.
      var best = 1 << 30;
      for (var i = 0; i < 10; i++) {
        final sw = Stopwatch()..start();
        expect(clip.search('ENTRY 499').single.text, startsWith('Entry 499'));
        if (sw.elapsedMicroseconds < best) best = sw.elapsedMicroseconds;
      }
      expect(best, lessThan(5000));
    });

    test('history persists across restarts', () async {
      clip.add('hello', 'x.exe');
      await clip.flush();
      final again = ClipboardModule(bridge, store('clip'),
          excludedApps: () => {});
      await again.enable();
      expect(again.entries.single.text, 'hello');
      again.dispose();
    });

    test('disable stops listening and drops retained history', () async {
      await clip.enable();
      clip.add('hello', 'x.exe');
      await clip.disable();
      expect(bridge.argsOf('watchClipboard').last, false);
      expect(clip.entries, isEmpty);
      clip.onEvent('clip', {'text': 'late', 'sourceExe': ''});
      expect(clip.entries, isEmpty);
      await clip.enable();
      expect(clip.entries.single.text, 'hello');
    });
  });

  group('snippets', () {
    test('expands placeholders', () {
      final at = DateTime(2026, 3, 4, 9, 5);
      expect(
          expandSnippet('{date} {time} [{clipboard}] {other}',
              now: at, clipboard: 'cb'),
          '2026-03-04 09:05 [cb] {other}');
    });

    test('clipboard text containing a placeholder is not expanded again', () {
      expect(
          expandSnippet('{clipboard}',
              now: DateTime(2026), clipboard: '{date}'),
          '{date}');
    });

    test('rejects blank titles and bodies', () async {
      final s = SnippetsModule(bridge, store('s'), lastClip: () => '');
      await s.enable();
      final n = s.items.length;
      expect(s.put(null, ' ', 'x'), isFalse);
      expect(s.put(null, 'x', ''), isFalse);
      expect(s.items.length, n);
      s.dispose();
    });

    test('pasting restores the previous clipboard', () async {
      final s = SnippetsModule(bridge, store('s'), lastClip: () => '');
      s.paste(const Snippet('t', 'body'));
      expect(bridge.argsOf('paste').single, {'text': 'body', 'restore': true});
      s.dispose();
    });
  });

  group('calculator', () {
    test('respects precedence, brackets, power and unary minus', () {
      expect(evaluate('2+3*4'), 14);
      expect(evaluate('(2+3)*4'), 20);
      expect(evaluate('-2^2'), -4);
      expect(evaluate('2^3^2'), 512);
      expect(evaluate('10 % 4'), 2);
      expect(evaluate('1.5 / 0.5'), 3);
    });

    test('rejects non-expressions', () {
      for (final s in ['', 'abc', '2+', '(2', '2 3', '1/0', '42']) {
        expect(evaluate(s), isNull, reason: s);
      }
    });
  });

  group('launcher', () {
    final apps = [
      const LaunchItem('Visual Studio Code', 'open:C:/code.lnk'),
      const LaunchItem('Calculator', 'open:C:/calc.lnk'),
      const LaunchItem('Google Chrome', 'open:C:/chrome.lnk'),
    ];
    List<String> titles(String q) =>
        launcherResults(q, apps).map((e) => e.title).toList();

    test('ranks prefix over word-start over subsequence', () {
      expect(titles('cal').first, 'Calculator');
      expect(titles('chrome').first, 'Google Chrome');
      expect(titles('vsc').first, 'Visual Studio Code');
    });

    test('offers the calculator result first', () {
      final r = launcherResults('6*7', apps).first;
      expect(r.title, '= 42');
      expect(r.command, 'copy:42');
    });

    test('an empty query never puts a system command under Enter', () {
      expect(launcherResults('', apps).first.command, startsWith('panel:'));
    });

    test('recognises addresses', () {
      expect(launcherResults('example.com/a', apps).first.command,
          'open:https://example.com/a');
      expect(launcherResults('http://localhost:3000', apps).first.command,
          'open:http://localhost:3000');
    });

    test('routes search prefixes with encoding', () {
      expect(launcherResults('gh a&b', apps).first.command,
          'open:https://github.com/search?q=a%26b');
    });

    test('always ends with a web search and never opens other schemes', () {
      final r = launcherResults('file:///c:/x', apps);
      expect(r.last.command, startsWith('open:https://www.google.com/search'));
      expect(r.any((e) => e.command.startsWith('open:file')), isFalse);
    });
  });

  group('timer', () {
    test('countdown uses wall clock and reports once when done', () {
      fakeAsync((t) {
        final base = DateTime(2026);
        final done = <String>[];
        final m = TimerModule(bridge,
            now: () => base.add(t.elapsed), onDone: done.add);
        m.startCountdown(const Duration(minutes: 5));
        t.elapse(const Duration(minutes: 2));
        expect(m.display, '3:00');
        t.elapse(const Duration(minutes: 10));
        expect(m.running, isFalse);
        expect(done.length, 1);
        expect(t.periodicTimerCount, 0);
        m.dispose();
      });
    });

    test('pause holds the remaining time', () {
      fakeAsync((t) {
        final base = DateTime(2026);
        final m = TimerModule(bridge,
            now: () => base.add(t.elapsed), onDone: (_) {});
        m.startCountdown(const Duration(minutes: 5));
        t.elapse(const Duration(minutes: 1));
        m.pauseResume();
        expect(t.periodicTimerCount, 0);
        t.elapse(const Duration(hours: 1));
        m.pauseResume();
        expect(m.display, '4:00');
        m.dispose();
      });
    });

    test('pomodoro alternates work and break', () {
      fakeAsync((t) {
        final base = DateTime(2026);
        final done = <String>[];
        final m = TimerModule(bridge,
            now: () => base.add(t.elapsed), onDone: done.add);
        m.startPomodoro();
        t.elapse(const Duration(minutes: 25, seconds: 1));
        expect(m.label, 'Break');
        t.elapse(const Duration(minutes: 5, seconds: 1));
        expect(m.label, 'Focus');
        expect(done.length, 2);
        m.dispose();
      });
    });

    test('stopwatch counts up', () {
      fakeAsync((t) {
        final base = DateTime(2026);
        final m = TimerModule(bridge,
            now: () => base.add(t.elapsed), onDone: (_) {});
        m.startStopwatch();
        t.elapse(const Duration(hours: 1, seconds: 5));
        expect(m.display, '1:00:05');
        m.dispose();
      });
    });

    test('disable cancels the ticker and keep-awake', () {
      fakeAsync((t) {
        final base = DateTime(2026);
        final m = TimerModule(bridge,
            now: () => base.add(t.elapsed), onDone: (_) {});
        m.setKeepAwake(true);
        m.startStopwatch();
        m.disable();
        expect(t.periodicTimerCount, 0);
        expect(bridge.argsOf('keepAwake').last, false);
        m.dispose();
      });
    });
  });

  group('shelf', () {
    test('keeps unique paths, persists, and never deletes files', () async {
      final f = File('${tmp.path}/doc.txt')..writeAsStringSync('x');
      final s = ShelfModule(bridge, store('shelf'));
      s.add([f.path, f.path]);
      expect(s.paths, [f.path]);
      await s.flush();
      final again = ShelfModule(bridge, store('shelf'));
      await again.enable();
      expect(again.paths, [f.path]);
      again.remove(f.path);
      expect(again.paths, isEmpty);
      expect(f.existsSync(), isTrue);
      s.dispose();
      again.dispose();
    });

    test('drag-out skips files that no longer exist', () {
      final f = File('${tmp.path}/doc.txt')..writeAsStringSync('x');
      final s = ShelfModule(bridge, store('shelf'));
      s.add([f.path, '${tmp.path}/gone.txt']);
      s.dragOut(s.paths);
      expect(bridge.argsOf('dragOut').single, [f.path]);
      s.dispose();
    });
  });
}
