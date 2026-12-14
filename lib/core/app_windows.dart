part of 'app.dart';

/// Tool windows the island hosts: what each one shows, and what it asks for.
extension AppWindows on App {
  // ------------------------------------------------------------ tool windows

  WindowHost _host(
    String id,
    String title,
    double w,
    double h,
    Map<String, Object?> Function() state,
    void Function(Map<dynamic, dynamic> m) onCommand, {
    double minW = 520,
    double minH = 360,
    bool borderless = false,
    bool top = false,
  }) => WindowHost(
    bridge,
    id,
    title,
    w: w,
    h: h,
    minW: minW,
    minH: minH,
    borderless: borderless,
    top: top,
    state: state,
    onCommand: onCommand,
    look: () => look,
  );

  void _pushHost(String id) {
    for (final h in _hosts) {
      if (h.id == id) h.push();
    }
  }

  /// Opens Settings at a section.
  void openSettingsWindow(String section) {
    _section = section;
    openTool('settings');
    _toSection();
  }

  void _toSection() => bridge.post('settings', {'section': _section});

  void openTool(String id) {
    switch (id) {
      case 'planner' || 'tasks':
        if (!planner.enabled) return;
        planner.openWindow();
        if (id == 'tasks') planner.post({'tab': 'tasks'});
      case 'notes':
        if (notes.enabled) notes.openWindow();
      case 'editor':
        unawaited(() async {
          if (workspace == null) await _openWorkspace();
          _profiles = await workspace?.profiles() ?? const [];
          await _refreshTree();
        }());
        for (final h in _hosts) {
          if (h.id == id) h.show();
        }
      default:
        for (final h in _hosts) {
          if (h.id == id) h.show();
        }
    }
  }

  Map<String, Object?> _calendarState() {
    final counts = <String, int>{};
    for (final i in planner.doc.items) {
      if (!i.live) continue;
      final k = i.cal.isNotEmpty
          ? i.cal
          : i.kind == PlanKind.habit
          ? habitsCal
          : i.list;
      counts[k] = (counts[k] ?? 0) + 1;
    }
    return {
      'cals': [for (final c in planner.doc.cals) c.toJson()],
      'lists': [
        for (final l in planner.doc.lists)
          if (!l.archived) l.toJson(),
      ],
      'counts': counts,
      'hidden': planner.doc.hiddenBuiltIns.toList(),
      'busy': calendars.busy,
      'error': calendars.error,
      'waiting': calendars.waiting,
    };
  }

  void _onCalendars(Map<dynamic, dynamic> m) {
    final id = m['id'] as String? ?? '';
    switch (m['cmd']) {
      case 'file':
        unawaited(calendars.addFile(m['path'] as String? ?? ''));
      case 'link':
        unawaited(calendars.subscribe(m['value'] as String? ?? ''));
      case 'new':
        calendars.addLocal(m['value'] as String? ?? '');
      case 'sync':
        unawaited(calendars.refresh());
      case 'cancel':
        calendars.cancel();
      case 'export':
        unawaited(calendars.export(m['path'] as String? ?? ''));
      case 'show':
        planner.run({'op': 'showCal', 'cal': id, 'v': m['v'] == true});
      case 'remove':
        calendars.remove(id);
      case 'keep':
        calendars.keepAsMine(id);
        planner.resend();
      case 'connect':
        unawaited(
          calendars.connect(
            m['to'] == 'google' ? CalKind.google : CalKind.outlook,
          ),
        );
    }
  }

  void _onPrompter(Map<dynamic, dynamic> m) {
    if (m['cmd'] == 'island') return openPrompter('island');
    if (m['cmd'] != 'save') return;
    _prompter = {
      for (final k in [
        'text',
        'wpm',
        'size',
        'hide',
        'mirror',
        'pause',
        'agent',
        'speak',
        'groq', // sealed to this Windows user (DPAPI)
      ])
        if (m[k] != null) k: m[k],
    };
    _savePrompter?.cancel();
    _savePrompter = Timer(
      const Duration(milliseconds: 800),
      () => unawaited(_prompterStore.save(_prompter)),
    );
  }

  Map<String, Object?> _miniState() => {
    'title': media.has ? media.title : 'Nothing playing',
    'artist': media.artist,
    'playing': media.playing,
    // Large covers are not worth sending as text.
    'art': media.art == null || media.art!.length > 600000
        ? ''
        : base64Encode(media.art!),
  };

  void _onMini(Map<dynamic, dynamic> m) {
    final c = m['cmd'];
    if (c == 'prev' || c == 'next' || c == 'toggle') media.send(c as String);
  }

  void _onPlannerWindow(String window, Map<dynamic, dynamic> m) {
    final i = planner.doc.byId(m['id']);
    final p = planner.doc.prefs;
    switch (m['cmd']) {
      case 'calendars':
        openTool('calendars');
      case 'focus':
        timer.startFocus(
          Duration(minutes: m['min'] is int ? m['min'] as int : p.pomo),
          title: i?.title ?? '',
          item: i?.id ?? '',
        );
      case 'watch':
        timer.startStopwatch(title: i?.title ?? '', item: i?.id ?? '');
      case 'rest':
        timer.startBreak();
      case 'pause':
        timer.pauseResume();
      case 'stop':
        timer.stop();
      case 'copy':
        unawaited(
          bridge.call<void>('setClipboard', m['text'] as String? ?? ''),
        );
      case 'stick':
        if (i != null) stickItem(i.id);
      case 'keepNote':
        notes.add(m['text'] as String? ?? '');
      case 'openFile':
        shelf.openFile(m['path'] as String? ?? '');
      case 'open':
        final u = Uri.tryParse(m['url'] as String? ?? '');
        if (u != null && (u.scheme == 'https' || u.scheme == 'http')) {
          bridge.open('$u');
        }
    }
  }

  // The planner shows the timer while it is open.
  void _pushTimer() {
    if (!planner.windowOpen) return;
    planner.post({
      'timer': {
        'active': timer.active,
        'running': timer.running,
        'display': timer.display,
        'label': timer.label,
        'share': timer.progress ?? 1,
      },
    });
  }

  void _onFocusDone(
    DateTime start,
    int minutes,
    String title,
    String item,
    bool watch,
  ) => planner.run({
    'op': 'logFocus',
    'record': FocusRecord(
      id: newPlanId(),
      start: start.millisecondsSinceEpoch,
      minutes: minutes,
      item: item,
      title: title,
      watch: watch,
    ).toJson(),
  });

  void _onDaily() {
    final d = planner.doc, t = dayOf(planner.now);
    final n = d.countOf(const Scope('smart', 'today'), t);
    final late = d.items.where((i) => isLate(i, t) && i.cal.isEmpty).length;
    if (n == 0) return;
    pill.toast(
      Toast(
        late == 0 ? '$n for today' : '$n for today, $late overdue',
        icon: I.sun,
        actionable: true,
        key: 'daily',
        actions: [
          ToastAction(I.open, 'Open the planner', () {
            planner.openWindow();
            planner.post({'tab': 'tasks'});
          }),
        ],
      ),
    );
  }

  void _planNote(Note n) {
    final i = PlanItem(
      id: newPlanId(),
      kind: PlanKind.note,
      title: n.title,
      emoji: n.emoji.isEmpty ? '📝' : n.emoji,
      day: dayOf(planner.now),
    );
    planner.run({'op': 'put', 'item': i.toJson()});
    planner.openWindow(i.id);
  }

  // ------------------------------------------------------------ notes editor

  Future<void> _openWorkspace() async {
    var docs = await sys.documentsDir();
    if (docs.isEmpty) {
      docs =
          '${Platform.environment['USERPROFILE'] ?? dataDir.path}\\Documents';
    }
    final w = Workspace(
      Directory('$docs\\${Workspace.folderName}'),
      profile: config.profile,
    );
    try {
      await w.prepare();
      workspace = w;
      await _refreshTree();
    } on FileSystemException {
      workspace = null; // Documents cannot be written; the editor says so
    }
  }

  /// Moves every plain note into `Notes\<title>.md` of the current profile.
  /// Each file is written and read back first; if any fails, the files made
  /// are removed and nothing changes, so the next start tries again.
  Future<void> _migrateNotes() async {
    final w = workspace;
    if (w == null || !notes.enabled) return;
    final todo = [
      for (final n in notes.doc.notes)
        if (n.file.isEmpty &&
            n.id != QuickNotePanel.noteId &&
            n.text.trim().isNotEmpty)
          n,
    ];
    final made = <Note, String>{};
    try {
      for (final n in todo) {
        final rel = await w.create('Notes', n.title);
        made[n] = rel;
        await w.writeChecked(rel, n.text);
      }
    } on FileSystemException {
      for (final rel in made.values) {
        await w.delete(rel);
      }
      return;
    }
    for (final e in made.entries) {
      notes.adopt(e.key, _fileKey(e.value));
    }
    if (made.isNotEmpty) await _refreshTree();
  }

  Future<void> _refreshTree() async {
    final w = workspace;
    if (w == null) return;
    _tree = await w.tree();
    _pushHost('editor');
  }

  Map<String, Object?> _editorState() {
    final w = workspace;
    return {
      'root': w?.root.path ?? 'Your Documents folder cannot be written.',
      'profile': config.profile,
      'profiles': _profiles,
      'tree': [
        for (final e in _tree) {'p': e.path, 'd': e.dir, 'n': e.depth},
      ],
      'tabs': _tabs,
      'active': _active,
      'rev': _rev,
      'text': _activeText,
      'kind': _active.isEmpty ? '' : Workspace.kindOf(_active),
      'abs': w?.resolve(_active) ?? '',
      'results': [
        for (final r in _results) {'path': r.path, 'line': r.line},
      ],
      'backlinks': _backlinks,
      'pinned': notes.fileNote(_fileKey(_active)) != null,
    };
  }

  String _fileKey(String rel) => '${config.profile}\\$rel';

  /// A sticky showing a file was edited: save the file, and the editor if open.
  void _writeSticky(String key, String text) {
    if (isAbsFile(key)) return _writeAbs(key, text);
    final w = workspace;
    final i = key.indexOf('\\');
    if (w == null || i < 0) return;
    final profile = key.substring(0, i), rel = key.substring(i + 1);
    final target = profile == w.profile
        ? w
        : _otherProfiles.putIfAbsent(
            profile,
            () => Workspace(w.home, profile: profile),
          );
    unawaited(target.write(rel, text).catchError((Object _) {}));
    if (key == _fileKey(_active)) {
      _activeText = text;
      _rev++;
      _pushHost('editor');
    }
  }

  static List<String> _profiles = const [];

  Future<void> _openFile(String rel) async {
    final w = workspace;
    if (w == null || w.resolve(rel) == null) return;
    final kind = Workspace.kindOf(rel);
    try {
      _activeText = kind == 'md' || kind == 'text' ? await w.read(rel) : '';
    } on FileSystemException {
      return;
    }
    if (!_tabs.contains(rel)) _tabs.add(rel);
    _active = rel;
    _rev++;
    _backlinks = kind == 'md' ? await w.backlinks(rel) : const [];
    _pushHost('editor');
  }

  void _onEditor(Map<dynamic, dynamic> m) {
    final w = workspace;
    if (w == null) return;
    final path = m['path'] as String? ?? '';
    switch (m['cmd']) {
      case 'open':
        unawaited(_openFile(path));
      case 'close':
        _tabs.remove(path);
        if (_active == path) {
          _active = '';
          _rev++;
          if (_tabs.isNotEmpty) {
            unawaited(_openFile(_tabs.last));
            return;
          }
        }
        _pushHost('editor');
      case 'write':
        final text = m['text'] as String? ?? '';
        if (path == _active) _activeText = text;
        unawaited(w.write(path, text).catchError((Object _) {}));
        notes.fileChanged(_fileKey(path), text);
      case 'sticky':
        notes.toggleFile(_fileKey(path), path == _active ? _activeText : '');
      case 'create':
        unawaited(() async {
          final rel = await w.create(
            m['folder'] as String? ?? '',
            m['name'] as String? ?? '',
          );
          await _refreshTree();
          await _openFile(rel);
        }());
      case 'folder':
        unawaited(w.makeFolder(path).then((_) => _refreshTree()));
      case 'link':
        unawaited(() async {
          final name = m['name'] as String? ?? '';
          final hit = await w.find(name);
          final rel = hit ?? await w.create('', name);
          await _refreshTree();
          await _openFile(rel);
        }());
      case 'search':
        _query = m['q'] as String? ?? '';
        unawaited(
          w.search(_query).then((r) {
            if ((m['q'] ?? '') == _query) {
              _results = r;
              _pushHost('editor');
            }
          }),
        );
      case 'profile':
        useProfile(m['name'] as String? ?? '');
      case 'external':
        final abs = w.resolve(path);
        if (abs != null) bridge.open(abs);
    }
  }

  /// Moves to another profile: the one left keeps its look and features, the
  /// new one brings back its own, its Home layout and its notes folder.
  void useProfile(String name) {
    if (name.isEmpty || name == config.profile) return;
    final j = config.toJson();
    editConfig(
      (c) => config = AppConfig.fromJson({
        ...j,
        ...?c.kept[name],
        'profile': name,
        'kept': {
          ...c.kept,
          c.profile: {for (final k in AppConfig.profileKeys) k: j[k]},
        }..remove(name),
      }),
    );
    _syncModules();
    final l = widgets.layouts
        .where((l) => l.name.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    if (l != null) widgets.pick(l.id);
    final w = workspace;
    if (w != null) {
      w.profile = name;
      _tabs.clear();
      _active = '';
      _rev++;
      unawaited(_refreshTree());
    }
    _pushHost('settings');
  }

  /// Opens the notes editor, with the profile's files fresh from disk.
  void openEditor() => openTool('editor');
}
