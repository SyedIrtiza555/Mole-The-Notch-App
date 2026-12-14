---
title: "Notch App V1: Tasks"
type: 📜 sop
tags: [notch, tasks]
status: 🟢 active
---

# Tasks

- [x] **T001** Scaffold and native build targets (FR-017)
- [x] **T002** C++ tests, then `gesture_core.h` (FR-018–022, 024–026, 028, 032)
- [x] **T003** Hook thread and actions (FR-017–028, 030)
- [x] **T004** Click-through shell prototype (FR-001–004, 008; SC-004, 005)
- [x] **T005** Dart tests, then store and config: `data-model.md` `Tuning.gesturePx`, `Tuning.anchorReleaseMs`, `Tuning.steppedCooldownMs`, `Tuning.cornerDwellMs`, `Tuning.hoverDwellMs`, `Tuning.capsLongMs`, `Tuning.edgePx` (FR-006, 009, 023, 032, 033)
- [x] **T006** Pill state machine and shell (FR-001, 003, 005, 007)
- [x] **T007** Clipboard and snippets: `data-model.md` `ClipEntry.text`, `Snippet.title`, `Snippet.body` (FR-012, 013; SC-006, 007)
- [x] **T008** Launcher, window controller, manual (FR-029–031)
- [x] **T009** Media, audio, timer, stats (FR-010, 011, 015, 016)
- [x] **T010** Shelf: `data-model.md` `ShelfItem.path` (FR-014)
- [x] **T011** Settings and calibration (FR-008, 032)
- [x] **T013** Notes model, sticky windows, Notes window, island panel (FR-034–038)
- [x] **T014** V2 look and shell (FR-005, 039–042)
- [x] **T015** Fonts, now playing, palette, planner, up next (FR-043–047)
- [x] **T016** Widgets, focus dial, world clock, now playing (FR-048–052)
- [x] **T017** Palette, clipboard mosaic, shelf tools, snapping (FR-053–056)
- [x] **T018** Extensions, teleprompter, calendars (FR-057–059)
- [x] **T019** Account and cloud: removed 2026-12-01, kept at tag `cloud-draft` (FR-060)
- [ ] **T020** Try Google and Outlook calendars against real services (needs the owner's app registrations)
- [x] **T021** Settings window, binding recorder, placement, setup (FR-062–067)
- [x] **T022** Tasks and events: model, views, parser (FR-068–073)
- [ ] **T023** Hand check: docking drag, full-screen hiding, two screens, recorder, per-program bindings
- [ ] **T024** Not planned yet: two-way calendar sync, per-task time zones, sharing, holiday calendars, printing, hotkeys recorded in the Bindings window
- [ ] **T012** Release build and benchmarks (SC-001–007)

## Distill
- **Overwatch**: Ordered build list.
- **Input**: [plan.md](plan.md).
- **Processing & Cost**: Test first for pure logic.
- **Output & Goal**: A working V1.

> **T012 status**: release build and resting CPU/RAM measured. Still to check by hand: gestures, chords, edges, corners, paste, drag in and out, hook p99, multi-monitor.
