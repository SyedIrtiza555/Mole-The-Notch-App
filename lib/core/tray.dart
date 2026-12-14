import 'app.dart';
import 'icons.dart';

/// One control a person can put in the peek tray.
class TrayAction {
  const TrayAction(
    this.id,
    this.icon,
    this.label,
    this.run, {
    this.on,
    this.step,
    this.module = '',
  });
  final String id;
  final IcData Function(App a) icon;
  final String Function(App a) label;
  final void Function(App a) run;
  final bool Function(App a)? on;

  /// Scrolling over the control, +1 or -1.
  final void Function(App a, int d)? step;

  /// Hidden while this module is off.
  final String module;
}

TrayAction _panel(String id, IcData icon, String label, {String? module}) =>
    TrayAction(
      id,
      (_) => icon,
      (_) => label,
      (a) => a.openPanel(id),
      module: module ?? id,
    );

final trayActions = <TrayAction>[
  _panel('home', I.home, 'Home', module: ''),
  TrayAction(
    'volume',
    (a) => a.audio.muted ? I.volumeOff : I.volume,
    (a) => a.audio.muted ? 'Unmute' : 'Mute, scroll for volume',
    (a) => a.audio.toggleMute(),
    step: (a, d) => a.audio.setVolume((a.audio.volume + d * .02).clamp(0, 1)),
  ),
  TrayAction(
    'mic',
    (a) => a.audio.micMuted ? I.micOff : I.mic,
    (a) => a.audio.micMuted ? 'Unmute microphone' : 'Mute microphone',
    (a) => a.audio.toggleMic(),
    on: (a) => a.audio.micMuted,
  ),
  TrayAction(
    'awake',
    (_) => I.cup,
    (_) => 'Keep awake',
    (a) => a.timer.setKeepAwake(!a.timer.keepAwake),
    on: (a) => a.timer.keepAwake,
    module: 'timer',
  ),
  TrayAction('sticky', (_) => I.note, (_) => 'New sticky', (a) {
    a.pill.collapse();
    a.notes.newSticky();
  }, module: 'notes'),
  _panel('quicknote', I.edit, 'Quick note', module: 'notes'),
  TrayAction('editor', (_) => I.note, (_) => 'Notes editor', (a) {
    a.pill.collapse();
    a.openEditor();
  }),
  _panel('clipboard', I.clip, 'Clipboard'),
  _panel('windows', I.snap, 'Window controls'),
  _panel('launcher', I.search, 'Search'),
  _panel('shelf', I.shelf, 'File shelf'),
  _panel('timer', I.timer, 'Focus'),
  _panel('world', I.globe, 'Time zones'),
  TrayAction('prompter', (_) => I.prompter, (_) => 'Teleprompter',
      (a) => a.openPrompter()),
  _panel('snippets', I.snippet, 'Snippets'),
  _panel('planner', I.calendar, 'Up next'),
  _panel('media', I.wave, 'Now playing'),
  _panel('notes', I.sticky, 'Notes and stickies'),
  _panel('manual', I.keys, 'Shortcuts', module: ''),
];

const defaultTray = [
  'home', 'planner', 'launcher', 'clipboard', 'notes', 'volume', 'mic', //
];
const maxTray = 8;
