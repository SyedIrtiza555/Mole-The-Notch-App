import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'planner/parts.dart' show box;
import 'core/ui.dart';
import 'core/window_link.dart';
import 'modules/notes_doc.dart';
import 'notes_panel.dart';

class NotesWindowApp extends StatelessWidget {
  const NotesWindowApp(this.link, {super.key});
  final WindowLink link;

  @override
  Widget build(BuildContext context) =>
      ToolApp(link, title: 'Notes', child: NotesWindow(link));
}

class NotesWindow extends StatefulWidget {
  const NotesWindow(this.link, {super.key});
  final WindowLink link;

  @override
  State<NotesWindow> createState() => _NotesWindowState();
}

class _NotesWindowState extends State<NotesWindow> {
  NotesDoc doc = NotesDoc();
  String? _sel;
  bool _open = true, _ready = false, _canPlan = false;

  /// Every note as a card, instead of one note open.
  bool _board = false;
  final _search = TextEditingController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _titleFocus = FocusNode();
  final _bodyFocus = FocusNode();

  Note? get _note => doc.byId(_sel);

  @override
  void initState() {
    super.initState();
    widget.link.listen(_onMessage);
    widget.link.hello();
  }

  @override
  void dispose() {
    for (final c in [_search, _title, _body]) {
      c.dispose();
    }
    _titleFocus.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _onMessage(Map<dynamic, dynamic> m) => setState(() {
        if (m['plan'] is bool) _canPlan = m['plan'] as bool;
        if (m['doc'] != null) {
          doc = NotesDoc.fromJson(m['doc']);
          _ready = true;
          if (_note == null) _sel = doc.notes.firstOrNull?.id;
        }
        if (m['op'] is Map) doc.apply(m['op'] as Map);
        if (m['select'] is String) _sel = m['select'] as String;
        if (m['said'] is String) _tell(m['said'] as String);
        _fill();
      });

  void _tell(String text) => ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 320,
      backgroundColor: T.hover.withAlpha(255),
      content: Text(text, style: T.body),
    ));

  /// Copy, paste, export or import, in the Stickies format; the island does
  /// the clipboard and files. Copy and export take the board's notes.
  void _stickies(String what) => widget.link.send({
        'stickies': what,
        'group': _note?.group ?? doc.groups.first,
        if (!_board && _note != null) 'ids': [_note!.id],
      });

  /// Shows the selected note, leaving a caret alone when nothing changed.
  void _fill() {
    final n = _note;
    final title = n == null ? '' : n.firstLine;
    final body = n?.body ?? '';
    if (_title.text != title) _title.text = title;
    if (_body.text != body) _body.text = body;
  }

  void _do(Map<String, Object?> op) {
    // Pinning waits for the island, which knows the screen.
    if (op['op'] != 'pin' && !doc.apply(op)) return;
    widget.link.send({'op': op});
    setState(_fill);
  }

  void _select(String id) => setState(() {
        _sel = id;
        _board = false;
        _fill();
      });

  void _add() {
    final g = _note?.group ?? doc.groups.first;
    final n = Note(id: newNoteId(), group: g);
    final at = doc.notes.indexWhere((m) => m.group == g);
    _search.clear();
    _do({'op': 'put', 'note': n.toJson(), 'at': at < 0 ? doc.notes.length : at});
    _select(n.id);
    _titleFocus.requestFocus();
  }

  void _edited() {
    final n = _note;
    if (n == null) return;
    final title = _title.text.replaceAll('\n', ' ');
    final op = {
      'op': 'text',
      'id': n.id,
      'text': _body.text.isEmpty ? title : '$title\n${_body.text}',
    };
    if (!doc.apply(op)) return;
    widget.link.send({'op': op});
    setState(() {});
  }

  void _delete() {
    final n = _note;
    if (n == null) return;
    final at = doc.notes.indexOf(n);
    final copy = n.toJson();
    _do({'op': 'del', 'id': n.id});
    final left = doc.notes;
    setState(() {
      _sel = left.isEmpty ? null : left[at.clamp(0, left.length - 1)].id;
      _fill();
    });
    showUndo(context, 'Deleted ${n.title}', () {
      _do({'op': 'put', 'note': copy, 'at': at});
      _select(n.id);
    });
  }

  Future<void> _newGroup([String? rename]) async {
    final c = TextEditingController(text: rename ?? '');
    final title = rename == null ? 'New group' : 'Rename group';
    final name = await box<String>(
      context,
      title,
      TextField(
          controller: c,
          autofocus: true,
          style: T.body,
          onSubmitted: (v) => Navigator.pop(context, v)),
      width: 320,
      actions: [
        IconBtn(I.check, rename == null ? 'Add group' : 'Rename group',
            () => Navigator.pop(context, c.text),
            fill: T.accent, color: T.ink),
      ],
    );
    if (name != null) {
      _do(rename == null
          ? {'op': 'addGroup', 'group': name}
          : {'op': 'renGroup', 'group': rename, 'to': name});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox();
    final still = MediaQuery.of(context).disableAnimations;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _add,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            setState(() => _open = !_open),
        const SingleActivator(LogicalKeyboardKey.keyG, control: true): () =>
            setState(() => _board = !_board),
      },
      child: Focus(
        autofocus: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AnimatedContainer(
            duration: Duration(milliseconds: still ? 0 : (_open ? 220 : 150)),
            curve: Curves.easeOutCubic,
            width: _open ? 264 : 64,
            color: T.shell.withAlpha(255),
            clipBehavior: Clip.hardEdge,
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: _open ? 264 : 64,
              maxWidth: _open ? 264 : 64,
              child: _open ? _sidebar() : _rail(),
            ),
          ),
          Expanded(child: _board ? _boardView() : _editor()),
        ]),
      ),
    );
  }

  Widget _sidebar() {
    final want = _search.text.trim().toLowerCase();
    final rows = <Widget>[];
    final keys = <(String, String?)>[]; // group, note id
    for (final g in doc.groups) {
      final notes = doc
          .inGroup(g)
          .where((n) => want.isEmpty || n.text.toLowerCase().contains(want))
          .toList();
      final shut = want.isEmpty && doc.shut.contains(g);
      keys.add((g, null));
      rows.add(_groupRow(g, notes.length, shut));
      if (shut) continue;
      for (final n in notes) {
        keys.add((g, n.id));
        rows.add(_noteRow(n, rows.length, want.isEmpty));
      }
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(children: [
        Row(children: [
          IconBtn(I.sidebar, 'Fold the sidebar',
              () => setState(() => _open = false)),
          const SizedBox(width: T.gap),
          Expanded(
              child: Field(_search, 'Search',
                  onChanged: (_) => setState(() {}))),
          const SizedBox(width: T.gap),
          IconBtn(I.plus, 'New note', _add, fill: T.accent, color: T.ink),
        ]),
        const SizedBox(height: 4),
        Expanded(
          child: ReorderableListView(
            buildDefaultDragHandles: false,
            proxyDecorator: (child, _, _) => Material(
                color: T.hover,
                elevation: 8,
                borderRadius: BorderRadius.circular(T.radius),
                child: child),
            onReorderItem: (from, to) => _reorder(keys, from, to),
            children: rows,
          ),
        ),
        Row(children: [
          IconBtn(I.folder, 'New group, right-click one to rename it',
              () => unawaited(_newGroup()), box: 34),
          const Spacer(),
          IconBtn(I.grid, _board ? 'One note (Ctrl+G)' : 'Board (Ctrl+G)',
              () => setState(() => _board = !_board),
              on: _board, box: 34),
          IconBtn(I.copy, _board ? 'Copy all as Stickies' : 'Copy as Stickies',
              () => _stickies('copy'), box: 34),
          IconBtn(I.paste, 'Paste Stickies', () => _stickies('paste'), box: 34),
          IconBtn(I.import_, 'Import .canvas or .stickies.json',
              () => _stickies('import'), box: 34),
          IconBtn(I.download, _board ? 'Export all' : 'Export this note',
              () => _stickies('export'), box: 34),
        ]),
      ]),
    );
  }

  /// [to] is the index after the dragged row has been lifted out.
  void _reorder(List<(String, String?)> keys, int from, int to) {
    final id = keys[from].$2;
    if (id == null) return;
    final rest = [...keys]..removeAt(from);
    // Above the first header there is no group: use the first.
    final group = to <= 0 ? keys.first.$1 : rest[to - 1].$1;
    final next = to < rest.length ? rest[to] : null;
    _do({
      'op': 'move',
      'id': id,
      'group': group,
      if (next != null && next.$1 == group && next.$2 != null)
        'before': next.$2,
    });
  }

  Widget _groupRow(String g, int count, bool shut) => Semantics(
        key: ValueKey('g:$g'),
        expanded: !shut,
        child: InkWell(
          onTap: () => _do({'op': 'shut', 'group': g}),
          onSecondaryTap: () => unawaited(_newGroup(g)),
          borderRadius: BorderRadius.circular(T.radius),
          hoverColor: T.raised,
          child: SizedBox(
            height: 34,
            child: Row(children: [
              const SizedBox(width: 6),
              AnimatedRotation(
                  turns: shut ? -.25 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Ic(I.chev, size: 16, color: T.dim)),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(g,
                      style: T.small,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis)),
              if (count == 0 && doc.groups.length > 1 && _search.text.isEmpty)
                IconBtn(I.x, 'Remove $g',
                    () => _do({'op': 'delGroup', 'group': g}),
                    bare: true, box: 32, size: 14, color: T.dim)
              else
                Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text('$count', style: T.small)),
            ]),
          ),
        ),
      );

  Widget _noteRow(Note n, int index, bool movable) => _NoteRow(
        key: ValueKey(n.id),
        note: n,
        index: index,
        movable: movable,
        selected: n.id == _sel,
        paper: paperOf(doc.palette, n.hue),
        onTap: () => _select(n.id),
        onPin: () => _do({'op': n.pinned ? 'unpin' : 'pin', 'id': n.id}),
      );

  Widget _rail() => Column(children: [
        const SizedBox(height: 12),
        IconBtn(I.sidebar, 'Open the sidebar',
            () => setState(() => _open = true)),
        IconBtn(I.plus, 'New note', _add, fill: T.accent, color: T.ink),
        const SizedBox(height: 4),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final g in doc.groups) ...[
                if (g != doc.groups.first && doc.inGroup(g).isNotEmpty)
                  Divider(color: T.line, indent: 8, endIndent: 8),
                for (final n in doc.inGroup(g))
                  Tip(
                    message: n.title,
                    child: Semantics(
                      button: true,
                      selected: n.id == _sel,
                      label: n.title,
                      child: Material(
                        color: n.id == _sel ? T.hover : Colors.transparent,
                        borderRadius: BorderRadius.circular(T.radius),
                        child: InkWell(
                          onTap: () => _select(n.id),
                          hoverColor: T.raised,
                          borderRadius: BorderRadius.circular(T.radius),
                          child: SizedBox(
                            height: 40,
                            child: Stack(alignment: Alignment.center, children: [
                              NoteGlyph(n),
                              if (n.pinned)
                                Positioned(
                                  right: 4,
                                  bottom: 4,
                                  child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                          color:
                                              paperOf(doc.palette, n.color),
                                          borderRadius:
                                              BorderRadius.circular(3))),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ]);

  List<Widget> _tools(Note n) => [
        IconBtn(
            I.sticky,
            n.pinned ? 'Remove from desktop' : 'Put on desktop',
            () => _do({'op': n.pinned ? 'unpin' : 'pin', 'id': n.id}),
            on: n.pinned),
        if (_canPlan)
          IconBtn(I.calendar, 'Put on a day',
              () => widget.link.send({'planNote': n.id})),
        IconBtn(
            I.text,
            'Text style, ${const ['normal', 'large', 'fixed width'][n.style]}',
            () => _do({'op': 'style', 'id': n.id})),
        IconBtn(
            I.list, 'Checklist', () => _do({'op': 'list', 'id': n.id})),
        OnTopBtn(widget.link),
        IconBtn(I.trash, 'Delete', _delete),
      ];

  Widget _editor() {
    final n = _note;
    if (n == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Empty('No note is open.'),
          const SizedBox(height: T.gap),
          IconBtn(I.plus, 'New note', _add, fill: T.accent, color: T.ink),
        ]),
      );
    }
    InputDecoration bare(String hint) => InputDecoration(
        border: InputBorder.none,
        isDense: true,
        hintText: hint,
        hintStyle: T.body.copyWith(color: T.dim));
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LayoutBuilder(builder: (context, box) {
          final title = TextField(
            controller: _title,
            focusNode: _titleFocus,
            onChanged: (_) => _edited(),
            onSubmitted: (_) => _bodyFocus.requestFocus(),
            cursorColor: T.accent,
            style: T.strong.copyWith(fontSize: 18),
            decoration: bare('Title'),
          );
          final tools = Row(
              mainAxisSize: MainAxisSize.min,
              spacing: T.gap,
              children: _tools(n));
          // A narrow window keeps the title whole and puts the tools under it.
          return box.maxWidth < 460
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  title,
                  FittedBox(fit: BoxFit.scaleDown, child: tools),
                ])
              : Row(children: [Expanded(child: title), tools]);
        }),
        if (n.pinned)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Wrap(children: [
              for (var i = 0; i < hueNames.length; i++)
                _Swatch(
                    hueNames[i],
                    paperOf(doc.palette, i),
                    n.color == i,
                    () => _do({'op': 'color', 'id': n.id, 'c': i})),
            ]),
          ),
        const SizedBox(height: 4),
        Expanded(
          child: TextField(
            controller: _body,
            focusNode: _bodyFocus,
            onChanged: (_) => _edited(),
            expands: true,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            cursorColor: T.accent,
            style: T.body.copyWith(
                fontSize: n.style == 1 ? 19 : 15,
                height: 1.6,
                fontFamily: n.style == 2 ? 'Cascadia Mono' : null,
                fontFamilyFallback: const ['Consolas', 'Segoe UI Emoji']),
            decoration: bare('Write'),
          ),
        ),
      ]),
    );
  }
}

extension on _NotesWindowState {
  Widget _boardView() {
    final want = _search.text.trim().toLowerCase();
    final parts = <Widget>[];
    for (final g in doc.groups) {
      final notes = [
        for (final n in doc.inGroup(g))
          if (want.isEmpty || n.text.toLowerCase().contains(want)) n,
      ];
      if (notes.isEmpty) continue;
      parts
        ..add(Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 0, 8),
            child: Text(g, style: T.small)))
        ..add(Wrap(spacing: 12, runSpacing: 12, children: [
          for (final n in notes)
            _Card(
              key: ValueKey('card:${n.id}'),
              note: n,
              paper: paperOf(doc.palette, n.hue),
              onOpen: () => _select(n.id),
              onState: () => _do({'op': 'state', 'id': n.id}),
              onPin: () => _do({'op': n.pinned ? 'unpin' : 'pin', 'id': n.id}),
            ),
        ]));
    }
    if (parts.isEmpty) return const Center(child: Empty('No notes to show.'));
    return ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        children: parts);
  }
}

/// One note on the board: its colour, title, a few lines and its state.
class _Card extends StatelessWidget {
  const _Card(
      {super.key,
      required this.note,
      required this.paper,
      required this.onOpen,
      required this.onState,
      required this.onPin});
  final Note note;
  final Color paper;
  final VoidCallback onOpen, onState, onPin;

  static const _states = {'': 'Open', 'progress': 'In progress', 'done': 'Done'};

  @override
  Widget build(BuildContext context) {
    final n = note;
    const ink = Color(0xFF26231F);
    final done = n.state == 'done';
    final where = n.file.isNotEmpty
        ? n.file.substring(n.file.lastIndexOf(RegExp(r'[\\/]')) + 1)
        : n.item.isNotEmpty
            ? 'Planner'
            : '';
    return Semantics(
      button: true,
      label: '${n.title}, ${_states[n.state]}',
      child: Material(
        color: paper,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 220,
            height: 150,
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${n.emoji.isEmpty ? '' : '${n.emoji} '}${n.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.body.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w600,
                      decoration: done ? TextDecoration.lineThrough : null)),
              const SizedBox(height: 4),
              Expanded(
                  child: Text(n.body,
                      maxLines: 4,
                      overflow: TextOverflow.fade,
                      style: T.small.copyWith(color: ink.withAlpha(200)))),
              Row(children: [
                TextButton(
                  onPressed: onState,
                  style: TextButton.styleFrom(
                      foregroundColor: ink,
                      backgroundColor: ink.withAlpha(done ? 40 : 18),
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: Text(_states[n.state]!,
                      style: T.small.copyWith(color: ink)),
                ),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(where,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.small.copyWith(color: ink.withAlpha(160)))),
                IconBtn(I.sticky,
                    n.pinned ? 'Remove from desktop' : 'Put on desktop', onPin,
                    on: n.pinned, bare: true, box: 32, size: 16, color: ink),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class NoteGlyph extends StatelessWidget {
  const NoteGlyph(this.note, {super.key});
  final Note note;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 22,
        child: note.emoji.isEmpty
            ? Ic(I.lines, size: 18, color: T.dim)
            : Text(note.emoji,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.visible,
                softWrap: false,
                style: const TextStyle(fontSize: 16)),
      );
}

class _NoteRow extends StatefulWidget {
  const _NoteRow(
      {super.key,
      required this.note,
      required this.index,
      required this.movable,
      required this.selected,
      required this.paper,
      required this.onTap,
      required this.onPin});
  final Note note;
  final int index;
  final bool movable, selected;
  final Color paper;
  final VoidCallback onTap, onPin;

  @override
  State<_NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends State<_NoteRow> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final n = widget.note;
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Material(
        color: widget.selected ? T.hover : Colors.transparent,
        borderRadius: BorderRadius.circular(T.radius),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(T.radius),
          hoverColor: T.raised,
          child: SizedBox(
            height: 50,
            child: Row(children: [
              if (widget.movable)
                ReorderableDragStartListener(
                  index: widget.index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: SizedBox(
                        width: 20,
                        height: 50,
                        child: Ic(I.grip,
                            key: const Key('grip'),
                            size: 14,
                            color: _over ? T.dim : Colors.transparent)),
                  ),
                )
              else
                const SizedBox(width: 20),
              NoteGlyph(n),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.title,
                          style: T.body
                              .copyWith(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      if (n.preview.isNotEmpty)
                        Text(n.preview,
                            style: T.small,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                    ]),
              ),
              // Stays in the tree so the keyboard can reach it.
              IconButton(
                tooltip: n.pinned ? 'Remove from desktop' : 'Put on desktop',
                onPressed: widget.onPin,
                constraints:
                    const BoxConstraints.tightFor(width: 34, height: 40),
                padding: EdgeInsets.zero,
                icon: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: n.pinned ? widget.paper : null,
                    border: n.pinned
                        ? null
                        : Border.all(
                            color: _over ? T.dim : Colors.transparent,
                            width: 1.5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.label, this.color, this.on, this.onTap);
  final String label;
  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        isSelected: on,
        onPressed: onTap,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: on ? Border.all(color: T.text, width: 2.5) : null,
          ),
        ),
      );
}
