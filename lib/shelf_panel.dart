import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app.dart';
import 'core/ui.dart';
import 'modules/file_tools.dart';
import 'modules/shelf.dart';

class ShelfPanel extends StatefulWidget {
  const ShelfPanel(this.app, {super.key});
  final App app;

  @override
  State<ShelfPanel> createState() => _ShelfPanelState();
}

class _ShelfPanelState extends State<ShelfPanel> {
  final _keys = {for (final a in ShelfAction.values) a: GlobalKey()};
  final _thumbs = <String, Uint8List?>{};
  final _sel = <String>{};
  final _input = TextEditingController();
  ShelfAction? _asking;
  List<String> _askFor = const [];
  String? _menuFor;
  double _scale = .5;

  ShelfModule get s => widget.app.shelf;

  @override
  void initState() {
    super.initState();
    s
      ..actionAt = _at
      ..ask = _ask;
  }

  @override
  void dispose() {
    s
      ..actionAt = null
      ..ask = null;
    _input.dispose();
    super.dispose();
  }

  ShelfAction? _at(Offset p) {
    for (final e in _keys.entries) {
      final box = e.value.currentContext?.findRenderObject();
      if (box is RenderBox &&
          box.attached &&
          (box.localToGlobal(Offset.zero) & box.size).contains(p)) {
        return e.key;
      }
    }
    return null;
  }

  /// The chosen files, or all of them.
  List<String> get _targets {
    final l = [for (final p in s.paths) if (_sel.contains(p)) p];
    return l.isEmpty ? [...s.paths] : l;
  }

  void _ask(ShelfAction a, List<String> files) => setState(() {
        _menuFor = null;
        _asking = a;
        _askFor = files;
        _input.text = a == ShelfAction.rename ? baseName(files.first) : '';
      });

  void _tap(ShelfAction a) {
    final t = _targets;
    if (!a.fits(t) || s.busy) return;
    a.asks ? _ask(a, t) : unawaited(s.run(a, t));
  }

  void _answer([Object? arg]) {
    final a = _asking!;
    final f = _askFor;
    setState(() => _asking = null);
    unawaited(s.run(a, f, arg: arg));
  }

  Uint8List? _thumb(String p) {
    if (!_thumbs.containsKey(p)) {
      _thumbs[p] = null;
      if (_thumbs.length > 60) _thumbs.remove(_thumbs.keys.first);
      unawaited(s.sys.thumbnail(p, 200).then((b) {
        if (mounted && b != null) setState(() => _thumbs[p] = b);
      }));
    }
    return _thumbs[p];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          _sel.removeWhere((p) => !s.paths.contains(p));
          final hot = s.drag == null ? null : _at(s.drag!);
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.delete): () {
                for (final p in [..._sel]) {
                  s.remove(p);
                }
              },
              const SingleActivator(LogicalKeyboardKey.keyC, control: true):
                  () => s.copyFiles(_targets),
              const SingleActivator(LogicalKeyboardKey.keyA, control: true):
                  () => setState(() => _sel.addAll(s.paths)),
              const SingleActivator(LogicalKeyboardKey.f2): () =>
                  _tap(ShelfAction.rename),
            },
            child: Focus(
              autofocus: true,
              child: Stack(children: [
                Column(children: [
                  Head('File shelf', actions: [
                    if (s.paths.isNotEmpty)
                      Text('${s.paths.length}',
                          style: T.digits(16, color: T.dim)),
                    DragOut(
                        onDrag: () => s.dragOut(_targets),
                        child: IconBtn(I.move, 'Drag out', () {})),
                    IconBtn(I.trash, 'Clear shelf, pinned files stay', s.clear),
                  ]),
                  _well(hot != null),
                  const SizedBox(height: 8),
                  SizedBox(height: 34, child: _line()),
                  const SizedBox(height: 6),
                  // Tools appear once there is a file to use them on.
                  Expanded(
                      child: s.paths.isEmpty && s.drag == null
                          ? const SizedBox.shrink()
                          : _actions(hot)),
                ]),
                if (_menuFor != null)
                  Positioned.fill(
                    child: ShelfMenu(
                      app: widget.app,
                      path: _menuFor!,
                      thumb: _thumb(_menuFor!),
                      onClose: () => setState(() => _menuFor = null),
                      onRun: (a, {arg}) {
                        final p = _menuFor!;
                        setState(() => _menuFor = null);
                        a.asks && arg == null
                            ? _ask(a, [p])
                            : unawaited(s.run(a, [p], arg: arg));
                      },
                    ),
                  ),
              ]),
            ),
          );
        },
      );

  Widget _well(bool overAction) {
    final over = s.drag != null && !overAction;
    return Container(
      height: 152,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: T.well,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
            color: over ? T.accent : T.line, width: over ? 2 : 1),
        boxShadow: over
            ? [BoxShadow(color: T.accent.withValues(alpha: .35), blurRadius: 18)]
            : null,
      ),
      child: s.paths.isEmpty && s.drag == null
          ? const Empty('Drop files here to keep them handy.\n'
              'Drag them back out when you need them.')
          : ListView(scrollDirection: Axis.horizontal, children: [
              if (s.drag != null)
                Container(
                  width: 112,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: T.accent, width: 2)),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Ic(I.import_, color: T.accent),
                        const SizedBox(height: 6),
                        Text(
                            s.dragCount > 1
                                ? 'Keep ${s.dragCount} files'
                                : 'Release to keep',
                            style: T.small),
                      ]),
                ),
              for (final p in s.paths)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: DragOut(
                    onDrag: () => s.dragOut(_sel.contains(p) ? _targets : [p]),
                    child: FileTile(
                      p,
                      thumb: _thumb(p),
                      on: _sel.contains(p),
                      pinned: s.pinned.contains(p),
                      onTap: () => setState(() {
                        final multi =
                            HardwareKeyboard.instance.isControlPressed;
                        if (_sel.contains(p)) {
                          _sel.remove(p);
                        } else {
                          if (!multi) _sel.clear();
                          _sel.add(p);
                        }
                      }),
                      onOpen: () => s.openFile(p),
                      onMenu: () => setState(() => _menuFor = p),
                    ),
                  ),
                ),
            ]),
    );
  }

  /// What is happening, what went wrong, or the question to answer.
  Widget _line() {
    final a = _asking;
    if (a != null) return _question(a);
    if (s.busy) {
      return Row(children: [
        Expanded(
            child: Text('Working…', style: T.small.copyWith(color: T.accent))),
      ]);
    }
    if (s.error.isNotEmpty) {
      return Row(children: [
        Ic(I.warn, size: 16, color: T.danger),
        const SizedBox(width: 8),
        Expanded(
            child: Text(s.error,
                style: T.small.copyWith(color: T.danger),
                maxLines: 1,
                overflow: TextOverflow.ellipsis)),
        IconBtn(I.x, 'Dismiss', s.clearError, bare: true, box: 28, size: 14),
      ]);
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
          s.paths.isEmpty
              ? ''
              : _sel.isEmpty
                  ? 'Actions use every file. Click to choose some.'
                  : '${_sel.length} chosen',
          style: T.small),
    );
  }

  Widget _question(ShelfAction a) {
    Widget go(String label, VoidCallback run, {bool danger = false}) =>
        IconBtn(I.check, label, run,
            box: 32,
            size: 16,
            fill: danger ? T.danger : T.accent,
            color: danger ? T.dangerInk : T.ink);
    final end = [
      const SizedBox(width: 8),
      IconBtn(I.x, 'Cancel', () => setState(() => _asking = null),
          box: 32, size: 16),
      const SizedBox(width: 8),
    ];
    switch (a) {
      case ShelfAction.delete:
        return Row(children: [
          Expanded(
              child: Text(
                  _askFor.length == 1
                      ? 'Move ${baseName(_askFor.first)} to the Recycle Bin?'
                      : 'Move ${_askFor.length} files to the Recycle Bin?',
                  style: T.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
          ...end,
          go('Move to the Recycle Bin', _answer, danger: true),
        ]);
      case ShelfAction.resize:
        return Row(children: [
          Text('Size', style: T.body),
          const SizedBox(width: 12),
          for (final v in [.25, .5, .75])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _Chip('${(v * 100).round()}%', _scale == v,
                  () => setState(() => _scale = v)),
            ),
          const Spacer(),
          ...end,
          go('Resize', () => _answer(_scale)),
        ]);
      case ShelfAction.convert:
        return ConvertBar(
            pdf: _askFor.every(isPdf),
            onCancel: () => setState(() => _asking = null),
            onGo: _answer);
      default:
        final lock = a == ShelfAction.lock;
        return Row(children: [
          Expanded(
            child: SizedBox(
              height: 34,
              child: TextField(
                controller: _input,
                autofocus: true,
                obscureText: lock,
                style: T.body,
                cursorColor: T.accent,
                onSubmitted: (v) => _answer(v),
                decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: T.well,
                    hintText: lock
                        ? 'Password for the zip. It cannot be recovered.'
                        : 'New name',
                    hintStyle: T.small,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none)),
              ),
            ),
          ),
          ...end,
          go(a.label, () => _answer(_input.text)),
        ]);
    }
  }

  Widget _actions(ShelfAction? hot) {
    final t = _targets;
    Widget tile(ShelfAction a) {
      final can = s.drag != null || a.fits(t);
      final lit = a == hot || _asking == a;
      return Tip(
        key: _keys[a],
        message: a.label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          enabled: can,
          label: a.label,
          child: Material(
            color: lit ? T.accent : (can ? T.well : Colors.transparent),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: can ? Colors.transparent : T.line)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: can ? () => _tap(a) : null,
              hoverColor: T.hover,
              child: SizedBox.expand(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Ic(a.icon, color: lit ? T.ink : (can ? T.text : T.faint)),
                    const SizedBox(height: 4),
                    Text(a.word,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.small.copyWith(
                            color: lit ? T.ink : (can ? T.text : T.faint))),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    const gap = 10.0;
    Widget row(Iterable<ShelfAction?> l) => Expanded(
          child: Row(children: [
            for (final (i, a) in l.indexed) ...[
              if (i > 0) const SizedBox(width: gap),
              Expanded(child: a == null ? const SizedBox() : tile(a)),
            ],
          ]),
        );
    final half = (ShelfAction.values.length + 1) ~/ 2;
    return Column(children: [
      row(ShelfAction.values.take(half)),
      const SizedBox(height: gap),
      // Same tile width as the row above when the count is odd.
      row([...ShelfAction.values.skip(half), null]
          .take(half)),
    ]);
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, this.on, this.onTap);
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: on ? T.accent : T.key,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(label,
                style: T.small.copyWith(
                    color: on ? T.ink : T.text, fontWeight: FontWeight.w600)),
          ),
        ),
      );
}

/// Format, quality and pages.
class ConvertBar extends StatefulWidget {
  const ConvertBar(
      {super.key,
      required this.pdf,
      required this.onGo,
      this.onCancel,
      this.tall = false});
  final bool pdf, tall;
  final void Function((String, double, bool) choice) onGo;
  final VoidCallback? onCancel;

  @override
  State<ConvertBar> createState() => _ConvertBarState();
}

class _ConvertBarState extends State<ConvertBar> {
  String _ext = 'png';
  double _q = .8;
  bool _all = true;

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final e in ['png', 'jpg', 'txt'])
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: _Chip(
              e.toUpperCase(), _ext == e, () => setState(() => _ext = e)),
        ),
    ];
    final slider = Slider(
        value: _q,
        min: .1,
        max: 1,
        semanticFormatterCallback: (v) => 'Quality ${(v * 100).round()}',
        onChanged: _ext == 'jpg' || widget.pdf
            ? (v) => setState(() => _q = v)
            : null);
    final go = IconBtn(
        I.loop, 'Convert', () => widget.onGo((_ext, _q, _all)),
        box: widget.tall ? 38 : 32, size: 16, fill: T.accent, color: T.ink);
    if (widget.tall) {
      return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: chips),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: Text('Quality', style: T.body)),
              Text('${(_q * 100).round()}', style: T.digits(16)),
            ]),
            SizedBox(height: 28, child: slider),
            if (widget.pdf)
              Row(children: [
                Expanded(child: Text('All pages', style: T.body)),
                Sw('All pages', _all, (v) => setState(() => _all = v)),
              ]),
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: go),
          ]);
    }
    return Row(children: [
      ...chips,
      SizedBox(width: 110, child: slider),
      Text('${(_q * 100).round()}', style: T.digits(15)),
      const Spacer(),
      if (widget.pdf) ...[
        Text('All pages', style: T.small),
        const SizedBox(width: 8),
        Sw('All pages', _all, (v) => setState(() => _all = v)),
      ],
      const SizedBox(width: 8),
      IconBtn(I.x, 'Cancel', widget.onCancel ?? () {}, box: 32, size: 16),
      const SizedBox(width: 8),
      go,
    ]);
  }
}

class FileTile extends StatelessWidget {
  const FileTile(this.path,
      {super.key,
      this.thumb,
      required this.on,
      required this.pinned,
      required this.onTap,
      required this.onOpen,
      required this.onMenu});
  final String path;
  final Uint8List? thumb;
  final bool on, pinned;
  final VoidCallback onTap, onOpen, onMenu;

  @override
  Widget build(BuildContext context) {
    final ext = extOf(path);
    return Semantics(
      button: true,
      selected: on,
      label: baseName(path),
      child: Tip(
        message: path,
        child: Material(
          color: T.raised,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                  color: on ? T.accent : Colors.transparent, width: 2)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            onDoubleTap: onOpen,
            onSecondaryTap: onMenu,
            hoverColor: T.hover,
            child: SizedBox(
              width: 112,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  Expanded(
                    child: Stack(children: [
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: thumb == null
                              ? ColoredBox(
                                  color: T.key,
                                  child: Center(
                                      child: Ic(I.file, color: T.dim)))
                              : Image.memory(thumb!,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                  errorBuilder: (_, _, _) =>
                                      Ic(I.file, color: T.dim)),
                        ),
                      ),
                      if (ext.isNotEmpty)
                        Positioned(
                          right: 2,
                          bottom: 2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                                color: T.shell,
                                borderRadius: BorderRadius.circular(6)),
                            child: Text(ext.toUpperCase(),
                                style: T.small.copyWith(
                                    fontSize: 10.5,
                                    color: T.text,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                      if (pinned)
                        Positioned(
                            left: 2,
                            top: 2,
                            child: Ic(I.pin, size: 14, color: T.accent)),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Text(baseName(path),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.small.copyWith(color: T.text)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Right-click on a file: quick actions, common ones, and a search for more.
class ShelfMenu extends StatefulWidget {
  const ShelfMenu(
      {super.key,
      required this.app,
      required this.path,
      required this.thumb,
      required this.onClose,
      required this.onRun});
  final App app;
  final String path;
  final Uint8List? thumb;
  final VoidCallback onClose;
  final void Function(ShelfAction a, {Object? arg}) onRun;

  @override
  State<ShelfMenu> createState() => _ShelfMenuState();
}

class _ShelfMenuState extends State<ShelfMenu> {
  final _find = TextEditingController();
  String _fly = '';
  bool _more = true, _preview = false, _details = false;
  List<String>? _handlers;
  Uint8List? _big;

  ShelfModule get s => widget.app.shelf;
  String get p => widget.path;

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  void _openFly(String f) {
    setState(() => _fly = _fly == f ? '' : f);
    if (f == 'open' && _handlers == null) {
      unawaited(s.sys.handlers(p).then((l) {
        if (mounted) setState(() => _handlers = l);
      }));
    }
  }

  void _do(VoidCallback f) {
    widget.onClose();
    f();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          onSecondaryTap: widget.onClose,
          child: ColoredBox(
            color: const Color(0x99050506),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (_preview || _details) Expanded(child: _side()),
              if (_fly.isNotEmpty) _flyout(),
              const SizedBox(width: 8),
              GestureDetector(onTap: () {}, child: _menu()),
            ]),
          ),
        ),
      );

  Widget _box(double w, Widget child) => Container(
        width: w,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: T.key,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: T.line),
            boxShadow: [
              BoxShadow(color: T.shade, blurRadius: 30)
            ]),
        child: child,
      );

  Widget _item(IcData icon, String label, VoidCallback run,
          {String hint = '', bool arrow = false, bool on = false}) =>
      Material(
        color: on ? T.hover : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: run,
          onHover: arrow ? (h) => h && _fly != _flyOf(label) ? _openFly(_flyOf(label)) : null : null,
          borderRadius: BorderRadius.circular(10),
          hoverColor: T.veil,
          child: SizedBox(
            height: 33,
            child: Row(children: [
              const SizedBox(width: 10),
              Ic(icon, size: 17),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: T.body)),
              if (hint.isNotEmpty) Text(hint, style: T.small),
              if (arrow) Ic(I.nextDay, size: 14, color: T.dim),
              const SizedBox(width: 10),
            ]),
          ),
        ),
      );

  static String _flyOf(String label) => label == 'Convert' ? 'conv' : 'open';

  Widget _menu() {
    final q = _find.text.trim().toLowerCase();
    final tiles = <(IcData, String, VoidCallback)>[
      if (isImage(p))
        (I.text, 'Copy text', () => widget.onRun(ShelfAction.readText)),
      if (isPdf(p))
        (I.text, 'Copy text', () => widget.onRun(ShelfAction.convert, arg: ('txt', .8, true))),
      (I.link, 'Copy path', () => widget.onRun(ShelfAction.copyPath)),
      if (isTextFile(p))
        (I.sticky, 'Stick to desktop', () => widget.onRun(ShelfAction.stick)),
      (I.share, 'Share', () => _do(() => s.share([p]))),
      (I.print, 'Print', () => widget.onRun(ShelfAction.print)),
      (I.moveTo, 'Move to', () => widget.onRun(ShelfAction.move)),
      (I.info, 'Details', () => setState(() {
            _details = !_details;
            _preview = false;
          })),
      for (final a in [
        ShelfAction.compress, ShelfAction.resize, ShelfAction.rotate, //
        ShelfAction.clean, ShelfAction.split, ShelfAction.lock,
        ShelfAction.email, ShelfAction.delete,
      ])
        if (a.fits([p]) && q.isNotEmpty)
          (a.icon, a.label, () => widget.onRun(a)),
    ];
    final shown = q.isEmpty
        ? (_more ? tiles : tiles.take(3).toList())
        : [for (final t in tiles) if (t.$2.toLowerCase().contains(q)) t];
    return _box(
      226,
      SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconBtn(I.eye, 'Preview', () {
              setState(() {
                _preview = !_preview;
                _details = false;
              });
              if (_big == null) {
                unawaited(s.sys.thumbnail(p, 640).then((b) {
                  if (mounted) setState(() => _big = b);
                }));
              }
            }, bare: true, box: 36, size: 18),
            IconBtn(I.copy, 'Copy', () => _do(() => s.copyFiles([p])),
                bare: true, box: 36, size: 18),
            IconBtn(I.edit, 'Rename', () => widget.onRun(ShelfAction.rename),
                bare: true, box: 36, size: 18),
            IconBtn(
                I.pin,
                s.pinned.contains(p) ? 'Unpin' : 'Pin to shelf',
                () => _do(() => s.togglePin(p)),
                bare: true,
                box: 36,
                size: 18,
                color: s.pinned.contains(p) ? T.accent : null),
            IconBtn(I.x, 'Remove from shelf', () => _do(() => s.remove(p)),
                bare: true, box: 36, size: 18),
          ]),
          Divider(color: T.line, height: 8),
          _item(I.open, 'Open', () => _do(() => s.openFile(p)), hint: 'Enter'),
          _item(I.apps, 'Open with', () => _openFly('open'),
              arrow: true, on: _fly == 'open'),
          if (ShelfAction.convert.fits([p]))
            _item(I.loop, 'Convert', () => _openFly('conv'),
                arrow: true, on: _fly == 'conv'),
          _item(I.zip, 'Compress to zip', () => widget.onRun(ShelfAction.zip)),
          _item(I.dir, 'Show in folder', () => _do(() => s.showInFolder(p))),
          Divider(color: T.line, height: 8),
          Row(children: [
            const SizedBox(width: 10),
            Ic(I.search, size: 15, color: T.dim),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _find,
                onChanged: (_) => setState(() {}),
                style: T.body,
                cursorColor: T.accent,
                decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    hintText: 'Find',
                    hintStyle: T.small),
              ),
            ),
            IconBtn(_more ? I.up : I.chev,
                _more ? 'Show fewer actions' : 'Show more actions',
                () => setState(() => _more = !_more),
                bare: true, box: 28, size: 14),
          ]),
          if (shown.isEmpty)
            Padding(
                padding: EdgeInsets.all(8),
                child: Text('No action matches.', style: T.small))
          else
            Wrap(spacing: 5, runSpacing: 5, children: [
              for (final (icon, label, run) in shown.take(9))
                Material(
                  color: T.hover,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: run,
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 66,
                      height: 52,
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Ic(icon, size: 17),
                            const SizedBox(height: 4),
                            Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.small.copyWith(
                                    fontSize: 11, color: T.text)),
                          ]),
                    ),
                  ),
                ),
            ]),
        ]),
      ),
    );
  }

  Widget _flyout() => GestureDetector(
        onTap: () {},
        child: _fly == 'conv'
            ? _box(
                176,
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: ConvertBar(
                      pdf: isPdf(p),
                      tall: true,
                      onGo: (c) => widget.onRun(ShelfAction.convert, arg: c)),
                ))
            : _box(
                176,
                Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final h in _handlers ?? const <String>[])
                    _item(I.max, h, () => _do(() => s.openWith(p, h))),
                  if (_handlers == null)
                    Padding(
                        padding: EdgeInsets.all(10),
                        child: Text('Looking…', style: T.small)),
                  Divider(color: T.line, height: 8),
                  _item(I.more, 'Choose an app', () => _do(() => s.openWith(p))),
                ])),
      );

  Widget _side() {
    if (_preview) {
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Center(
          child: _big == null && widget.thumb == null
              ? Ic(I.file, size: 64, color: T.faint)
              : ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(_big ?? widget.thumb!,
                      fit: BoxFit.contain, gaplessPlayback: true)),
        ),
      );
    }
    final st = FileStat.statSync(p);
    String two(int v) => v.toString().padLeft(2, '0');
    final m = st.modified;
    final rows = [
      ('Name', baseName(p)),
      ('Folder', dirName(p)),
      if (st.type == FileSystemEntityType.file) ('Size', sizeText(st.size)),
      (
        'Changed',
        '${m.year}-${two(m.month)}-${two(m.day)} ${two(m.hour)}:${two(m.minute)}'
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Center(
        child: _box(
          300,
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (k, v) in rows) ...[
                    Text(k, style: T.small),
                    Text(v, style: T.body, maxLines: 3),
                    const SizedBox(height: 8),
                  ],
                ]),
          ),
        ),
      ),
    );
  }
}

/// Hands over to the system drag after a short pull.
class DragOut extends StatefulWidget {
  const DragOut({super.key, required this.onDrag, required this.child});
  final VoidCallback onDrag;
  final Widget child;

  @override
  State<DragOut> createState() => _DragOutState();
}

class _DragOutState extends State<DragOut> {
  Offset? _start;

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (e) => _start = e.buttons == 1 ? e.position : null,
        onPointerUp: (_) => _start = null,
        onPointerMove: (e) {
          final s = _start;
          if (s != null && (e.position - s).distance > max(8, 8)) {
            _start = null;
            widget.onDrag();
          }
        },
        child: widget.child,
      );
}
