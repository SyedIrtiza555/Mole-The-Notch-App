import 'package:flutter/material.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/notes.dart';
import 'modules/notes_doc.dart';

Color paperOf(int palette, int hue) =>
    Color(0xFF000000 | palettes[palette][hue]);

const arrangeIcons = <Arrange, (IcData, String)>{
  Arrange.free: (I.free, 'As I left them'),
  Arrange.grid: (I.grid, 'Grid'),
  Arrange.edge: (I.edge, 'Right edge'),
  Arrange.stack: (I.stack, 'Stack'),
};

/// The island's one-shot controls for desktop stickies.
class NotesPanel extends StatelessWidget {
  const NotesPanel(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.notes,
    builder: (context, _) {
      final m = app.notes;
      final doc = m.doc;
      final some = doc.stickies.isNotEmpty;
      final allFolded = some && doc.stickies.every((n) => n.folded);
      final add = IconBtn(
        I.plus,
        'New sticky',
        () {
          app.pill.collapse();
          m.newSticky();
        },
        fill: T.accent,
        color: T.ink,
      );
      return Column(
        children: [
          Head(
            'Notes',
            actions: [
              add,
              IconBtn(I.open, 'Open all notes in a window', () {
                app.pill.collapse();
                m.openWindow();
              }, word: 'Open all'),
              if (some)
                IconBtn(
                  doc.hidden ? I.eyeOff : I.eye,
                  doc.hidden ? 'Show stickies' : 'Hide stickies',
                  () => m.setHidden(!doc.hidden),
                  on: doc.hidden,
                ),
              if (some)
                IconBtn(
                  allFolded ? I.unfold : I.fold,
                  allFolded ? 'Unfold all' : 'Fold all',
                  () => m.run({'op': 'foldAll', 'v': !allFolded}),
                ),
              // Less often: how stickies sit and their colours.
              ViewSwitch(
                [for (final e in arrangeIcons.values) e],
                Arrange.values.indexOf(doc.mode),
                (i) => m.arrange(Arrange.values[i]),
              ),
              for (var i = 0; i < palettes.length; i++)
                PaletteButton(
                  i,
                  doc.palette == i,
                  () => m.run({'op': 'palette', 'i': i}),
                ),
            ],
          ),
          Expanded(
            child: doc.notes.isEmpty
                ? Empty(
                    'Notes are things you write down so you do not forget.\n'
                    'A sticky is a note that stays on your desktop.',
                    first: add,
                  )
                : ListView.builder(
                    itemCount: doc.notes.length,
                    itemBuilder: (context, i) {
                      final n = doc.notes[i];
                      return Line(
                        title: n.emoji.isEmpty
                            ? n.title
                            : '${n.emoji} ${n.title}',
                        subtitle: n.preview,
                        onTap: () {
                          app.pill.collapse();
                          m.openWindow(n.id);
                        },
                        trailing: [
                          IconBtn(
                            I.sticky,
                            n.pinned ? 'Remove from desktop' : 'Put on desktop',
                            () => n.pinned
                                ? m.run({'op': 'unpin', 'id': n.id})
                                : m.pin(n),
                            bare: true,
                            color: n.pinned
                                ? paperOf(doc.palette, n.color)
                                : T.dim,
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );
}

class PaletteButton extends StatelessWidget {
  const PaletteButton(this.index, this.on, this.onTap, {super.key});
  final int index;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tip(
    message: paletteNames[index],
    child: Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? T.hover : Colors.transparent,
        borderRadius: BorderRadius.circular(T.radius),
        child: InkWell(
          onTap: onTap,
          hoverColor: T.hover,
          borderRadius: BorderRadius.circular(T.radius),
          child: SizedBox(
            width: 48,
            height: 36,
            child: Center(
              child: SizedBox(
                width: 36,
                child: Wrap(
                  spacing: 3,
                  runSpacing: 3,
                  children: [
                    for (var i = 0; i < hueNames.length; i++)
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: paperOf(index, i),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// One note kept close at hand, typed straight into the island.
class QuickNotePanel extends StatefulWidget {
  const QuickNotePanel(this.app, {super.key});
  final App app;

  /// The note it writes to; made on first use.
  static const noteId = 'quick';

  @override
  State<QuickNotePanel> createState() => _QuickNotePanelState();
}

class _QuickNotePanelState extends State<QuickNotePanel> {
  late final TextEditingController _c;

  NotesModule get _m => widget.app.notes;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(
      text: _m.doc.byId(QuickNotePanel.noteId)?.text ?? '',
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _save(String v) {
    if (_m.doc.byId(QuickNotePanel.noteId) == null) {
      _m.run({
        'op': 'put',
        'note': Note(
          id: QuickNotePanel.noteId,
          text: v,
          group: _m.doc.groups.first,
        ).toJson(),
      });
    } else {
      _m.run({'op': 'text', 'id': QuickNotePanel.noteId, 'text': v});
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final words = wordCount(_c.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Quick note', style: T.title)),
            Text(_c.text.isEmpty ? '' : 'Saved', style: T.small),
            const SizedBox(width: T.gap),
            IconBtn(I.up, 'Fold', widget.app.pill.collapse, box: 34, size: 18),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: TextField(
            controller: _c,
            autofocus: true,
            maxLines: null,
            expands: true,
            onChanged: _save,
            style: T.body.copyWith(height: 1.55),
            cursorColor: T.accent,
            decoration: InputDecoration(
              border: InputBorder.none,
              isDense: true,
              hintText: 'Write it down before it goes',
              hintStyle: T.body.copyWith(color: T.dim),
            ),
          ),
        ),
        Divider(height: 16, color: T.line),
        Row(
          children: [
            Expanded(
              child: Text(
                words == 1 ? '1 word' : '$words words',
                style: T.small,
              ),
            ),
            Btn(
              'Copy',
              () => widget.app.bridge.call<void>('setClipboard', _c.text),
            ),
            const SizedBox(width: T.gap),
            Btn('Done', widget.app.pill.collapse, on: true),
          ],
        ),
      ],
    );
  }
}
