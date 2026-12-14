part of 'app.dart';

/// Any text file, or a planner task or event, shown as a desktop sticky.
extension AppStickies on App {
  void _say(String text) => pill.toast(Toast(text, icon: I.sticky));

  /// Puts each text file on the desktop, or takes it off when it is there.
  Future<void> stickFiles(List<String> paths) async {
    // Windows reports changes with backslashes; store the same.
    for (final p in [for (final p in paths) p.replaceAll('/', r'\')]) {
      if (notes.fileNote(p) != null) {
        notes.toggleFile(p, '');
        _say('${baseName(p)} is off the desktop');
        continue;
      }
      final text = await _readAbs(p);
      if (text == null) return;
      if (!notes.toggleFile(p, text)) {
        _say(
          notes.enabled
              ? 'The desktop holds ${NotesModule.maxStickies} stickies at most'
              : 'Turn on Notes to use stickies',
        );
        return;
      }
    }
    _syncFileWatch();
  }

  /// The file's text with \n line ends, or null after saying why not.
  Future<String?> _readAbs(String path) async {
    if (!isTextFile(path)) {
      _say('Only text files can be stickies');
      return null;
    }
    try {
      final f = File(path);
      if (await f.length() > 1 << 20) {
        _say('${baseName(path)} is too long for a sticky');
        return null;
      }
      var bytes = await f.readAsBytes();
      final bom =
          bytes.length >= 3 &&
          bytes[0] == 0xEF &&
          bytes[1] == 0xBB &&
          bytes[2] == 0xBF;
      if (bom) bytes = bytes.sublist(3);
      final raw = utf8.decode(bytes);
      final crlf = raw.contains('\r\n');
      _fileForm[path.toLowerCase().replaceAll('/', r'\')] = (
        crlf: crlf,
        bom: bom,
      );
      return crlf ? raw.replaceAll('\r\n', '\n') : raw;
    } on FormatException {
      // Writing it back as UTF-8 would change other characters.
      _say('${baseName(path)} is not UTF-8 text');
    } on FileSystemException {
      _say('Could not open ${baseName(path)}');
    }
    return null;
  }

  /// Saves a sticky's text to its file, in the file's own line ends.
  void _writeAbs(String path, String text) {
    final key = path.toLowerCase().replaceAll('/', r'\');
    final form = _fileForm[key] ?? (crlf: false, bom: false);
    final out = form.crlf ? text.replaceAll('\n', '\r\n') : text;
    final bytes = [
      if (form.bom) ...[0xEF, 0xBB, 0xBF],
      ...utf8.encode(out),
    ];
    // One save at a time per file, in order.
    _absWrites[key] = (_absWrites[key] ?? Future.value()).then((_) async {
      _wroteAt[key] = DateTime.now();
      try {
        await File(path).writeAsBytes(bytes, flush: true);
      } on FileSystemException {
        _say('Could not save ${baseName(path)}');
      }
      _wroteAt[key] = DateTime.now();
    });
  }

  /// Watches the folders of file stickies, so outside edits show; a new
  /// watch also reads the file once (it may have changed while Notch slept).
  void _syncFileWatch() {
    final files = [
      for (final n in notes.doc.stickies)
        if (isAbsFile(n.file)) n.file,
    ];
    final dirs = {for (final f in files) dirName(f).toLowerCase(): dirName(f)};
    for (final d in [..._fileWatch.keys]) {
      if (!dirs.containsKey(d)) unawaited(_fileWatch.remove(d)!.cancel());
    }
    for (final MapEntry(key: k, value: d) in dirs.entries) {
      if (_fileWatch.containsKey(k)) continue;
      try {
        _fileWatch[k] = Directory(d)
            .watch(
              events:
                  FileSystemEvent.modify |
                  FileSystemEvent.create |
                  FileSystemEvent.move,
            )
            .listen(
              (e) => _fileTouched(
                e is FileSystemMoveEvent ? e.destination ?? e.path : e.path,
              ),
              onError: (Object _) => _fileWatch.remove(k)?.cancel(),
            );
      } on FileSystemException {
        continue; // folder gone; the sticky keeps its last text
      }
      for (final f in files) {
        if (dirName(f).toLowerCase() == k) _fileTouched(f);
      }
    }
  }

  void _fileTouched(String path) {
    final key = path.toLowerCase().replaceAll('/', r'\');
    final n = notes.fileNote(path);
    if (n == null) return;
    _reread[key]?.cancel();
    _reread[key] = Timer(const Duration(milliseconds: 250), () async {
      _reread.remove(key);
      // shortcut: our own save echoes back; skip events just after one.
      // An outside edit within that second is missed until the next one.
      final w = _wroteAt[key];
      if (w != null && DateTime.now().difference(w).inMilliseconds < 1000) {
        return;
      }
      final text = await _readAbs(n.file);
      if (text != null) notes.fileChanged(n.file, text);
    });
  }

  /// Puts planner item [id] on the desktop, or takes it off.
  void stickItem(String id) {
    final i = planner.doc.byId(id);
    if (notes.itemNote(id) != null) {
      notes.toggleItem(id, '');
      _say('Off the desktop');
    } else if (i == null || !i.live) {
      return;
    } else if (!notes.toggleItem(id, itemStickyText(i, dayOf(planner.now)))) {
      _say(
        notes.enabled
            ? 'The desktop holds ${NotesModule.maxStickies} stickies at most'
            : 'Turn on Notes to use stickies',
      );
    }
  }

  /// The planner changed: every planner sticky shows its item again.
  void _syncItemStickies() {
    final today = dayOf(planner.now);
    for (final n in [...notes.doc.stickies]) {
      if (n.item.isEmpty) continue;
      final i = planner.doc.byId(n.item);
      notes.itemChanged(
        n.item,
        i == null || !i.live ? null : itemStickyText(i, today),
      );
    }
  }

  /// A planner sticky was ticked or typed on.
  void _writeItem(String id, String text, Map<dynamic, dynamic> op) {
    final i = planner.doc.byId(id);
    if (i == null) return;
    final today = dayOf(planner.now);
    if (op['op'] == 'check' && op['line'] == 0) {
      planner.run({'op': 'tick', 'id': id, 'day': today});
    } else if (op['op'] == 'text') {
      final e = itemStickyEdit(i, text, today);
      final title = e.title == 'Untitled' && i.title.isEmpty ? '' : e.title;
      if (title != i.title || e.desc != i.desc) {
        planner.run({'op': 'set', 'id': id, 'title': title, 'desc': e.desc});
      }
    }
    // A read-only calendar refuses; the sticky goes back to the item.
    _syncItemStickies();
  }

  /// Arguments from a second launch, e.g. Explorer's "Stick to desktop".
  void onArgs(List<String> args) {
    for (var k = 0; k < args.length; k++) {
      if (args[k] == '--sticky' && k + 1 < args.length) {
        unawaited(stickFiles([args[++k]]));
      } else if (args[k].startsWith('--')) {
        openTool(args[k].substring(2));
      }
    }
  }

  /// Text-file types for Explorer's "Stick to desktop" (AQS).
  static String get _verbApplies =>
      [for (final e in textExts) 'System.FileExtension:=.$e'].join(' OR ');

  Future<void> setStickyVerb(bool on) async {
    await bridge.call<bool>('setStickyVerb', {
      'on': on,
      'applies': _verbApplies,
    });
    _stickyVerb = await bridge.call<bool>('stickyVerb') ?? false;
    _pushHost('settings');
  }
}
