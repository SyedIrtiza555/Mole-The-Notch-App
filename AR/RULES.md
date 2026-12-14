# RULES | rev: 2026-12-12 | pair: CR/HOWTO.md
hard rules: ../AGENTS.md "Hard rules" (desktop capture, input, secrets, downloads, push, online, one state owner, corners). they win.
## commands (one heavy command at a time; owner PC memory is tight)
analyze: dart analyze lib test
test: flutter test
native: windows\native_test\run.cmd
renders: flutter test --update-goldens tool/render_test.dart -> build/renders (look at Paper and Outline too)
build: flutter build windows --release (needs Developer Mode; never while notch_app.exe runs from build/)
live: python tool/live_check.py plain 0 (real window ~20 s, hooks off, throwaway data; exits if Notch runs)
docs: node scripts/docs-check.mjs [--bump]
## conventions
see ../AGENTS.md Conventions. short list: plain words; icons for actions; two urgency levels; two motions; T.* tokens never const; new setting = field + fromJson clamp + toJson + row + _index; planner change = op + undoFor + test; tool window = _host + windowMain case
island region: window clipped to PillController.settle rects; while hovered a full-width band with tipRoom (48 px). draw nothing outside; shell_test "every tooltip fits the window region" guards it; add new island modes to its list
plugins in tool windows: RegisterPlugins runs for every engine (tool_window.cpp:60); test with a fake (e.g. Voice) so tests never call a plugin
window messages: Bridge.post(id, map) to send, Bridge.message(event) to read; never jsonDecode window data by hand
## testing sessions
run: flutter run -d windows --dart-define=NOTCH_TRACE=1 (records to <data>/sessions/<utc>.jsonl)
owner: python tool/session.py note "..." | send [min] ["comment"] (-> reports/sessions/inbox/) | report
agent triage per error: classic (overflow, unbounded constraints, null, setState after dispose, missing key) -> reproduce in a test, fix, no question. ambiguous (intent, layout taste, which behaviour is right) -> ask one question with the taps before it
live: agent watches reports/sessions/inbox with Monitor; after a fix the owner presses r in the run tab (or agent hot reloads via dart MCP in a new session)
ranking: report "Use (taps)": >=10% share front, 2-10% one step, <2% under More. needs several sessions before acting
forui dialogs: open with box() (or showFDialog); content inside FDialog needs Material(type: transparency) for TextField/InkWell
forui: every control sits under FTheme(T.forui) (main.dart, ToolApp). tooltips are Tip, never Tooltip; tests use findTip. a test that ends right after tapping a forui button pumps 150 ms first
## pitfalls seen
D-1 2026-12-03 flutter_tts Windows build needs nuget.exe -> dropped
D-2 2026-12-03 pumping one long frame does not finish an animation started outside a pump; use pumpAndSettle
D-3 2026-12-03 Workspace cache was shared across profiles; profile setter now clears it
D-4 2026-12-03 Windows PowerShell 5.1 New-Item symlink needs admin even with Developer Mode; Flutter's own links work
