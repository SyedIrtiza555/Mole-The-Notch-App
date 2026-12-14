# TODO | rev: 2026-12-12 | pair: CR/NEXT.md
format: T-n | P1..P3 | what | who | blocker
T-24 | P1 | teleprompter hearing engine: Groq Whisper built (key in Options); owner weighs it against sherpa-onnx (offline, Apache-2.0, Flutter Windows plugin, model download) | owner decides | -
T-25 | P2 | call helper hears only the person's mic; both sides would need WASAPI loopback + echo cancelling (NexQ, project-raven do it) | owner decides (consent of the other side) | -
T-23 | P1 | stickies plan CR/PLAN-stickies.md: built 2026-12-10; hand checks U-11..U-13, then commit | owner | owner quits Notch for the release build
T-1 | P1 | commit trace + tray fix | owner says go | -
T-16 | P1 | simplify plan CR/PLAN-simplify.md: steps 1-9 built (6-9 on 2026-12-10, not committed); left: loading states (step 8 second half) | agent | rail renders (build/renders/dock_left_*, dock_right_*) to be looked at by owner
T-17 | P2 | jumpy and laggy: measure in a release NOTCH_TRACE build before fixing (debug is slow by design) | owner runs | -
T-20 | done 2026-12-04 (Start here, Shelf, Clipboard, Focus) | - | -
T-22 | P2 | words on planner, editor and Settings view switches: make each header flexible first (they overflow at 640x420 and 720x420) | agent | -
T-21 | done 2026-12-04 (14274c8) | - | -
T-19 | P2 | flutter_ai_toolkit: CR/PLAN-ai.md AI-1 spike (Windows not listed, firebase_ai + google_fonts deps) then AI-2..4 teleprompter agent pane | agent | owner picks spike or house pane
T-18 | P1 | apps plan CR/PLAN-apps.md: steps 1-3 done 2026-12-03; step 4 (missing windows) needs a better plan with owner first; then step 5 | agent + owner | -
T-14 | P1 | next traced session: find the 3 px overflow (U-9) | owner runs, agent fixes | -
T-15 | done 2026-12-10 (runner registers plugins only for the teleprompter window) | - | -
T-2 | done 2026-12-10: live_check plain 89.4 MB with speech off in the island (budget 95) | - | -
T-3 | P1 | hand check: island tooltips not cut (tray, peek bar, panels, every dock) | owner | needs a person at the PC
T-4 | P1 | verifier bot: live metrics + errors from a real build (CR/PLAN-verifier.md) | agent + owner | owner picks option
T-5 | P2 | build sleeping features and switches (CR/PLAN-sleeping-features.md) | agent | T-2 first
T-6 | P2 | teleprompter: try mic follow on a real script; agent link against a real A2A server | owner | -
T-7 | P2 | agent token field for agents that need one | agent | owner yes (secret storage)
T-8 | P3 | narration: a voice without nuget.exe (or owner allows nuget) | owner decides | -
T-9 | P1 | hand check T023: Alt-drag docking, full screen hiding, two screens, recorder, per-program bindings | owner | person at PC
T-10 | P2 | calendar accounts T020: owner registers apps, writes calendar-keys.json | owner | -
T-11 | P3 | Shortcuts group on Bindings board; boards: redraw Placement and Appearance, draw planner views | agent | -
T-13 | P3 | refactor: split planner/tasks_view.dart (1550), calendar_view, more_views, widgets_panel; extract a Tip widget for 25 Tooltip+Semantics copies | agent | -
T-12 | P3 | drop specs/ for new work; keep 001, 002 as history | done 2026-12-03 | -
