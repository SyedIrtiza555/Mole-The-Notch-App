# STATE | rev: 2026-12-12 | pair: CR/STATUS.md
app: Notch, local-first Windows 11 island (launcher, clipboard, shelf, planner, notes+stickies, notes editor, focus, media, widgets, teleprompter, mouse + Caps Lock input engine). Flutter (Dart ^3.12) + C++ runner (windows/runner).
release: none; no installer, no users but the owner
## repo
branch: settings-tasks (not merged to main). main = last state with the cloud draft; tag cloud-draft
last commit: 5f043db 2026-12-10 "buff doctor: state branch, lat.md links, S02 stickies in map; ignore tool caches" (stickies committed in 74ff9cb)
working tree 2026-12-12: trackpad drag fix, window hello retry, Apps cards, NOT committed; 404 tests pass, native pass, release build OK, rest 89.5 MB
working tree 2026-12-11: simplify steps 6-9 (rail) + teleprompter voice, read aloud, Groq call helper, NOT committed; 402 tests pass, native pass, release build OK, rest 89.4 MB
working tree 2026-12-03: NOT committed (see SESSIONS 2026-12-03): stickies from editor files, notes migration, teleprompter voice + agent link, island tooltip region, CR/AR docs
## checks (2026-12-03, working tree)
dart analyze lib test: clean
flutter test: 286 pass (island Settings panel tests went with it); python tool/session_test.py ok
native tests: not run this session (?)
release build: OK, build/windows/x64/runner/Release/notch_app.exe (after flutter_tts removed)
live_check.py plain 0: 118.7 MB working set, 14% of one core (budget 95 MB; U-1)
## budgets (AGENTS.md)
rest: 82-84 MB (2026-12-01), limit 95 MB, 0-0.6% CPU | planner open 155 MB | settings open 141 MB | closed tool window keeps 25-60 MB until restart
## packages added 2026-12-03 (owner yes)
speech_to_text 7.5.0 (+ speech_to_text_windows 1.0.1). flutter_tts added then removed (needs nuget.exe; owner chose to drop narration)
## live test 2026-12-03 (debug, typeperf 10 s, ~35 min)
working set 222-468 MB, private 183-332 MB, no steady climb (debug; not budget numbers). errors: tray editor interpolate/overflow (fixed); RenderFlex 3 px bottom x8 (U-9). speech plugin created per engine incl. island
## release session 2026-12-03 (traced, 12 min)
memory: 97 MB at start, 41 MB after 6 min idle, 247 MB with planner+teleprompter+editor open, 157 MB after closing them. slow frames: Home first open 305/334/148 ms; 13 frames of 110-130 ms while a focus timer ran on Home (fixed: tiles); settings first paint 213 ms; planner view switches 96-132 ms
## live checks 2026-12-03 21:xx (release, NOTCH_TRACE, throwaway data, hooks off)
plain: 86.0 MB ws, 0.8% CPU, 0 errors, worst frame 96 ms | planner open 153.5 MB, after close 138.7 | settings 145.4 -> 130.6 | notes + 3 stickies 144.7 -> 130.8 | editor 147.5 MB, 2.1% CPU in first 8 s | teleprompter 113.2 MB, 0 slow frames. every run 0 errors; slow frames only at window first paint (251-264 ms)
## env
data dir: %LOCALAPPDATA%\NotchApp (NOTCH_DATA_DIR overrides; notch-data beside exe = portable)
Developer Mode ON (2026-12-03, needed for plugin symlinks). nuget.exe not on PATH.
