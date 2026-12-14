# 🔭 Plan: a verifier that sees real data
rev: 2026-12-03 · agent twin: [AR/TODO.md](../AR/TODO.md) T-4

> **TL;DR** Notch writes its own health numbers and errors to a local file while you use it. A small script, and Claude, read that file and say what broke and what grew. For fixing on the go while you test, a debug build stays connected to Claude and takes changes without restarting.

## What it can and cannot see
| Sees | Never sees |
|---|---|
| Memory, processor share, slow frames | Your screen or desktop |
| Errors and crashes, with the code line | What you type, note text, clipboard |
| Which panel or window opened, feature on or off | Other programs |

## The pieces, in order
```mermaid
flowchart LR
  A[Notch build you use] -->|health lines every 10 s| B[diag file on this PC]
  B --> C[verify script: budgets, errors]
  C --> D[report in reports/verify]
  D --> E[Claude reads, fixes, tests]
  E -->|debug build: hot reload| A
```

| # | Piece | What it is | Cost | Needs your yes |
|---|---|---|---|---|
| 1 | **Health log** | A setting writes one JSON line every 10 s (memory, processor, slow frames) and one per error, to a local folder, kept 7 days | Small code, no download | Turn it on |
| 2 | **Verify script** | `tool/verify.py` grows from `live_check.py`: reads the log, checks the 95 MB and 1% budgets, slow frames and errors, writes `reports/verify/<date>.md` | Small code | No |
| 3 | **Live fixing while testing** | You run `flutter run -d windows` (debug). The official Dart and Flutter MCP server lets Claude read the app's runtime errors and widget tree and hot reload a fix into the running app | Adds the MCP server to Claude's settings | Yes (settings change) |
| 4 | **Real-app tests** | `integration_test` (part of Flutter) drives the real Windows build from inside the app, not with the mouse | No download | No |
| 5 | **Watching** | Claude watches the log while you test, or a scheduled task reads the report each morning | None | Yes, to schedule |

Later, only when other people test:
| Piece | What it is | Needs |
|---|---|---|
| GlitchTip | Open-source, Sentry-compatible error collector you can run on this PC | Docker, a download, the `online` switch |
| Shorebird | Code push: send Dart fixes to installed builds without a new installer. Supports Windows | An account you create |

## Projects to copy from or learn from
| Project | Take |
|---|---|
| Flutter DevTools memory view | how to read memory from the app itself |
| dart-lang `leak_tracker` (already in flutter_test) | finding what stays after a window closes |
| dart-lang/ai `dart_mcp_server` | live errors, widget tree, hot reload for an agent |
| GlitchTip | error grouping and a simple local dashboard |
| Shorebird | patch flow and rollback for code push |

## Native only, in a few hours
Everything below is already on this PC (Windows 11, Flutter and Dart SDK). No download.

| Time | What | How |
|---|---|---|
| 15 min | **Windows counters to a file** | `typeperf "\Process(notch_app)\Working Set - Private" "\Process(notch_app)\% Processor Time" -si 10 -f CSV -o diag.csv` |
| 5 min | **Crashes from the Windows log** | `Get-WinEvent -FilterHashtable @{LogName='Application'; Id=1000} \| ? Message -match 'notch_app'` |
| 30 min | **Live errors and hot reload for Claude** | `dart mcp-server` ships with Dart 3.9+; add it to Claude Code, run `flutter run -d windows`, Claude reads runtime errors and the widget tree and hot reloads |
| 1–2 h | **Health log from inside the app** | `ProcessInfo.currentRss`, `SchedulerBinding.addTimingsCallback` (slow frames), `PlatformDispatcher.instance.onError` and `FlutterError.onError`, one JSON line each to a local file |
| 1 h | **Verify script** | `tool/verify.py` reads the CSV or JSON lines, checks budgets, writes a report |
| later | **Deep traces** | `wpr -start GeneralProfile` … `wpr -stop trace.etl` (Windows Performance Recorder is built in) |

## Recommendation
Build 1 and 2 first (local, no downloads), then 3 for the testing phase. Leave GlitchTip and Shorebird until someone besides you tests.
