---
title: "Notch App V1: Data Model"
type: 🟣 reference
tags: [notch, data]
status: 🟢 active
---

# Data Model

Location order: `NOTCH_DATA_DIR`, then `notch-data` beside the executable, then `%LOCALAPPDATA%\NotchApp`.
(`data` beside the executable belongs to Flutter.)

## Pill modes
`collapsed`, `peek`, `toast`, `expanded`.

## AppConfig (`config.json`)
- `disabledModules`: List<String>
- `hideFromCapture`: bool (false)
- `bindings`: Map<trigger, action>; overrides defaults, empty string disables
- `off`: bindings switched off but remembered; `profiles`: program → trigger → action
- `skin` (bezel, slate, glass, paper, outline), `accent` 0–4, `custom` (RGB, 0 none), `winAccent`, `followTheme`, `motion` (springy, quick, off), `glow` 0–100
- `dock` (top, bottom, left, right, float), `along`, `fx`, `fy` 0–1, `monitor` (primary, follow, or a number), `pillW` 96–260, `pillH` 22–48, `radius` 4–24, `hideFull`
- `quiet`, `noMenu`, `noPill`: messages and features left out; `setupDone`
- `excludedApps`: List<String> (mouse engine off)
- `clipboardExcludedApps`: List<String>
- `tuning`: Tuning

## Tuning

| Field | Min | Max | Default |
|---|---|---|---|
| `gesturePx` | 10 | 200 | 30 |
| `anchorReleaseMs` | 300 | 2000 | 700 |
| `steppedCooldownMs` | 100 | 1000 | 250 |
| `cornerDwellMs` | 150 | 2000 | 350 |
| `hoverDwellMs` | 40 | 1000 | 120 |
| `capsLongMs` | 600 | 3000 | 1200 |
| `edgePx` | 1 | 2 | 2 |

Feature switches: `gestures`, `chords`, `edges`, `corners`, `capsLayer` (bool, true).

## ClipEntry (`clipboard.json`)
`text` (non-empty, at most 256 KB), `sourceExe`, `at` (ms), `pinned` (bool). Maximum 500 unpinned; duplicates move to the front.

## Snippet (`snippets.json`)
`title` (non-empty), `body` (non-empty).

## ShelfItem (`shelf.json`)
`path` (unique). Files are referenced, never copied or deleted.

## Notes (`notes.json`)

| Field | Rule |
|---|---|
| `notes[].id` | unique text |
| `notes[].text` | first line is the title; `☐ ` / `☑ ` lines are checks |
| `notes[].group` | one of `groups`, else the first |
| `notes[].color` | 0–5 on the desktop, -1 off it; `hue` keeps the last colour |
| `notes[].x`, `y` | physical pixels |
| `notes[].w`, `h` | logical, 140–900 and 80–1200 |
| `notes[].folded`, `top`, `z` | sticky state and order |
| `groups`, `shut` | order, and which are folded |
| `palette`, `mode`, `hidden` | shared sticky state |

## Planner (`planner.json`)

| Field | Rule |
|---|---|
| `items[].kind` | task, habit, event, ooo, focus, note, countdown |
| `items[].day` | days since 1970-01-01, or null in the tray |
| `items[].start`, `len` | minutes; null start is all day; length 15–1440 |
| `items[].rule` | RRULE-like repeat; see `plan_rule.dart` |
| `items[].bells` | up to 5, minutes before |
| `items[].list`, `section`, `parent`, `tags`, `priority` 0–3 | where it belongs; five levels deep |
| `items[].desc`, `checks`, `files`, `pomos`, `days`, `order`, `pinned` | content and shape |
| `items[].doneAt`, `wont`, `trashed` | how it ended; trash is kept 30 days |
| `items[].habit`, `count` | habit plan and log; countdown type and style |
| `items[].done` | the days it was ticked |

`lists[]` with `sections`, `folders[]`, `tags[]`, `filters[]`, `templates[]`, `focus[]` records and `prefs` are beside `items`. Every change is an `apply(op)` map, and `undoFor(op)` gives its opposite.

Also `items[].url` (web addresses only), `place`, `cal`; `cals[]` with `kind` file, link, google or outlook (local ones became lists); `hidden` built-in calendars.

## Widgets (`widgets.json`)
`layouts[]`: `id`, `name`, `icon`, `tint` 0–4, `rules[]` (`hours`, `wifi`, `event`, `focus`, `away`), `items[]` (`k`, `x`, `y`, `w`, `h`, `a`) on 4 columns by 6 rows. `current` layout.

## Other files

| File | Holds |
|---|---|
| `world.json` | pinned cities, selected city, home zone |
| `rates.json` | last rates, when, pins, recent, one reading a day for 60 days |
| `teleprompter.json` | text, words a minute, size, options |
| `extensions\*.json` | packs, at most 60 of 512 kB |
| `clips\*.png` | copied pictures, at most 30 |
| `calendars.bin` | calendar sign-in tokens, sealed by Windows for this user |
| `calendar-keys.json` | calendar app registrations, written by hand |

`config.json` also has `density` 0–3, `pillCity`, `online` (features allowed on the internet) and `extensions` (packs that are on).

## Distill
- **Overwatch**: Stored state and its limits.
- **Input**: None.
- **Processing & Cost**: Debounced atomic writes.
- **Output & Goal**: Human-readable local files.
