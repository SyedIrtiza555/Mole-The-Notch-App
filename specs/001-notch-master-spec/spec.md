---
title: "Notch App V1: Feature Specification"
type: 📄 note
tags: [notch, spec, windows]
status: 🟢 active
---

# Feature Specification: Notch App V1 (Windows 11)

**Focus**: a **reactive**, **low-resource** top-edge island plus a mouse and keyboard input engine.
**Pre-rescope version**: `docs/archive/2026-11-29-pre-rescope/`.

## User stories

1. **Island (P1)**: The pill rests at the top centre. Clicks and flicks pass through it; a short dwell peeks; a click expands. It never takes focus except for text entry.
2. **Input engine (P1)**: Chords, rockers, gestures, edge scrolling, corner dwell and a Caps Lock layer run actions with no perceptible delay to normal input.
3. **Cards (P1)**: Launcher, clipboard and snippets, window controller, and a reference manual open from the keyboard and close with `Esc`, restoring focus.
4. **Everyday tools (P2)**: Media, volume and app mixer, mic mute, timers, keep-awake, system stats, file shelf.
5. **Calibration (P2)**: Thresholds are adjustable, clamped, and stored locally.

### Edge cases

- **Right-button drag**: hold still past the release timeout, or hold a keyboard modifier, for the native drag.
- **Fullscreen apps**: mouse features, edges and corners are suspended; the keyboard layer stays.
- **Elevated windows**: Windows withholds input from non-elevated hooks; the app does not auto-elevate.
- **Lock or desktop switch**: all held input state resets.
- **Uneven monitors**: only edges and corners with no adjoining monitor are active.
- **Power loss**: an interrupted save restores the newest valid backup.
- **Oversized clips**: text over 256 KB is not recorded.

## Requirements

### Shell
- **FR-001** Pill at the top centre of the primary monitor, animating at native refresh.
- **FR-002** Every pixel outside the visible pill, and the whole collapsed pill, passes clicks to windows below.
- **FR-003** No focus theft; keyboard focus only for text entry, restored on `Esc`.
- **FR-004** Dwell gate on hover; inert during native window drags.
- **FR-005** The pill shows one thing, the most pressing: counting, then playing, then rest.
- **FR-006** Disabled modules hold no timers, listeners or retained state.
- **FR-007** `Ctrl+Alt+K` opens the launcher.
- **FR-008** Optional exclusion from screen capture.
- **FR-039** V2 look: matte shell with concave ears, smoke panels, black wells, dense glass only on floating trays, icon actions with names on hover, five accents.
- **FR-040** Two urgency levels. Ambient toasts leave after 4 s; actionable (coral) ones stay until settled, survive panels, and pause while pointed at.
- **FR-041** Two motions: 220 ms spring to open, 150 ms ease-out to close, reversible midway, instant when Windows animations are off.
- **FR-042** A peek tray of up to 8 chosen actions; scrolling adjusts volume and time. The gap between bezel and tray passes clicks.
- **FR-043** Now playing shows the cover, position and seeking where the player allows it; positions are derived, never polled.
- **FR-044** The palette converts units offline, shows the answer as a ruler, and runs results with Alt and a number.
- **FR-045** Planner: tasks, habits, events, out of office, focus time and notes; day, several days, week, month and year; typed quick add; drag to move, resize or schedule; repeats and streaks.
- **FR-046** Reminders are coral, can be snoozed, and use one timer that survives sleep and clock changes.
- **FR-047** Up next shows the next three things, a countdown and the window launcher.

### V2 boards: widgets to calendars

- **FR-048** Home shows editable widgets on a 4-column grid in named layouts. Editing works on a copy with undo, cancel and reset; tiles never overlap.
- **FR-049** A layout opens by itself for hours, Wi-Fi, a word in an event, a running focus timer, or travel. A choice made by hand holds for 30 minutes; after that rules apply again.
- **FR-050** Now playing has shuffle, repeat, a mixer, a sleep timer, a mini player and timed lyrics.
- **FR-051** A focus dial sets 5 to 60 min (120 by scroll), shows the next event with Join, and plays rain, brown noise or cafe sound made on this PC.
- **FR-052** A world clock with a day and night map, a 24-hour slider and 38 cities; up to 5 are pinned and one can sit in the resting pill.
- **FR-053** The palette has four row sizes, `Alt` + number, `Ctrl + K` actions, unit and currency answers. Currency shows how old a rate is and works offline.
- **FR-054** Clipboard keeps text, links, colours, code, files and pictures (30 pictures) in a mosaic with filters.
- **FR-055** The shelf compresses, converts, zips, locks (AES-256), merges, splits, resizes, rotates, cleans location, reads text, renames, moves, prints, emails and recycles. New files never replace old ones.
- **FR-056** Windows snap to 8 layouts with a preview on the desktop.
- **FR-057** Extensions are JSON packs of data only. They cannot start programs or open local files, and are off until chosen.
- **FR-058** A borderless teleprompter scrolls by words a minute and is hidden from screen sharing until that is turned off.
- **FR-059** Calendars come from `.ics` files, links, Google or Outlook, all read only; local ones export as `.ics`.
- **FR-060** *Deferred 2026-12-01.* An optional account that syncs notes, plans, settings and pinned files. A draft is kept at git tag `cloud-draft`.
- **FR-061** Nothing goes online unless that feature was turned on or set up. Calendar sign-in tokens are sealed by Windows.

### Placement, skins and settings

- **FR-062** The island docks to the top, bottom, left or right edge, or floats. 40 px at each end of an edge stays free: corners belong to hot corners (FR-026).
- **FR-063** `Alt` + drag moves it; letting go within 56 px of an edge docks, elsewhere floats. A screen can be fixed, the main one, or the active window's.
- **FR-064** Five skins (Bezel, Slate, Glass, Paper, Outline), any accent, Windows accent, light and dark following, motion, glow and sizes. Text keeps 4.5:1 and accents 3:1 in every skin.
- **FR-065** A Settings window covers every setting, finds them by name, undoes 40 steps, and imports or saves themes, bindings and backups.
- **FR-066** Bindings are recorded by doing them once, warn about clashes, can be switched off without being lost, and can differ for each program.
- **FR-067** Setup is four short screens at the first start; it can be skipped and replayed.

### Tasks and events

- **FR-068** Lists in folders, sections, nested tags, saved filters and smart lists (Today, Tomorrow, Next 7 days, Inbox, All, Completed, Won't do, Trash).
- **FR-069** Tasks have notes, check items, subtasks to five levels, four priorities, tags, links, places, files, several reminders, days or times, and planned focus.
- **FR-070** Repeats follow RRULE: by date or by completion, with ends and exceptions; a change can apply to one, the following or all.
- **FR-071** List, board and timeline views; group, sort, batch edit, templates, undo, trash for 30 days.
- **FR-072** Calendar agenda, day, days, week, month and year with drag; an Eisenhower matrix; habits with targets, streaks and a log; countdowns; focus records with goals; statistics and a text summary.
- **FR-073** Typed quick add reads dates, times, ranges, repeats, reminders, `!priority`, `#tag` and `~list/section`.
- **FR-074** Editing the action tray: right-click the tray under the peek bar, or hold a key for half a second, to edit it in place. A drawer below lists every action by group; drag one in (a gap opens where it lands), drag between keys to reorder, drag off or press the badge to remove. Up to eight keys, counted as you go; one icon puts the set back as it came. Each profile keeps its own set. Keyboard: arrows move focus, Space picks up, arrows move, Enter drops, Delete removes. The Settings list stays as a second way.
- **FR-009** Portable atomic JSON storage with 3 backups.

### Everyday tools
- **FR-010** Now Playing with transport controls.
- **FR-011** Master volume HUD, per-app volume and mute, mic mute.
- **FR-012** Clipboard history (text and file paths), search, pinning, secret exclusion, 500 unpinned maximum.
- **FR-013** Snippets with `{date}`, `{time}`, `{clipboard}` placeholders, pasted into the previous app.
- **FR-014** File shelf: drop in, drag out, persistent references.
- **FR-015** Countdown/Pomodoro, stopwatch, keep-awake.
- **FR-016** Battery and Caps Lock HUDs; CPU/RAM stats polled only while visible.

### Notes and stickies (V2, first slice)
- **FR-034** Notes in foldable groups, searchable, reorderable by dragging, in their own window with a sidebar that folds to a strip.
- **FR-035** Any note can sit on the desktop as a sticky: a thin bar, drag with snapping, resize, fold, recolour, tick, edit in place.
- **FR-036** A pinned sticky stays on top (`F12` while it has focus); others behave as ordinary windows and never take focus when moved.
- **FR-037** Soft Pop and Playful Pastel palettes switch every sticky at once; arrangements are free, grid, right edge and stack; fold all; hide all. At most 12 stickies.
- **FR-038** Stickies and tool windows follow the screen-capture exclusion setting.

### Input engine
- **FR-017** One hook thread; primary-button input passes through unless an anchor is held; no blocking work in callbacks.
- **FR-018** Rockers: hold one button, tap the other.
- **FR-019** Clutch-wheel: anchor + wheel; the anchor's native click is suppressed.
- **FR-020** The anchor's click is replayed if no chord or gesture happened.
- **FR-021** Movement resolves to U/D/L/R by dominant axis beyond a threshold.
- **FR-022** Clockwise and counter-clockwise circles; any chord aborts the gesture.
- **FR-023** A configurable trigger-to-action table.
- **FR-024** Per-monitor exposed edge zones of 1–2 px.
- **FR-025** Continuous scroll (no debounce) and stepped scroll (cooldown).
- **FR-026** Corner dwell without a click.
- **FR-027** The window class under the cursor routes chords (taskbar, caption, elsewhere) without focus change.
- **FR-028** Caps Lock: tap toggles, hold + key is a layer, solo hold opens the manual.

### Cards and calibration
- **FR-029** Launcher: apps, calculator, web search, URLs, system commands.
- **FR-030** Window controller: pin, centre, ghost, snap, minimise, close, end process. End process needs confirmation and refuses system processes; ghost and pin are undone on exit.
- **FR-031** Reference manual generated from the live table.
- **FR-032** All thresholds clamped to safe bounds.
- **FR-033** Configuration stored separately from the engine.

## Success criteria

- **SC-001** Idle: `< 0.2%` CPU, `< 95 MB` working set.
- **SC-002** Hook callback `< 1 ms` at p99.
- **SC-003** Hotkey to visible card `< 100 ms`.
- **SC-004** 0 expansions from fast flicks across the pill.
- **SC-005** Passive interactions never change the foreground window.
- **SC-006** Clipboard search over 500 entries `< 5 ms`.
- **SC-007** Concealed clips never stored; 0 outbound network calls until a person turns on or sets up an online feature.

## Deferred

Lyrics, audio spectrum, volume boost, DDC/CI, OCR, image clips, shake-to-shelf, zip, screenshot pin, teleprompter, mirror, calendar, DND, Bluetooth battery, AI and agents, Android, LAN bridge.

## Distill
- **Overwatch**: What V1 does and how it is judged.
- **Input**: Windows 11 22H2+.
- **Processing & Cost**: Event-driven; no idle polling.
- **Output & Goal**: A responsive island that stays out of the way.
