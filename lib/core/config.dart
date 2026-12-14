import 'tray.dart' show defaultTray, maxTray;

class TuningSpec {
  const TuningSpec(this.label, this.min, this.max, this.initial, this.unit);
  final String label, unit;
  final int min, max, initial;
}

const tuningSpecs = <String, TuningSpec>{
  'gesturePx': TuningSpec('Gesture distance', 10, 200, 30, 'px'),
  'anchorReleaseMs': TuningSpec('Right-drag hold', 300, 2000, 700, 'ms'),
  'steppedCooldownMs': TuningSpec('Scroll step delay', 100, 1000, 250, 'ms'),
  'cornerDwellMs': TuningSpec('Corner delay', 150, 2000, 350, 'ms'),
  'hoverDwellMs': TuningSpec('Pill hover delay', 40, 1000, 120, 'ms'),
  'capsLongMs': TuningSpec('Caps Lock hold', 600, 3000, 1200, 'ms'),
  'edgePx': TuningSpec('Edge thickness', 1, 2, 2, 'px'),
};

const switchLabels = <String, String>{
  'gestures': 'Mouse gestures',
  'chords': 'Button chords',
  'edges': 'Edge scrolling',
  'corners': 'Corner actions',
  'capsLayer': 'Caps Lock layer',
};

/// Few on purpose: one or two per kind of trigger, so each kind shows how it
/// works. Everything else the person records in Settings, Bindings.
const defaultBindings = <String, String>{
  'chord:wheel-up': 'volume:up',
  'chord:wheel-down': 'volume:down',
  'chord:middle': 'media:toggle',
  'gesture:L': 'keys:alt+left',
  'gesture:R': 'keys:alt+right',
  'edge:left:wheel-up': 'volume:up',
  'edge:left:wheel-down': 'volume:down',
  'corner:tl': 'desktop:taskview',
  'caps:hold': 'ui:manual',
};

class AppConfig {
  AppConfig({
    Set<String>? disabledModules,
    this.hideFromCapture = false,
    this.accent = 0,
    this.custom = 0,
    this.skin = 'bezel',
    this.winAccent = false,
    this.followTheme = false,
    this.motion = 'springy',
    this.glow = 60,
    this.dock = 'top',
    this.along = .5,
    this.fx = .5,
    this.fy = .3,
    this.monitor = 'primary',
    this.pillW = 132,
    this.pillH = 28,
    this.radius = 14,
    this.hideFull = true,
    this.setupDone = false,
    Set<String>? quiet,
    Set<String>? noMenu,
    Set<String>? noPill,
    Set<String>? off,
    Map<String, Map<String, String>>? profiles,
    Map<String, Map<String, Object?>>? kept,
    this.prompterIn = 'window',
    this.density = 1,
    this.pillCity = '',
    this.profile = 'Work',
    Set<String>? online,
    Set<String>? guide,
    Set<String>? extensions,
    List<String>? tray,
    Map<String, String>? bindings,
    Set<String>? excludedApps,
    Set<String>? clipboardExcludedApps,
    Map<String, int>? tuning,
    Map<String, bool>? switches,
  }) : disabledModules = disabledModules ?? {},
       quiet = quiet ?? {},
       noMenu = noMenu ?? {},
       noPill = noPill ?? {},
       off = off ?? {},
       profiles = profiles ?? {},
       kept = kept ?? {},
       tray = tray ?? [...defaultTray],
       online = online ?? {},
       guide = guide ?? {},
       extensions = extensions ?? {},
       bindings = bindings ?? {},
       excludedApps = excludedApps ?? {},
       clipboardExcludedApps =
           clipboardExcludedApps ??
           {'1password.exe', 'bitwarden.exe', 'keepassxc.exe'},
       tuning = {
         for (final e in tuningSpecs.entries)
           e.key: (tuning?[e.key] ?? e.value.initial).clamp(
             e.value.min,
             e.value.max,
           ),
       },
       switches = {for (final k in switchLabels.keys) k: switches?[k] ?? true};

  final Set<String> disabledModules;
  bool hideFromCapture;

  /// Index into the accent list, or a colour of one's own (0 is none).
  int accent, custom;

  /// The skin, and whether Windows decides the accent and light or dark.
  String skin;
  bool winAccent, followTheme;

  /// springy, quick or off.
  String motion;

  /// Strength of lamps and shadows, 0 to 100.
  int glow;

  /// top, bottom, left, right or float, and where there.
  String dock;
  double along, fx, fy;

  /// primary, follow, or a screen's number.
  String monitor;
  int pillW, pillH, radius;
  bool hideFull, setupDone;

  /// Messages that are not shown.
  final Set<String> quiet;

  /// Features left out of the menu, and out of the pill.
  final Set<String> noMenu, noPill;

  /// Bindings that are switched off but remembered.
  final Set<String> off;

  /// Other bindings while one program is in front.
  final Map<String, Map<String, String>> profiles;

  /// Palette row size, 0 compact to 3 tiles.
  int density;

  /// City shown in the resting pill, or empty.
  String pillCity;

  /// The profile: its notes folder, Home layout of the same name, and the
  /// look and features kept for it below.
  String profile;

  /// What each profile not in use keeps, by name: [profileKeys] values.
  final Map<String, Map<String, Object?>> kept;
  static const profileKeys = [
    'skin', 'accent', 'custom', 'winAccent', 'followTheme', 'motion', //
    'glow', 'density', 'disabledModules',
  ];

  /// Where the teleprompter opened last: island or window.
  String prompterIn;

  /// Features allowed to use the internet.
  final Set<String> online;

  /// The Start here guide: steps done that leave no trace ('apps'), and
  /// 'hidden' once the person puts it away.
  final Set<String> guide;

  /// Extension packs that are on.
  final Set<String> extensions;

  /// Controls under the peek bar, in order.
  final List<String> tray;
  final Map<String, String> bindings;
  final Set<String> excludedApps;
  final Set<String> clipboardExcludedApps;
  final Map<String, int> tuning;
  final Map<String, bool> switches;

  /// A hand-edited file must never stop the app from starting.
  factory AppConfig.fromJson(Object? json) {
    final m = json is Map ? json : const {};
    final t = m['tuning'] is Map ? m['tuning'] as Map : const {};
    final b = m['bindings'] is Map ? m['bindings'] as Map : const {};
    Set<String>? strings(Object? v) => v is List
        ? {...v.whereType<String>().map((s) => s.toLowerCase())}
        : null;
    int n(String k, int d, int lo, int hi) =>
        m[k] is num && (m[k] as num).isFinite
        ? (m[k] as num).round().clamp(lo, hi)
        : d;
    double f(String k, double d) => m[k] is num && (m[k] as num).isFinite
        ? (m[k] as num).toDouble().clamp(0, 1)
        : d;
    return AppConfig(
      disabledModules: strings(m['disabledModules']),
      hideFromCapture: m['hideFromCapture'] == true,
      accent: m['accent'] is int ? (m['accent'] as int).clamp(0, 4) : 0,
      custom: m['custom'] is int ? (m['custom'] as int) & 0xFFFFFFFF : 0,
      skin: m['skin'] is String ? m['skin'] as String : 'bezel',
      winAccent: m['winAccent'] == true,
      followTheme: m['followTheme'] == true,
      motion: const {'springy', 'quick', 'off'}.contains(m['motion'])
          ? m['motion'] as String
          : 'springy',
      glow: n('glow', 60, 0, 100),
      dock:
          const {'top', 'bottom', 'left', 'right', 'float'}.contains(m['dock'])
          ? m['dock'] as String
          : 'top',
      along: f('along', .5),
      fx: f('fx', .5),
      fy: f('fy', .3),
      monitor: m['monitor'] is String ? m['monitor'] as String : 'primary',
      pillW: n('pillW', 132, 96, 260),
      pillH: n('pillH', 28, 22, 48),
      radius: n('radius', 14, 4, 24),
      hideFull: m['hideFull'] != false,
      setupDone: m['setupDone'] == true,
      quiet: strings(m['quiet']),
      noMenu: strings(m['noMenu']),
      noPill: strings(m['noPill']),
      off: m['off'] is List
          ? {...(m['off'] as List).whereType<String>()}
          : null,
      profiles: {
        if (m['profiles'] is Map)
          for (final e in (m['profiles'] as Map).entries)
            if (e.key is String && e.value is Map)
              (e.key as String).toLowerCase(): {
                for (final b in (e.value as Map).entries)
                  if (b.key is String && b.value is String)
                    b.key as String: b.value as String,
              },
      },
      kept: {
        if (m['kept'] is Map)
          for (final e in (m['kept'] as Map).entries)
            if (e.key is String && e.value is Map)
              e.key as String: {
                for (final k in profileKeys)
                  if ((e.value as Map).containsKey(k)) k: (e.value as Map)[k],
              },
      },
      prompterIn: m['prompterIn'] == 'island' ? 'island' : 'window',
      density: m['density'] is int ? (m['density'] as int).clamp(0, 3) : 1,
      pillCity: m['pillCity'] is String ? m['pillCity'] as String : '',
      profile: m['profile'] is String && (m['profile'] as String).isNotEmpty
          ? m['profile'] as String
          : 'Work',
      online: strings(m['online']),
      guide: strings(m['guide']),
      extensions: m['extensions'] is List
          ? {...(m['extensions'] as List).whereType<String>()}
          : null,
      tray: m['tray'] is List
          ? {...(m['tray'] as List).whereType<String>()}.take(maxTray).toList()
          : null,
      bindings: {
        for (final e in b.entries)
          if (e.key is String && e.value is String) e.key: e.value,
      },
      excludedApps: strings(m['excludedApps']),
      clipboardExcludedApps: strings(m['clipboardExcludedApps']),
      tuning: {
        for (final e in t.entries)
          if (e.key is String && e.value is num)
            e.key: (e.value as num).toInt(),
      },
      switches: {
        for (final e in t.entries)
          if (e.key is String && e.value is bool) e.key: e.value,
      },
    );
  }

  Map<String, Object> toJson() => {
    'disabledModules': disabledModules.toList(),
    'hideFromCapture': hideFromCapture,
    'accent': accent,
    'custom': custom,
    'skin': skin,
    'winAccent': winAccent,
    'followTheme': followTheme,
    'motion': motion,
    'glow': glow,
    'dock': dock,
    'along': along,
    'fx': fx,
    'fy': fy,
    'monitor': monitor,
    'pillW': pillW,
    'pillH': pillH,
    'radius': radius,
    'hideFull': hideFull,
    'setupDone': setupDone,
    'quiet': quiet.toList(),
    'noMenu': noMenu.toList(),
    'noPill': noPill.toList(),
    'off': off.toList(),
    'profiles': profiles,
    'density': density,
    'pillCity': pillCity,
    'profile': profile,
    'kept': kept,
    'prompterIn': prompterIn,
    'online': online.toList(),
    'guide': guide.toList(),
    'extensions': extensions.toList(),
    'tray': tray,
    'bindings': bindings,
    'excludedApps': excludedApps.toList(),
    'clipboardExcludedApps': clipboardExcludedApps.toList(),
    'tuning': {...tuning, ...switches},
  };

  Map<String, String> get effectiveBindings =>
      {...defaultBindings, ...bindings}
        ..removeWhere((k, v) => v.isEmpty || off.contains(k));

  Map<String, Object> get engineArgs => {
    'tuning': {...tuning, ...switches},
    'bindings': effectiveBindings,
    'profiles': profiles,
    'excludedApps': excludedApps.toList(),
  };
}

const _arrows = {'U': '↑', 'D': '↓', 'L': '←', 'R': '→'};

String describeTrigger(String t) {
  final at = t.indexOf('@');
  final where = switch (at < 0 ? '' : t.substring(at + 1)) {
    'caption' => ' on a title bar',
    'taskbar' => ' on the taskbar',
    _ => '',
  };
  final parts = (at < 0 ? t : t.substring(0, at)).split(':');
  final arg = parts.skip(1).join(' ').replaceAll('wheel-', 'scroll ');
  final text = switch (parts.first) {
    'rocker' when arg == 'left-right' => 'Hold left, tap right',
    'rocker' => 'Hold right, tap left',
    'chord' when arg == 'middle' => 'Hold right, click wheel',
    'chord' => 'Hold right, $arg',
    'gesture' when arg == 'circle-cw' => 'Right-drag clockwise',
    'gesture' when arg == 'circle-ccw' => 'Right-drag anticlockwise',
    'gesture' =>
      'Right-drag ${arg.split('').map((c) => _arrows[c] ?? c).join(' ')}',
    'edge' => 'Screen edge, $arg',
    'surface' => arg.replaceFirst('taskbar', 'Taskbar,'),
    'corner' =>
      'Rest in ${switch (arg) {
        'tl' => 'top-left',
        'tr' => 'top-right',
        'bl' => 'bottom-left',
        _ => 'bottom-right',
      }} corner',
    'caps' when arg == 'hold' => 'Hold Caps Lock alone',
    'caps' => 'Caps Lock + ${_title(arg)}',
    _ => arg.isEmpty ? parts.first : arg,
  };
  return '$text$where';
}

String describeAction(String a) {
  final i = a.indexOf(':');
  final kind = i < 0 ? a : a.substring(0, i);
  final arg = i < 0 ? '' : a.substring(i + 1);
  return switch (kind) {
    'keys' => _keyLabels[arg] ?? arg.split('+').map(_title).join(' + '),
    'ui' =>
      arg.startsWith('snippet:')
          ? 'Paste ${arg.substring(8)}'
          : arg.startsWith('open:')
          ? 'Open ${arg.substring(5).split(RegExp(r'[\\/]')).last}'
          : 'Open ${switch (arg) {
              'manual' => 'the shortcut list',
              'windows' => 'window controls',
              'planner' => 'up next',
              'timer' => 'focus',
              'launcher' => 'the palette',
              'win-planner' => 'the Planner window',
              'win-notes' => 'the Notes window',
              'win-editor' => 'the notes editor',
              'win-settings' => 'the Settings window',
              'win-teleprompter' => 'the teleprompter',
              'win-calendars' => 'the Calendars window',
              _ => arg,
            }}',
    'volume' => arg == 'mute' ? 'Mute' : 'Volume $arg',
    'mic' => 'Mute microphone',
    'media' => switch (arg) {
      'next' => 'Next track',
      'prev' => 'Previous track',
      _ => 'Play or pause',
    },
    'desktop' => switch (arg) {
      'next' => 'Next desktop',
      'prev' => 'Previous desktop',
      'taskview' => 'Task view',
      _ => 'Show desktop',
    },
    'sys' => 'Lock screen',
    'window' => switch (arg) {
      'pin' => 'Keep window on top',
      'center' => 'Centre window',
      'ghost' => 'See-through window',
      'ghost-up' => 'Window more solid',
      'ghost-down' => 'Window more see-through',
      'min' => 'Minimise window',
      'max' => 'Maximise window',
      'close' => 'Close window',
      _ => 'Snap window $arg',
    },
    _ => kind,
  };
}

const _keyLabels = {
  'enter': 'Confirm (Enter)',
  'esc': 'Cancel (Esc)',
  'alt+left': 'Back',
  'alt+right': 'Forward',
  'f5': 'Refresh',
  'ctrl+w': 'Close tab',
  'ctrl+shift+t': 'Reopen tab',
  'ctrl+tab': 'Next tab',
  'ctrl+shift+tab': 'Previous tab',
};

String _title(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Everything a binding can do, for choosing from.
final actionChoices = <String>[
  for (final p in [
    'launcher', 'home', 'planner', 'clipboard', 'snippets', 'notes', 'shelf', //
    'timer', 'world', 'media', 'windows', 'extensions', 'manual', 'settings',
    'win-planner', 'win-notes', 'win-editor', 'win-teleprompter',
    'win-settings',
  ])
    'ui:$p',
  'volume:up', 'volume:down', 'volume:mute', 'mic:toggle', //
  'media:toggle', 'media:next', 'media:prev',
  'window:left', 'window:right', 'window:max', 'window:min', 'window:center',
  'window:pin', 'window:ghost', 'window:ghost-up', 'window:ghost-down',
  'window:close',
  'desktop:prev', 'desktop:next', 'desktop:taskview', 'desktop:show',
  'sys:lock',
  for (final k in _keyLabels.keys) 'keys:$k',
];

/// The family a trigger belongs to.
String triggerGroup(String t) => switch (t.split(':').first) {
  'caps' => 'Caps Lock',
  'rocker' || 'chord' => 'Right button',
  'gesture' => 'Gestures',
  'edge' || 'surface' => 'Edges',
  'corner' => 'Corners',
  _ => 'Other',
};

const triggerGroups = [
  'Caps Lock',
  'Right button',
  'Gestures',
  'Edges',
  'Corners',
];
