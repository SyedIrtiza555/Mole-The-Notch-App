# 🛠️ How to
rev: 2026-12-12 · agent twin: [AR/OPS.md](../AR/OPS.md) · [AR/RULES.md](../AR/RULES.md)

> **TL;DR** Every check runs on this PC. Run one heavy command at a time.
> Building needs Developer Mode on and Notch closed.
> The docs check keeps CR and AR in step.

| Do | Command |
|---|---|
| Check the code | `dart analyze lib test` |
| Run tests | `flutter test` |
| Native tests | `windows\native_test\run.cmd` |
| Pictures of every view | `flutter test --update-goldens tool/render_test.dart` |
| Release build | `flutter build windows --release` |
| Real window, 20 s, throwaway data | `python tool/live_check.py plain 0` |
| Docs in step | `node scripts/docs-check.mjs` |

## 🎥 A testing session
```mermaid
flowchart LR
  A[You use Notch] -->|taps, panels, errors, memory| B[session file]
  N[Your notes] --> B
  B -->|send: last few minutes| C[inbox]
  C --> D[Claude: fixes plain bugs, asks about the rest]
  D -->|press r in the run tab| A
```
| Do | Command |
|---|---|
| Start a recorded build | `flutter run -d windows --dart-define=NOTCH_TRACE=1` |
| Add a note while testing | `python tool/session.py note "the tray jumped"` |
| Hand the last 3 minutes to Claude | `python tool/session.py send 3 "this felt slow"` |
| Full report with use ranking | `python tool/session.py report` |

Recorded: names of buttons you press, panels and windows, errors with the code line, slow frames, memory. Never typed text or the screen. Files stay in `%LOCALAPPDATA%\NotchApp\sessions` and `reports/sessions` (not in git).
