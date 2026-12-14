# 🕒 Timeline
rev: 2026-12-12 · agent twin: [AR/SESSIONS.md](../AR/SESSIONS.md)

> **TL;DR** Newest first. Each row is one working session.
> "Not committed" means it is only on this PC.
> Older history is in git and in `specs/`.

| Date | What happened |
|---|---|
| 12 Dec | Fixed: a trackpad scroll over the planner calendar added an event (and could move blocks, widgets, the dock). Fixed: the teleprompter window could open empty and stay that way; it now shows its script in under a second. The Apps screen got a colour per app and named lines for every view and window. |
| 11 Dec | Found why the teleprompter could not follow your voice: Windows 11 has no speech recognizer on this PC. It now hears through Groq's free Whisper (your key, kept encrypted), reads the script aloud in the Windows voice, and has a call helper that suggests one short cue and answers questions. 402 tests pass. Not committed. |
| 10 Dec | On a left or right edge the island is now a rail: the resting pill reads upright, peek is a tall column, panels are 420 wide, and the row and tooltips sit beside them. Home shows two columns there; the world clock becomes a list of cities. 388 tests pass. Not committed. |
| 10 Dec | Settings show the basics first, with "Show advanced" in each section. Profiles (Home, Work, Vibe Coding) now keep their own look and features, and bring their Home layout and notes folder. The teleprompter can read in the island too, and opens where you used it last. The speech plugin loads only in the teleprompter. Not committed, not tried by hand. |
| 10 Dec | Stickies: notes now copy, paste, import and export in the open Stickies format (Obsidian opens them). New Board view in Notes. Any text file, task or event can be stuck to the desktop; edits go both ways. Not committed, not tried by hand. |
| 2026-12-09 | An outside agent (opencode) ran the verification plan: all safety and core checks passed. Fixed what it found: planner screenshots now show each tab, a flaky notes test, a wrong label in the live check. Calendars and the teleprompter agent go online only when you add a calendar or type an address; the plan now says so. |
| 4 Dec | Start here guide on Home, one step at a time. Shelf, Clipboard and Focus name their buttons. A settings save that failed no longer stops later ones. Committed. |
| 4 Dec | Panel buttons now say what they do; at most 1 main + 5, the rest under More. Notes panel simplified. Hugeicons icons everywhere. Two saving bugs fixed. Committed. |
| 3 Dec | Simpler start: tray icon with Quit, Outline skin gone, few starting bindings, three profiles, Settings only as a window, calendars only in the planner. Not committed. |
| 3 Dec | You tested a debug build. The tray editor crashed when dragging to its end: fixed, with a test. Testing sessions now record what you press and match it with errors and memory. Not committed. |
| 3 Dec | Code tidy: repeated window-message and word-count code merged; two new tests. Not committed. |
| 3 Dec | Island tooltips no longer cut; a test now hovers every one. CR and AR folders set up. Sleeping-features plan written. Not committed. |
| 3 Dec | Teleprompter follows your voice and can talk to an agent; spoken replies dropped. Release build works. Not committed. |
| 2–3 Dec | Any note file can sit on the desktop as a sticky; old notes move into files. Not committed. |
| 2 Dec | Notes editor: profile folders, live Markdown, tabs, search (`d42add4`). |
