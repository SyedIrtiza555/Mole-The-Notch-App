import 'dart:math';

import 'package:flutter/material.dart';

import 'clipboard_panel.dart';
import 'core/app.dart';
import 'core/apps.dart';
import 'core/config.dart';
import 'core/trace.dart';
import 'core/ui.dart';
import 'extensions_panel.dart';
import 'focus_panel.dart';
import 'live_panels.dart';
import 'modules/media.dart';
import 'modules/snippets.dart';
import 'notes_panel.dart';
import 'palette_panel.dart';
import 'prompter_panel.dart';
import 'shelf_panel.dart';
import 'tray_panel.dart';
import 'widgets_panel.dart';
import 'world_panel.dart';

Widget buildPanel(App app, String id) => switch (id) {
      'media' => PlayingPanel(app),
      'planner' => UpNextPanel(app),
      'launcher' => LauncherPanel(app),
      'clipboard' => ClipboardPanel(app),
      'snippets' => SnippetsPanel(app),
      'notes' => NotesPanel(app),
      'quicknote' => QuickNotePanel(app),
      'trayedit' => TrayEditPanel(app),
      'more' => AppsPanel(app),
      'shelf' => ShelfPanel(app),
      'timer' => FocusPanel(app),
      'world' => WorldPanel(app),
      'prompter' => PrompterPanel(app),
      'windows' => SnapPanel(app),
      'extensions' => ExtensionsPanel(app),
      'manual' => ManualPanel(app),
      _ => HomePanel(app),
    };

class MediaRow extends StatelessWidget {
  const MediaRow(this.media,
      {super.key, this.seek = false, this.controls = true});
  final MediaModule media;

  /// False when the controls sit outside the row, as in the peek bar.
  final bool controls;

  /// Shows the position instead of the artist.
  final bool seek;

  @override
  Widget build(BuildContext context) => Row(children: [
        Cover(media, 52),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(media.title,
                  style: T.strong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              if (seek && media.duration > Duration.zero)
                SeekBar(media, times: false)
              else if (media.artist.isNotEmpty)
                Text(media.artist,
                    style: T.small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        if (controls) ...[
          const SizedBox(width: T.gap),
          IconBtn(I.prev, 'Previous track', () => media.send('prev'),
              bare: true),
          IconBtn(media.playing ? I.pause : I.play,
              media.playing ? 'Pause' : 'Play', () => media.send('toggle'),
              fill: T.accent, color: T.ink),
          IconBtn(I.next, 'Next track', () => media.send('next'), bare: true),
        ],
      ]);
}

class SnippetsPanel extends StatefulWidget {
  const SnippetsPanel(this.app, {super.key});
  final App app;

  @override
  State<SnippetsPanel> createState() => _SnippetsPanelState();
}

class _SnippetsPanelState extends State<SnippetsPanel> {
  final _title = TextEditingController(), _body = TextEditingController();
  bool _editing = false;
  int? _index;
  String _error = '';

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _edit([int? i, Snippet? s]) => setState(() {
        _editing = true;
        _index = i;
        _error = '';
        _title.text = s?.title ?? '';
        _body.text = s?.body ?? '';
      });

  void _save() => setState(() {
        if (widget.app.snippets.put(_index, _title.text, _body.text)) {
          _editing = false;
        } else {
          _error = 'Enter a name and some text.';
        }
      });

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      return Column(children: [
        Field(_title, 'Name', autofocus: true),
        const SizedBox(height: T.gap),
        Field(_body, 'Text. You can use {date}, {time} and {clipboard}',
            lines: 6),
        const SizedBox(height: T.gap),
        Row(children: [
          Expanded(
              child: Text(_error, style: T.small.copyWith(color: T.danger))),
          IconBtn(I.x, 'Cancel', () => setState(() => _editing = false)),
          const SizedBox(width: T.gap),
          IconBtn(I.check, 'Save snippet', _save,
              fill: T.accent, color: T.ink),
        ]),
      ]);
    }
    final s = widget.app.snippets;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Column(children: [
        Head('Snippets', actions: [
          IconBtn(I.plus, 'New snippet', _edit, fill: T.accent, color: T.ink),
        ]),
        Expanded(
          child: s.items.isEmpty
              ? const Empty('Save text you use often as a snippet.')
              : ListView.builder(
                  itemCount: s.items.length,
                  itemBuilder: (context, i) {
                    final e = s.items[i];
                    return Line(
                      title: e.title,
                      subtitle: e.body.replaceAll(RegExp(r'\s+'), ' '),
                      onTap: () => s.paste(e),
                      trailing: [
                        IconBtn(I.edit, 'Edit', () => _edit(i, e),
                            bare: true, color: T.dim, size: 16),
                        IconBtn(I.x, 'Remove', () => s.remove(e),
                            bare: true, color: T.dim, size: 16),
                      ],
                    );
                  }),
        ),
      ]),
    );
  }
}

class ManualPanel extends StatelessWidget {
  const ManualPanel(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final b = app.config.effectiveBindings.entries.toList();
    return Column(children: [
      Head('Shortcuts', actions: [
        IconBtn(I.edit, 'Change bindings', () {
          app.pill.collapse();
          app.openSettingsWindow('bindings');
        }),
      ]),
      Expanded(child: ListView.builder(
      itemCount: b.length + 1,
      itemBuilder: (context, i) => i == 0
          ? const Line(
              title: 'Ctrl + Alt + K',
              subtitle: 'Open launcher')
          : Line(
              title: describeTrigger(b[i - 1].key),
              subtitle: describeAction(b[i - 1].value)),
      )),
    ]);
  }
}

const _windowNames = {
  'planner': 'Planner window',
  'editor': 'Notes editor',
  'notes': 'Notes window',
  'teleprompter': 'Prompter window',
  'mini': 'Mini player',
};

/// Each app's own colour, so a card is found by colour before it is read.
const _hues = {
  'home': Color(0xFF6DB8FF),
  'plan': Color(0xFFFF9F45),
  'notes': Color(0xFFFFD166),
  'focus': Color(0xFFFF7468),
  'media': Color(0xFFFF8FB3),
  'clipboard': Color(0xFFA6D86A),
  'windows': Color(0xFF4FC6D0),
};

/// Notch's apps as cards: the head opens the app where it starts, the lines
/// under it open its other views and windows, each named.
class AppsPanel extends StatelessWidget {
  const AppsPanel(this.app, {super.key});
  final App app;

  @override
  Widget build(BuildContext context) {
    final shown = {for (final p in app.visiblePanels) p.id: p};
    final cards = <_AppCard>[
      for (final a in apps)
        if (a.panels.any(shown.containsKey))
          _cardOf(a, [for (final p in a.panels) ?shown[p]]),
      if (shown['launcher'] case final l?)
        _AppCard(
          name: 'Search',
          note: 'Apps, files and actions',
          icon: l.icon,
          hue: T.accent,
          open: () => app.openPanel(l.id),
          lines: [
            for (final id in ['manual', 'extensions'])
              if (shown[id] case final p?)
                (p.icon, p.label, () => app.openPanel(p.id), false),
          ],
        ),
    ];
    final most = cards.fold(1, (m, c) => max(m, c.lines.length));
    return Column(children: [
      Head('Apps', actions: [
        IconBtn(I.edit, 'Change the row under the island',
            () => app.openPanel('trayedit'), word: 'Edit the row'),
      ]),
      const SizedBox(height: 8),
      Expanded(
        child: GridView(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: app.pill.side ? 2 : 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: _AppCard.head + most * _AppCard.line + 8,
          ),
          children: cards,
        ),
      ),
    ]);
  }

  _AppCard _cardOf(AppDef a, List<PanelInfo> views) {
    final first = views.first;
    final lines = [
      for (final p in views.skip(1))
        (p.icon, p.label, () => app.openPanel(p.id), false),
      for (final w in a.windows)
        (I.open, _windowNames[w] ?? w, () {
          app.pill.collapse();
          app.openTool(w);
        }, true),
    ];
    return _AppCard(
      name: a.name,
      note: first.label == a.name ? '' : first.label,
      icon: a.icon,
      hue: _hues[a.id] ?? T.accent,
      open: () {
        Trace.tap(a.name);
        app.openPanel(first.id);
      },
      // An app with nothing more still says what it opens.
      lines: lines.isEmpty
          ? [(first.icon, first.label, () => app.openPanel(first.id), false)]
          : lines,
    );
  }
}

// window: it opens beside the island, not in it (its icon says so).
typedef _Line = (IcData icon, String label, VoidCallback go, bool window);

class _AppCard extends StatefulWidget {
  const _AppCard({
    required this.name,
    required this.note,
    required this.icon,
    required this.hue,
    required this.open,
    required this.lines,
  });
  final String name, note;
  final IcData icon;
  final Color hue;
  final VoidCallback open;
  final List<_Line> lines;

  static const head = 54.0, line = 25.0;

  @override
  State<_AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<_AppCard> {
  bool _over = false, _down = false;

  @override
  Widget build(BuildContext context) {
    final hue = widget.hue, ink = readable(hue, T.skin);
    final dark = T.skin.dark;
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = _down = false),
      child: AnimatedSlide(
        // A card lifts a little under the pointer.
        offset: Offset(0, _over ? -.015 : 0),
        duration: T.time(T.close),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: T.time(T.close),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: RadialGradient(
              center: const Alignment(-1.1, -1.2),
              radius: 1.35,
              colors: [
                hue.withValues(alpha: (dark ? .15 : .16) * (_over ? 1.5 : 1)),
                T.raised,
              ],
            ),
            border: Border.all(
                color: _over ? hue.withValues(alpha: .55) : T.raised, width: 1.2),
            boxShadow: [
              if (_over)
                BoxShadow(
                    color: hue.withValues(alpha: dark ? .18 : .22),
                    blurRadius: 18,
                    offset: const Offset(0, 6)),
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(
              button: true,
              label: 'Open ${widget.name}',
              excludeSemantics: true,
              child: GestureDetector(
                onTapDown: (_) => setState(() => _down = true),
                onTapCancel: () => setState(() => _down = false),
                onTapUp: (_) => setState(() => _down = false),
                onTap: widget.open,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: AnimatedScale(
                    scale: _down ? .97 : 1,
                    duration: T.time(T.close),
                    curve: Curves.easeOut,
                    child: SizedBox(
                      height: _AppCard.head,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 10, 2),
                        child: Row(children: [
                          Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(11),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  hue.withValues(alpha: _over ? .42 : .32),
                                  hue.withValues(alpha: .12),
                                ],
                              ),
                            ),
                            child: Ic(widget.icon, size: 20, color: ink),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(widget.name,
                                    style: T.strong.copyWith(fontSize: 15),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                if (widget.note.isNotEmpty)
                                  Text(widget.note,
                                      style: T.small.copyWith(fontSize: 11.5, height: 1.2),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
              child: Column(children: [
                for (final (icon, label, go, _) in widget.lines)
                  SizedBox(
                    height: _AppCard.line,
                    child: InkWell(
                      onTap: go,
                      borderRadius: BorderRadius.circular(8),
                      hoverColor: hue.withValues(alpha: .16),
                      splashColor: hue.withValues(alpha: .22),
                      highlightColor: hue.withValues(alpha: .12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(children: [
                          Ic(icon, size: 15, color: ink),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(label,
                                style: T.small.copyWith(color: T.text),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
