---
title: "Notch: handoff for the next agent"
type: 🧭 protocol
tags: [notch, agents, handoff, flutter, windows]
status: 🟢 active
---

# Notch: handoff for the next agent

Notch is a **local-first** Windows 11 island: launcher, clipboard, shelf, planner, notes, focus, media, widgets, and a mouse and Caps Lock **input engine**. Flutter draws it; C++ in `windows/runner` talks to Windows.

## Hard rules

- **Never capture the owner's desktop** and never send test input to it. Render headlessly (see *Check*). An earlier capture exposed a sign-in code.
- **Never name the tool** that inspired the mouse features, in code, docs or chat.
- **No passwords, API keys or tokens** typed, asked for, or committed. No accounts created for the owner.
- **Do not stop** a running `notch_app.exe` or other programs. Build in a copy, or wait.
- **No new download** (fonts, packages, tools) without permission.
- **Never push automatically.** Only push when the owner explicitly asks. Commit on a branch, with a plain message. End messages with the attribution line your session gives you.
- **Nothing goes online** unless that feature was turned on (`Net`, `config.online`).
- Use **one state owner**: the island. Tool windows send `op` maps and never write files.
- **Corners belong to hot corners.** The island docks to edges or floats, and leaves 40 px free.

## State on 2026-12-01

Newer state is in `AR/STATE.md`; this section is kept as the last snapshot before CR/AR.

- **Branch** `settings-tasks`, not merged into `main`. `main` is the last state with the cloud; tag **`cloud-draft`** marks it.
- **All** Dart tests (404 on 2026-12-12) and all native tests pass; `dart analyze` is clean.
- Release build at rest: **82–84 MB** working set (Night and Day), **0–0.6%** of one core. The limit is 95 MB.
- Planner window open: 155 MB; Settings open: 141 MB. Each tool window is a second Flutter engine, and about 45–60 MB stays until Notch restarts.

## Map

| Where | What |
|---|---|
| `lib/main.dart` | two entry points: `main` (island) and `windowMain` (tool windows) |
| `lib/core/app.dart` | wires modules and state; its parts `app_windows.dart` (tool windows, notes editor), `app_settings.dart` (Settings, Setup, backup), `app_events.dart` (native events, launcher) hold the methods as extensions |
| `lib/core/config.dart` | every setting, clamped; default bindings; names of triggers and actions |
| `lib/core/pill.dart`, `shell.dart` | island states and geometry on every edge; drawing |
| `lib/core/skin.dart`, `ui.dart` | five skins (`bezel` is Night, `glass` reads as Day); tokens `T.*` (getters, so **never `const`** around them) and shared controls |
| `lib/core/window_link.dart`, `window_host.dart` | both ends of a tool window |
| `lib/modules/plan_rule.dart` | days as integers, repeats (RRULE) |
| `lib/modules/plan_model.dart`, `planner_doc.dart` | items, lists, tags, habits, focus; `apply(op)`, `undoFor(op)` |
| `lib/modules/plan_query.dart`, `plan_parse.dart` | smart lists, groups, statistics; typed quick add |
| `lib/planner/` | planner window views; `ctx.dart` is the shared context |
| `lib/modules/workspace.dart`, `markdown.dart`, `lib/editor_window.dart` | notes editor: profile folders in Documents, live Markdown, the window |
| `lib/tray_panel.dart` | editing the action tray |
| `lib/settings_window.dart`, `lib/settings/`, `setup_window.dart` | Settings, Bindings and recorder, setup |
| `lib/*_panel.dart`, `lib/*_window.dart` | island panels and other windows |
| `windows/runner/native/` | hooks, gestures, dock geometry, stickies, media, files |
| `windows/runner/flutter_window.cpp`, `tool_window.cpp`, `file_calls.cpp` | the native side of the bridge |
| `test/`, `windows/native_test/` | tests |
| `tool/` | `render_test.dart` (pictures), `live_check.py` (real build, throwaway data) |
| `AR/`, `CR/` | current state, todos, unknowns and plans (agent and human twins); start at `AR/README.md` |
| `specs/001-notch-master-spec/` | FR list, data model, native bridge contract, tasks (history; new plans go in `CR/PLAN-*.md`) |
| `reports/`, `research_notes/` | task and event feature research |

Design boards: <https://claude.ai/artifact/JM8AjBHhdWRQ51uPvp6H4N>. The **Placement** board still shows corners and the **Appearance** board shows four skins; FR-062 and FR-064 are newer.

## Check

```powershell
dart analyze lib test
```
```powershell
flutter test
```
```powershell
windows\native_test\run.cmd
```
```powershell
flutter test --update-goldens tool/render_test.dart
```
```powershell
flutter build windows --release
```
```powershell
python tool/live_check.py plain 0
```

- **Renders** land in `build/renders`; look at them after any visual change, in **Paper** and **Outline** too.
- Memory on the owner's PC is tight: analysis can take minutes. Run one heavy command at a time.
- Widgets in tests draw text with a wide stand-in font. If it overflows there, make the layout flexible.
- `live_check.py` opens a real window for about 20 seconds with every hook off. It exits if Notch is already running.

## Conventions

- Plain words in the interface. **Icons** for actions and view switches, words for warnings and values. No em dashes.
- **Two** urgency levels: coral waits for the person, everything else leaves by itself. **Two** motions: 220 ms spring, 150 ms ease-out; both scale by `T.pace`.
- New colour: add a token to `Skin`, with a value for all five. `settings_test.dart` checks contrast.
- Text on something that is dark in every skin uses `T.light`; shadows use `T.shade`.
- New setting: field, `fromJson` clamp and `toJson` in `config.dart`; a row and an `_index` entry in `settings_window.dart`.
- New planner change: an `op` in `PlannerDoc.apply`, its opposite in `undoFor`, and a test.
- New tool window: a `_host(...)` in `App`, a case in `windowMain`.
- Saving is debounced and atomic with three backups; a hand-edited file must never stop the start.
- **The island window is clipped** to the rectangles `PillController.settle` sends; anything drawn outside them is cut. While the pointer is on the island the region is a full-width band with `tipRoom` above and below, so tooltips fit. Draw nothing (popups, menus, badges) outside that band; `shell_test.dart` hovers every tooltip on the island and fails if one leaves the region. Add new island modes to that test's list.

## Decisions

| Date | Decision | Reason | Approved by |
|---|---|---|---|
| 2026-11-30 | Matte black shell, glass only on floating trays (replaced 2026-12-02) | readable over any wallpaper | owner |
| 2026-11-30 | Extensions are JSON data, no code | safety | owner |
| 2026-11-30 | Long tasks get their own window | the island keeps glances | owner |
| 2026-12-01 | Every edge or floating, never corners | corners are hot corners | owner |
| 2026-12-01 | Five skins: Bezel, Slate, Glass, Paper, Outline (Outline removed 2026-12-03) | unique but conventional | owner asked for five; names and looks chosen by agent |
| 2026-12-01 | No cloud for now; code kept at `cloud-draft` | build it later | owner |
| 2026-12-01 | Google and Outlook calendars stay read only | enough for now | owner |
| 2026-12-01 | Local calendars became lists | one place for grouping | agent |
| 2026-12-01 | Today holds what is due or overdue; past events are never overdue | events pass by themselves | agent |
| 2026-12-01 | A repeating task shows only its next turn in lists | short lists | agent |
| 2026-12-01 | Trash empties after 30 days | no growth | agent |
| 2026-12-01 | Skipping a habit day keeps its streak | a skip is a choice | agent |
| 2026-12-01 | Bindings live inside Settings, not in a window of their own | one window, less memory | agent |
| 2026-12-01 | Alt + drag moves the island | a plain drag belongs to its content | agent |
| 2026-12-01 | A stopwatch counts as focus only when it is for a task | plain timing is not focus | agent |
| 2026-12-02 | Soft solid look in light and dark, blue accent `#2563EB`, no blur; skins Night (was Bezel), Day (was Glass), Slate, Paper, Outline; panels 716 wide | owner's picture; Windows cannot blur part of a window | owner |
| 2026-12-02 | Notes editor first release: Markdown only; other formats as coloured text | smaller first release | owner |
| 2026-12-02 | No scripting inside Notch; agents propose `<name>.proposed<ext>` files shown as cards | keeps extensions data only | owner |
| 2026-12-02 | Old notes move into the profile folder as `.md`, no backup; 20 recent files cached | one place for notes | owner |
| 2026-12-02 | Caveat bundled, folder `Notchy App - Profiles`, Office opens in its apps, PDF export as pictures | defaults accepted | owner |

| 2026-12-03 | Skins: Night, Graphite, Terminal, Day, Warm studio; Outline, Slate and Paper removed (saved ones map to Night, Graphite, Warm studio) | owner's picks | owner |
| 2026-12-03 | A tray icon beside the clock: click opens Home; menu Open, Settings, Quit. Quitting is only from there or the palette | closing windows must not end the app | owner |
| 2026-12-03 | Default bindings are a few per kind (chords, gestures, left edge, top-left corner, Caps hold); the person records the rest | simpler start | owner |
| 2026-12-03 | The island Settings panel is gone; Settings opens its window | simpler | owner |
| 2026-12-03 | Calendars are added only from the planner | one place | owner |
| 2026-12-03 | Starting profiles and home layouts: Home, Work, Vibe Coding | simpler | owner |
| 2026-12-03 | One row under the island in every state: your actions, then All panels (More); it never moves sideways | owner: positions kept changing | owner |
| 2026-12-03 | Three kinds: apps (every view: pill, peek, open island, window), actions (one tap, inside an app), widgets (island only). Seven apps: Home, Plan, Notes, Focus, Media, Clipboard, Windows; Profile > App > Collection > Item > Detail; island first, then window (CR/PLAN-apps.md) | one hierarchy for everything | owner |
| 2026-12-03 | On a side edge the island is a rail: upright text only, 120-wide peek column, 420-wide panels, menu as a column, 2-column Home, compact wide views, teleprompter in a window (CR/PLAN-simplify.md) | lists fit a rail, turned text reads badly | agent, owner asked for it |

Change an **owner** decision only with the owner's yes.

## Left to do

1. **Hand check (T023)**: Alt-drag docking, hiding in full screen, two screens, the recorder, per-program bindings. These need a person at the PC.
2. **Calendar accounts (T020)**: the owner registers apps and writes `calendar-keys.json`; only local stand-ins were tried.
3. **Shortcuts group** on the Bindings board: key combinations other than Caps Lock are not recorded; only `Ctrl + Alt + K` exists.
4. **Boards**: redraw Placement and Appearance; draw the planner's new views.
5. **Memory after a window closes**: 25–60 MB stays with the engine.
6. **Not planned yet**: cloud, two-way calendar sync, per-task time zones, a second time-zone column, sharing and comments, holiday and lunar calendars, printing plans, desktop widgets outside the notch.

## Distill
- **Overwatch**: What Notch is, its rules, its code map, how to check it, what was decided and what is left.
- **Input**: Windows 11, Flutter 3.44+, Visual Studio 2022 Build Tools, Python 3 for `live_check.py`.
- **Processing & Cost**: Read once, about 150 lines; every check runs locally.
- **Output & Goal**: The next agent can change one part safely without reading the rest.
