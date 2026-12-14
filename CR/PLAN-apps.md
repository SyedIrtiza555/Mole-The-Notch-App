# 🧩 Plan: apps, actions and widgets
rev: 2026-12-03 · agent twin: [AR/TODO.md](../AR/TODO.md) T-18

> **TL;DR** Everything in Notch becomes one of three things: an **app** (works in every view of the island and in a window), an **action** (one tap, always inside an app), or a **widget** (shows only in the island).
> Seven apps, each the parent of its own collections and items: Profile › App › Collection › Item › Detail.
> Apps open in the island first; "Open" moves the same place to a window for deep work.

## The three kinds (owner, 3 Dec)
| Kind | Lives in | Rule | Example |
|---|---|---|---|
| **App** | resting pill, peek, open island, its own window | same parent-to-child path in every view | Plan: Up next in the island, Planner in a window |
| **Action** | inside one app; can be put on the row under the island | does one thing and is done; no view of its own | Mute microphone (Media), Keep awake (Focus), New sticky (Notes) |
| **Widget** | the island only (pill, peek, Home grid) | a glance; never a window | Clock, Battery, Memory, World clock |

## The seven apps
| App | Pill (resting) | Peek | Open island | Window | Owns (parent › child) |
|---|---|---|---|---|---|
| **Home** | live status | clock, row | layout grid of widgets | **to build**: layout editor | layouts › widgets |
| **Plan** | next event countdown | next item | Up next | Planner ✓ | lists › sections › tasks › subtasks; habits; calendars |
| **Notes** | — | — | Notes, Quick note | Notes editor ✓ | profiles › folders › files › stickies |
| **Focus** | timer ring | timer, +5 | Focus panel | **to build** (today: teleprompter, focus stats in Planner) | sessions › blocks; scripts (teleprompter) |
| **Media** | playing bars | track, controls | Now playing | Mini player ✓ | players › tracks; mixer › apps |
| **Clipboard** | — | — | Clipboard, Snippets, Shelf | **to build**: history manager | history › clips; snippets; shelf › files |
| **Windows** | — | — | Window controls | **to build**: snap layout editor | layouts › zones; per-program rules |

Not apps: **Search** (the palette, reaches every app), **Settings**, **Extensions**, **Shortcuts** (they configure apps, they are not used as one).

## Actions, by owning app
| App | Actions |
|---|---|
| Media | Mute or set volume, Mute microphone, Play/pause, Next, Previous |
| Focus | Start focus, Add 5 minutes, Keep awake, Start teleprompter |
| Notes | New sticky, New note, Quick note, Put file on desktop |
| Plan | Quick add, Today, Start focus on a task |
| Clipboard | Paste snippet, Clear history, Add to shelf |
| Windows | Pin, Ghost, Centre, Snap, Minimise, End process |
| (system) | Lock PC, Open Settings, Quit |

## Widgets (island only)
Clock, World clock, Battery, Memory, CPU, Leave by, Banner, Habit ring, Sessions today, Mixer strip, Next event. World clock stops being a panel and becomes a widget plus a time-zone view inside Plan.

## What changes for the person
- **All panels** becomes **Apps**: seven tiles; each opens its app in the island.
- The row under the island takes **apps and actions** (as today), grouped by app in its editor.
- Inside an app, its own actions sit in its header; the same action anywhere in Notch is the same button.
- Each app shows its children in one consistent order: collection list › items › detail, in the island and in the window.

## Data model
- `AppDef { id, name, icon, views {pill, peek, island, window}, actions[], widgets[], children }`, declared as data (like extensions), so a new app gets its tile, row entries and Settings switch without new UI code.
- Each existing panel and window is registered under its app; nothing is deleted, ids stay, saved rows and bindings keep working.

## Order
| # | Step | Done when |
|---|---|---|
| 1 | `AppDef` registry with the 7 apps, their actions and widgets; All panels → Apps grid | every old panel reachable from its app |
| 2 | Row editor groups by app; actions carry their app | tests, renders |
| 3 | World clock → widget + Plan view | no panel left without an app |
| 4 | Missing windows: Clipboard history, Focus, Windows layouts, Home layout editor | each app has all four views |
| 5 | Same parent-to-child order in island and window per app | renders per app, both views |

## Risks
- Step 4 adds four windows; each costs memory while open (sleeping features plan covers giving it back).
