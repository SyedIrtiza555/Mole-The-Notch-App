import 'dart:async';
import 'dart:io';
import 'dart:ui' show Offset;

import '../core/bridge.dart';
import '../core/icons.dart';
import '../core/module.dart';
import '../core/store.dart';
import '../core/sys.dart';
import 'file_tools.dart';

enum ShelfAction {
  compress(I.compress, 'Compress'),
  convert(I.loop, 'Convert'),
  zip(I.zip, 'Zip'),
  readText(I.ocr, 'Copy text from image'),
  merge(I.merge, 'Merge into one PDF'),
  split(I.split, 'Split pages'),
  resize(I.resize, 'Resize'),
  rotate(I.rotate, 'Rotate'),
  clean(I.noPlace, 'Remove location'),
  lock(I.lock, 'Lock with password'),
  rename(I.rename, 'Rename'),
  move(I.moveTo, 'Move to folder'),
  copyPath(I.path, 'Copy path'),
  stick(I.sticky, 'Stick to desktop'),
  email(I.mail, 'Email'),
  print(I.print, 'Print'),
  delete(I.trash, 'Delete');

  const ShelfAction(this.icon, this.label);
  final IcData icon;
  final String label;

  /// The word under its icon on the shelf: one or two short words.
  String get word => switch (this) {
        readText => 'Copy text',
        merge => 'Merge PDF',
        split => 'Split',
        clean => 'No location',
        lock => 'Lock',
        move => 'Move',
        stick => 'Stick',
        _ => label,
      };

  /// Whether it can do anything with these files.
  bool fits(List<String> paths) {
    if (paths.isEmpty) return false;
    return switch (this) {
      readText || resize || rotate => paths.every(isImage),
      clean => paths.every(
          (p) => const {'jpg', 'jpeg', 'png'}.contains(extOf(p))),
      convert => paths.every((p) => isImage(p) || isPdf(p)),
      merge => paths.where(isImage).isNotEmpty &&
          paths.every((p) => isImage(p)),
      split => paths.every(isPdf),
      stick => paths.length <= 12 && paths.every(isTextFile),
      rename => paths.length == 1,
      print => !paths.any(FileSystemEntity.isDirectorySync),
      _ => true,
    };
  }

  /// Needs an answer before it can run.
  bool get asks => const {convert, resize, lock, rename, delete}.contains(this);
}

/// References to files; originals are only changed by rename, move and delete.
class ShelfModule extends NotchModule {
  ShelfModule(this._bridge, this._store, {this.onNote, this.onStick}) {
    _save = DebouncedSave(_store, () => [
          for (final p in paths)
            {'path': p, if (pinned.contains(p)) 'pinned': true},
        ]);
  }

  final Bridge _bridge;
  final JsonStore _store;

  /// Says what happened when the panel is closed.
  final void Function(String text, {String path})? onNote;

  /// Puts text files on the desktop as stickies.
  final void Function(List<String> paths)? onStick;
  late final DebouncedSave _save;
  late final Sys sys = Sys(_bridge.call);
  late final FileTools tools = FileTools(sys);
  List<String> paths = [];
  Set<String> pinned = {};
  bool busy = false;
  String error = '';

  /// Where dragged files are over the island, in logical pixels.
  Offset? drag;
  int dragCount = 0;

  /// Set by the panel: the action under a point, if any.
  ShelfAction? Function(Offset at)? actionAt;

  /// Set by the panel: an action that needs an answer first.
  void Function(ShelfAction a, List<String> paths)? ask;

  @override
  String get id => 'shelf';

  @override
  Future<void> enable() async {
    await super.enable();
    final j = await _store.load();
    final list = [...(j is List ? j : const []).whereType<Map<dynamic, dynamic>>()];
    paths = [
      for (final e in list)
        if (e['path'] is String) e['path'] as String,
    ];
    pinned = {
      for (final e in list)
        if (e['path'] is String && e['pinned'] == true) e['path'] as String,
    };
    notifyListeners();
  }

  @override
  Future<void> disable() async {
    await super.disable();
    if (_save.pending) await _save.flush();
    paths = [];
    pinned = {};
    drag = null;
    notifyListeners();
  }

  @override
  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (!enabled) return;
    Offset? at() => data['x'] is num && data['y'] is num
        ? Offset((data['x'] as num).toDouble(), (data['y'] as num).toDouble())
        : null;
    switch (name) {
      case 'dragMove':
        final p = at(), n = data['count'] as int? ?? 1;
        if (p == drag && n == dragCount) return;
        drag = p;
        dragCount = n;
        notifyListeners();
      case 'dragLeave':
        drag = null;
        notifyListeners();
      case 'drop':
        final files = [
          ...(data['paths'] as List? ?? const []).whereType<String>(),
        ];
        final p = at();
        drag = null;
        final a = p == null ? null : actionAt?.call(p);
        add(files);
        if (a != null && a.fits(files)) {
          a.asks && ask != null ? ask!(a, files) : unawaited(run(a, files));
        }
    }
  }

  void add(Iterable<String> files) {
    for (final p in files) {
      if (!paths.contains(p)) paths.add(p);
    }
    _changed();
  }

  void remove(String p) {
    paths.remove(p);
    pinned.remove(p);
    _changed();
  }

  void togglePin(String p) {
    if (!pinned.remove(p)) pinned.add(p);
    _changed();
  }

  /// Pinned files stay.
  void clear() {
    paths.removeWhere((p) => !pinned.contains(p));
    _changed();
  }

  void dragOut(List<String> files) {
    final there = files
        .where((p) =>
            FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound)
        .toList();
    if (there.isNotEmpty) unawaited(_bridge.call<void>('dragOut', there));
  }

  void openFile(String p) => _bridge.open(p);
  void copyText(String s) => unawaited(_bridge.call<void>('setClipboard', s));
  void copyFiles(List<String> p) =>
      unawaited(sys.run('copyFiles', {'paths': p}).then(_report));
  void share(List<String> p) =>
      unawaited(sys.run('shareFiles', {'paths': p}).then(_report));
  void showInFolder(String p) =>
      unawaited(sys.run('showInFolder', {'path': p}).then(_report));
  void openWith(String p, [String app = '']) =>
      unawaited(sys.run('openWith', {'path': p, 'app': app}).then(_report));

  void _report(FileResult r) {
    if (r.ok) return;
    error = r.error;
    onNote?.call(r.error);
    notifyListeners();
  }

  void clearError() {
    if (error.isEmpty) return;
    error = '';
    notifyListeners();
  }

  /// Runs one action on every file. [arg] answers actions that ask.
  Future<void> run(ShelfAction a, List<String> files, {Object? arg}) async {
    if (busy || !a.fits(files)) return;
    final there = files
        .where((p) =>
            FileSystemEntity.typeSync(p) != FileSystemEntityType.notFound)
        .toList();
    if (there.isEmpty) {
      _report(const FileResult(error: 'Those files are no longer there.'));
      return;
    }
    busy = true;
    error = '';
    notifyListeners();
    final made = <String>[];
    FileResult last = const FileResult();
    var said = '';
    try {
      switch (a) {
        case ShelfAction.zip:
          last = await tools.zip(there);
        case ShelfAction.merge:
          last = await tools.mergePdf(there);
        case ShelfAction.lock:
          last = await tools.lockZip(there, arg as String? ?? '');
        case ShelfAction.stick:
          onStick?.call(there);
        case ShelfAction.copyPath:
          copyText(there.join('\n'));
          said = there.length == 1 ? 'Path copied' : 'Paths copied';
        case ShelfAction.email:
          last = await sys.run('mailFiles', {'paths': there});
        case ShelfAction.delete:
          last = await sys.run('recycle', {'paths': there});
          for (final p in there) {
            if (FileSystemEntity.typeSync(p) == FileSystemEntityType.notFound) {
              paths.remove(p);
              pinned.remove(p);
            }
          }
          if (last.ok) said = 'Moved to the Recycle Bin';
        case ShelfAction.move:
          final dir = arg as String? ?? await sys.pickFolder('Move to');
          if (dir.isEmpty) break;
          for (final p in there) {
            last = await tools.moveTo(p, dir);
            if (!last.ok) break;
            _swap(p, last.paths.first);
          }
          last = FileResult(error: last.error);
          if (last.ok) said = 'Moved';
        case ShelfAction.rename:
          last = await tools.rename(there.first, arg as String? ?? '');
          if (last.ok) _swap(there.first, last.paths.first);
          last = FileResult(error: last.error);
        default:
          for (final p in there) {
            last = await _one(a, p, arg);
            if (!last.ok) break;
            made.addAll(last.paths);
            if (a == ShelfAction.readText) {
              said = 'Text copied';
              copyText(last.text);
            }
          }
      }
      if (made.isEmpty) made.addAll(last.paths);
    } on FileSystemException {
      last = const FileResult(error: 'Windows did not allow that.');
    }
    busy = false;
    for (final p in made) {
      if (!paths.contains(p)) paths.add(p);
    }
    if (last.ok) {
      if (said.isEmpty && made.isNotEmpty) {
        said = made.length == 1
            ? '${baseName(made.first)} saved'
            : '${made.length} files saved';
      }
      if (said.isNotEmpty) {
        onNote?.call(said, path: made.isEmpty ? '' : made.first);
      }
    } else {
      error = last.error;
      onNote?.call(last.error);
    }
    _changed();
  }

  Future<FileResult> _one(ShelfAction a, String p, Object? arg) => switch (a) {
        ShelfAction.compress => tools.compress(p),
        ShelfAction.convert => () {
            final (ext, q, all) =
                arg as (String, double, bool)? ?? ('png', .8, true);
            return tools.convert(p, ext, quality: q, allPages: all);
          }(),
        ShelfAction.readText => tools.readText(p),
        ShelfAction.split => tools.splitPdf(p),
        ShelfAction.resize => tools.resize(p, arg as double? ?? .5),
        ShelfAction.rotate => tools.rotate(p),
        ShelfAction.clean => tools.cleanCopy(p),
        ShelfAction.print => sys.run('printFile', {'path': p}),
        _ => Future.value(const FileResult()),
      };

  void _swap(String from, String to) {
    final i = paths.indexOf(from);
    if (i >= 0) paths[i] = to;
    if (pinned.remove(from)) pinned.add(to);
  }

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
