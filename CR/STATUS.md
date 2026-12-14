# 📊 Status
rev: 2026-12-12 · agent twin: [AR/STATE.md](../AR/STATE.md)

> **TL;DR** Everything built on 2 and 3 December passes its tests and the release build works.
> None of it is committed yet, and none of it has been tried by hand.
> Memory at start read **118.7 MB**, above the 95 MB budget; that is the first thing to look at.

| Item | State |
|---|---|
| 🌿 Branch | `settings-tasks`, last commit `5f043db` (10 Dec) |
| 🛠️ 12 Dec | Trackpad scroll no longer adds planner events; teleprompter window no longer opens empty; Apps screen redone. **Not committed** |
| 💾 Today's work | ⏳ Settings basic/advanced, profiles, island teleprompter: built, **not committed** |
| 🧪 Tests | ✅ 404 pass · ✅ analysis clean · ✅ native tests pass |
| 🏗️ Release build | ✅ builds |
| 🧠 Memory at rest | ✅ 89.4 MB (budget 95), checked 10 Dec; the speech plugin now loads only in the teleprompter |
| 🧪 Real app, 6 runs | ✅ 0 errors: island, planner, settings, notes with stickies, editor, teleprompter |
| 🗒️ Notes as stickies | ✅ built · ⏳ not tried by hand |
| 📌 Files, tasks, events as stickies; Stickies format; Board | ✅ built, 21 tests (333 total pass, native pass) · ⏳ not tried by hand · not committed |
| 🎤 Teleprompter follows your voice | ✅ built · ⏳ not tried by hand |
| 🤖 Agent link (A2A) | ✅ built · ⏳ no real agent tried |
| 🔊 Spoken replies | ⛔ dropped for now (needed an extra download) |
| 🧪 Live test (3 Dec) | ✅ 1 bug found and fixed (tray editor) · ⏳ one small overflow not located yet |
| 🧹 Simpler start | ✅ tray icon with Quit · 4 skins · 9 starting bindings · Home, Work, Vibe Coding · no island Settings panel · calendars only in the planner |
| 🎥 Testing sessions | ✅ recorder built: taps, panels, errors, memory |
| 💬 Island tooltips | ✅ fixed, guarded by a test · ⏳ not checked on screen |
