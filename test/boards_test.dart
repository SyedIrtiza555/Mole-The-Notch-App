import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notch_app/core/net.dart';
import 'package:notch_app/core/oauth.dart' as oauth;
import 'package:notch_app/core/store.dart';
import 'package:notch_app/core/sys.dart';
import 'package:notch_app/modules/calendars.dart';
import 'package:notch_app/modules/clipboard.dart';
import 'package:notch_app/modules/extensions.dart';
import 'package:notch_app/modules/file_tools.dart';
import 'package:notch_app/modules/ics.dart';
import 'package:notch_app/modules/lyrics.dart';
import 'package:notch_app/modules/notes_doc.dart';
import 'package:notch_app/modules/planner_doc.dart';
import 'package:notch_app/modules/rates.dart';
import 'package:notch_app/modules/shelf.dart';
import 'package:notch_app/modules/widgets.dart';
import 'package:notch_app/modules/widgets_doc.dart';
import 'package:notch_app/modules/world.dart';

import 'fake_bridge.dart';

class FakeNet extends Net {
  FakeNet(this.answer) : super(allowed: (_) => true);
  Object? Function(Uri url) answer;
  int sent = 0;

  @override
  Future<NetReply> send(String feature, String method, Uri url,
      {Map<String, String> headers = const {}, Object? body}) async {
    sent++;
    final a = answer(url);
    if (a is NetError) throw a;
    return NetReply(200, utf8.encode(a is String ? a : jsonEncode(a)));
  }
}

String hex(List<int> b) =>
    b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();

void main() {
  late Directory tmp;
  late FakeBridge bridge;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('notch_boards');
    bridge = FakeBridge();
  });
  tearDown(() => tmp.deleteSync(recursive: true));
  JsonStore store(String n) => JsonStore(File('${tmp.path}\\$n.json'));

  group('widgets', () {
    test('every ready-made layout fits its grid without overlap', () {
      for (final l in defaultLayouts()) {
        for (final a in l.items) {
          expect(a.x + a.w <= gridCols && a.y + a.h <= maxRows, isTrue);
          expect(sizesOf(a.kind), contains((a.w, a.h)));
          for (final b in l.items) {
            if (a != b) expect(a.hits(b), isFalse, reason: '${l.id} ${a.kind}');
          }
        }
      }
    });

    test('moving a tile makes room and never overlaps', () {
      final items = defaultLayouts().first.items;
      final t = items.last..x = 0..y = 0;
      expect(settle(items, t), isTrue);
      expect((t.x, t.y), (0, 0));
      for (final a in items) {
        for (final b in items) {
          if (a != b) expect(a.hits(b), isFalse);
        }
      }
    });

    test('a move with no room changes nothing', () {
      final items = [
        for (var y = 0; y < maxRows; y++)
          for (var x = 0; x < gridCols; x++)
            WidgetItem(WidgetKind.cpu, x, y, 1, 1),
      ];
      final t = items.first..w = 2;
      expect(settle(items, t), isFalse);
      expect(items[1].x, 1);
    });

    test('damaged layouts load without overlap', () {
      final l = WidgetLayout.fromJson({
        'id': 'a', 'name': 'A', 'items': [
          {'k': 'cpu', 'x': 99, 'y': -4, 'w': 1, 'h': 1},
          {'k': 'cpu', 'x': 3, 'y': 0, 'w': 1, 'h': 1},
          {'k': 'nothing'}, 7,
        ],
      })!;
      expect(l.items.length, 2);
      expect(l.items.first.hits(l.items.last), isFalse);
    });

    test('rules match hours, whole words and travel', () {
      final monday = DateTime(2026, 11, 30, 10);
      LayoutContext c(DateTime t, [List<(String, int)> e = const []]) =>
          LayoutContext(t, events: e);
      const work =
          LayoutRule('hours', from: 540, to: 1080, days: LayoutRule.weekdays);
      expect(work.matches(c(monday)), isTrue);
      expect(work.matches(c(DateTime(2026, 11, 29, 10))), isFalse);
      const night = LayoutRule('hours', from: 1320, to: 360);
      expect(night.matches(c(DateTime(2026, 11, 30, 23))), isTrue);
      expect(night.matches(c(DateTime(2026, 11, 30, 12))), isFalse);
      const date = LayoutRule('event', to: 120, text: 'dinner|date');
      expect(date.matches(c(monday, [('Product update', 10)])), isFalse);
      expect(date.matches(c(monday, [('Dinner, Sam', 90)])), isTrue);
      expect(date.matches(c(monday, [('Dinner, Sam', 300)])), isFalse);
    });

    test('a layout opens by rule, but not over a choice just made', () async {
      var now = DateTime(2026, 11, 30, 10);
      final w = WidgetsModule(store('w'), Sys(bridge.call),
          context: (n, wifi) => LayoutContext(n, wifi: wifi), now: () => now);
      await w.enable();
      await w.refresh();
      expect(w.current, 'work');
      now = DateTime(2026, 11, 30, 19);
      await w.refresh();
      expect(w.current, 'home');
      w.pick('vibe');
      await w.refresh();
      expect((w.current, w.suggested), ('vibe', 'home'));
      now = now.add(const Duration(minutes: 31));
      await w.refresh();
      expect(w.current, 'home');
      w.dispose();
    });

    test('edits can be undone, cancelled and kept', () async {
      final w = WidgetsModule(store('w'), Sys(bridge.call),
          context: (n, _) => LayoutContext(n));
      await w.enable();
      final before = w.layout.items.length;
      w.edit();
      expect(w.add(WidgetKind.battery), isTrue);
      w.undo();
      expect(w.items.length, before);
      w.add(WidgetKind.battery);
      w.cancel();
      expect(w.layout.items.length, before);
      w.edit();
      w.remove(w.items.first);
      w.keep();
      expect(w.layout.items.length, before - 1);
      await w.disable();
      final again = WidgetsModule(store('w'), Sys(bridge.call),
          context: (n, _) => LayoutContext(n));
      await again.enable();
      expect(again.layout.items.length, before - 1);
    });
  });

  group('world', () {
    test('the sun is where it should be', () {
      final noon = DateTime.utc(2026, 6, 21, 12);
      expect(sunHeight(noon, 0, 23.4), greaterThan(.99));
      expect(sunHeight(noon, 180, 0), lessThan(-.9));
      // The far north has no night in June and no day in December.
      expect(sunHeight(DateTime.utc(2026, 6, 21), 0, 80), greaterThan(0));
      expect(sunHeight(DateTime.utc(2026, 12, 21, 12), 0, 80), lessThan(0));
    });

    test('the map lists every city that has a zone', () {
      final d = WorldData.parse(File('assets/world.json').readAsStringSync());
      expect({for (final c in d.cities) c.name}, cityZones.keys.toSet());
      for (final c in d.cities) {
        expect(c.zone, cityZones[c.name]);
        expect(c.outline.getBounds().isEmpty, isFalse, reason: c.name);
      }
    });

    test('a sixth city replaces one that is not selected', () {
      final w = WorldModule(store('wo'), Sys(bridge.call))..selected = 'London';
      const lon = {'Tokyo': 139.0, 'London': 0.0, 'Paris': 2.0};
      w.toggle('Paris', lon);
      expect(w.pins.length, WorldModule.maxPins);
      expect(w.pins, containsAll(['London', 'Paris']));
      w.dispose();
    });

    test('an unknown offset gives no time', () async {
      final w = WorldModule(store('wo'), Sys(bridge.call));
      bridge.replies['zoneOffsets'] = [
        for (var i = 0; i < cityZones.length; i++) i == 0 ? -300 : -9999,
      ];
      await w.refresh(DateTime.utc(2026, 1, 1, 12));
      expect(w.timeIn('New York', DateTime.utc(2026, 1, 1, 12))!.hour, 7);
      expect(w.timeIn('London'), isNull);
    });
  });

  group('rates', () {
    bool known(String c) =>
        currencies.any((e) => e.code == c) || pegged.containsKey(c);

    test('questions people type', () {
      expect(askedRate('50 usd to eur', known),
          (amount: 50.0, from: 'USD', to: 'EUR'));
      expect(askedRate('€20 in bdt', known),
          (amount: 20.0, from: 'EUR', to: 'BDT'));
      expect(askedRate('100 yen', known),
          (amount: 100.0, from: 'JPY', to: null));
      expect(askedRate(r'$5 eur', known),
          (amount: 5.0, from: 'USD', to: 'EUR'));
      for (final q in ['12 in to cm', '50', 'usd', '5 usd to usd', '9 xyz']) {
        expect(askedRate(q, known), isNull, reason: q);
      }
    });

    test('old rates stay when the fetch fails', () async {
      var now = DateTime(2026, 11, 30, 9);
      final net = FakeNet((_) => {
            'rates': {'USD': 1, 'EUR': .8, 'GBP': .7, 'BAD': -1},
          });
      final r = RatesModule(store('r'), net, now: () => now);
      await r.enable();
      await r.refresh();
      expect(r.convert(50, 'USD', 'EUR'), 40);
      expect(r.convert(1, 'USD', 'AED'), 3.6725);
      expect(r.rates.containsKey('BAD'), isFalse);
      await r.refresh();
      expect(net.sent, 1, reason: 'fresh rates are not fetched again');
      now = now.add(const Duration(days: 1));
      net.answer = (_) => const NetError(0, 'No connection.');
      await r.refresh();
      expect((r.offline, r.convert(50, 'USD', 'EUR')), (true, 40));
      expect(r.age('USD', 'EUR'), 'Yesterday');
      expect(r.age('USD', 'AED'), 'Fixed');
      await r.disable();
    });

    test('nothing is asked while the feature is off', () async {
      final net = Net(allowed: (_) => false);
      final r = RatesModule(store('r'), net);
      await r.enable();
      await r.refresh();
      expect(r.rates, isEmpty);
      await expectLater(net.send('rates', 'GET', Uri.parse('https://x.test')),
          throwsA(isA<NetError>()));
    });

    test('plain addresses are refused', () async {
      await expectLater(
          Net(allowed: (_) => true)
              .send('x', 'GET', Uri.parse('http://example.test')),
          throwsA(isA<NetError>().having((e) => e.status, 'status', 400)));
    });
  });

  test('lyrics are read and followed', () {
    final l = parseLrc('[ti:x]\n[00:10.50]One\n[00:20][00:40.5]Two\nplain');
    expect([for (final e in l) e.text], ['One', 'Two', 'Two']);
    expect(lineAt(l, const Duration(seconds: 5)), -1);
    expect(lineAt(l, const Duration(seconds: 25)), 1);
    expect(l.last.at.inMilliseconds, 40500);
  });

  group('clipboard kinds', () {
    ClipKind k(String s) => ClipEntry(s, '', 0).kind;
    test('are told apart', () {
      expect(k('https://a.test/x'), ClipKind.link);
      expect(k('#FF9F45'), ClipKind.colour);
      expect(k('#FF9F45, #6DB8FF #6FD6B4'), ClipKind.palette);
      expect(k(r'C:\Users\a\b.png'), ClipKind.files);
      expect(k('const a = 1;'), ClipKind.code);
      expect(k('Meet at 5, see #123456 there'), ClipKind.text);
      expect(k('Lunch with Sam'), ClipKind.text);
    });
    test('pictures are kept to a limit and only in our folder', () async {
      final dir = Directory('${tmp.path}\\clips')..createSync();
      final outside = File('${tmp.path}\\mine.png')..writeAsStringSync('x');
      final c = ClipboardModule(bridge, store('c'),
          excludedApps: () => {'secret.exe'}, imageDir: dir);
      await c.enable();
      for (var i = 0; i < ClipboardModule.maxImages + 5; i++) {
        final f = File('${dir.path}\\$i.png')..writeAsStringSync('x');
        c.addImage(f.path, 10, 10, 'a.exe');
      }
      expect(c.entries.length, ClipboardModule.maxImages);
      c.addImage(outside.path, 1, 1, 'secret.exe');
      // Deletes run in the background: wait for them, not a fixed time.
      for (var i = 0; i < 750 && dir.listSync().length > ClipboardModule.maxImages; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(outside.existsSync(), isTrue);
      expect(dir.listSync().length, ClipboardModule.maxImages);
      expect(c.search('', ClipKind.image).length, ClipboardModule.maxImages);
      await c.disable();
    });
  });

  group('file tools', () {
    test('known answers for the hashes and ciphers', () {
      expect(hex(sha1(ascii.encode('abc'))),
          'a9993e364706816aba3e25717850c26c9cd0d89d');
      expect(hex(hmacSha1(ascii.encode('Jefe'),
              ascii.encode('what do ya want for nothing?'))),
          'effcdf6ae5eb2fa2d27416d5f184df9c259a7c79');
      expect(
          hex(pbkdf2Sha1(ascii.encode('password'),
              Uint8List.fromList(ascii.encode('salt')), 2, 20)),
          'ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957');
      expect(hex(oauth.sha256(ascii.encode('abc'))),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(hex(oauth.sha256(List.filled(119, 97))).length, 64);
    });

    test('a proof key matches the published example', () {
      const v = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
      expect(oauth.base64Url(oauth.sha256(ascii.encode(v))),
          'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
      expect(oauth.Pkce().verifier.length, greaterThanOrEqualTo(43));
    });

    test('a locked zip opens with its password', () {
      final z = buildLockedZip([
        ('a.txt', Uint8List.fromList(utf8.encode('hello hello hello'))),
      ], 'correct horse');
      final d = ByteData.sublistView(z);
      expect(d.getUint32(0, Endian.little), 0x04034b50);
      expect(d.getUint16(8, Endian.little), 99);
      // Undo it by hand, as any unzipper would.
      final nameLen = d.getUint16(26, Endian.little);
      final extraLen = d.getUint16(28, Endian.little);
      final size = d.getUint32(18, Endian.little);
      final o = 30 + nameLen + extraLen;
      final salt = z.sublist(o, o + 16);
      final keys = pbkdf2Sha1(utf8.encode('correct horse'), salt, 1000, 66);
      expect(z.sublist(o + 16, o + 18), keys.sublist(64, 66));
      final data = z.sublist(o + 18, o + size - 10);
      expect(hmacSha1(keys.sublist(32, 64), data).sublist(0, 10),
          z.sublist(o + size - 10, o + size));
      final plain = ZLibDecoder(raw: true)
          .convert(Aes256(keys.sublist(0, 32)).counter(data));
      expect(utf8.decode(plain), 'hello hello hello');
    });

    test('each block of a locked file is different', () {
      final key = Uint8List.fromList([for (var i = 0; i < 32; i++) i]);
      final a = Aes256(key).counter(Uint8List(40));
      final b = Aes256(key).counter(Uint8List(16));
      expect(a.sublist(0, 16), b);
      expect(a.sublist(16, 32), isNot(b));
    });

    test('a cleaned photo keeps its turn and loses its place', () {
      List<int> seg(int m, List<int> body) =>
          [0xFF, m, (body.length + 2) >> 8, (body.length + 2) & 255, ...body];
      final exif = [
        ...ascii.encode('Exif'), 0, 0, 0x49, 0x49, 42, 0, 8, 0, 0, 0, //
        1, 0, 0x12, 0x01, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0, 0, 0, 0, 0,
        ...ascii.encode('GPSSECRET'),
      ];
      final jpg = Uint8List.fromList([
        0xFF, 0xD8, ...seg(0xE1, exif), ...seg(0xFE, ascii.encode('note')), //
        ...seg(0xDB, List.filled(65, 1)), 0xFF, 0xDA, 0, 2, 9, 9, 0xFF, 0xD9,
      ]);
      final c = cleanJpeg(jpg)!;
      final s = latin1.decode(c);
      expect(s.contains('GPSSECRET') || s.contains('note'), isFalse);
      expect(c[2] == 0xFF && c[3] == 0xE1, isTrue);
      expect(c.sublist(c.length - 4), [9, 9, 0xFF, 0xD9]);
      expect(cleanJpeg(Uint8List.fromList([1, 2, 3, 4])), isNull);
    });

    test('a PDF points at each of its objects', () {
      final pdf = buildPdf([
        (Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), 300, 150),
        (Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]), 150, 300),
      ]);
      final s = latin1.decode(pdf);
      final at = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(s)![1]!);
      expect(s.substring(at, at + 4), 'xref');
      var n = 0;
      for (final m in RegExp(r'^(\d{10}) 00000 n', multiLine: true).allMatches(s)) {
        n++;
        expect(s.substring(int.parse(m[1]!)), startsWith('$n 0 obj'));
      }
      expect(n, 8);
      expect(s, contains('/MediaBox[0 0 144.00 72.00]'));
    });

    test('new files never take a name that is used', () async {
      File('${tmp.path}\\a.txt').writeAsStringSync('1');
      expect(freeName('${tmp.path}\\a.txt', '', 'txt'), endsWith('a 2.txt'));
      final t = FileTools(Sys(bridge.call));
      File('${tmp.path}\\b.txt').writeAsStringSync('2');
      expect((await t.rename('${tmp.path}\\a.txt', 'b.txt')).ok, isFalse);
      expect((await t.rename('${tmp.path}\\a.txt', r'..\c.txt')).ok, isFalse);
      expect((await t.rename('${tmp.path}\\a.txt', 'c.txt')).ok, isTrue);
      final d = Directory('${tmp.path}\\in')..createSync();
      File('${d.path}\\c.txt').writeAsStringSync('3');
      final m = await t.moveTo('${tmp.path}\\c.txt', d.path);
      expect(m.paths.single, endsWith('c 2.txt'));
      expect(File('${d.path}\\c.txt').readAsStringSync(), '3');
    });

    test('a zip is made beside the files', () async {
      File('${tmp.path}\\a.txt').writeAsStringSync('hello');
      final r = await FileTools(Sys(bridge.call)).zip(['${tmp.path}\\a.txt']);
      expect(r.error, '');
      expect(File(r.paths.single).readAsBytesSync().take(2), [0x50, 0x4B]);
    });
  });

  group('shelf', () {
    test('a drop on an action runs it, and one on the panel only adds',
        () async {
      final s = ShelfModule(bridge, store('s'));
      await s.enable();
      final f = File('${tmp.path}\\a.txt')..writeAsStringSync('x');
      s.actionAt = (p) => p.dx > 100 ? ShelfAction.copyPath : null;
      s.onEvent('drop', {'paths': [f.path], 'x': 10, 'y': 10});
      await Future<void>.delayed(Duration.zero);
      expect(bridge.argsOf('setClipboard'), isEmpty);
      s.onEvent('drop', {'paths': [f.path], 'x': 200, 'y': 10});
      for (var i = 0; i < 750 && bridge.argsOf('setClipboard').isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(bridge.argsOf('setClipboard').single, f.path);
      expect(s.paths, [f.path]);
      await s.disable();
    });

    test('actions offer themselves only to files they fit', () {
      expect(ShelfAction.readText.fits(['a.png']), isTrue);
      expect(ShelfAction.readText.fits(['a.docx']), isFalse);
      expect(ShelfAction.rename.fits(['a', 'b']), isFalse);
      expect(ShelfAction.split.fits(['a.pdf']), isTrue);
    });

    test('pinned files survive a clear', () async {
      final s = ShelfModule(bridge, store('s'));
      await s.enable();
      s.add(['a', 'b']);
      s.togglePin('a');
      s.clear();
      expect(s.paths, ['a']);
      await s.disable();
      await s.enable();
      expect(s.pinned, {'a'});
      await s.disable();
    });
  });

  group('extensions', () {
    test('packs may only do what was agreed', () {
      for (final a in [
        'open:https://a.test', 'copy:x', 'paste:x', 'keys:ctrl+h', //
        'media:next', 'window:pin', 'ui:notes', 'sys:lock',
      ]) {
        expect(actionProblem(a), isNull, reason: a);
      }
      for (final a in [
        r'open:C:\Windows\System32\calc.exe', 'open:file:///c:/x', //
        'open:javascript:alert(1)', 'open:ms-settings:', 'run:calc',
        'sys:shutdown', 'window:kill', 'paste:', 'quit', 'keys:a b',
        r'open:\\server\share',
      ]) {
        expect(actionProblem(a), isNotNull, reason: a);
      }
    });

    test('every pack that ships is sound', () {
      for (final e in builtInPacks.entries) {
        expect(parsePack(e.key, e.value).error, '', reason: e.key);
      }
    });

    test('a bad pack says which line is wrong', () {
      expect(parsePack('a', '{"name": "A",\n"commands": [,]}').error,
          startsWith('Line 2'));
      expect(
          parsePack('a',
                  '{"name": "A",\n"commands": [\n{"title": "x", "do": "run:y"}]}')
              .error,
          startsWith('Line 3'));
    });

    test('a pack is copied in once and off until it is chosen', () async {
      final on = <String>{};
      final x = ExtensionsModule(Directory('${tmp.path}\\ext'),
          isOn: on.contains);
      await x.enable();
      final f = File('${tmp.path}\\mine.json')
        ..writeAsStringSync(
            '{"name": "Mine", "commands": [{"title": "Go", "do": "ui:notes"}]}');
      expect(await x.add(f.path), '');
      expect(await x.add(f.path), isNotEmpty);
      expect(x.items, isEmpty);
      on.add('file:mine.json');
      expect(x.items.single.command, 'panel:notes');
    });
  });

  group('calendar files', () {
    // A zone an hour behind UTC all year.
    Future<List<int?>> zones(String z, List<DateTime> at) async =>
        [for (final _ in at) z == 'Test/Minus1' ? -60 : null];
    Future<IcsCalendar> read(String body, {int from = 0, int to = 40000}) =>
        parseIcs(
            'BEGIN:VCALENDAR\r\nX-WR-CALNAME:Team\r\n$body\r\nEND:VCALENDAR',
            cal: 'c',
            fromDay: from,
            toDay: to,
            zones: zones);
    String ev(String lines) =>
        'BEGIN:VEVENT\r\nUID:1\r\n$lines\r\nEND:VEVENT';

    test('a file that is not a calendar is refused', () async {
      await expectLater(
          parseIcs('hello', cal: 'c', fromDay: 0, toDay: 1, zones: zones),
          throwsA(isA<IcsError>()));
    });

    test('folding, escapes, links and length', () async {
      final r = await read(ev('SUMMARY:Lunch\\, then\r\n  a walk\r\n'
          'DTSTART:20260105T120000\r\nDTEND:20260105T133000\r\n'
          'LOCATION:Cafe\r\nDESCRIPTION:Join https://meet.google.com/abc-d now'));
      expect(r.name, 'Team');
      final i = r.items.single;
      expect((i.title, i.start, i.len), ('Lunch, then a walk', 720, 90));
      expect((i.place, i.url), ('Cafe', 'https://meet.google.com/abc-d'));
      expect(i.day, dayOf(DateTime(2026, 1, 5)));
    });

    test('zones and UTC become local time', () async {
      final u = (await read(ev('SUMMARY:a\r\nDTSTART:20260105T120000Z')))
          .items
          .single;
      final l = DateTime.utc(2026, 1, 5, 12).toLocal();
      expect((u.day, u.start), (dayOf(l), l.hour * 60 + l.minute));
      final z = (await read(
              ev('SUMMARY:a\r\nDTSTART;TZID=Test/Minus1:20260105T110000')))
          .items
          .single;
      expect((z.day, z.start), (u.day, u.start));
    });

    test('several days become one item a day', () async {
      final r = await read(ev('SUMMARY:Trip\r\nDTSTART;VALUE=DATE:20260105\r\n'
          'DTEND;VALUE=DATE:20260108'));
      expect(r.items.length, 3);
      expect(r.items.every((i) => i.start == null), isTrue);
    });

    test('repeats, exceptions and moved days', () async {
      final r = await read('${ev('SUMMARY:Standup\r\nDTSTART:20260105T090000\r\n'
              'RRULE:FREQ=WEEKLY;BYDAY=MO,WE;COUNT=5\r\n'
              'EXDATE:20260107T090000')}\r\n'
          '${ev('SUMMARY:Standup\r\nRECURRENCE-ID:20260112T090000\r\n'
              'DTSTART:20260113T100000')}');
      expect([for (final i in r.items) dateOf(i.day!).day]..sort(),
          [5, 13, 14, 19]);
    });

    test('monthly and yearly patterns', () async {
      Future<List<String>> days(String rule, {String start = '20260101'}) async =>
          [
            for (final i in (await read(ev(
                        'SUMMARY:x\r\nDTSTART;VALUE=DATE:$start\r\nRRULE:$rule')))
                    .items)
              '${dateOf(i.day!).month}/${dateOf(i.day!).day}',
          ];
      expect(await days('FREQ=MONTHLY;BYDAY=2TU;COUNT=3'),
          ['1/13', '2/10', '3/10']);
      expect(await days('FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3'),
          ['1/31', '2/28', '3/31']);
      expect(
          await days('FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1;COUNT=2'),
          ['1/30', '2/27']);
      expect(await days('FREQ=YEARLY;COUNT=2'), ['1/1', '1/1']);
      expect(await days('FREQ=DAILY;INTERVAL=2;UNTIL=20260105'),
          ['1/1', '1/3', '1/5']);
    });

    test('an end in UTC keeps the last day in a zone ahead of it', () async {
      Future<List<int?>> tokyo(String z, List<DateTime> at) async =>
          [for (final _ in at) 540];
      final r = await parseIcs(
          'BEGIN:VCALENDAR\r\n${ev('SUMMARY:x\r\n'
              'DTSTART;TZID=Asia/Tokyo:20260105T090000\r\n'
              'RRULE:FREQ=DAILY;UNTIL=20260107T000000Z')}\r\nEND:VCALENDAR',
          cal: 'c', fromDay: 0, toDay: 40000, zones: tokyo);
      expect(r.items.length, 3);
    });

    test('rules that never come round end at once', () async {
      for (final rule in [
        'FREQ=MONTHLY;BYMONTHDAY=32', 'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30', //
        'FREQ=MONTHLY;BYDAY=6MO', 'FREQ=MONTHLY;BYDAY=MO;BYSETPOS=9',
      ]) {
        final r =
            await read(ev('SUMMARY:x\r\nDTSTART:20260101T090000\r\nRRULE:$rule'));
        expect(r.items, isEmpty, reason: rule);
      }
    });

    test('what is written can be read back', () async {
      final items = [
        PlanItem(
            id: 'a',
            kind: PlanKind.event,
            emoji: '🎨',
            title: 'Review; with, marks \\ and a long title that has to be folded over lines',
            day: dayOf(DateTime(2026, 1, 5)),
            start: 630,
            len: 45,
            repeat: Repeat.daily),
        PlanItem(id: 't', title: 'No day'),
      ];
      final text = writeIcs(items, stamp: DateTime.utc(2026));
      expect(text.split('\r\n').every((l) => l.length <= 75), isTrue);
      final r = await parseIcs(text,
          cal: 'c',
          fromDay: dayOf(DateTime(2026, 1, 5)),
          toDay: dayOf(DateTime(2026, 1, 7)),
          zones: zones);
      expect(r.items.length, 3);
      expect(r.items.first.title, '🎨 ${items.first.title}');
      expect((r.items.first.start, r.items.first.len), (630, 45));
    });

    test('accounts give items in local time', () {
      final g = googleItems({
        'id': 'x',
        'summary': 'Call',
        'start': {'dateTime': '2026-01-05T12:00:00Z'},
        'end': {'dateTime': '2026-01-05T12:30:00Z'},
        'hangoutLink': 'https://meet.google.com/a',
      }, 'g1').single;
      final l = DateTime.utc(2026, 1, 5, 12).toLocal();
      expect((g.start, g.len, g.url),
          (l.hour * 60 + l.minute, 30, 'https://meet.google.com/a'));
      final o = outlookItems({
        'id': 'y',
        'subject': 'Call',
        'start': {'dateTime': '2026-01-05T12:00:00.0000000'},
        'end': {'dateTime': '2026-01-05T12:30:00.0000000'},
      }, 'o1').single;
      expect((o.start, o.day), (g.start, g.day));
      expect(googleItems({'id': 'z', 'status': 'cancelled'}, 'g'), isEmpty);
      expect(outlookItems({'id': 'z', 'start': 4}, 'g'), isEmpty);
    });
  });

  test('an event can only open a web page', () {
    for (final u in [
      r'C:\Windows\System32\calc.exe', 'file:///c:/x', 'javascript:alert(1)', //
      'ms-settings:', 'https://', '', 5, null,
    ]) {
      expect(PlanItem.fromJson({'id': 'a', 'url': u})!.url, '', reason: '$u');
    }
    expect(PlanItem.fromJson({'id': 'a', 'url': 'https://x.test/a'})!.url,
        'https://x.test/a');
  });

  test('groups can be renamed and notes restyled', () {
    final d = NotesDoc()
      ..groups = ['A', 'B']
      ..notes = [Note.fromJson({'id': 'n', 'text': 'x', 'group': 'A'})!];
    expect(d.apply({'op': 'renGroup', 'group': 'A', 'to': 'B'}), isFalse);
    expect(d.apply({'op': 'renGroup', 'group': 'A', 'to': 'C'}), isTrue);
    expect((d.groups.first, d.notes.single.group), ('C', 'C'));
    for (var i = 0; i < 3; i++) {
      d.apply({'op': 'style', 'id': 'n'});
    }
    expect(d.notes.single.style, 0);
  });
}
