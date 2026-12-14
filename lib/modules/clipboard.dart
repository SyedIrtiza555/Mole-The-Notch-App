import 'dart:async';
import 'dart:io';
import 'dart:ui' show Color;

import '../core/bridge.dart';
import '../core/module.dart';
import '../core/store.dart';

enum ClipKind { text, link, colour, palette, image, code, files }

final _hex = RegExp(
    r'#(?:[0-9a-f]{8}|[0-9a-f]{6}|[0-9a-f]{3})(?![0-9a-f])',
    caseSensitive: false);
final _link = RegExp(
    r'^(https?://\S+|(?:[a-z0-9-]+\.)+[a-z]{2,}(?:/\S*)?)$',
    caseSensitive: false);
final _path = RegExp(r'^(?:[A-Za-z]:\\|\\\\)[^\n]+$');
final _code = RegExp(
    r'^\s*(?:\$ |npm |git |flutter |cd |const |let |var |def |class |import |#include|function |SELECT )|[;{}]\s*$|=>|</\w+>',
    multiLine: true);

Color? hexColor(String s) {
  var h = s.replaceFirst('#', '');
  if (h.length == 3) h = h.split('').map((c) => c * 2).join();
  if (h.length != 6 && h.length != 8) return null;
  final v = int.tryParse(h.substring(0, 6), radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

class ClipEntry {
  ClipEntry(this.text, this.sourceExe, this.at,
      {this.pinned = false, this.image = '', this.w = 0, this.h = 0})
      : _lower = text.toLowerCase();

  final String text, sourceExe;
  final int at;

  /// A saved picture and its size; empty for text.
  final String image;
  final int w, h;

  late final List<Color> colours = [
    if (text.length < 400)
      for (final m in _hex.allMatches(text)) ?hexColor(m[0]!),
  ];

  late final ClipKind kind = () {
    if (image.isNotEmpty) return ClipKind.image;
    final s = text.trim();
    if (s.length < 400 && colours.isNotEmpty) {
      final rest = s.replaceAll(_hex, '').replaceAll(RegExp(r'[\s,;]'), '');
      if (rest.isEmpty) {
        return colours.length > 2 ? ClipKind.palette : ClipKind.colour;
      }
    }
    if (s.length < 2000 && _link.hasMatch(s)) return ClipKind.link;
    final lines = s.split('\n');
    if (lines.length < 101 && lines.every((l) => _path.hasMatch(l.trim()))) {
      return ClipKind.files;
    }
    return s.length < 4000 && _code.hasMatch(s) ? ClipKind.code : ClipKind.text;
  }();

  /// One line that stands for it.
  String get label => image.isNotEmpty
      ? 'Picture, $w × $h'
      : (text.length > 200 ? text.substring(0, 200) : text)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  bool pinned;
  final String _lower;

  static ClipEntry? fromJson(Object? j) =>
      j is Map &&
              j['text'] is String &&
              ((j['text'] as String).isNotEmpty || j['image'] is String)
          ? ClipEntry(
              j['text'] as String,
              j['sourceExe'] is String ? j['sourceExe'] as String : '',
              j['at'] is int ? j['at'] as int : 0,
              pinned: j['pinned'] == true,
              image: j['image'] is String ? j['image'] as String : '',
              w: j['w'] is int ? j['w'] as int : 0,
              h: j['h'] is int ? j['h'] as int : 0,
            )
          : null;

  Map<String, Object> toJson() => {
        'text': text,
        'sourceExe': sourceExe,
        'at': at,
        'pinned': pinned,
        if (image.isNotEmpty) ...{'image': image, 'w': w, 'h': h},
      };
}

class ClipboardModule extends NotchModule {
  ClipboardModule(this._bridge, this._store,
      {required this.excludedApps, this.imageDir}) {
    _save = DebouncedSave(
        _store, () => [for (final e in entries) e.toJson()]);
  }

  static const maxUnpinned = 500, maxImages = 30;

  /// Where copied pictures are kept; null keeps none.
  final Directory? imageDir;

  final Bridge _bridge;
  final JsonStore _store;
  final Set<String> Function() excludedApps;
  late final DebouncedSave _save;
  List<ClipEntry> entries = [];

  @override
  String get id => 'clipboard';

  @override
  Future<void> enable() async {
    await super.enable();
    final j = await _store.load();
    entries = j is List
        ? j.map(ClipEntry.fromJson).whereType<ClipEntry>().toList()
        : [];
    await _tidyImages();
    await _bridge.call<void>('clipImages', imageDir?.path ?? '');
    await _bridge.call<void>('watchClipboard', true);
    notifyListeners();
  }

  @override
  Future<void> disable() async {
    await super.disable();
    await _bridge.call<void>('watchClipboard', false);
    await _bridge.call<void>('clipImages', '');
    if (_save.pending) await _save.flush();
    entries = [];
    notifyListeners();
  }

  @override
  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (name != 'clip' || !enabled) return;
    final exe = data['sourceExe'] as String? ?? '';
    final image = data['image'] as String? ?? '';
    if (image.isNotEmpty) {
      addImage(image, data['w'] as int? ?? 0, data['h'] as int? ?? 0, exe);
    } else {
      add(data['text'] as String? ?? '', exe);
    }
  }

  void addImage(String path, int w, int h, String exe) {
    if (excludedApps().contains(exe.toLowerCase())) {
      _deleteImage(path);
      return;
    }
    entries.insert(0,
        ClipEntry('', exe, DateTime.now().millisecondsSinceEpoch,
            image: path, w: w, h: h));
    final old = [
      for (final e in entries) if (e.image.isNotEmpty && !e.pinned) e,
    ].skip(maxImages).toList();
    for (final e in old) {
      entries.remove(e);
      _deleteImage(e.image);
    }
    _changed();
  }

  // Only ever deletes inside our own folder.
  void _deleteImage(String path) {
    final dir = imageDir?.path;
    if (path.isEmpty || dir == null || !path.startsWith('$dir\\')) return;
    unawaited(File(path).delete().then((_) {}, onError: (_) {}));
  }

  /// Forgets pictures whose file is gone, and files nothing points to.
  Future<void> _tidyImages() async {
    final dir = imageDir;
    if (dir == null || !await dir.exists()) return;
    entries.removeWhere(
        (e) => e.image.isNotEmpty && !File(e.image).existsSync());
    final keep = {for (final e in entries) e.image.toLowerCase()};
    await for (final f in dir.list()) {
      if (f is File &&
          f.path.toLowerCase().endsWith('.png') &&
          !keep.contains(f.path.toLowerCase())) {
        _deleteImage(f.path);
      }
    }
  }

  void add(String text, String exe) {
    if (text.trim().isEmpty || excludedApps().contains(exe.toLowerCase())) {
      return;
    }
    final i = entries.indexWhere((e) => e.image.isEmpty && e.text == text);
    final pinned = i >= 0 && entries.removeAt(i).pinned;
    entries.insert(
        0,
        ClipEntry(text, exe, DateTime.now().millisecondsSinceEpoch,
            pinned: pinned));
    if (entries.length > maxUnpinned) {
      var kept = 0;
      entries.removeWhere((e) => !e.pinned && ++kept > maxUnpinned);
    }
    _changed();
  }

  static bool _is(ClipEntry e, ClipKind k) =>
      e.kind == k || (k == ClipKind.colour && e.kind == ClipKind.palette);

  List<ClipEntry> search(String query, [ClipKind? kind]) {
    final q = query.trim().toLowerCase();
    final pinned = <ClipEntry>[], rest = <ClipEntry>[];
    for (final e in entries) {
      if (kind != null && !_is(e, kind)) continue;
      if (q.isEmpty || e._lower.contains(q)) (e.pinned ? pinned : rest).add(e);
    }
    return pinned..addAll(rest);
  }

  void togglePin(ClipEntry e) {
    e.pinned = !e.pinned;
    _changed();
  }

  void remove(ClipEntry e) {
    entries.remove(e);
    _deleteImage(e.image);
    _changed();
  }

  void clear() {
    for (final e in entries) {
      if (!e.pinned) _deleteImage(e.image);
    }
    entries.removeWhere((e) => !e.pinned);
    _changed();
  }

  void paste(ClipEntry e) => unawaited(e.image.isNotEmpty
      ? _bridge.call<void>('pasteImage', e.image)
      : _bridge.call<void>('paste', {'text': e.text, 'restore': false}));

  void copy(ClipEntry e) => unawaited(e.image.isNotEmpty
      ? _bridge.call<void>('copyImage', e.image)
      : _bridge.call<void>('setClipboard', e.text));

  Future<void> flush() => _save.flush();

  void _changed() {
    _save.touch();
    notifyListeners();
  }

  @override
  void dispose() {
    _save.cancel();
    super.dispose();
  }
}
