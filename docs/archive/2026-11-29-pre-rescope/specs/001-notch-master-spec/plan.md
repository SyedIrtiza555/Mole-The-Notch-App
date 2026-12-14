# Implementation Plan: Notch App V1.0 (Windows 11 Flagship)

**Branch**: `001-notch-master-spec` | **Date**: 2026-11-29 | **Spec**: [spec.md](file:///c:/Users/Irtiza/Documents/Projects/Notch%20App/specs/001-notch-master-spec/spec.md)  
**Design**: [2026-11-27-notch-design.md](file:///c:/Users/Irtiza/Documents/Projects/Notch%20App/docs/superpowers/specs/2026-11-27-notch-design.md)  
**Executable Task Plan**: [2026-11-29-notch-v1-windows.md](file:///c:/Users/Irtiza/Documents/Projects/Notch%20App/docs/superpowers/plans/2026-11-29-notch-v1-windows.md)

---

## Summary

Build **Phase 1 (`V1.0` Windows 11 Flagship)** of **Notch App**: a single-process, portable, 120Hz GPU-rendered Dynamic Island and AI Agent Mission Control built with **Flutter (`3.44+`)** + **Pure Dart Atomic JSON / HTTP Core** + **~500–800 LOC in-runner Win32/WinRT C++20 bridge (`windows/runner/`)**. Delivers all 6 V1 feature pillars (including all 6 hard OS-integration features: dynamic click-through `WS_EX_NOACTIVATE` windowing, WASAPI 16-bar FFT + `150%` smart-duck mixer, `DDC/CI` external monitor brightness, Shake-to-Shelf + native OLE file drag-out, Caps Lock Hyper Key + Knock, and shared-mode Camera Mirror + Window Snapping) with zero kernel drivers and zero database dependencies.

---

## Technical Context

**Language/Version**: Dart `3.12+` (Flutter `3.44+` stable) + C++20 (`MSVC` / Windows 11 SDK inside `windows/runner`)  
**Primary Dependencies**: Minimal pure-Dart packages (`archive` for `.zip`, `http` for `LRCLIB`/`.ics`, `uuid`, `crypto`); zero native SQLite/FFI plugins—OS integration lives directly in `windows/runner/` over Flutter `MethodChannel` & `EventChannel`  
**Storage**: Portable atomic JSON files (`config.json`, `clipboard.json`, `shelf.json`, `snippets.json`, `focus.json`, `api.token`) in `./data` or `%LOCALAPPDATA%\NotchApp` with 3 rolling `.bak` snapshots + in-RAM search index  
**Testing**: `flutter test` (Dart unit & widget tests) + C++ pure-logic header unit checks / integration harness  
**Target Platform**: Windows 11 (`22H2+`, x64 & ARM64); interfaces designed cleanly for Phase 2 Android 10+ & LAN Bridge  
**Project Type**: Single desktop executable (`NotchApp.exe`) + standalone Dart MCP stdio bridge script (`bin/notch_mcp.dart`)  
**Performance Goals**: `120 Hz` spring animations, `< 0.2%` idle CPU, `< 45 MB` private Dart/C++ heap (`< 95 MB` warm GPU OS Working Set), `< 30 ms` hotkey response, `< 1 ms` clipboard/OCR RAM search  
**Constraints**: 100% user-mode (no installer, no kernel/APO drivers, no elevated daemons), zero focus theft (`WS_EX_NOACTIVATE`), zero top-edge Aero Snap / browser-tab misfires, password-manager clipboard safe  
**Scale/Scope**: V1.0 Windows Flagship (`FR-001`–`FR-025`, 10 self-contained implementation tasks)

---

## Constitution & `<development_style>` Gate Check

- **Zero-Residue Portability**: PASS — Portable folder/exe with `./data` & `NOTCH_DATA_DIR` support, atomic writes, and 3 rolling timestamped backups; zero registry pollution or system drivers.
- **Predictable Navigation**: PASS — `Esc` steps `sub-view -> Home -> collapse & restore prior HWND focus`; `Ctrl+C` copies active item cleanly; zero dead ends.
- **Simplified Stack Without Regression**: PASS — Eliminated separate external FFI DLL, SQLite/FTS5 C-binaries, and dual-mode stdio locking while keeping all 6 V1 pillars intact.

---

## Project Structure

### Documentation (this feature)

```text
specs/001-notch-master-spec/
├── spec.md                         # Prioritized user stories & FR-001..FR-028
├── plan.md                         # This architectural plan
├── research.md                     # Phase 0 OS & Win32 technical decisions
├── data-model.md                   # Phase 1 entities & state machine
├── quickstart.md                   # Dev & portable release instructions
├── contracts/
│   └── localhost-agent-api.md      # HTTP :9977, MCP tools, and PlatformChannel schemas
└── checklists/
    └── requirements.md             # Spec validation checklist

docs/superpowers/
├── specs/
│   └── 2026-11-27-notch-design.md  # Validated system design doc
└── plans/
    └── 2026-11-29-notch-v1-windows.md # Step-by-step TDD execution plan
```

### Source Code (repository root)

```text
lib/
├── main.dart                       # App bootstrap, data-dir resolution, single-instance guard
├── core/
│   ├── storage/
│   │   └── atomic_json_store.dart  # Atomic temp-write + rename + 3-backup recovery
│   ├── modules/
│   │   └── notch_module.dart       # Zero-RAM module interface & ModuleRegistry
│   ├── bridge/
│   │   └── win_core_bridge.dart    # Typed MethodChannel / EventChannel wrapper + mockable interface
│   └── shell/
│       ├── pill_state_machine.dart # 3-State Pill controller (Collapsed, Peek, Toast, Expanded)
│       ├── pill_positioner.dart    # Multi-monitor & mixed-DPI coordinate math
│       ├── fluid_pill_shell.dart   # 120Hz spring morph container + hit-box sync
│       └── command_palette.dart    # Ctrl+Alt+K search across modules, clips, snippets, shelf
├── modules/
│   ├── media/                      # Now Playing, LRCLIB synced lyrics, floating player
│   ├── audio/                      # Per-app mixer (150% smart-duck), 16-bar FFT, mic mute
│   ├── clipboard/                  # History, Copy Stack, Smart Actions, WinRT OCR, Snippets
│   ├── shelf/                      # File Shelf, Shake-to-Shelf, OLE drag-out, Zip, Screenshot Pin
│   ├── focus/                      # Pomodoro, Stopwatch, Caffeine, Teleprompter, Mirror, .ics Calendar
│   ├── huds/                       # Volume, DDC/CI Brightness, Battery, Stats, Privacy Guard, Snap
│   └── agents/                     # :9977 HTTP server, session/log watcher, Voice Dictation, A2UI renderer
└── shared/
    └── widgets/                    # Premade Liquid-Glass cards, chips, sliders, badges

bin/
└── notch_mcp.dart                  # Lightweight stdio MCP -> 127.0.0.1:9977 JSON-RPC bridge

windows/runner/
├── flutter_window.cpp              # WS_EX_NOACTIVATE, DWM glass transparency, dynamic WM_NCHITTEST, WDA_EXCLUDEFROMCAPTURE
├── notch_channel_plugin.h/.cpp     # MethodChannel('notch/win_core') & EventChannel('notch/win_events') router
├── input_hook.h/.cpp               # Dedicated WH_KEYBOARD_LL & WH_MOUSE_LL thread (Velocity hover, Knock, Hyper Key, Shake)
├── audio_bridge.h/.cpp             # WASAPI per-app volume, smart-duck boost, 256-pt FFT loopback, mic mute
├── media_ocr_bridge.h/.cpp         # C++/WinRT GSMTC media controls + Windows.Media.Ocr + Speech dictation
├── ole_drag_bridge.h/.cpp          # RegisterDragDrop incoming + SHDoDragDrop outbound native file drag
└── system_hw_bridge.h/.cpp         # Async DDC/CI brightness, PDH CPU/RAM/Net stats, ConsentStore privacy, Window Snap

test/
├── core/                           # Unit & widget tests for store, registry, state machine, positioner, palette
└── modules/                        # Unit & widget tests for every V1 module + review-focus edge cases
```

**Structure Decision**: Single Flutter Windows workspace with focused feature directories under `lib/modules/` and 5 single-responsibility C++ bridge files inside `windows/runner/`, avoiding monorepo overhead or external DLL packaging scripts.
