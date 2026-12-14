import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/sys.dart';
import 'core/ui.dart';
import 'core/window_link.dart';
import 'modules/markdown.dart';
import 'planner/parts.dart' show askText;

class EditorWindowApp extends StatelessWidget {
  const EditorWindowApp(this.link, {super.key});
  final WindowLink link;

  @override
  Widget build(BuildContext context) =>
      ToolApp(link, title: 'Notes editor', child: EditorWindow(link));
}

/// The profile's files on the left, the open note in the middle, its
/// outline and links on the right. Reads and writes go through the island.
class EditorWindow extends StatefulWidget {
  const EditorWindow(this.link, {super.key});
  final WindowLink link;

  @override
  State<EditorWindow> createState() => _EditorWindowState();
}

class _EditorWindowState extends State<EditorWindow> {
  Map<dynamic, dynamic> _s = const {};
  final _c = MdController();
  final _find = TextEditingController();
  final _focus = FocusNode();
  String _path = ''; // the file the editor holds
  int _rev = -1;
  Timer? _save;
  List<String> _pages = const [];

  Sys get _sys => Sys(widget.link.call);

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
    widget.link.listen((m) {
      final s = m['state'];
      if (s is! Map) return;
      setState(() => _s = s);
      // Only a different file, or a newer copy from disk, replaces the text.
      final p = s['active'] as String? ?? '';
      final rev = s['rev'] as int? ?? 0;
      if (p != _path || rev != _rev) {
        _flush();
        final same = p == _path; // a newer copy of the open file keeps the caret
        final at = _c.selection;
        _path = p;
        _rev = rev;
        _sent = s['text'] as String? ?? '';
        _c.value = TextEditingValue(
            text: _sent,
            selection: same && at.isValid
                ? TextSelection(
                    baseOffset: at.baseOffset.clamp(0, _sent.length),
                    extentOffset: at.extentOffset.clamp(0, _sent.length))
                : const TextSelection.collapsed(offset: -1));
        _pages = const [];
        if (s['kind'] == 'pdf') unawaited(_pdf(s['abs'] as String? ?? ''));
      }
    });
    widget.link.hello();
  }

  @override
  void dispose() {
    _flush();
    _c.dispose();
    _find.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send(String cmd, [Map<String, Object?> more = const {}]) =>
      widget.link.send({'cmd': cmd, ...more});

  String _sent = '';
  void _changed() {
    if (_path.isEmpty || _c.text == _sent) {
      setState(() {}); // the caret moved: marks show on its line
      return;
    }
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), _flush);
    setState(() {});
  }

  void _flush() {
    _save?.cancel();
    if (_path.isEmpty || _c.text == _sent || !_editable) return;
    _sent = _c.text;
    _send('write', {'path': _path, 'text': _c.text});
  }

  bool get _editable => _s['kind'] == 'md' || _s['kind'] == 'text';

  Future<void> _pdf(String abs) async {
    final dir = await Directory.systemTemp.createTemp('notch_pdf');
    final r = await _sys.run('pdfPages',
        {'path': abs, 'stem': '${dir.path}\\page', 'max': 20, 'width': 1400});
    if (mounted && r.ok) setState(() => _pages = r.paths);
  }

  Future<void> _new() async {
    final n = await askText(context, 'New note', hint: 'Name');
    if (n != null && n.isNotEmpty) _send('create', {'folder': '', 'name': n});
  }

  @override
  Widget build(BuildContext context) {
    if (_s.isEmpty) return const SizedBox();
    _c
      ..accent = T.accent
      ..dim = T.faint;
    final md = _s['kind'] == 'md';
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _flush,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _new,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () => _c.wrap('**'),
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): () => _c.wrap('*'),
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _c.toggleTask,
      },
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 248, child: _side()),
        VerticalDivider(width: 1, color: T.line),
        Expanded(child: _middle()),
        if (md && _path.isNotEmpty) ...[
          VerticalDivider(width: 1, color: T.line),
          SizedBox(width: 220, child: _right()),
        ],
      ]),
    );
  }

  // ------------------------------------------------------------------ left

  Widget _side() {
    final profiles = [...(_s['profiles'] as List? ?? const [])];
    final results = _s['results'] as List? ?? const [];
    final tree = _s['tree'] as List? ?? const [];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: PopupMenuButton<String>(
              tooltip: 'Profile',
              color: T.hover.withAlpha(255),
              onSelected: (p) => _send('profile', {'name': p}),
              itemBuilder: (_) => [
                for (final p in profiles)
                  PopupMenuItem(value: '$p', child: Text('$p', style: T.body)),
              ],
              child: Row(children: [
                Ic(I.folder, size: 18, color: T.dim),
                const SizedBox(width: 8),
                Flexible(
                    child: Text('${_s['profile']}',
                        style: T.strong, overflow: TextOverflow.ellipsis)),
                Ic(I.chev, size: 16, color: T.dim),
              ]),
            ),
          ),
          IconBtn(I.plus, 'New note', _new, bare: true, box: 34, size: 18),
          IconBtn(I.folder, 'New folder', () async {
            final n = await askText(context, 'New folder', hint: 'Name');
            if (n != null && n.isNotEmpty) _send('folder', {'path': n});
          }, bare: true, box: 34, size: 18),
        ]),
        const SizedBox(height: 8),
        Field(_find, 'Search ${_s['profile']}',
            onChanged: (v) => _send('search', {'q': v})),
        const SizedBox(height: 8),
        Expanded(
          child: _find.text.trim().isNotEmpty
              ? ListView(children: [
                  if (results.isEmpty) Text('Nothing has that.', style: T.small),
                  for (final r in results)
                    _row(I.file, '${r['path']}'.split('\\').last, 0,
                        () => _send('open', {'path': r['path']}),
                        sub: '${r['line']}'),
                ])
              : ListView(children: [
                  for (final e in tree)
                    _row(
                        e['d'] == true ? I.folder : _iconOf('${e['p']}'),
                        '${e['p']}'.split('\\').last,
                        e['n'] as int? ?? 0,
                        e['d'] == true ? null : () => _send('open', {'path': e['p']}),
                        on: e['p'] == _path),
                  if (tree.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text('No notes yet. Ctrl + N makes one.', style: T.small),
                    ),
                ]),
        ),
        Text('${_s['root']}', style: T.small.copyWith(fontSize: 11), maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  IcData _iconOf(String p) => switch (p.split('.').last.toLowerCase()) {
        'md' => I.note,
        'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' => I.image,
        'pdf' => I.file,
        _ => I.file,
      };

  Widget _row(IcData icon, String name, int depth, VoidCallback? tap,
          {bool on = false, String sub = ''}) =>
      Material(
        color: on ? T.raised : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          hoverColor: T.veil,
          onTap: tap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(8 + depth * 14.0, 6, 8, 6),
            child: Row(children: [
              Ic(icon, size: 16, color: T.dim),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name.replaceAll(RegExp(r'\.md$'), ''),
                      style: on ? T.strong.copyWith(fontSize: 13.5) : T.body.copyWith(fontSize: 13.5),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (sub.isNotEmpty)
                    Text(sub, style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ]),
          ),
        ),
      );

  // ---------------------------------------------------------------- middle

  Widget _middle() {
    final tabs = [...(_s['tabs'] as List? ?? const [])];
    final kind = _s['kind'] as String? ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 44,
        child: Row(children: [
          Expanded(
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(10, 6, 0, 6), children: [
              for (final t in tabs) _tab('$t'),
            ]),
          ),
          if (_editable && _path.isNotEmpty)
            IconBtn(
                I.sticky,
                _s['pinned'] == true ? 'Remove from desktop' : 'Put on desktop',
                () {
                  _flush();
                  _send('sticky', {'path': _path});
                },
                on: _s['pinned'] == true,
                bare: true,
                box: 34,
                size: 18),
          if (kind == 'md')
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ViewSwitch(const [(I.edit, 'Live'), (I.text, 'Source'), (I.eye, 'Read')],
                  _c.view.index, (i) => setState(() => _c.view = MdView.values[i])),
            ),
        ]),
      ),
      Divider(height: 1, color: T.line),
      Expanded(child: _path.isEmpty ? Empty('Open a note on the left, or press Ctrl + N.') : _body(kind)),
      Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.centerLeft,
        child: Text(_status, style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ]);
  }

  /// "path · 120 words · saved" under the note.
  String get _status {
    if (_path.isEmpty) return '';
    if (!_editable) return _path;
    final saving = _c.text != _sent && (_save?.isActive ?? false);
    return '$_path · ${wordCount(_c.text)} words · ${saving ? 'saving' : 'saved'}';
  }

  Widget _tab(String p) {
    final on = p == _path;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: on ? T.raised : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _send('open', {'path': p}),
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(children: [
              Text(p.split('\\').last.replaceAll(RegExp(r'\.md$'), ''),
                  style: T.body.copyWith(fontSize: 13, color: on ? T.text : T.dim)),
              IconBtn(I.x, 'Close ${p.split('\\').last}', () => _send('close', {'path': p}),
                  bare: true, box: 30, size: 14),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _body(String kind) => switch (kind) {
        'md' || 'text' => Stack(children: [
            Positioned.fill(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(48, 24, 48, 40),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: TextField(
                      controller: _c,
                      focusNode: _focus,
                      readOnly: kind == 'md' && _c.view == MdView.read,
                      maxLines: null,
                      style: kind == 'md'
                          ? T.body.copyWith(fontSize: 15, height: 1.7)
                          : TextStyle(fontFamily: 'Consolas', fontSize: 13.5, height: 1.6, color: T.text),
                      cursorColor: T.accent,
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                    ),
                  ),
                ),
              ),
            ),
            if (kind == 'md' && !_c.selection.isCollapsed && _c.view != MdView.read)
              Positioned(top: 10, left: 0, right: 0, child: Center(child: _formatBar())),
          ]),
        'image' => InteractiveViewer(
            maxScale: 8,
            child: Center(child: Image.file(File('${_s['abs']}'), errorBuilder: (_, _, _) => const Empty('This picture could not be read.')))),
        'pdf' => _pages.isEmpty
            ? const Empty('Reading the pages…')
            : ListView(padding: const EdgeInsets.all(24), children: [
                for (final p in _pages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Image.file(File(p)),
                  ),
              ]),
        _ => Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Notch does not show this kind of file yet.', style: T.body),
              const SizedBox(height: 12),
              Btn('Open in its own app', () => _send('external', {'path': _path}), icon: I.open),
            ]),
          ),
      };

  // A floating row of icons over the note while something is selected.
  Widget _formatBar() => Material(
        color: T.hover.withAlpha(255),
        elevation: 6,
        shadowColor: T.shade,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (icon, label, run) in <(IcData, String, VoidCallback)>[
              (I.bold, 'Bold', () => _c.wrap('**')),
              (I.italic, 'Italic', () => _c.wrap('*')),
              (I.mark, 'Highlight', () => _c.wrap('==')),
              (I.strike, 'Strike through', () => _c.wrap('~~')),
              (I.link, 'Link a note', () => _c.wrap('[[', ']]')),
              (I.heading, 'Heading', () => _c.prefixLines('## ')),
              (I.list, 'List', () => _c.prefixLines('- ')),
              (I.check, 'Check item', _c.toggleTask),
              (I.quote, 'Quote', () => _c.prefixLines('> ')),
            ])
              IconBtn(icon, label, () {
                run();
                _focus.requestFocus();
              }, bare: true, box: 34, size: 17),
          ]),
        ),
      );

  // ----------------------------------------------------------------- right

  Widget _right() {
    final p = parseMd(_c.text);
    final back = _s['backlinks'] as List? ?? const [];
    Widget head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
        child: Text(t, style: T.small));
    return ListView(padding: const EdgeInsets.all(8), children: [
      head('Outline'),
      if (p.headings.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('Headings show here.', style: T.small)),
      for (final h in p.headings)
        _row(I.lines, h.title, h.level - 1, () {
          _c.selection = TextSelection.collapsed(offset: h.at);
          _focus.requestFocus();
        }),
      head('Links in this note'),
      for (final l in p.links) _row(I.link, l, 0, () => _send('link', {'name': l})),
      if (p.links.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('Type [[ and a name to link a note.', style: T.small)),
      head('Linked from'),
      for (final b in back) _row(I.note, '$b'.split('\\').last, 0, () => _send('open', {'path': b})),
      if (back.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('No note links here yet.', style: T.small)),
    ]);
  }
}
