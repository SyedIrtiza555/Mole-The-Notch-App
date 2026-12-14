import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/config.dart';
import 'package:notch_app/core/store.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('notch_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('JsonStore', () {
    test('round-trips', () async {
      final s = JsonStore(File('${tmp.path}/a.json'));
      await s.save({'x': 1});
      expect(await s.load(), {'x': 1});
    });

    test('missing file loads null', () async {
      expect(await JsonStore(File('${tmp.path}/none.json')).load(), isNull);
    });

    test('truncated file falls back to the newest backup', () async {
      final f = File('${tmp.path}/a.json');
      final s = JsonStore(f);
      await s.save({'v': 1});
      await s.save({'v': 2});
      await s.save({'v': 3});
      f.writeAsStringSync('{"v":');
      expect(await s.load(), {'v': 2});
    });

    test('a corrupt primary never overwrites good backups', () async {
      final f = File('${tmp.path}/a.json');
      final s = JsonStore(f);
      await s.save({'v': 1});
      await s.save({'v': 2});
      f.writeAsStringSync('');
      await s.save({'v': 3});
      f.writeAsStringSync('');
      expect(await s.load(), {'v': 1});
    });

    test('keeps at most three backups', () async {
      final s = JsonStore(File('${tmp.path}/a.json'));
      for (var i = 0; i < 8; i++) {
        await s.save({'v': i});
      }
      final names = tmp.listSync().map((e) => e.uri.pathSegments.last).toSet();
      expect(names,
          {'a.json', 'a.json.bak1', 'a.json.bak2', 'a.json.bak3'});
    });

    test('one failed save does not stop the next ones', () async {
      final f = File('${tmp.path}/a.json');
      final s = JsonStore(f);
      // A folder where the temporary file goes: this save must fail.
      final block = Directory('${f.path}.tmp')..createSync();
      await expectLater(s.save({'x': 1}), throwsA(isA<FileSystemException>()));
      block.deleteSync();
      await s.save({'x': 2});
      expect(await s.load(), {'x': 2});
    });

    test('overlapping saves finish in call order', () async {
      final s = JsonStore(File('${tmp.path}/a.json'));
      await Future.wait([for (var i = 0; i < 20; i++) s.save({'v': i})]);
      expect(await s.load(), {'v': 19});
    });
  });

  group('data directory', () {
    test('environment override wins', () {
      final d = resolveDataDir(
          exeDir: tmp.path, env: {'NOTCH_DATA_DIR': '${tmp.path}/x'});
      expect(d.path, '${tmp.path}/x');
    });

    test('portable folder beside the executable beats LOCALAPPDATA', () {
      Directory('${tmp.path}/notch-data').createSync();
      final d = resolveDataDir(
          exeDir: tmp.path, env: {'LOCALAPPDATA': '${tmp.path}/l'});
      expect(d.path, endsWith('notch-data'));
    });

    test('falls back to LOCALAPPDATA', () {
      final d = resolveDataDir(
          exeDir: tmp.path, env: {'LOCALAPPDATA': '${tmp.path}/l'});
      expect(d.path, startsWith('${tmp.path}/l'));
      expect(d.path, endsWith('NotchApp'));
    });
  });

  group('AppConfig', () {
    test('out-of-range tuning is clamped', () {
      final c = AppConfig.fromJson({
        'tuning': {'gesturePx': 1, 'anchorReleaseMs': 99999, 'edgePx': 50},
      });
      expect(c.tuning['gesturePx'], 10);
      expect(c.tuning['anchorReleaseMs'], 2000);
      expect(c.tuning['edgePx'], 2);
    });

    test('wrong types and unknown keys fall back to defaults', () {
      final c = AppConfig.fromJson({
        'tuning': {'gesturePx': 'abc', 'bogus': 4},
        'disabledModules': 'nope',
        'bindings': [1],
      });
      expect(c.tuning['gesturePx'], 30);
      expect(c.tuning.containsKey('bogus'), isFalse);
      expect(c.disabledModules, isEmpty);
      expect(c.bindings, isEmpty);
    });

    test('overrides merge over defaults and an empty action disables', () {
      final c = AppConfig.fromJson({
        'bindings': {'gesture:L': 'keys:ctrl+z', 'corner:tl': ''},
      });
      expect(c.effectiveBindings['gesture:L'], 'keys:ctrl+z');
      expect(c.effectiveBindings.containsKey('corner:tl'), isFalse);
      expect(c.effectiveBindings['gesture:R'], isNotEmpty);
    });

    test('survives a JSON round trip', () {
      final c = AppConfig.fromJson({
        'hideFromCapture': true,
        'disabledModules': ['media'],
        'tuning': {'gestures': false, 'hoverDwellMs': 200},
      });
      final d = AppConfig.fromJson(c.toJson());
      expect(d.hideFromCapture, isTrue);
      expect(d.disabledModules, {'media'});
      expect(d.tuning['hoverDwellMs'], 200);
      expect(d.switches['gestures'], isFalse);
    });

    test('every default binding has a readable trigger and action', () {
      for (final e in defaultBindings.entries) {
        expect(describeTrigger(e.key), isNot(contains(':')), reason: e.key);
        expect(describeAction(e.value), isNot(contains(':')), reason: e.value);
      }
    });
  });
}
