---
title: "Plan: Stickies format and anything-on-the-desktop"
type: 🧭 protocol
tags: [notes, stickies, planner, files]
status: 🟡 draft
---
# 🗒️ Plan: Stickies format, and anything as a desktop sticky
rev: 2026-12-10 · agent twin: [AR/TODO.md](../AR/TODO.md) T-23

> **TL;DR** Notes speak the open **Stickies** format (stickies.live, a JSON Canvas superset): a **Board** view, **copy/paste**, **import/export** (`.canvas`, `.stickies.json`).
> **Any text file**, any **planner task or event** can be stuck to the desktop. File stickies are live and two-way; planner stickies are a live link.
> No new packages. One native change: a second launch hands its arguments to the running Notch.

## Owner decisions (10 Dec)
| Question | Answer |
|---|---|
| What Stickies adds | Board view + copy/paste + import/export |
| Any text file | **live, two-way** (like editor-file stickies today) |
| Where to stick a file from | drop on island (Shelf action), Explorer right-click, launcher |
| Planner task/event | **live link**: tick completes, edits flow back, deleted task drops the sticky |

## Steps
| # | Step | Files |
|---|---|---|
| 1 | `Note.state` (open/progress/done) and `Note.item` (planner id); `file` may be an absolute path | lib/modules/notes_doc.dart |
| 2 | Stickies codec: notes ⇄ Stickies 0.1 document; colour map; Notch fields under `ext.notch` | lib/modules/stickies_format.dart + test |
| 3 | Any-file stickies: read/write on disk, watch the folder, text types only, 1 MB cap | lib/modules/notes.dart, lib/core/app_windows.dart |
| 4 | Entry points: Shelf action **Stick**, launcher **Stick a file…** / typed path, Explorer verb (Settings switch writes HKCU) + `--sticky <path>` forwarded by WM_COPYDATA | shelf.dart, launcher.dart, main.cpp, flutter_window.cpp |
| 5 | Planner stickies: text built from the item, tick → `tick`, title/notes edits → `set`, follows planner changes | lib/core/app_stickies.dart |
| 6 | Notes window: **Board** view, **Copy as Stickies**, **Paste Stickies**, **Export**, **Import** | lib/notes_window.dart |

## Colour map
| Notch hue | Stickies `colorName` |
|---|---|
| Yellow | yellow |
| Peach | yellow (hue kept in `ext.notch.hue`) |
| Pink | pink |
| Lilac | purple |
| Sky | blue |
| Mint | green |

## Limits
- At most 12 stickies on the desktop (unchanged).
- A file sticky shows files up to 1 MB with a text extension; others are refused with a toast.
- Planner sticky: the second line (when) is display only; edits to it are ignored. Checklists are not shown.
- Explorer verb sits under **Show more options** on Windows 11 (classic menu).

---
**Overwatch:** How Notch adopts the Stickies format and pins files and planner items to the desktop.
**Input:** Owner answers above; existing NotesModule, PlannerModule, Shelf, launcher.
**Processing & Cost:** Dart only, plus one native arg hand-off; folder watches only while a file sticky exists.
**Output & Goal:** Notes that travel to Obsidian/Notion and back; one desktop for notes, files and tasks.
