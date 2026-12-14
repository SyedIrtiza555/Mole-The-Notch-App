part of 'app.dart';

/// The Settings and Setup windows: their state, their commands, backup.
extension AppSettings on App {
  // --------------------------------------------------------------- settings

  Future<void> _readMonitors() async {
    _monitors = await bridge.call<List<dynamic>>('monitors') ?? const [];
    _pushHost('settings');
  }

  Map<String, Object?> _settingsState() => {
    'config': config.toJson(),
    'look': look,
    'modules': [
      for (final (m, label) in optional)
        {'id': m.id, 'label': label, 'on': m.enabled},
    ],
    'panels': [
      for (final p in panels) {'id': p.id, 'label': p.label},
    ],
    'layouts': [
      for (final l in widgets.layouts)
        {
          'id': l.id,
          'name': l.name,
          'rules': [for (final r in l.rules) r.label],
          'n': l.items.length,
        },
    ],
    'packs': [
      for (final p in extensions.packs)
        {
          'id': p.id,
          'name': p.name,
          'n': p.commands.length,
          'error': p.error,
          'on': config.extensions.contains(p.id),
          'file': p.file,
        },
    ],
    'snippets': [for (final s in snippets.items) s.title],
    'tray': [
      for (final a in trayActions)
        if (!config.disabledModules.contains(a.module))
          {'id': a.id, 'label': a.label(this)},
    ],
    'monitors': _monitors,
    'autoStart': _autoStart,
    'stickyVerb': _stickyVerb,
    'paused': paused,
    'canUndo': _history.isNotEmpty,
    'trigger': _trigger,
    'dataDir': dataDir.path,
    'prefs': planner.doc.prefs.toJson(),
    'profiles': {
      ...Workspace.starterProfiles,
      ...AppWindows._profiles,
      config.profile,
    }.toList(),
    'note': _note,
  };

  void _onSettings(Map<dynamic, dynamic> m) {
    final v = m['v'], k = m['k'] as String? ?? '';
    switch (m['cmd']) {
      case 'set':
        editConfig((c) {
          final j = {...c.toJson(), k: ?v};
          config = AppConfig.fromJson(j);
        });
      case 'ready': // an open window got this already
        if (_section.isNotEmpty) _toSection();
        _section = '';
      case 'many':
        if (v is Map) {
          editConfig(
            (c) => config = AppConfig.fromJson({
              ...c.toJson(),
              ...v.cast<String, Object?>(),
            }),
          );
        }
      case 'toggle': // puts a name in a set, or takes it out
        editConfig((c) {
          final l = {...(c.toJson()[k]! as List).cast<String>()};
          m['on'] == true ? l.add('$v') : l.remove('$v');
          config = AppConfig.fromJson({...c.toJson(), k: l.toList()});
        });
      case 'tune':
        editConfig((c) {
          if (v is int) c.tuning[k] = v;
          if (v is bool) c.switches[k] = v;
        });
      case 'useProfile':
        useProfile('$v');
      case 'module':
        for (final (mod, _) in optional) {
          if (mod.id == k) unawaited(setModule(mod, v == true));
        }
      case 'bind':
        editConfig((c) {
          final profile = m['profile'] as String? ?? '';
          final to = profile.isEmpty ? c.bindings : c.profiles[profile] ??= {};
          if (v is String) {
            to[k] = v;
            if (profile.isEmpty) c.off.remove(k);
          } else {
            to.remove(k);
            if (profile.isEmpty) c.off.remove(k);
          }
        });
      case 'profile':
        editConfig((c) {
          if (v == null) {
            c.profiles.remove(k);
          } else {
            c.profiles[k.toLowerCase()] = {...?c.profiles['$v']};
          }
        });
      case 'resetBindings':
        editConfig(
          (c) => c
            ..bindings.clear()
            ..off.clear(),
        );
      case 'importBindings':
        if (v is Map) {
          editConfig(
            (c) => c.bindings.addAll({
              for (final e in v.entries)
                if (e.key is String && e.value is String)
                  e.key as String: e.value as String,
            }),
          );
        }
      case 'pause':
        paused = v == true;
        _pushConfig();
        _pushHost('settings');
      case 'listen':
        unawaited(bridge.call<void>('listen', v == true));
      case 'undo':
        undoConfig();
      case 'autoStart':
        unawaited(
          bridge.call<bool>('setAutoStart', v == true).then((ok) async {
            _autoStart = await bridge.call<bool>('autoStart') ?? false;
            _pushHost('settings');
          }),
        );
      case 'stickyVerb':
        unawaited(setStickyVerb(v == true));
      case 'layout':
        widgets.pick(k);
        openPanel('home');
      case 'panel':
        openPanel(k);
      case 'tool':
        openTool(k);
      case 'reloadPacks':
        unawaited(extensions.reload().then((_) => _pushHost('settings')));
      case 'addPack':
        unawaited(
          extensions.add('$v').then((e) {
            _say(e.isEmpty ? 'Added' : e);
          }),
        );
      case 'folder':
        bridge.open(dataDir.path);
      case 'open':
        final u = Uri.tryParse('$v');
        if (u != null && u.scheme == 'https') bridge.open('$u');
      case 'copy':
        unawaited(bridge.call<void>('setClipboard', '$v'));
      case 'backup':
        unawaited(_backup('$v'));
      case 'restore':
        unawaited(_restore('$v'));
      case 'prefs':
        if (v is Map) {
          planner.run({'op': 'prefs', 'v': v.cast<String, Object?>()});
          _pushHost('settings');
        }
      case 'resetAll':
        editConfig((c) => config = AppConfig(setupDone: true));
      case 'quit':
        unawaited(quit());
    }
  }

  void _say(String text) {
    _note = text;
    _pushHost('settings');
    _note = '';
  }

  // Everything but pictures and caches, in one zip.
  Future<void> _backup(String path) async {
    await _flushAll();
    final files = [
      await for (final f in dataDir.list())
        if (f is File && f.path.endsWith('.json')) f.path,
    ];
    if (files.isEmpty) return _say('There is nothing to keep yet.');
    final r = await shelf.tools.zip(files);
    if (!r.ok) return _say(r.error);
    try {
      await File(r.paths.single).copy(path);
      await File(r.paths.single).delete();
      _say('Saved ${baseName(path)}');
    } on FileSystemException {
      _say('It could not be saved there.');
    }
  }

  /// Unpacks a backup beside the current files; it is read at the next start.
  Future<void> _restore(String path) async {
    final root = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    final tmp = await Directory.systemTemp.createTemp('notch_restore');
    await _flushAll(); // nothing may be written after the backup is in
    try {
      final r = await Process.run('$root\\System32\\tar.exe', [
        '-x',
        '-f',
        path,
        '-C',
        tmp.path,
      ]);
      if (r.exitCode != 0) return _say('That is not a backup.');
      var n = 0;
      await for (final f in tmp.list()) {
        if (f is! File || !f.path.endsWith('.json')) continue;
        try {
          jsonDecode(await f.readAsString());
        } on FormatException {
          continue;
        }
        await f.copy(
          '${dataDir.path}${Platform.pathSeparator}${baseName(f.path)}',
        );
        n++;
      }
      if (n == 0) return _say('That is not a backup.');
      _say('Restored. Notch closes now; start it again.');
      _skipSave = true;
      await Future<void>.delayed(const Duration(seconds: 2));
      await bridge.call<void>('quit');
    } finally {
      await tmp.delete(recursive: true);
    }
  }

  Future<void> _flushAll() async {
    await _configStore.save(config.toJson());
    for (final f in [
      planner.flush, clipboard.flush, notes.flush, shelf.flush, //
      widgets.flush,
    ]) {
      await f();
    }
  }

  // ------------------------------------------------------------------ setup

  void _tried(String what) {
    if (what.isEmpty || config.setupDone || !_done.add(what)) return;
    _pushHost('setup');
  }

  Map<String, Object?> _setupState() => {
    'config': config.toJson(),
    'modules': [
      for (final (m, label) in optional)
        {'id': m.id, 'label': label, 'on': m.enabled},
    ],
    'tried': _done.toList(),
  };

  void _onSetup(Map<dynamic, dynamic> m) {
    switch (m['cmd']) {
      case 'finish':
        editConfig((c) => c.setupDone = true);
        for (final h in _hosts) {
          if (h.id == 'setup') h.close();
        }
      default:
        _onSettings(m);
        _pushHost('setup');
    }
  }
}
