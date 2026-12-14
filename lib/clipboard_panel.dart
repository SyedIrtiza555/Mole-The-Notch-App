import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/clipboard.dart';

/// Columns and rows a clip takes in the mosaic.
(int, int) clipSpan(ClipEntry e) => switch (e.kind) {
      ClipKind.image => e.h > e.w * 1.2 ? (1, 2) : (2, 2),
      ClipKind.colour => (1, 1),
      ClipKind.palette || ClipKind.link => (1, 1),
      ClipKind.files => (2, 1),
      ClipKind.code => e.text.length > 60 ? (2, 1) : (1, 1),
      ClipKind.text => e.text.length > 36 ? (2, 1) : (1, 1),
    };

/// First-fit packing into four columns, keeping newest clips near the top.
List<(int x, int y, int w, int h)> packClips(List<ClipEntry> list) {
  const cols = 4;
  final taken = <int>{};
  var first = 0;
  final out = <(int, int, int, int)>[];
  for (final e in list) {
    final (w, h) = clipSpan(e);
    for (var y = first;; y++) {
      var put = false;
      for (var x = 0; x + w <= cols && !put; x++) {
        var free = true;
        for (var dy = 0; dy < h && free; dy++) {
          for (var dx = 0; dx < w && free; dx++) {
            free = !taken.contains((y + dy) * cols + x + dx);
          }
        }
        if (!free) continue;
        for (var dy = 0; dy < h; dy++) {
          for (var dx = 0; dx < w; dx++) {
            taken.add((y + dy) * cols + x + dx);
          }
        }
        out.add((x, y, w, h));
        put = true;
      }
      if (put) break;
      // Rows that are full never need another look.
      if (y == first && [0, 1, 2, 3].every((x) => taken.contains(y * cols + x))) {
        first++;
      }
    }
  }
  return out;
}

class ClipboardPanel extends StatefulWidget {
  const ClipboardPanel(this.app, {super.key});
  final App app;

  @override
  State<ClipboardPanel> createState() => _ClipboardPanelState();
}

class _ClipboardPanelState extends State<ClipboardPanel> {
  final _text = TextEditingController();
  int _sel = 0, _view = 0;
  bool _more = false;

  ClipboardModule get clip => widget.app.clipboard;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<ClipEntry> get _items => clip
      .search(
          _text.text,
          const [null, ClipKind.link, ClipKind.image, ClipKind.colour][_view])
      .take(120)
      .toList();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: clip,
        builder: (context, _) {
          final items = _items;
          if (_sel >= items.length) _sel = max(0, items.length - 1);
          void move(int d) => setState(() {
                _more = false;
                _sel = items.isEmpty ? 0 : (_sel + d).clamp(0, items.length - 1);
              });
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowDown): () => move(1),
              const SingleActivator(LogicalKeyboardKey.arrowUp): () => move(-1),
              const SingleActivator(LogicalKeyboardKey.enter): () {
                if (items.isNotEmpty) clip.paste(items[_sel]);
              },
              const SingleActivator(LogicalKeyboardKey.keyP, control: true): () {
                if (items.isNotEmpty) clip.togglePin(items[_sel]);
              },
            },
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Field(
                      _text,
                      const [
                        'Search clipboard', 'Search links', //
                        'Pictures', 'Search colours',
                      ][_view],
                      autofocus: true,
                      onChanged: (_) => setState(() => _sel = 0)),
                ),
                const SizedBox(width: T.gap),
                worded(IconBtn(I.trash, 'Clear unpinned', clip.clear, word: 'Clear')),
              ]),
              const SizedBox(height: 10),
              // What to show, under the search: the search stays wide.
              Align(
                alignment: Alignment.centerLeft,
                child: ViewSwitch(words: true, const [
                  (I.clip, 'All'),
                  (I.link, 'Links'),
                  (I.image, 'Images'),
                  (I.colour, 'Colours'),
                ], _view, (i) => setState(() {
                      _view = i;
                      _sel = 0;
                    })),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: items.isEmpty
                    ? Empty(_text.text.isEmpty && _view == 0
                        ? 'Everything you copy is kept here, so you can paste it '
                            'again later.\nCopy any text or picture to begin.'
                        : 'Nothing here yet.')
                    : _mosaic(items),
              ),
            ]),
          );
        },
      );

  Widget _mosaic(List<ClipEntry> items) => LayoutBuilder(
        builder: (context, box) {
          const gap = 12.0, rowH = 100.0;
          final colW = (box.maxWidth - gap * 3) / 4;
          final spots = packClips(items);
          final rows = spots.fold(0, (m, s) => max(m, s.$2 + s.$4));
          return SingleChildScrollView(
            child: SizedBox(
              height: rows * (rowH + gap) - gap,
              child: Stack(children: [
                for (final (i, (x, y, w, h)) in spots.indexed)
                  Positioned(
                    left: x * (colW + gap),
                    top: y * (rowH + gap),
                    width: w * colW + (w - 1) * gap,
                    height: h * rowH + (h - 1) * gap,
                    child: ClipTile(
                      items[i],
                      on: i == _sel,
                      more: i == _sel && _more,
                      onTap: () => i == _sel
                          ? clip.paste(items[i])
                          : setState(() {
                              _sel = i;
                              _more = false;
                            }),
                      onMore: () => setState(() => _more = !_more),
                      app: widget.app,
                      wide: w > 1,
                    ),
                  ),
              ]),
            ),
          );
        },
      );
}

class ClipTile extends StatelessWidget {
  const ClipTile(this.e,
      {super.key,
      required this.on,
      required this.more,
      required this.wide,
      required this.onTap,
      required this.onMore,
      required this.app});
  final ClipEntry e;
  final bool on, more, wide;
  final VoidCallback onTap, onMore;
  final App app;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (e.kind) {
      ClipKind.text => (const Color(0xFFF1EEE8), const Color(0xFF17181B)),
      ClipKind.link => (const Color(0xFF215F85), T.light),
      ClipKind.colour => (
          e.colours.first,
          e.colours.first.computeLuminance() > .35
              ? const Color(0xFF17181B)
              : T.light
        ),
      _ => (T.raised, T.text),
    };
    return Semantics(
      button: true,
      selected: on,
      label: e.label,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: on ? T.accent : Colors.transparent, width: 2),
        ),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              Positioned.fill(child: _body(fg)),
              if (e.pinned)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: T.shell, shape: BoxShape.circle),
                    child: Ic(I.pin, size: 13, color: T.accent),
                  ),
                ),
              if (on) Positioned(left: 6, right: 6, bottom: 6, child: _bar()),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bar() {
    final c = app.clipboard;
    final url = e.kind == ClipKind.link ? e.text.trim() : '';
    final b = more
        ? [
            (I.copy, 'Copy', () => c.copy(e)),
            if (url.isNotEmpty)
              (
                I.open,
                'Open link',
                () {
                  app.pill.collapse();
                  app.bridge.open(url.contains('://') ? url : 'https://$url');
                }
              ),
            if (e.image.isEmpty && app.notes.enabled)
              (I.note, 'Save as a note', () => app.notes.add(e.text)),
            if (e.image.isNotEmpty && app.shelf.enabled)
              (I.shelf, 'Put on the shelf', () => app.shelf.add([e.image])),
            (I.trash, 'Remove', () => c.remove(e)),
          ]
        : [
            (I.paste, 'Paste', () => c.paste(e)),
            if (e.image.isEmpty && wide)
              (I.text, 'Paste as plain text', () => c.paste(e)),
            (I.pin, e.pinned ? 'Unpin' : 'Pin', () => c.togglePin(e)),
          ];
    return Center(
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
            color: T.shell, borderRadius: BorderRadius.circular(16)),
        child: FittedBox(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (icon, label, run) in b)
              IconBtn(icon, label, run, bare: true, box: 30, size: 15),
            IconBtn(I.more, more ? 'Back' : 'More', onMore,
                bare: true, box: 30, size: 15),
          ]),
        ),
      ),
    );
  }

  Widget _body(Color fg) {
    const mono = TextStyle(
        fontFamily: 'Cascadia Mono',
        fontFamilyFallback: ['Consolas'],
        fontSize: 12,
        height: 1.45);
    Text t(String s, {int lines = 3, TextStyle? style}) => Text(s,
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        style: (style ?? T.strong).copyWith(color: fg));
    const pad = EdgeInsets.all(13);
    switch (e.kind) {
      case ClipKind.image:
        return Stack(fit: StackFit.expand, children: [
          Image.file(File(e.image),
              fit: BoxFit.cover,
              cacheWidth: 400,
              errorBuilder: (_, _, _) =>
                  Center(child: Ic(I.image, color: T.faint))),
          Positioned(
            left: 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                  color: const Color(0xCC050506),
                  borderRadius: BorderRadius.circular(8)),
              child: Text('${e.w} × ${e.h}',
                  style: mono.copyWith(fontSize: 11, color: T.light)),
            ),
          ),
        ]);
      case ClipKind.colour:
        final c = e.colours.first;
        int v(double x) => (x * 255).round();
        return Padding(
          padding: pad,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            t(e.text.trim().toUpperCase(), lines: 1),
            Text('${v(c.r)} ${v(c.g)} ${v(c.b)}',
                style: mono.copyWith(color: fg)),
          ]),
        );
      case ClipKind.palette:
        return Row(children: [
          for (final c in e.colours.take(8)) Expanded(child: Container(color: c)),
        ]);
      case ClipKind.link:
        final u = Uri.tryParse(
            e.text.contains('://') ? e.text.trim() : 'https://${e.text.trim()}');
        return Padding(
          padding: pad,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Ic(I.link, size: 18, color: fg),
            const Spacer(),
            t(u?.host ?? e.text, lines: 1),
            if (u != null && u.path.length > 1)
              t(u.path, lines: 1, style: T.small),
          ]),
        );
      case ClipKind.code:
        return Padding(
            padding: pad,
            child: Text(e.text.trim(),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: mono.copyWith(color: T.calm)));
      case ClipKind.files:
        final l = e.text.trim().split('\n');
        return Padding(
          padding: pad,
          child: Row(children: [
            Ic(I.file, size: 26, color: T.dim),
            const SizedBox(width: 12),
            Expanded(
                child: t(
                    l.length == 1
                        ? l.first.split('\\').last
                        : '${l.length} files',
                    lines: 2)),
          ]),
        );
      case ClipKind.text:
        return Padding(
            padding: pad,
            child: t(e.label, lines: wide ? 3 : 4,
                style: T.body.copyWith(
                    fontWeight: FontWeight.w500, height: 1.3)));
    }
  }
}
