import 'icons.dart';

/// One of Notch's apps: it works in every view (pill, peek, the open island
/// and a window) and is the parent of its panels, windows and actions.
/// Actions do one thing inside their app; widgets live only in the island.
/// See CR/PLAN-apps.md.
class AppDef {
  const AppDef(
    this.id,
    this.name,
    this.icon, {
    required this.panels,
    this.windows = const [],
    this.actions = const [],
  });
  final String id, name;
  final IcData icon;

  /// Its views in the island, the first being where the app opens.
  final List<String> panels;

  /// Its tool windows, for deep work.
  final List<String> windows;

  /// Row actions (ids in trayActions) that belong to it.
  final List<String> actions;
}

const apps = <AppDef>[
  AppDef(
    'home',
    'Home',
    I.home,
    panels: ['home', 'trayedit'],
    actions: ['home'],
  ),
  AppDef(
    'plan',
    'Plan',
    I.calendar,
    panels: ['planner', 'world'],
    windows: ['planner'],
    actions: ['planner', 'world'],
  ),
  AppDef(
    'notes',
    'Notes',
    I.sticky,
    panels: ['notes', 'quicknote'],
    windows: ['editor', 'notes'],
    actions: ['notes', 'quicknote', 'sticky', 'editor'],
  ),
  AppDef(
    'focus',
    'Focus',
    I.timer,
    panels: ['timer', 'prompter'],
    windows: ['teleprompter'],
    actions: ['timer', 'awake', 'prompter'],
  ),
  AppDef(
    'media',
    'Media',
    I.wave,
    panels: ['media'],
    windows: ['mini'],
    actions: ['media', 'volume', 'mic'],
  ),
  AppDef(
    'clipboard',
    'Clipboard',
    I.clip,
    panels: ['clipboard', 'snippets', 'shelf'],
    actions: ['clipboard', 'snippets', 'shelf'],
  ),
  AppDef(
    'windows',
    'Windows',
    I.snap,
    panels: ['windows'],
    actions: ['windows'],
  ),
];

/// Not apps: they reach or configure apps (CR/PLAN-apps.md).
const notchActions = ['launcher', 'manual'];

/// The app a panel belongs to, or null for Notch's own (search, shortcuts).
AppDef? appOfPanel(String panel) =>
    apps.where((a) => a.panels.contains(panel)).firstOrNull;
