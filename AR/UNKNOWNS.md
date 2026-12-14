# UNKNOWNS | rev: 2026-12-12 | pair: CR/UNKNOWN.md
classes: C1 drift | C2 never run for real | C3 remote state | C4 owner-only | C5 agent env | C6 missing detail | C7 hygiene
format: U-n | class | what | resolve by | status
U-18 | C2 | trackpad scroll no longer draws/moves in the planner (tested with synthetic pan-zoom only); touch screens still drag-draw on the calendar | owner scrolls the week view with two fingers | OPEN
U-1 | C2 | 118.7 MB at start in live_check (budget 95). start spike or the speech plugin? | live_check after 60 s idle, with and without speech_to_text | MOSTLY RESOLVED 2026-12-03: release traced session 97 MB at start, 41 MB after 6 min idle; start spike. closed windows keep ~60-115 MB (T-5)
U-2 | C2 | island tooltips not cut on a real screen | owner hovers tray + peek bar + panels on each dock | OPEN
U-3 | C2 | notes.json migration on the owner's real notes | owner starts the build once; check Documents\Notchy App - Profiles\<profile>\Notes | OPEN
U-4 | C2 | mic follow with Windows speech on this PC (privacy setting "Online speech recognition"?) | owner tries a script | OPEN
U-5 | C2 | agent link against a real A2A server | owner runs one on localhost | OPEN
U-6 | C5 | native tests not run since 2026-12-01 | windows\native_test\run.cmd | RESOLVED 2026-12-10 96 checks + sticky/dock/files pass
U-7 | C6 | exact JsonStore data folder | read App dataDir in lib/core/app.dart | RESOLVED 2026-12-03 %LOCALAPPDATA%\NotchApp (store.dart resolveDataDir)
U-10 | C2 | tray icon Quit on a real PC | owner | RESOLVED 2026-12-03 owner confirmed Quit closed Notch
U-9 | C2 | "RenderFlex overflowed by 3.0 px on the bottom" x8 in the live test, place unknown | next NOTCH_TRACE session report names the line | OPEN
U-11 | C2 | Explorer "Stick to desktop" + second-launch hand-off on a real PC (verb under Show more options) | owner turns on the Settings switch, right-clicks a .txt | OPEN
U-12 | C2 | Stickies clipboard pasted into Obsidian/Notion/Word, and pasted back | owner | OPEN
U-13 | C2 | outside edit of a stuck file within 1 s of a sticky save is missed (shortcut in app_stickies.dart) | hand check; upgrade to content compare if it bites | OPEN (accepted risk)
U-17 | C2 | teleprompter on a real call: mic capture (waveIn), Groq Whisper phrases, read-aloud voice (Zira), helper cues and question detection | owner, with own Groq key | OPEN
U-16 | C2 | the rail on a real side edge: peek column, 420-wide panels, tips beside controls, Home on 2 columns | owner docks Notch on the left or right edge | OPEN
U-14 | C2 | profile switch on the real app: look, features, Home layout and notes folder change together | owner picks Home in Settings > Widgets > Profile | OPEN
U-15 | C2 | teleprompter in the island on a real screen (reading size, scroll speed vs the window) | owner opens it from the row, then "Open in a window" and back | OPEN
U-8 | C2 | sticky + editor typing at the same moment: last save wins | hand check | OPEN (accepted risk)
