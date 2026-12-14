import 'dart:convert';
import 'dart:io';

import '../core/store.dart' show swapIn;
import 'markdown.dart';

/// One entry of a profile's tree, its path relative to the profile.
typedef Entry = ({String path, bool dir, int depth});

/// The files of one profile: `<Documents>\Notchy App - Profiles\<profile>\`.
/// Plain files only; nothing is kept about them that they do not hold, apart
/// from the recent texts below, which can always be read again.
class Workspace {
  Workspace(this.home, {this._profile = 'Work'});

  /// The folder that holds every profile.
  final Directory home;
  String _profile;
  String get profile => _profile;

  /// Another profile has other files under the same names, so the cache goes.
  set profile(String p) {
    if (p == _profile) return;
    _profile = p;
    _recent.clear();
  }

  static const folderName = 'Notchy App - Profiles';
  static const starterProfiles = ['Home', 'Work', 'Vibe Coding'];

  /// Recently opened files, newest last: their text, so reopening is instant.
  /// At most [cacheFiles] files and [cacheChars] characters together.
  static const cacheFiles = 20, cacheChars = 4 << 20;
  final _recent = <String, String>{};

  Directory get root => Directory('${home.path}${Platform.pathSeparator}$profile');

  /// Makes the starter profiles once; never touches what is there.
  Future<void> prepare() async {
    for (final p in starterProfiles) {
      await Directory('${home.path}${Platform.pathSeparator}$p').create(recursive: true);
    }
  }

  Future<List<String>> profiles() async => [
        if (await home.exists())
          for (final e in await home.list().toList())
            if (e is Directory) e.uri.pathSegments.where((s) => s.isNotEmpty).last,
      ]..sort();

  // ---------------------------------------------------------------- paths

  /// The full path of [rel], or null when it would lead out of the profile.
  String? resolve(String rel) {
    final clean = rel.replaceAll('/', '\\');
    if (clean.isEmpty ||
        clean.startsWith('\\') ||
        clean.contains(':') ||
        clean.split('\\').any((p) => p == '..' || p == '.')) {
      return null;
    }
    return '${root.path}\\$clean';
  }

  String relOf(String abs) => abs.substring(root.path.length + 1);

  // ----------------------------------------------------------------- tree

  /// Folders first, then files, by name; hidden and temporary files left out.
  Future<List<Entry>> tree() async {
    final out = <Entry>[];
    Future<void> walk(Directory d, int depth) async {
      final all = await d.list().toList();
      bool shown(FileSystemEntity e) {
        final n = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
        return !n.startsWith('.') && !n.endsWith('.tmp');
      }

      final dirs = [for (final e in all) if (e is Directory && shown(e)) e]
        ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      final files = [for (final e in all) if (e is File && shown(e)) e]
        ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
      for (final x in dirs) {
        out.add((path: relOf(x.path), dir: true, depth: depth));
        await walk(x, depth + 1);
      }
      for (final f in files) {
        out.add((path: relOf(f.path), dir: false, depth: depth));
      }
    }

    if (await root.exists()) await walk(root, 0);
    return out;
  }

  // ------------------------------------------------------------ read, write

  Future<String> read(String rel) async {
    final hit = _recent.remove(rel);
    if (hit != null) return _remember(rel, hit);
    final p = resolve(rel);
    if (p == null) throw FileSystemException('Outside the profile', rel);
    final bytes = await File(p).readAsBytes();
    // A byte-order mark is dropped; anything that is not UTF-8 reads as Latin-1.
    var text = bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF
        ? utf8.decode(bytes.sublist(3), allowMalformed: true)
        : _decode(bytes);
    text = text.replaceAll('\r\n', '\n');
    return _remember(rel, text);
  }

  static String _decode(List<int> b) {
    try {
      return utf8.decode(b);
    } on FormatException {
      return latin1.decode(b);
    }
  }

  String _remember(String rel, String text) {
    _recent[rel] = text;
    var size = _recent.values.fold(0, (a, b) => a + b.length);
    while (_recent.length > cacheFiles || (size > cacheChars && _recent.length > 1)) {
      size -= _recent.remove(_recent.keys.first)!.length;
    }
    return text;
  }

  List<String> get recent => _recent.keys.toList().reversed.toList();

  /// Forgets a cached copy, after the file changed outside Notch.
  void forget(String rel) => _recent.remove(rel);

  /// Saves still running, per file: the editor and a sticky can save the
  /// same file at once, and two saves must not share its temporary file.
  final _saving = <String, Future<void>>{};

  /// Writes through a temporary file, so a crash never leaves half a note.
  /// Saves of one file run one after another, in the order they were asked.
  Future<void> write(String rel, String text) => _saving[rel] =
      (_saving[rel] ?? Future<void>.value())
          .catchError((Object _) {}) // a failed save must not stop later ones
          .then((_) => _write(rel, text));

  Future<void> _write(String rel, String text) async {
    final p = resolve(rel);
    if (p == null) throw FileSystemException('Outside the profile', rel);
    final f = File(p);
    await f.parent.create(recursive: true);
    final tmp = File('$p.tmp');
    await tmp.writeAsString(text, flush: true);
    await swapIn(tmp, p);
    _remember(rel, text);
  }

  /// [write], then reads the file back from disk; throws when it differs.
  Future<void> writeChecked(String rel, String text) async {
    await write(rel, text);
    forget(rel);
    if (await read(rel) != text.replaceAll('\r\n', '\n')) {
      throw FileSystemException('Read back differs', rel);
    }
  }

  /// Removes a file of the profile; one already gone is fine.
  Future<void> delete(String rel) async {
    final p = resolve(rel);
    if (p == null) return;
    try {
      await File(p).delete();
      _recent.remove(rel);
    } on FileSystemException {
      // already gone
    }
  }

  /// A new note named like [name], never replacing one: `Name 2.md` and so on.
  Future<String> create(String folder, String name) async {
    final base = name.trim().isEmpty ? 'Untitled' : name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
    for (var n = 1;; n++) {
      final rel = '${folder.isEmpty ? '' : '$folder\\'}$base${n == 1 ? '' : ' $n'}.md';
      final p = resolve(rel);
      if (p != null && !await File(p).exists()) {
        await write(rel, '');
        return rel;
      }
    }
  }

  Future<void> makeFolder(String rel) async {
    final p = resolve(rel);
    if (p != null) await Directory(p).create(recursive: true);
  }

  /// Renames within the profile; false when the name is taken.
  Future<bool> rename(String rel, String to) async {
    final a = resolve(rel), b = resolve(to);
    if (a == null || b == null || await FileSystemEntity.type(b) != FileSystemEntityType.notFound) {
      return false;
    }
    await (await FileSystemEntity.isDirectory(a) ? Directory(a) : File(a)).rename(b);
    final t = _recent.remove(rel);
    if (t != null) _remember(to, t);
    return true;
  }

  // ---------------------------------------------------------------- search

  static const _textTypes = {
    'md', 'markdown', 'txt', 'json', 'jsonc', 'jsonl', 'csv', 'tsv', 'toml', //
    'ini', 'env', 'config', 'yaml', 'yml', 'xml', 'html', 'css', 'js', 'ts',
    'dart', 'py', 'c', 'cpp', 'h', 'cs', 'go', 'rs', 'java', 'sql', 'log', 'mermaid',
  };

  static String kindOf(String rel) {
    final e = rel.contains('.') ? rel.substring(rel.lastIndexOf('.') + 1).toLowerCase() : '';
    if (e == 'md' || e == 'markdown') return 'md';
    if (_textTypes.contains(e)) return 'text';
    if (const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}.contains(e)) return 'image';
    if (e == 'pdf') return 'pdf';
    return 'other';
  }

  /// Text files whose name or text holds [q], with the first matching line.
  Future<List<({String path, String line})>> search(String q) async {
    final needle = q.trim().toLowerCase();
    if (needle.isEmpty) return const [];
    final out = <({String path, String line})>[];
    for (final e in await tree()) {
      if (e.dir) continue;
      if (e.path.toLowerCase().contains(needle)) {
        out.add((path: e.path, line: ''));
      } else if (kindOf(e.path) != 'other' && kindOf(e.path) != 'image' && kindOf(e.path) != 'pdf') {
        final f = File(resolve(e.path)!);
        if (await f.length() > 2 << 20) continue;
        final line = (await read(e.path))
            .split('\n')
            .where((l) => l.toLowerCase().contains(needle))
            .firstOrNull;
        if (line != null) out.add((path: e.path, line: line.trim()));
      }
      if (out.length >= 50) break;
    }
    return out;
  }

  /// Notes that link to [rel] with `[[its name]]`.
  Future<List<String>> backlinks(String rel) async {
    final name = rel.split('\\').last.replaceAll(RegExp(r'\.md$'), '');
    return [
      for (final e in await tree())
        if (!e.dir && kindOf(e.path) == 'md' && e.path != rel)
          if (parseMd(await read(e.path)).links.contains(name)) e.path,
    ];
  }

  /// The note a `[[link]]` names, anywhere in the profile.
  Future<String?> find(String name) async => (await tree())
      .where((e) => !e.dir && e.path.split('\\').last.toLowerCase() == '${name.toLowerCase()}.md')
      .map((e) => e.path)
      .firstOrNull;
}
