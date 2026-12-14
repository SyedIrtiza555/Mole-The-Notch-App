import 'dart:math';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart' show mergeSort;

/// Sticky colours, in the same order in both palettes so a switch keeps hues.
const hueNames = ['Yellow', 'Peach', 'Pink', 'Lilac', 'Sky', 'Mint'];
const paletteNames = ['Soft Pop', 'Playful Pastel'];
const palettes = [
  [0xFFE066, 0xFFB38A, 0xFF9EC4, 0xC9A7FF, 0x8FD0FF, 0x8FE3B8],
  [0xFFF3B8, 0xFFDCC8, 0xFFD3E4, 0xE2D6FF, 0xCFE6FF, 0xCDF2DE],
];

enum Arrange { free, grid, edge, stack }

const stickyW = 220.0, stickyH = 180.0, stickyFoldedH = 30.0;
const openBox = '☐ ', doneBox = '☑ ';

/// Stickies states besides open, which is empty.
const noteStates = ['progress', 'done'];

/// A path outside the notes editor: `C:\…` or `\\server\…`.
bool isAbsFile(String f) => RegExp(r'^([A-Za-z]:[\\/]|\\\\)').hasMatch(f);

String newNoteId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '${Random().nextInt(1296).toRadixString(36).padLeft(2, '0')}';

/// A leading emoji, or empty. Letters, digits and box glyphs do not count.
String leadingEmoji(String text) {
  final t = text.trimLeft();
  if (t.isEmpty) return '';
  bool emoji(int r) =>
      r >= 0x1F000 ||
      (r >= 0x2600 && r <= 0x27BF && r != 0x2610 && r != 0x2611);
  final runes = t.runes.toList();
  if (!emoji(runes.first)) return '';
  final out = [runes.first];
  for (var i = 1; i < runes.length; i++) {
    final r = runes[i];
    final joined = runes[i - 1] == 0x200D;
    final flag = out.length == 1 &&
        r >= 0x1F1E6 && r <= 0x1F1FF &&
        out.first >= 0x1F1E6 && out.first <= 0x1F1FF;
    if (r == 0xFE0F || r == 0x200D || joined || flag ||
        (r >= 0x1F3FB && r <= 0x1F3FF)) {
      out.add(r);
    } else {
      break;
    }
  }
  return String.fromCharCodes(out);
}

class Note {
  Note({
    required this.id,
    this.text = '',
    this.group = '',
    this.color = -1,
    this.x = 0,
    this.y = 0,
    this.w = stickyW,
    this.h = stickyH,
    this.folded = false,
    this.top = false,
    this.hue = 0,
    this.z = 0,
    this.style = 0,
    this.file = '',
    this.item = '',
    this.state = '',
  });

  final String id;
  String text, group;

  /// `Profile\path.md` when this sticky shows a file of the notes editor, or
  /// an absolute path for any other text file. Its text is the file's; the
  /// note exists only while it is on the desktop.
  String file;

  /// The planner item this sticky shows; like [file], desktop only.
  String item;

  /// Stickies state: '' open, 'progress' or 'done'.
  String state;

  /// A file, or a planner item: the note lives elsewhere.
  bool get linked => file.isNotEmpty || item.isNotEmpty;

  /// Palette index while on the desktop, -1 otherwise.
  int color;

  /// The last colour, kept while the note is off the desktop.
  int hue;

  /// Position in physical screen pixels; size in logical pixels.
  double x, y, w, h;
  bool folded, top;

  /// Order among stickies; the sidebar order is the list itself.
  int z;

  /// 0 normal, 1 large, 2 fixed width.
  int style;

  bool get pinned => color >= 0;
  String get firstLine => text.split('\n').first;
  String get emoji => leadingEmoji(firstLine);
  String get title {
    final t = firstLine.trimLeft().substring(emoji.length).trim();
    return t.isEmpty ? 'Untitled' : t;
  }

  String get body {
    final i = text.indexOf('\n');
    return i < 0 ? '' : text.substring(i + 1);
  }

  String get preview => body
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');

  Map<String, Object> toJson() => {
        'id': id,
        'text': text,
        'group': group,
        'color': color,
        'hue': hue,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'folded': folded,
        'top': top,
        'z': z,
        if (style != 0) 'style': style,
        if (file.isNotEmpty) 'file': file,
        if (item.isNotEmpty) 'item': item,
        if (state.isNotEmpty) 'state': state,
      };

  /// Null when the entry cannot be used.
  static Note? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    double n(String k, double d, [double lo = -1e6, double hi = 1e6]) {
      final v = j[k];
      return v is num && v.isFinite ? v.toDouble().clamp(lo, hi) : d;
    }

    return Note(
      id: j['id'] as String,
      text: j['text'] is String ? j['text'] as String : '',
      group: j['group'] is String ? j['group'] as String : '',
      color: n('color', -1, -1, 5).toInt(),
      hue: n('hue', 0, 0, 5).toInt(),
      x: n('x', 0),
      y: n('y', 0),
      w: n('w', stickyW, 140, 900),
      h: n('h', stickyH, 80, 1200),
      folded: j['folded'] == true,
      top: j['top'] == true,
      z: n('z', 0).toInt(),
      style: n('style', 0, 0, 2).toInt(),
      file: j['file'] is String ? j['file'] as String : '',
      item: j['item'] is String ? j['item'] as String : '',
      state: noteStates.contains(j['state']) ? j['state'] as String : '',
    );
  }
}

class Placement {
  const Placement(this.x, this.y, this.folded);
  final double x, y;
  final bool folded;
}

/// Notes as plain data changed only by [apply]. The island and the Notes
/// window each hold one and exchange the same operations.
class NotesDoc {
  NotesDoc();

  List<Note> notes = [];
  List<String> groups = ['Notes'];
  Set<String> shut = {};
  int palette = 0;
  Arrange mode = Arrange.free;
  bool hidden = false;

  List<Note> get stickies {
    final l = [for (final n in notes) if (n.pinned) n];
    mergeSort(l, compare: (a, b) => a.z - b.z); // stable
    return l;
  }

  Note? byId(Object? id) {
    for (final n in notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  List<Note> inGroup(String g) =>
      [for (final n in notes) if (n.group == g) n];

  Map<String, Object> toJson() => {
        'v': 1,
        'notes': [for (final n in notes) n.toJson()],
        'groups': groups,
        'shut': shut.toList(),
        'palette': palette,
        'mode': mode.name,
        'hidden': hidden,
      };

  factory NotesDoc.fromJson(Object? json) {
    final d = NotesDoc();
    if (json is! Map) return d;
    final g = json['groups'];
    if (g is List) {
      final names = <String>{
        for (final s in g.whereType<String>())
          if (s.trim().isNotEmpty) s,
      }.toList();
      if (names.isNotEmpty) d.groups = names;
    }
    final seen = <String>{};
    if (json['notes'] is List) {
      for (final j in json['notes'] as List) {
        final n = Note.fromJson(j);
        if (n == null || !seen.add(n.id)) continue;
        if (!d.groups.contains(n.group)) n.group = d.groups.first;
        d.notes.add(n);
      }
    }
    if (json['shut'] is List) {
      d.shut = {
        for (final s in (json['shut'] as List).whereType<String>())
          if (d.groups.contains(s)) s,
      };
    }
    d.palette = json['palette'] == 1 ? 1 : 0;
    d.mode = Arrange.values.firstWhere((m) => m.name == json['mode'],
        orElse: () => Arrange.free);
    d.hidden = json['hidden'] == true;
    return d;
  }

  /// Applies one operation. Returns false when it changed nothing.
  bool apply(Map<dynamic, dynamic> op) {
    final n = byId(op['id']);
    double num_(String k, double d) =>
        op[k] is num ? (op[k] as num).toDouble() : d;
    switch (op['op']) {
      case 'put':
        final add = Note.fromJson(op['note']);
        if (add == null || byId(add.id) != null) return false;
        if (!groups.contains(add.group)) add.group = groups.first;
        final at = op['at'];
        notes.insert(at is int ? at.clamp(0, notes.length) : 0, add);
        shut.remove(add.group);
      case 'text':
        if (n == null || op['text'] is! String || n.text == op['text']) {
          return false;
        }
        n.text = op['text'] as String;
      case 'del':
        if (n == null) return false;
        notes.remove(n);
      case 'move':
        // Places a note before [before], or at the end of [group].
        final g = op['group'];
        if (n == null || !groups.contains(g)) return false;
        final b = byId(op['before']);
        if (b == n) return false;
        notes.remove(n);
        n.group = g as String;
        if (b != null) {
          notes.insert(notes.indexOf(b), n);
        } else {
          final last = notes.lastIndexWhere((m) => m.group == g);
          notes.insert(last < 0 ? notes.length : last + 1, n);
        }
      case 'pin':
        if (n == null || n.pinned) return false;
        n.z = stickies.fold(0, (m, s) => max(m, s.z)) + 1;
        n.color = n.hue;
        n.x = num_('x', n.x);
        n.y = num_('y', n.y);
        n.folded = false;
        hidden = false;
      case 'unpin':
        if (n == null || !n.pinned) return false;
        n.hue = n.color;
        n.color = -1;
      case 'color':
        final c = op['c'];
        if (n == null || c is! int || c < 0 || c >= hueNames.length) {
          return false;
        }
        n.hue = c;
        if (n.pinned) n.color = c;
      case 'place':
        if (n == null) return false;
        n.x = num_('x', n.x);
        n.y = num_('y', n.y);
        n.w = num_('w', n.w).clamp(140, 900);
        n.h = num_('h', n.h).clamp(80, 1200);
      case 'fold':
        if (n == null) return false;
        n.folded = op['v'] is bool ? op['v'] as bool : !n.folded;
      case 'foldAll':
        for (final s in stickies) {
          s.folded = op['v'] == true;
        }
      case 'top':
        if (n == null) return false;
        n.top = !n.top;
      case 'front': // the open card of a stack
        if (n == null) return false;
        n.z = stickies.fold(n.z, (m, s) => max(m, s.z)) + 1;
      case 'lead': // the first to unfold along the edge
        if (n == null) return false;
        n.z = stickies.fold(n.z, (m, s) => min(m, s.z)) - 1;
      case 'check':
        final i = op['line'];
        if (n == null || i is! int) return false;
        final lines = n.text.split('\n');
        if (i < 0 || i >= lines.length) return false;
        final l = lines[i];
        if (l.startsWith(openBox)) {
          lines[i] = doneBox + l.substring(openBox.length);
        } else if (l.startsWith(doneBox)) {
          lines[i] = openBox + l.substring(doneBox.length);
        } else {
          return false;
        }
        n.text = lines.join('\n');
      case 'list':
        // Turns the body into a checklist, or back into plain lines.
        if (n == null) return false;
        final lines = n.text.split('\n');
        bool boxed(String l) => l.startsWith(openBox) || l.startsWith(doneBox);
        final body = lines.skip(1).where((l) => l.trim().isNotEmpty);
        final strip = body.isNotEmpty && body.every(boxed);
        for (var i = 1; i < lines.length; i++) {
          final l = lines[i];
          if (strip && boxed(l)) {
            lines[i] = l.substring(2);
          } else if (!strip && l.trim().isNotEmpty && !boxed(l)) {
            lines[i] = openBox + l;
          }
        }
        if (body.isEmpty) lines.add(openBox);
        n.text = lines.join('\n');
      case 'palette':
        palette = op['i'] == 1 ? 1 : 0;
      case 'mode':
        mode = Arrange.values.firstWhere((m) => m.name == op['m'],
            orElse: () => mode);
        hidden = false;
      case 'hidden':
        hidden = op['v'] == true;
      case 'shut':
        final g = op['group'];
        if (!groups.contains(g)) return false;
        if (!shut.remove(g)) shut.add(g as String);
      case 'state':
        // Sets [v], or steps open → progress → done → open.
        if (n == null) return false;
        final v = op['v'];
        final next = v is String
            ? v
            : ['', ...noteStates][(noteStates.indexOf(n.state) + 2) % 3];
        if (next == n.state || (next.isNotEmpty && !noteStates.contains(next))) {
          return false;
        }
        n.state = next;
      case 'style':
        if (n == null) return false;
        n.style = (n.style + 1) % 3;
      case 'renGroup':
        final from = op['group'], to = (op['to'] as String? ?? '').trim();
        final i = groups.indexOf('$from');
        if (i < 0 || to.isEmpty || groups.contains(to)) return false;
        groups[i] = to;
        for (final m in notes) {
          if (m.group == from) m.group = to;
        }
        if (shut.remove(from)) shut.add(to);
      case 'addGroup':
        final g = (op['group'] as String? ?? '').trim();
        if (g.isEmpty || groups.contains(g)) return false;
        groups.add(g);
      case 'delGroup':
        final g = op['group'];
        if (groups.length < 2 || inGroup('$g').isNotEmpty) return false;
        shut.remove(g);
        return groups.remove(g);
      default:
        return false;
    }
    return true;
  }

  /// Where each sticky shows now. [area] is the work area in physical pixels.
  Map<String, Placement> layout(Rect area, double scale) {
    final list = stickies;
    final out = <String, Placement>{};
    final gap = 12 * scale;
    // The island sits at the top centre; keep clear of it.
    final top = area.top + 56 * scale;
    double hOf(Note n, bool folded) =>
        (folded ? stickyFoldedH : n.h) * scale;
    switch (mode) {
      case Arrange.free:
        for (final n in list) {
          out[n.id] = Placement(n.x, n.y, n.folded);
        }
      case Arrange.grid:
        final colW =
            list.fold(0.0, (m, n) => max(m, n.w)) * scale + gap;
        final cols = max(1, ((area.width - gap) / max(colW, 1)).floor());
        final ys = List.filled(cols, top);
        for (final n in list) {
          var c = 0;
          for (var i = 1; i < cols; i++) {
            if (ys[i] < ys[c]) c = i;
          }
          out[n.id] =
              Placement(area.left + gap + c * colW, ys[c], n.folded);
          ys[c] += hOf(n, n.folded) + gap;
        }
      case Arrange.edge:
        // Unfold from the top while there is room for the rest as strips.
        final g = gap / 2;
        var room = area.bottom -
            top -
            gap -
            list.length * (stickyFoldedH * scale + g);
        var y = top;
        for (final n in list) {
          final extra = hOf(n, false) - stickyFoldedH * scale;
          final folded = n.folded || extra > room;
          if (!folded) room -= extra;
          out[n.id] =
              Placement(area.right - gap - n.w * scale, y, folded);
          y += hOf(n, folded) + g;
        }
      case Arrange.stack:
        final step = (stickyFoldedH + 2) * scale;
        final w = list.isEmpty ? 0.0 : list.last.w * scale;
        for (var i = 0; i < list.length; i++) {
          out[list[i].id] = Placement(
              area.center.dx - w / 2, top + i * step, i < list.length - 1);
        }
    }
    return out;
  }

  /// Makes the arranged layout the free one, before a person moves a sticky.
  void bake(Rect area, double scale) {
    if (mode == Arrange.free) return;
    final at = layout(area, scale);
    for (final n in stickies) {
      final p = at[n.id]!;
      n
        ..x = p.x
        ..y = p.y
        ..folded = p.folded;
    }
    mode = Arrange.free;
  }
}
