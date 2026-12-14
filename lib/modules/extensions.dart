import 'dart:convert';
import 'dart:io';

import '../core/module.dart';
import 'launcher.dart';

/// One thing a pack adds to the palette.
class PackCommand {
  const PackCommand(this.title, this.action, this.hint);
  final String title, action, hint;
}

class Pack {
  const Pack(this.id, this.name, this.art, this.commands,
      {this.file = '', this.error = ''});
  final String id, name, art, file;

  /// Why the pack cannot be used, or empty.
  final String error;
  final List<PackCommand> commands;

  bool get opensPages => commands.any((c) => c.action.startsWith('open:'));
  bool get pastes => commands.any(
      (c) => c.action.startsWith('paste:') || c.action.startsWith('copy:'));
}

const packArts = {'links', 'writing', 'colour', 'cards', 'clock', 'plain'};

const _windowOps = {
  'pin', 'center', 'ghost', 'ghost-up', 'ghost-down', 'min', 'max', //
  'close', 'left', 'right', 'top', 'bottom',
};

/// Null when [a] is allowed, otherwise what is wrong with it. Packs are data:
/// they can never start a program or open a local file.
String? actionProblem(String a) {
  final i = a.indexOf(':');
  final kind = i < 0 ? a : a.substring(0, i);
  final arg = i < 0 ? '' : a.substring(i + 1);
  String? one(Set<String> ok) =>
      ok.contains(arg) ? null : '“$a” is not an action';
  switch (kind) {
    case 'open':
      final u = Uri.tryParse(arg);
      return u != null &&
              {'https', 'http', 'mailto'}.contains(u.scheme) &&
              (u.scheme == 'mailto' || u.host.isNotEmpty)
          ? null
          : '“$a” is not a web address';
    case 'copy' || 'paste':
      return arg.isNotEmpty && arg.length <= 20000
          ? null
          : '“$kind:” needs some text';
    case 'keys':
      return RegExp(r'^[a-z0-9+\[\];,./\\`=\-]+$').hasMatch(arg)
          ? null
          : '“$a” is not a shortcut';
    case 'media':
      return one({'toggle', 'next', 'prev'});
    case 'volume':
      return one({'up', 'down', 'mute'});
    case 'mic':
      return one({'toggle'});
    case 'window':
      return one(_windowOps);
    case 'desktop':
      return one({'next', 'prev', 'taskview', 'show'});
    case 'sys':
      return one({'lock'});
    case 'ui':
      return RegExp(r'^[a-z]+$').hasMatch(arg) ? null : '“$a” is not a panel';
  }
  return '“$a” is not an action';
}

int _lineOf(String text, int offset) =>
    '\n'.allMatches(text.substring(0, offset.clamp(0, text.length))).length + 1;

/// Reads a pack, naming the first line that is wrong.
Pack parsePack(String id, String text, {String file = ''}) {
  Pack bad(String name, int line, String why) => Pack(id, name, 'plain', const [],
      file: file, error: 'Line $line: $why');
  final Object? j;
  try {
    j = jsonDecode(text);
  } on FormatException catch (e) {
    return bad(id, _lineOf(text, e.offset ?? 0), 'this is not valid JSON');
  }
  if (j is! Map) return bad(id, 1, 'a pack starts with {');
  int at(Object? v) {
    final s = jsonEncode(v);
    final i = text.indexOf(s);
    return i < 0 ? 1 : _lineOf(text, i);
  }

  final name = j['name'];
  if (name is! String || name.trim().isEmpty) {
    return bad(id, 1, 'the pack needs a name');
  }
  final list = j['commands'];
  if (list is! List || list.isEmpty) {
    return bad(name, 1, 'the pack needs commands');
  }
  final out = <PackCommand>[];
  for (final c in list.take(200)) {
    if (c is! Map || c['title'] is! String || c['do'] is! String) {
      return bad(name, c is Map ? at(c['title'] ?? c['do']) : at(c),
          'a command needs a title and a do');
    }
    final problem = actionProblem(c['do'] as String);
    if (problem != null) return bad(name, at(c['do']), problem);
    out.add(PackCommand(c['title'] as String, c['do'] as String,
        c['hint'] is String ? c['hint'] as String : name));
  }
  return Pack(id, name, packArts.contains(j['art']) ? j['art'] as String : 'plain',
      out, file: file);
}

/// Packs that come with Notch. Nothing is on until it is chosen.
const builtInPacks = <String, String>{
  'developer-links': '''
{"name": "Developer links", "art": "links", "commands": [
  {"title": "GitHub", "do": "open:https://github.com"},
  {"title": "Stack Overflow", "do": "open:https://stackoverflow.com"},
  {"title": "MDN web docs", "do": "open:https://developer.mozilla.org"},
  {"title": "Can I use", "do": "open:https://caniuse.com"},
  {"title": "Regex tester", "do": "open:https://regex101.com"}
]}''',
  'writing-kit': '''
{"name": "Writing kit", "art": "writing", "commands": [
  {"title": "Em dash", "do": "paste:—"},
  {"title": "Ellipsis", "do": "paste:…"},
  {"title": "Curly quotes", "do": "paste:“”"},
  {"title": "Thanks, short", "do": "paste:Thank you, that works for me."},
  {"title": "Find and replace", "do": "keys:ctrl+h"}
]}''',
  'colour-lab': '''
{"name": "Colour lab", "art": "colour", "commands": [
  {"title": "Ember", "do": "copy:#FF9F45", "hint": "Colour"},
  {"title": "Sky", "do": "copy:#6DB8FF", "hint": "Colour"},
  {"title": "Mint", "do": "copy:#6FD6B4", "hint": "Colour"},
  {"title": "Rose", "do": "copy:#FF8FB3", "hint": "Colour"}
]}''',
  'study-cards': '''
{"name": "Study cards", "art": "cards", "commands": [
  {"title": "Start a 25 min focus", "do": "ui:timer"},
  {"title": "Open notes", "do": "ui:notes"},
  {"title": "Wikipedia", "do": "open:https://en.wikipedia.org"}
]}''',
  'desk-clock': '''
{"name": "Desk clock", "art": "clock", "commands": [
  {"title": "World clock", "do": "ui:world"},
  {"title": "Timer", "do": "ui:timer"}
]}''',
};

class ExtensionsModule extends NotchModule {
  ExtensionsModule(this.dir, {required this.isOn});

  final Directory dir;
  final bool Function(String id) isOn;
  List<Pack> packs = [];

  @override
  String get id => 'extensions';

  @override
  Future<void> enable() async {
    await super.enable();
    await reload();
  }

  @override
  Future<void> disable() async {
    await super.disable();
    packs = [];
    notifyListeners();
  }

  Future<void> reload() async {
    final out = [
      for (final e in builtInPacks.entries) parsePack(e.key, e.value),
    ];
    if (await dir.exists()) {
      final files = await dir
          .list()
          .where((f) => f is File && f.path.toLowerCase().endsWith('.json'))
          .toList();
      files.sort((a, b) => a.path.compareTo(b.path));
      for (final f in files.take(60)) {
        final name = f.uri.pathSegments.last;
        try {
          if (await (f as File).length() > 512 * 1024) {
            out.add(Pack(name, name, 'plain', const [],
                file: f.path, error: 'This file is larger than 512 kB'));
            continue;
          }
          out.add(parsePack('file:$name', await f.readAsString(), file: f.path));
        } on FileSystemException {
          out.add(Pack(name, name, 'plain', const [],
              file: f.path, error: 'This file could not be read'));
        }
      }
    }
    packs = out;
    notifyListeners();
  }

  /// Copies a pack file in. Returns a sentence when it cannot be used.
  Future<String> add(String path) async {
    final f = File(path);
    if (await f.length() > 512 * 1024) return 'This file is larger than 512 kB.';
    final text = await f.readAsString();
    final name = f.uri.pathSegments.last;
    final p = parsePack('file:$name', text);
    await dir.create(recursive: true);
    final to = File('${dir.path}${Platform.pathSeparator}$name');
    if (await to.exists()) return 'A pack with that file name is already here.';
    await to.writeAsString(text, flush: true);
    await reload();
    return p.error;
  }

  /// What the enabled packs add to the palette.
  List<LaunchItem> get items => [
        for (final p in packs)
          if (p.error.isEmpty && isOn(p.id))
            for (final c in p.commands)
              LaunchItem(c.title, _command(c.action), hint: c.hint),
      ];

  static String _command(String a) {
    final i = a.indexOf(':');
    final kind = a.substring(0, i), arg = a.substring(i + 1);
    return switch (kind) {
      'open' || 'copy' || 'paste' => a,
      'ui' => 'panel:$arg',
      _ => 'action:$a',
    };
  }
}
