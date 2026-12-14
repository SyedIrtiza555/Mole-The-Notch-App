part of 'app.dart';

/// What Windows tells the island, and what the launcher runs.
extension AppEvents on App {
  /// A tool window's trace line, or its closing, goes to the session file.
  bool _traced(Map<dynamic, dynamic> data) {
    if (data['event'] == 'closed') {
      Trace.emit({'k': 'window', 'id': data['id'], 'e': 'closed'});
    }
    final e = Bridge.message(data)?['trace'];
    if (e is Map) Trace.sink?.call(e.cast<String, Object?>());
    return e is Map;
  }

  void onEvent(String name, Map<dynamic, dynamic> data) {
    if (Trace.on && name == 'window' && _traced(data)) return;
    for (final m in _all) {
      m.onEvent(name, data);
    }
    for (final h in _hosts) {
      h.onEvent(name, data);
    }
    switch (name) {
      case 'tray':
        switch (data['cmd']) {
          case 'open':
            pill.open('home');
          case 'settings':
            openTool('settings');
          case 'quit':
            unawaited(quit());
        }
      case 'args':
        onArgs([...(data['args'] as List? ?? const []).whereType<String>()]);
      case 'hover':
        pill.hover(data['inside'] == true);
        if (data['inside'] == true) _tried('hover');
      case 'dragOver':
        if (shelf.enabled) pill.open('shelf');
      case 'drop':
        if (shelf.enabled && !(pill.expanded && pill.panel == 'shelf')) {
          pill.open('shelf');
        }
      case 'ui':
        final id = data['id'] as String? ?? '';
        _tried(id == 'launcher' ? 'palette' : '');
        if (id.startsWith('win-') || id == 'settings') {
          openTool(id.replaceFirst('win-', ''));
        } else if (id.startsWith('open:')) {
          bridge.open(id.substring(5));
        } else if (id.startsWith('snippet:')) {
          final s = snippets.items
              .where((s) => s.title == id.substring(8))
              .firstOrNull;
          if (s != null) snippets.paste(s);
        } else if (visiblePanels.any((p) => p.id == id)) {
          pill.toggle(id);
        }
      case 'dock':
        pill.place(pill.dock, data);
      case 'moved':
        editConfig(
          (c) => c
            ..dock = data['dock'] as String? ?? c.dock
            ..along = (data['along'] as num?)?.toDouble() ?? c.along
            ..fx = (data['fx'] as num?)?.toDouble() ?? c.fx
            ..fy = (data['fy'] as num?)?.toDouble() ?? c.fy,
        );
        _pushHost('setup');
      case 'look':
        unawaited(_readWindows());
      case 'trigger':
        _trigger = data['id'] as String? ?? '';
        _pushHost('settings');
        _trigger = '';
      case 'display':
        unawaited(_readMonitors());
      case 'collapse':
        pill.collapse();
      case 'volume':
        _tried('volume');
        if (config.quiet.contains('volume')) return;
        pill.toast(
          Toast(
            audio.muted ? 'Muted' : 'Volume',
            icon: audio.muted ? I.volumeOff : I.volume,
            value: audio.volume,
          ),
        );
      case 'mic':
        if (config.quiet.contains('mic')) return;
        pill.toast(
          Toast(
            audio.micMuted ? 'Microphone muted' : 'Microphone on',
            icon: audio.micMuted ? I.micOff : I.mic,
          ),
        );
      case 'caps':
        if (config.quiet.contains('caps')) return;
        pill.toast(
          Toast(
            data['on'] == true ? 'Caps Lock on' : 'Caps Lock off',
            icon: I.caps,
          ),
        );
      case 'power':
        _onPower(data);
    }
  }

  void _onPower(Map<dynamic, dynamic> d) {
    if (config.quiet.contains('power')) return;
    final charging = d['charging'] == true;
    final level = d['battery'] as int? ?? 0;
    final plugChanged = _charging != null && _charging != charging;
    _charging = charging;
    if (charging) {
      pill.clearHeld('battery');
      _warned = false;
    }
    if (plugChanged) {
      pill.toast(
        Toast(
          charging ? 'Charging, $level%' : 'On battery, $level%',
          icon: charging ? I.plug : I.battery,
        ),
      );
    } else if (!charging && level <= 10) {
      if (_warned) return; // once per discharge
      _warned = true;
      pill.toast(
        Toast(
          '$level% left, plug in',
          icon: I.battery,
          actionable: true,
          key: 'battery',
          actions: [
            ToastAction(
              I.leaf,
              'Power settings',
              () => bridge.open('ms-settings:batterysaver'),
            ),
          ],
        ),
      );
    } else if (!charging && level <= 20 && level % 5 == 0) {
      pill.toast(Toast('Battery low, $level%', icon: I.battery));
    }
  }

  void runLaunch(LaunchItem item) {
    final c = item.command;
    final i = c.indexOf(':');
    final kind = i < 0 ? c : c.substring(0, i);
    final arg = i < 0 ? '' : c.substring(i + 1);
    if (kind == 'panel') {
      openPanel(arg);
      return;
    }
    pill.collapse();
    switch (kind) {
      case 'open':
        bridge.open(arg);
      case 'copy':
        unawaited(bridge.call<void>('setClipboard', arg));
      case 'action':
        bridge.action(arg);
      case 'paste':
        unawaited(bridge.call<void>('paste', {'text': arg, 'restore': true}));
      case 'window':
        openTool(arg);
      case 'stick':
        unawaited(() async {
          final files = arg.isNotEmpty
              ? [arg]
              : await sys.pickFiles(
                  'Stick a file to the desktop',
                  'Text files',
                  [for (final e in textExts) '*.$e'].join(';'),
                  many: true,
                );
          if (files.isNotEmpty) await stickFiles(files);
        }());
      case 'quit':
        unawaited(quit());
    }
  }

  Future<void> quit() async {
    _saveConfig?.cancel();
    if (_skipSave) {
      await bridge.call<void>('quit');
      return;
    }
    await _configStore.save(config.toJson());
    calendars.stop();
    _savePrompter?.cancel();
    if (_prompter.isNotEmpty) await _prompterStore.save(_prompter);
    for (final m in [
      planner, clipboard, snippets, notes, shelf, rates, world, widgets, //
    ]) {
      if (m.enabled) await m.disable();
    }
    await bridge.call<void>('quit');
  }
}
