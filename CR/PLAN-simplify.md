# 🧹 Plan: simpler, smoother, one look
rev: 2026-12-03 · agent twin: [AR/TODO.md](../AR/TODO.md) T-16, T-17

> **TL;DR** Your answers from 3 December, and what follows from them.
> First the lag (measured, then cut), then the menu, themes and forui, then profiles and the teleprompter.
> Each step ships alone and is tested before the next.

## What you decided (3 Dec)
| Topic | Decision |
|---|---|
| Island menu | **5 fixed + More**: Home, Up next, Launcher, Clipboard, Notes; the rest in a More grid. Later the use ranking from sessions can swap the five |
| Themes | **Night, Day, Graphite, Terminal, Warm studio**. Slate and Paper go. No theme draws a line along the island's edge |
| Teleprompter | **Remembers the last way**: in the expanded island, or in its own window. Editing always moves to the window |
| Profiles | Each of Home, Work, Vibe Coding carries **its home layout, notes folder, look and which features are on**. Bindings stay shared |
| UI kit | **Adopt forui** (MIT, desktop and touch, shadcn-inspired; Windows listed; v0.28.0 on pub.dev, 3 Dec) |
| Settings | **Basic first, then "Show advanced"** in each section |
| Lag | Felt in **switching panels** and **island open/close**; also slow first paint of views |

## Decided by the agent (no question needed)
| Topic | Rule |
|---|---|
| Loading | Anything that may take over 300 ms shows its state in place: a thin progress line at once, words after 1 s ("Reading 40 notes…"), an error with "Try again" if it fails. Never an empty view while waiting. Windows show a skeleton of their layout on first paint |
| States | Each surface with modes gets one small state type and one place that changes it (as the island's `PillMode` does). First: teleprompter `closed → island → window`, and each tool window `opening → ready → closing` |
| Caching | Cache only what is read often and costly to rebuild, with a size limit, dropped on sleep: open notes (exists), parsed Markdown of the open file, planner day lists. Nothing cached "just in case" |
| Themes | Built with the 3-tier method: one accent, one tinted grey ramp, 2–4 semantic colours; text 4.5:1, accents 3:1, checked in light and dark |

## Vertical edges (left and right)
Today a side-docked island stands up only while resting; peek and panels come out as the same wide landscape cards as on the top edge, with a horizontal menu under them (see `build/renders/dock_left_bezel_*`). On a side, the island becomes a **rail**: tall and narrow, reading from the edge inward.

| Part | Top and bottom edge | Left and right edge |
|---|---|---|
| Resting pill | wide, short | tall, narrow; **no turned text**: icons and stacked digits read upright |
| Peek | 420 wide bar | **120 × 420 column**: time stacked (16 / 00), date, timer ring, cover with play |
| Panel | 716 wide, up to 484 tall | **420 wide, up to 600 tall**, centred on the pin point, 40 px from each corner |
| Menu (5 + More) | row under the panel | **column beside the panel**, on the side away from the edge |
| Tooltips | above or below | **beside the control**, away from the edge (forui tooltips can anchor to a side) |
| Toasts | a bar | a card beside the pill, at most 300 wide |
| Home widgets | 4 columns | **2 columns**, same widgets in order |
| Lists (Up next, Clipboard, Notes, Launcher) | as now | as now, taller: they suit a rail best |
| Wide views (world map, lyrics, mixer) | full | **compact**: world clock as a list of cities, lyrics as the current line, mixer as one slider per app |
| Teleprompter | island or window | **always a window**: lines under 25 characters read badly |

Why: a side edge suits people with wide or several screens who want a launcher and glances without losing width. Lists fit a rail; grids and maps do not, so they fold to their compact form rather than overflowing sideways. Text never turns, because reading turned text costs more than the space it saves.

Done when every panel renders on all four edges and floating, with no overflow, and the tooltip test passes on each edge.

## Order
| # | Step | Done when |
|---|---|---|
| 1 | **Measure lag** in a release build with the recorder on; you switch panels and open the island for 2 minutes | report lists slow frames by panel |
| 2 | **Cut the cost**: rebuild only what changes when panels switch and the island grows; heavy panels build once and stay | no frame over 16 ms in the report for those two |
| 3 | **Menu**: 5 fixed + More grid | renders and the tooltip test pass |
| 4 | **forui** brought in; house controls (buttons, switches, tiles, tooltips) map onto it one by one | every view renders in all themes |
| 5 | **Themes**: Graphite, Terminal, Warm studio; Slate and Paper removed (saved ones fall back to Night) | contrast test passes |
| 6 | **Settings**: Basic and Advanced | every setting still reachable |
| 7 | **Profiles** carry layout, folder, look and features | switching profile changes all four |
| 8 | **Teleprompter** in the island or a window, remembered; loading states everywhere listed above | state test, renders |
| 6-8 | ✅ built 10 Dec (loading states still to do) | |
| 9 | ✅ built 10 Dec: **Rail on vertical edges** (table above) | renders on every edge, no overflow, tooltip test per edge |

## Risks
- forui is pre-1.0 (0.28.0): its API can change between versions; pin the version.
- forui adds memory and code size; measured against the 95 MB budget after step 4.
- Removing Slate and Paper changes the look for anyone using them.
