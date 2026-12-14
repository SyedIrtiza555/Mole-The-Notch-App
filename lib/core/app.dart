import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../modules/calendars.dart';
import '../modules/clipboard.dart';
import '../modules/extensions.dart';
import '../modules/file_tools.dart'
    show baseName, dirName, isTextFile, textExts;
import '../modules/item_sticky.dart';
import '../modules/launcher.dart';
import '../modules/lyrics.dart';
import '../modules/media.dart';
import '../modules/notes.dart';
import '../notes_panel.dart' show QuickNotePanel;
import '../modules/notes_doc.dart' show Note, isAbsFile;
import '../modules/planner.dart';
import '../modules/planner_doc.dart'
    show
        CalKind,
        FocusRecord,
        PlanItem,
        PlanKind,
        PlanQuery,
        Scope,
        Upcoming, //
        dayOf,
        habitsCal,
        isLate,
        newPlanId,
        relDay;
import '../modules/rates.dart';
import '../modules/shelf.dart';
import '../modules/snippets.dart';
import '../modules/timer.dart';
import '../modules/widgets.dart';
import '../modules/widgets_doc.dart' show LayoutContext;
import '../modules/workspace.dart';
import '../modules/world.dart';
import 'bridge.dart';
import 'config.dart';
import 'module.dart';
import 'net.dart';
import 'pill.dart';
import 'store.dart';
import 'sys.dart';
import 'trace.dart';
import 'tray.dart';
import 'ui.dart';
import 'window_host.dart';

part 'app_events.dart';
part 'app_settings.dart';
part 'app_stickies.dart';
part 'app_windows.dart';

class PanelInfo {
  const PanelInfo(this.id, this.label, this.icon, {this.typing = false});
  final String id, label;
  final IcData icon;
  final bool typing;
}

const panels = [
  PanelInfo('home', 'Home', I.home),
  PanelInfo('media', 'Now playing', I.wave),
  PanelInfo('planner', 'Up next', I.calendar, typing: true),
  PanelInfo('launcher', 'Launcher', I.search, typing: true),
  PanelInfo('clipboard', 'Clipboard', I.clip, typing: true),
  PanelInfo('snippets', 'Snippets', I.snippet, typing: true),
  PanelInfo('notes', 'Notes and stickies', I.sticky),
  PanelInfo('quicknote', 'Quick note', I.edit, typing: true),
  PanelInfo('trayedit', 'Your actions', I.plus, typing: true),
  PanelInfo('more', 'Apps', I.apps),
  PanelInfo('shelf', 'Shelf', I.shelf),
  PanelInfo('timer', 'Focus', I.timer),
  PanelInfo('prompter', 'Teleprompter', I.prompter),
  PanelInfo('world', 'Time zones', I.globe),
  PanelInfo('windows', 'Window controls', I.snap),
  PanelInfo('extensions', 'Extensions', I.puzzle),
  PanelInfo('manual', 'Shortcuts', I.keys),
];

/// Wires modules, configuration and the pill together.
class App {
  App(this.bridge, Directory dir) : dataDir = dir {
    final sep = Platform.pathSeparator;
    JsonStore store(String name) =>
        JsonStore(File('${dir.path}$sep$name.json'));
    File file(String name) => File('${dir.path}$sep$name');
    sys = Sys(bridge.call);
    net = Net(
      allowed: (f) => f == 'calendars'
          ? true // the person's own act: only calendars they added from the planner
          : config.online.contains(f),
    );
    _keysFile = file('calendar-keys.json');
    _configStore = store('config');
    pill = PillController(bridge);
    media = MediaModule(bridge);
    audio = AudioState(bridge);
    clipboard = ClipboardModule(
      bridge,
      store('clipboard'),
      excludedApps: () => config.clipboardExcludedApps,
      imageDir: Directory('${dir.path}${sep}clips'),
    );
    snippets = SnippetsModule(
      bridge,
      store('snippets'),
      lastClip: () =>
          clipboard.entries.isEmpty ? '' : clipboard.entries.first.text,
    );
    shelf = ShelfModule(
      bridge,
      store('shelf'),
      onStick: (p) => unawaited(stickFiles(p)),
      onNote: (text, {path = ''}) => pill.toast(
        Toast(
          text,
          icon: path.isEmpty ? I.shelf : I.check,
          actions: [
            if (path.isNotEmpty)
              ToastAction(
                I.dir,
                'Show in folder',
                () => shelf.showInFolder(path),
              ),
          ],
        ),
      ),
    );
    rates = RatesModule(store('rates'), net);
    lyrics = LyricsModule(net, media);
    world = WorldModule(store('world'), sys);
    extensions = ExtensionsModule(
      Directory('${dir.path}${sep}extensions'),
      isOn: (id) => config.extensions.contains(id),
    );
    widgets = WidgetsModule(store('widgets'), sys, context: _layoutContext);
    notes = NotesModule(bridge, store('notes'), look: () => look);
    timer = TimerModule(bridge, onDone: _onTimer)
      ..onFocus = _onFocusDone
      ..prefs = () => planner.doc.prefs;
    planner = PlannerModule(
      bridge,
      store('planner'),
      onBell: _onBell,
      look: () => look,
    );
    planner.onCommand = _onPlannerWindow;
    planner.onDaily = _onDaily;
    timer.addListener(_pushTimer);
    configChanged.addListener(() => _pushHost('settings'));
    notes.onPlan = _planNote;
    notes.onFileWrite = _writeSticky;
    notes.onItemWrite = _writeItem;
    notes.addListener(() => _pushHost('editor'));
    notes.addListener(_syncFileWatch);
    planner.addListener(_syncItemStickies);
    calendars = Calendars(
      planner,
      net,
      sys,
      file('calendars.bin'),
      openUrl: bridge.open,
    );
    _prompterStore = store('teleprompter');
    _hosts = [
      _host(
        'editor',
        'Notes editor',
        1180,
        760,
        _editorState,
        _onEditor,
        minW: 720,
        minH: 420,
      ),
      _host(
        'calendars',
        'Calendars',
        760,
        540,
        _calendarState,
        _onCalendars,
        minH: 440,
      ),
      _host(
        'settings',
        'Notch settings',
        1080,
        720,
        _settingsState,
        _onSettings,
        minW: 720,
        minH: 480,
      ),
      _host(
        'setup',
        'Welcome to Notch',
        760,
        540,
        _setupState,
        _onSetup,
        minW: 640,
        minH: 480,
      ),
      _host(
        'teleprompter',
        'Teleprompter',
        680,
        380,
        () => _prompter,
        _onPrompter,
        minW: 420,
        minH: 260,
        borderless: true,
        top: true,
      ),
      _host(
        'mini',
        'Mini player',
        340,
        96,
        _miniState,
        _onMini,
        minW: 300,
        minH: 96,
        borderless: true,
        top: true,
      ),
    ];
    calendars.onChange = () => _pushHost('calendars');
    planner.addListener(() => _pushHost('calendars'));
    media.addListener(() => _pushHost('mini'));
    _applyLook();
  }

  final Bridge bridge;
  final Directory dataDir;
  late final JsonStore _configStore, _prompterStore;
  late final File _keysFile;
  late final Sys sys;
  late final Net net;
  late final RatesModule rates;
  late final LyricsModule lyrics;
  late final WorldModule world;
  late final ExtensionsModule extensions;
  late final WidgetsModule widgets;
  late final Calendars calendars;
  late final List<WindowHost> _hosts;
  Map<String, Object?> _prompter = const {};
  late final PillController pill;
  late final MediaModule media;
  late final AudioState audio;
  late final ClipboardModule clipboard;
  late final SnippetsModule snippets;
  late final ShelfModule shelf;
  late final NotesModule notes;
  late final TimerModule timer;
  late final PlannerModule planner;
  AppConfig config = AppConfig();
  final configChanged = ValueNotifier(0);
  bool? _charging;
  bool _warned = false;
  Timer? _saveConfig;

  List<NotchModule> get _all => [
    media, audio, planner, clipboard, snippets, notes, shelf, timer, //
    rates, lyrics, world, extensions, widgets,
  ];

  /// Modules a person can turn off.
  List<(NotchModule, String)> get optional => [
    (media, 'Now playing'),
    (planner, 'Planner'),
    (clipboard, 'Clipboard history'),
    (snippets, 'Snippets'),
    (notes, 'Notes and stickies'),
    (shelf, 'File shelf'),
    (timer, 'Focus and keep-awake'),
    (world, 'Time zones'),
    (extensions, 'Extensions'),
  ];

  /// What the menu under an open panel shows.
  List<PanelInfo> get menuPanels => [
    for (final p in visiblePanels)
      if (!config.noMenu.contains(p.id) &&
          p.id != 'quicknote' &&
          p.id != 'trayedit' &&
          p.id != 'more')
        p,
  ];

  List<PanelInfo> get visiblePanels => [
    for (final p in panels)
      if (!config.disabledModules.contains(p.id)) p,
  ];

  Future<void> start() async {
    config = AppConfig.fromJson(await _configStore.load());
    for (final m in [media, timer]) {
      m.addListener(_updateBusy);
    }
    _applyLook();
    configChanged.value++;
    await place();
    _pushConfig();
    unawaited(_readWindows());
    final opened = _openWorkspace();
    await Future.wait([
      for (final m in _all)
        if (!config.disabledModules.contains(m.id)) m.enable(),
    ]);
    unawaited(opened.then((_) => _migrateNotes()));
    // Read once; events keep it true. A scroll over the tray starts from it.
    unawaited(audio.refresh());
    final p = await _prompterStore.load();
    if (p is Map) _prompter = p.cast<String, Object?>();
    try {
      calendars.keys = CalendarKeys.fromJson(
        jsonDecode(await _keysFile.readAsString()),
      );
    } on FileSystemException {
      // no account registrations in this build
    } on FormatException {
      // a hand-edited file must not stop the app
    }
    if (planner.enabled) calendars.start();
    unawaited(_readMonitors());
    _autoStart = await bridge.call<bool>('autoStart') ?? false;
    _stickyVerb = await bridge.call<bool>('stickyVerb') ?? false;
    if (!config.setupDone) openTool('setup');
  }

  bool get _mediaLive => media.has && !config.noPill.contains('media');
  bool get _timerLive => timer.active && !config.noPill.contains('timer');

  void _updateBusy() => pill.setLive(
    busy:
        (_mediaLive && media.playing) ||
        _timerLive ||
        config.pillCity.isNotEmpty,
    rich: media.has || timer.active,
  );

  // ------------------------------------------------------------------- look

  Map<dynamic, dynamic> _windows = const {};

  /// What every window needs to look the same.
  Map<String, Object?> get look => {
    'skin': T.skin.id,
    'accent': _pureAccent,
    'pace': T.pace,
  };

  int get _pureAccent => config.winAccent && _windows['accent'] is int
      ? 0xFF000000 | (_windows['accent']! as int)
      : config.custom != 0
      ? 0xFF000000 | config.custom
      : T.accents[config.accent].$2.toARGB32();

  void _pushLook() {
    redrawAll();
    final dark = T.skin.dark;
    unawaited(
      bridge.call<void>('toolLook', {
        'dark': dark,
        'color': T.shell.withAlpha(255).toARGB32() & 0xFFFFFF,
      }),
    );
    for (final id in ['planner', 'notes', for (final h in _hosts) h.id]) {
      bridge.post(id, {'look': look});
    }
  }

  Future<void> _readWindows() async {
    _windows =
        await bridge.call<Map<dynamic, dynamic>>('windowsLook') ?? const {};
    _applyLook();
    configChanged.value++;
  }

  // ------------------------------------------------------------------ place

  /// Puts the island where the settings say.
  Future<void> place() async {
    final d = Dock.values.firstWhere(
      (v) => v.name == config.dock,
      orElse: () => Dock.top,
    );
    pill.dock = d;
    final at = await bridge.call<Map<dynamic, dynamic>>('setDock', {
      'dock': config.dock,
      'along': config.along,
      'fx': config.fx,
      'fy': config.fy,
      'monitor': config.monitor,
      'hideFull': config.hideFull,
      'cw': PillController.canvasW,
      'ch': pill.canvasH,
      'pillW': pill.liveSize.width,
      'pillH': pill.rest.height,
    });
    pill.place(d, at);
  }

  /// The peek tray's controls that can be used now.
  List<TrayAction> get tray => [
    for (final id in config.tray)
      for (final t in trayActions)
        if (t.id == id && !config.disabledModules.contains(t.module)) t,
  ];

  void _applyLook() {
    final light = config.followTheme && _windows['light'] == true;
    final pure = config.winAccent && _windows['accent'] is int
        ? Color(0xFF000000 | (_windows['accent']! as int))
        : config.custom != 0
        ? Color(0xFF000000 | config.custom)
        : T.accents[config.accent].$2;
    final changed = T.look(
      light ? 'day' : config.skin,
      pure,
      motion: switch (config.motion) {
        'off' => 0,
        'quick' => .6,
        _ => 1,
      },
    );
    T.glow = config.glow / 100;
    pill
      ..peekItems = tray.length + 1
      ..navItems =
          tray.length +
          1 // the same row in both states
      ..rest = Size(config.pillW.toDouble(), config.pillH.toDouble())
      ..radius = config.radius.toDouble();
    _updateBusy();
    if (changed) _pushLook();
  }

  // A pomodoro rolls on by itself; a finished countdown is waiting for you.
  void _onTimer(String message) {
    if (timer.active) {
      pill.toast(
        Toast(
          message,
          icon: I.timer,
          actions: [ToastAction(I.stop, 'Stop', timer.stop)],
        ),
      );
      return;
    }
    void again(int m) => timer.startCountdown(Duration(minutes: m));
    pill.toast(
      Toast(
        message,
        icon: I.timer,
        actionable: true,
        key: 'timer',
        actions: [ToastAction(I.again, '5 more min', () => again(5))],
      ),
    );
  }

  void _onBell(Upcoming u) {
    final wait = DateTime(
      u.at.year,
      u.at.month,
      u.at.day,
      u.at.hour,
      u.at.minute + u.bell,
    ).difference(planner.now);
    final mins = (wait.inSeconds / 60).ceil();
    final when = !u.item.timed
        ? relDay(u.day, dayOf(planner.now)).toLowerCase()
        : mins <= 0
        ? 'now'
        : mins < 90
        ? '$mins min'
        : '${(mins / 60).round()} h';
    pill.toast(
      Toast(
        '${u.item.emoji} ${u.item.title}, $when'.trim(),
        icon: I.calendar,
        actionable: true,
        key: 'plan:${u.item.id}',
        actions: [
          ToastAction(
            I.zz,
            'Remind me in 10 min',
            () => planner.snooze(u, const Duration(minutes: 10)),
          ),
          ToastAction(
            I.check,
            'Done',
            () => planner.run({'op': 'tick', 'id': u.item.id, 'day': u.day}),
          ),
          ToastAction(
            I.open,
            'Open in the planner',
            () => planner.openWindow(u.item.id),
          ),
        ],
      ),
    );
  }

  /// All bindings rest until this is turned off again.
  bool paused = false;

  void _pushConfig() {
    final args = config.engineArgs;
    if (paused) {
      args['tuning'] = {
        ...config.tuning,
        for (final k in config.switches.keys) k: false,
      };
    }
    unawaited(bridge.call<void>('configure', args));
    unawaited(bridge.call<void>('setCaptureExcluded', config.hideFromCapture));
  }

  final _history = <String>[];

  /// Takes back the last settings edit.
  void undoConfig() {
    if (_history.isEmpty) return;
    final j = _history.removeLast();
    config = AppConfig.fromJson(jsonDecode(j));
    _syncModules();
    editConfig((_) {});
    unawaited(place());
  }

  /// Turns modules on and off to match the config.
  void _syncModules() {
    for (final (m, _) in optional) {
      final on = !config.disabledModules.contains(m.id);
      if (on != m.enabled) unawaited(on ? m.enable() : m.disable());
    }
  }

  /// The teleprompter's script and choices, as its window saved them.
  Map<String, Object?> get prompter => _prompter;

  /// Opens the teleprompter where it was last, or [to]: 'island' or
  /// 'window'. On a side edge it is always a window: short lines read badly.
  void openPrompter([String? to]) {
    final where = to ?? config.prompterIn;
    if (where != config.prompterIn) editConfig((c) => c.prompterIn = where);
    if (where == 'island' && !const {'left', 'right'}.contains(config.dock)) {
      for (final h in _hosts) {
        if (h.id == 'teleprompter') h.close();
      }
      openPanel('prompter');
    } else {
      pill.collapse();
      openTool('teleprompter');
    }
  }

  /// Applies a settings edit at once and saves it shortly after.
  void editConfig(void Function(AppConfig c) edit) {
    final before = jsonEncode(config.toJson());
    edit(config);
    if (jsonEncode(config.toJson()) != before) {
      _history.add(before);
      if (_history.length > 40) _history.removeAt(0);
    }
    final was = jsonDecode(before) as Map;
    final moved = const [
      'dock', 'along', 'fx', 'fy', 'monitor', 'hideFull', 'pillW', 'pillH', //
    ].any((k) => was[k] != config.toJson()[k]);
    _applyLook();
    if (moved) unawaited(place());
    _pushConfig();
    pill.trayChanged();
    _saveConfig?.cancel();
    _saveConfig = Timer(
      const Duration(milliseconds: 600),
      () => unawaited(_configStore.save(config.toJson())),
    );
    configChanged.value++;
  }

  Future<void> setModule(NotchModule m, bool on) async {
    editConfig(
      (c) => on ? c.disabledModules.remove(m.id) : c.disabledModules.add(m.id),
    );
    await (on ? m.enable() : m.disable());
  }

  LayoutContext _layoutContext(DateTime now, String wifi) => LayoutContext(
    now,
    wifi: wifi,
    focusing: timer.focusing,
    away: world.away,
    events: [
      if (planner.enabled)
        for (final u in planner.doc.next(now, count: 5, days: 2))
          (u.item.title, u.at.difference(now).inMinutes),
    ],
  );

  void openPanel(String id) {
    final p = panels.firstWhere((e) => e.id == id, orElse: () => panels.first);
    pill.open(p.id, focus: p.typing);
    if (p.id == 'more' && !config.guide.contains('apps')) {
      editConfig((c) => c.guide.add('apps')); // Start here, step one
    }
  }

  // Fields the parts below use.
  String _section = '';
  Timer? _savePrompter;
  String _trigger = '';
  List<Object?> _monitors = const [];
  bool _autoStart = false;
  String _note = '';
  bool _skipSave = false;
  final _done = <String>{};

  // The notes editor: which files are open, and the one in front.
  Workspace? workspace;

  /// Stickies of files in other profiles save through these, one per profile,
  /// so their saves queue like the open profile's.
  final _otherProfiles = <String, Workspace>{};

  // Stickies of any text file: how each is written, saves in flight, and
  // the folder watches that bring outside edits in. Keys are lower case.
  final _fileForm = <String, ({bool crlf, bool bom})>{};
  final _absWrites = <String, Future<void>>{};
  final _wroteAt = <String, DateTime>{};
  final _reread = <String, Timer>{};
  final _fileWatch = <String, StreamSubscription<FileSystemEvent>>{};
  bool _stickyVerb = false;
  final _tabs = <String>[];
  String _active = '', _activeText = '', _query = '';
  int _rev = 0;
  List<Entry> _tree = const [];
  List<({String path, String line})> _results = const [];
  List<String> _backlinks = const [];
}
