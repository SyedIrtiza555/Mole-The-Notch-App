import 'dart:convert';

import 'notes_doc.dart';

/// Notes in the open Stickies 0.1 format (stickies.live/spec.md), a JSON
/// Canvas file with a few extra fields, so Obsidian opens it as it is.

/// Notch hue index → Stickies colour name. Peach has no match; its hue
/// travels in `ext.notch.hue`.
const _names = ['yellow', 'yellow', 'pink', 'purple', 'blue', 'green'];
const _hex = {
  'yellow': '#fdf6c8',
  'blue': '#ddedfb',
  'green': '#def3d7',
  'pink': '#fbe1ed',
  'purple': '#ede3fb',
  'grey': '#f2f2f1',
};
const _hueOfName = {
  'yellow': 0, 'pink': 2, 'purple': 3, 'blue': 4, 'green': 5, 'grey': 0, //
};
// JSON Canvas presets 1..6: red, orange, yellow, green, cyan, purple.
const _hueOfPreset = {'1': 2, '2': 1, '3': 0, '4': 5, '5': 4, '6': 3};

const stickiesMime = 'application/vnd.stickies+json';
const noteW = 240, noteH = 160, gap = 40, perRow = 4;

String _stamp(DateTime t) =>
    '${t.toUtc().toIso8601String().split('.').first}Z';

/// Checkbox glyphs ⇄ Markdown task items, so other apps see real checklists.
String _toMarkdown(String t) => t
    .split('\n')
    .map((l) => l.startsWith(openBox)
        ? '- [ ] ${l.substring(openBox.length)}'
        : l.startsWith(doneBox)
            ? '- [x] ${l.substring(doneBox.length)}'
            : l)
    .join('\n');

String _fromMarkdown(String t) => t.split('\n').map((l) {
      final m = RegExp(r'^\s*[-*] \[([ xX])\] ?').firstMatch(l);
      if (m == null) return l;
      return (m[1] == ' ' ? openBox : doneBox) + l.substring(m.end);
    }).join('\n');

/// A Stickies document of [notes], laid out in rows of four.
Map<String, Object> toStickies(List<Note> notes, {DateTime? now}) {
  final at = _stamp(now ?? DateTime.now());
  return {
    'stickies': '0.1',
    'source': {'app': 'Notch'},
    'nodes': [
      for (final (i, n) in notes.indexed)
        {
          'id': n.id,
          'type': 'text',
          'text': _toMarkdown(n.text),
          'x': i % perRow * (noteW + gap),
          'y': i ~/ perRow * (noteH + gap),
          'width': noteW,
          'height': noteH,
          'color': _hex[_names[n.hue]]!,
          'colorName': _names[n.hue],
          if (n.state.isNotEmpty) 'state': n.state,
          'createdAt': at,
          'updatedAt': at,
          'ext': {
            'notch': {'hue': n.hue, 'group': n.group},
          },
        },
    ],
    'edges': <Object>[],
  };
}

/// The notes in a Stickies or JSON Canvas document, with fresh ids, in
/// reading order (top to bottom, then left to right). Empty if none.
List<Note> fromStickies(Object? doc, {String group = ''}) {
  if (doc is String) {
    try {
      doc = jsonDecode(doc);
    } on FormatException {
      return const [];
    }
  }
  if (doc is! Map || doc['nodes'] is! List) return const [];
  final nodes = [
    for (final j in doc['nodes'] as List)
      if (j is Map && j['type'] == 'text' && j['text'] is String) j,
  ];
  num at(Map j, String k) => j[k] is num ? j[k] as num : 0;
  nodes.sort((a, b) {
    final dy = at(a, 'y').compareTo(at(b, 'y'));
    return dy != 0 ? dy : at(a, 'x').compareTo(at(b, 'x'));
  });
  final out = <Note>[];
  for (final j in nodes) {
    final ext = j['ext'] is Map ? (j['ext'] as Map)['notch'] : null;
    final hue = switch (ext is Map ? ext['hue'] : null) {
      final int h when h >= 0 && h < hueNames.length => h,
      _ => _hueOfName[j['colorName']] ?? _hueOfPreset['${j['color']}'] ?? 0,
    };
    final state = j['state'];
    out.add(Note(
      id: '${newNoteId()}${out.length}',
      text: _fromMarkdown(j['text'] as String),
      group: group,
      hue: hue,
      state: noteStates.contains(state) ? state as String : '',
    ));
  }
  return out;
}

/// Each note's text, a blank line between: the plain clipboard form.
String stickiesText(Map<String, Object> doc) => [
      for (final n in doc['nodes'] as List) (n as Map)['text'],
    ].join('\n\n');

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Coloured boxes carrying the whole document: the HTML clipboard form.
String stickiesHtml(Map<String, Object> doc) {
  final b = StringBuffer(
      '<div data-stickies="${_esc(jsonEncode(doc))}" '
      'style="display:flex;flex-wrap:wrap;gap:12px">');
  for (final n in (doc['nodes'] as List).cast<Map>()) {
    b.write('<div style="background:${n['color']};color:#1f1f1f;'
        'width:200px;min-height:120px;padding:12px;border-radius:6px;'
        'font-family:sans-serif;white-space:pre-wrap">'
        '${_esc(n['text'] as String)}</div>');
  }
  b.write('</div>');
  return b.toString();
}

/// The document inside HTML copied by a Stickies app, or null.
Object? stickiesInHtml(String html) {
  final m = RegExp(r'data-stickies="([^"]*)"').firstMatch(html);
  if (m == null) return null;
  final raw = m[1]!
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');
  try {
    return jsonDecode(raw);
  } on FormatException {
    return null;
  }
}
