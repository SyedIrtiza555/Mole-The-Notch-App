import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect;

import '../core/bridge.dart';
import '../core/module.dart';
import '../core/store.dart';
import '../core/sys.dart';
import 'notes_doc.dart';
import 'stickies_format.dart';

/// Owns the notes, the desktop stickies and the Notes window's copy.
class NotesModule extends NotchModule {
  NotesModule(this._bridge, this._store, {this.look}) {
    _save = DebouncedSave(_store, () => doc.toJson());
  }

  /// Each sticky is a small native window; more than this is clutter.
  static const maxStickies = 12;

  final Bridge _bridge;
  final JsonStore _store;
  final Map<String, Object?> Function()? look;

  /// The window wants a note put on a day.
  void Function(Note n)? onPlan;
  late final DebouncedSave _save;
  NotesDoc doc = NotesDoc();
  Rect _area = const Rect.fromLTWH(0, 0, 1920, 1040);
  double _scale = 1;
  bool _windowOpen = false;

  @override
  String get id => 'notes';

  @override
  Future<void> enable() async {
    await super.enable();
    doc = NotesDoc.fromJson(await _store.load());
    await _readArea();
    _sync();
    notifyListeners();
  }

  @override
  Future<void> disable() async {
    // Half-typed text arrives before this call returns.
    await _bridge.call<void>('commitStickies');
    await super.disable();
    if (_save.pending) await _save.flush();
    if (_windowOpen) unawaited(_bridge.call<void>('closeWindow', 'notes'));
    _windowOpen = false;
    doc = NotesDoc();
    unawaited(_bridge.call<void>('syncStickies', _payload()));
    notifyListeners();
  }

  Future<void> _readArea() async {
    final a = await _bridge.call<Map<dynamic, dynamic>>('stickyArea');
    if (a == null) return;
    double n(String k) => (a[k] as num).toDouble();
    _area = Rect.fromLTWH(n('x'), n('y'), n('w'), n('h'));
    _scale = n('scale');
  }

  /// Runs an operation from the island and shares it with the Notes window.
  bool run(Map<String, Object?> op) => _run(op, share: true);

  bool _run(Map<dynamic, dynamic> op, {required bool share, bool write = true}) {
    // A file or planner sticky has no life off the desktop: off is gone.
    if (op['op'] == 'unpin' && (doc.byId(op['id'])?.linked ?? false)) {
      op = {'op': 'del', 'id': op['id']};
    }
    if (!enabled || !doc.apply(op)) return false;
    if (share && _windowOpen) _post({'op': op});
    final n = doc.byId(op['id']);
    if (write && n != null && (op['op'] == 'text' || op['op'] == 'check')) {
      if (n.file.isNotEmpty) onFileWrite?.call(n.file, n.text);
      if (n.item.isNotEmpty) onItemWrite?.call(n.item, n.text, op);
    }
    _changed();
    return true;
  }

  /// A sticky that shows a file changed its text; the host saves the file.
  void Function(String file, String text)? onFileWrite;

  /// A planner sticky changed its text; [op] says how (a tick or an edit).
  void Function(String item, String text, Map<dynamic, dynamic> op)?
      onItemWrite;

  /// The sticky showing [file], if it is on the desktop. Absolute paths
  /// compare without case, as Windows does.
  Note? fileNote(String file) {
    final abs = isAbsFile(file);
    String key(String f) => abs ? f.toLowerCase().replaceAll('/', '\\') : f;
    final f = key(file);
    return doc.notes.where((n) => key(n.file) == f).firstOrNull;
  }

  /// The sticky showing planner item [item], if it is on the desktop.
  Note? itemNote(String item) =>
      doc.notes.where((n) => n.item == item).firstOrNull;

  /// Puts [file] on the desktop as a sticky, or takes it off again.
  /// False when nothing changed: the desktop is full, or notes are off.
  bool toggleFile(String file, String text) =>
      _toggle(fileNote(file), text, file: file);

  /// Same, for a planner item.
  bool toggleItem(String item, String text) =>
      _toggle(itemNote(item), text, item: item);

  bool _toggle(Note? on, String text, {String file = '', String item = ''}) {
    if (on != null) return run({'op': 'unpin', 'id': on.id});
    if (!enabled || doc.stickies.length >= maxStickies) return false;
    final n = Note(
        id: newNoteId(),
        text: text,
        group: doc.groups.first,
        file: file,
        item: item);
    run({'op': 'put', 'note': n.toJson()});
    run({'op': 'color', 'id': n.id, 'c': doc.notes.length % hueNames.length});
    return pin(n);
  }

  /// The planner item changed: its sticky follows, without echo; a gone
  /// item takes its sticky with it.
  void itemChanged(String item, String? text) {
    final n = itemNote(item);
    if (n == null) return;
    if (text == null) {
      run({'op': 'del', 'id': n.id});
    } else if (n.text != text) {
      _run({'op': 'text', 'id': n.id, 'text': text}, share: true, write: false);
    }
  }

  /// [n] now lives in [file], which already holds its text: a sticky stays on
  /// the desktop as that file's sticky; a plain note is dropped.
  void adopt(Note n, String file) {
    if (n.pinned) {
      n.file = file;
      _changed();
    } else {
      run({'op': 'del', 'id': n.id});
    }
  }

  /// The file was edited in the editor: the sticky follows, without echo.
  void fileChanged(String file, String text) {
    final n = fileNote(file);
    if (n != null && n.text != text) {
      _run({'op': 'text', 'id': n.id, 'text': text}, share: true, write: false);
    }
  }

  Note add(String text) {
    final n = Note(id: newNoteId(), text: text, group: doc.groups.first);
    run({'op': 'put', 'note': n.toJson()});
    return n;
  }

  /// False when the desktop already holds [maxStickies].
  bool pin(Note n) => _pin(n.id, share: true);

  bool _pin(String id, {required bool share}) {
    if (doc.stickies.length >= maxStickies) return false;
    final n = doc.byId(id);
    if (n == null) return false;
    // Cascade from the upper right, clear of the island.
    final i = doc.stickies.length;
    final step = 34 * _scale;
    return _run({
      'op': 'pin',
      'id': id,
      'x': _area.right - (n.w + 40) * _scale - i % 6 * step,
      'y': _area.top + 72 * _scale + i % 6 * step,
    }, share: share);
  }

  void newSticky() {
    if (doc.stickies.length >= maxStickies) return;
    final n = add('New sticky');
    run({
      'op': 'color',
      'id': n.id,
      'c': doc.notes.length % hueNames.length,
    });
    pin(n);
    unawaited(_bridge.call<void>('editSticky', n.id));
  }

  Future<void> arrange(Arrange m) async {
    await _readArea();
    run({'op': 'mode', 'm': m.name});
    unawaited(_bridge.call<void>('raiseStickies'));
  }

  void setHidden(bool v) {
    run({'op': 'hidden', 'v': v});
    if (!v) unawaited(_bridge.call<void>('raiseStickies'));
  }

  void openWindow([String? noteId]) {
    _windowOpen = true;
    unawaited(_bridge.call<void>('openWindow',
        {'id': 'notes', 'title': 'Notes', 'w': 860.0, 'h': 580.0}));
    if (noteId != null) {
      _select = noteId;
      _post({'select': noteId});
    }
  }

  String? _select;

  void _post(Map<String, Object?> message) => _bridge.post('notes', message);

  late final Sys _sys = Sys(_bridge.call);

  /// The notes named by [ids], or every note when there are none.
  List<Note> _chosen(Object? ids) {
    final l = [
      if (ids is List)
        for (final id in ids) ?doc.byId(id),
    ];
    return l.isEmpty ? [...doc.notes] : l;
  }

  /// Adds [l] at the end of [group]; returns how many.
  int _addAll(List<Note> l, String group) {
    final g = doc.groups.contains(group) ? group : doc.groups.first;
    for (final n in l) {
      n.group = g;
      run({'op': 'put', 'note': n.toJson(), 'at': doc.notes.length});
    }
    return l.length;
  }

  String _count(int n) => n == 1 ? '1 note' : '$n notes';

  /// Copies notes as Stickies JSON, coloured HTML and plain text at once.
  Future<String> copyStickies([Object? ids]) async {
    final l = _chosen(ids);
    final d = toStickies(l);
    await _bridge.call<void>('setClipboardStickies', {
      'json': jsonEncode(d),
      'html': stickiesHtml(d),
      'text': stickiesText(d),
    });
    return 'Copied ${_count(l.length)} as Stickies';
  }

  /// Adds the Stickies (or JSON Canvas) on the clipboard as notes.
  Future<String> pasteStickies(String group) async {
    final c = await _bridge.call<Map<dynamic, dynamic>>('readStickies') ?? {};
    String s(String k) => c[k] is String ? c[k] as String : '';
    final text = s('text').trim();
    final d = s('json').isNotEmpty
        ? s('json')
        : stickiesInHtml(s('html')) ?? (text.startsWith('{') ? text : null);
    final n = _addAll(fromStickies(d), group);
    return n == 0 ? 'No Stickies on the clipboard' : 'Pasted ${_count(n)}';
  }

  /// Saves notes as a `.canvas` file (Obsidian) or `.stickies.json`.
  Future<String> exportStickies([Object? ids]) async {
    final l = _chosen(ids);
    final path = await _sys.saveAs('Export notes', 'Canvas or Stickies',
        '*.canvas;*.json', 'Notes.canvas');
    if (path.isEmpty) return '';
    try {
      await File(path).writeAsString(
          const JsonEncoder.withIndent('  ').convert(toStickies(l)));
    } on FileSystemException {
      return 'Could not save the file';
    }
    return 'Exported ${_count(l.length)}';
  }

  /// Adds the notes in `.canvas` or `.stickies.json` files.
  Future<String> importStickies(String group) async {
    final files = await _sys.pickFiles(
        'Import notes', 'Canvas or Stickies', '*.canvas;*.json',
        many: true);
    if (files.isEmpty) return '';
    var n = 0;
    for (final f in files) {
      try {
        n += _addAll(fromStickies(await File(f).readAsString()), group);
      } on FileSystemException {
        continue;
      }
    }
    return n == 0 ? 'No notes in that file' : 'Imported ${_count(n)}';
  }

  @override
  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (!enabled) return;
    switch (name) {
      case 'sticky':
        _onSticky(data);
      case 'display':
        unawaited(_readArea().then((_) => _sync()));
      case 'window':
        if (data['id'] == 'notes') _onWindow(data);
    }
  }

  void _onWindow(Map<dynamic, dynamic> d) {
    if (d['event'] == 'closed') {
      _windowOpen = false;
      return;
    }
    final m = Bridge.message(d);
    if (m == null) return;
    if (m['hello'] == true) {
      _windowOpen = true;
      _post({
        'plan': onPlan != null,
        'doc': doc.toJson(),
        'select': ?_select,
        'look': ?look?.call(),
      });
      _select = null;
    } else if (m['stickies'] is String) {
      final g = m['group'] as String? ?? '';
      unawaited((switch (m['stickies']) {
        'copy' => copyStickies(m['ids']),
        'paste' => pasteStickies(g),
        'export' => exportStickies(m['ids']),
        'import' => importStickies(g),
        _ => Future.value(''),
      }).then((said) {
        if (said.isNotEmpty) _post({'said': said});
      }));
    } else if (m['planNote'] is String) {
      final n = doc.byId(m['planNote']);
      if (n != null) onPlan?.call(n);
    } else if (m['op'] is Map) {
      final op = m['op'] as Map;
      if (op['op'] == 'pin') {
        // Only the island knows the screen, so it decides the spot.
        _pin('${op['id']}', share: true);
      } else {
        _run(op, share: false);
      }
    }
  }

  void _onSticky(Map<dynamic, dynamic> d) {
    final id = d['id'];
    final n = doc.byId(id);
    if (n == null) return;
    switch (d['event']) {
      case 'place':
        if (doc.mode != Arrange.free) {
          doc.bake(_area, _scale);
          if (_windowOpen) _post({'doc': doc.toJson()});
        }
        run({
          'op': 'place',
          'id': id,
          'x': d['x'],
          'y': d['y'],
          'w': d['w'],
          'h': d['h'],
        });
      case 'fold':
        if (doc.mode == Arrange.stack) {
          run({'op': 'front', 'id': id});
        } else if (doc.layout(_area, _scale)[id]?.folded == true &&
            !n.folded) {
          run({'op': 'lead', 'id': id}); // folded only for lack of room
        } else {
          run({'op': 'fold', 'id': id});
        }
      case 'top':
        run({'op': 'top', 'id': id});
      case 'unpin':
        run({'op': 'unpin', 'id': id});
      case 'color':
        run({'op': 'color', 'id': id, 'c': d['c']});
      case 'text':
        run({'op': 'text', 'id': id, 'text': d['text']});
      case 'check':
        run({'op': 'check', 'id': id, 'line': d['line']});
      case 'open':
        openWindow(n.id);
    }
  }

  Map<String, Object> _payload() {
    final at = doc.layout(_area, _scale);
    final colors = palettes[doc.palette];
    return {
      'palette': colors,
      'names': hueNames,
      'items': [
        if (!doc.hidden)
          for (final n in doc.stickies)
            {
              'id': n.id,
              'text': n.text,
              'title': n.firstLine.trim().isEmpty
                  ? 'Untitled'
                  : n.firstLine.trim(),
              'c': n.color,
              'x': at[n.id]!.x,
              'y': at[n.id]!.y,
              'w': n.w,
              'h': n.h,
              'folded': at[n.id]!.folded,
              'top': n.top,
              'style': n.style,
            },
      ],
    };
  }

  void _sync() =>
      unawaited(_bridge.call<void>('syncStickies', _payload()));

  void _changed() {
    _save.touch();
    _sync();
    notifyListeners();
  }

  Future<void> flush() => _save.flush();

  @override
  void dispose() {
    _save.cancel();
    super.dispose();
  }
}
