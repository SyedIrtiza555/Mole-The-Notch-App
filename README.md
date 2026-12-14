---
title: "Notch"
type: 🛠️ tool
tags: [notch, windows, flutter]
status: 🟡 draft
---

# Notch

A **dockable island** for Windows 11 with a launcher, clipboard history, file shelf, timers, audio controls, and **mouse and Caps Lock shortcuts**.

- **Open the launcher**: `Ctrl + Alt + K`
- **See every shortcut**: hold `Caps Lock` alone, or press `Caps Lock + /`
- **Right-drag natively**: hold the right button still for a moment, or hold `Ctrl`, `Shift` or `Alt`
- **Notes and stickies**: `Caps Lock + N`; drag a sticky by its thin bar, double-click the bar to fold, `F12` to keep it on top
- **Plan**: `Caps Lock + D` for what is next; type `Dentist fri 3pm`, or open the Planner window
- **Convert**: type `12 in to cm` or `50 usd to eur` in the launcher
- **Widgets**: Home; the pencil edits them, the sliders choose when a layout opens by itself
- **Files**: drop files on an action in the shelf, or right-click one for everything else
- **Windows**: Planner, Notes, Calendars, Teleprompter and Settings open from the launcher or Up next
- **Extensions**: put a pack in the `extensions` folder; see the packs that come with Notch for the shape
- **Move it**: hold `Alt` and drag; near an edge it docks, elsewhere it floats. Corners stay free for hot corners
- **Tasks**: in the Planner, type `Report tomorrow 3pm !high #work ~Home/Errands every week`
- **Change a shortcut**: Settings, Bindings, then **New binding** records it
- **Look**: five skins, any accent, in Settings
- **Data**: everything stays on this PC; Settings can back up and restore it
- **Quit**: Settings, or type `quit` in the launcher

Working on the code: [AGENTS.md](AGENTS.md). Build and test steps are in [quickstart](specs/001-notch-master-spec/quickstart.md). Native tests: `windows\native_test\run.cmd`.

**Fonts**: Instrument Sans and Saira Semi Condensed, under the SIL Open Font License in `assets/fonts`.

## Distill
- **Overwatch**: What Notch is and how to use it.
- **Input**: Windows 11 22H2+.
- **Processing & Cost**: Event-driven; nothing polls while the pill rests.
- **Output & Goal**: Common actions without leaving the current app.
