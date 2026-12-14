# ❓ What we don't know yet
rev: 2026-12-12 · agent twin: [AR/UNKNOWNS.md](../AR/UNKNOWNS.md)

> **TL;DR** Everything the agent could not check is listed here.
> Most are "built and tested, never tried for real". Closing one is usually one test by you.
> Agents add new gaps here as they find them.

| # | Kind | What | How to close | State |
|---|---|---|---|---|
| U-18 | 🧪 | Scrolling the planner with a trackpad no longer adds events (checked only in tests) | Scroll the week view with two fingers | Open |
| U-1 | 🧪 Never tried for real | Memory at start read 118.7 MB | Agent measures after 1 min idle, with and without the speech package | Open |
| U-2 | 🧪 | Tooltips on a real screen | You hover the island on each edge | Open |
| U-3 | 🧪 | Your old notes moving into files | You start the build once, look in `Documents\Notchy App - Profiles\<profile>\Notes` | Open |
| U-4 | 🧪 | Mic following on this PC | You try a script | Open |
| U-5 | 🧪 | A real agent answering | You run one on this PC | Open |
| U-6 | 🧰 Agent's tools | Native tests not run since 1 Dec | Agent runs them | ✅ Closed 10 Dec, all pass |
| U-11 | 🧪 | "Stick to desktop" in Explorer's right-click menu | Turn on the switch in Settings, right-click a .txt, Show more options | Open |
| U-12 | 🧪 | Copied stickies pasting into Obsidian, Notion, Word and back | You paste once in each | Open |
| U-13 | 🧪 | A file edited elsewhere less than a second after you typed on its sticky | Accepted; watch for it | Open |
| U-7 | 📝 Missing detail | Exact folder of Notch's data files | `%LOCALAPPDATA%\NotchApp` | ✅ Closed |
| U-10 | 🧪 | Quit from the tray icon | You tried it | ✅ Works (3 Dec) |
| U-9 | 🧪 | A 3-pixel overflow seen 8 times in the live test, place unknown | Next recorded session names the line | Open |
| U-14 | 🧪 | Switching profile changes look, features, Home layout and notes folder together | Pick Home in Settings, Widgets, Profile | Open |
| U-17 | 🧪 | The teleprompter on a real call: hearing, reading aloud, the helper | Add your Groq key and try a test call | Open |
| U-16 | 🧪 | The island on a side edge (the rail) on a real screen | Dock Notch on the left or right edge | Open |
| U-15 | 🧪 | The teleprompter in the island on a real screen | Open it from the row, then a window and back | Open |
| U-8 | 🧪 | Typing in a sticky and the editor at once: last save wins | Accepted risk | Open |
