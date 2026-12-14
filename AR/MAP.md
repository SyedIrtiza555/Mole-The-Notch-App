# MAP | rev: 2026-12-12 | pair: CR/ARCHITECTURE.md
full file table: ../AGENTS.md "Map". additions below.
## entry points
lib/main.dart: main (island) | windowMain (tool windows: planner, notes, editor, settings, setup, calendars, teleprompter, mini player)
windows/runner/flutter_window.cpp: island window, region (ApplyPill), bridge | tool_window.cpp: second engine per tool window
## data flow
native events -> Bridge -> App (lib/core/app.dart + parts) -> modules (ChangeNotifier) -> Shell/panels
tool window -> WindowLink op map -> island App (_host) -> module.apply -> JsonStore (debounced, atomic, 3 backups) -> pushes state back
## added 2026-12-03
lib/modules/notes.dart: file stickies (Note.file = "Profile\\rel.md"), toggleFile, fileChanged, adopt, onFileWrite
lib/core/app_windows.dart: _migrateNotes (notes.json -> Notes\<title>.md), _writeSticky, editor cmd 'sticky'
lib/modules/workspace.dart: profile setter clears cache
lib/modules/prompt_follow.dart: PromptFollow (forward-only word matcher)
lib/modules/agent_link.dart: AgentLink, A2aAgent (JSON-RPC message/send over Net)
lib/modules/voice.dart: Voice, SystemVoice (speech_to_text)
lib/teleprompter_window.dart: mic follow, agent address field, replies as a note
lib/core/pill.dart: tipRoom, hovered region band
## added 2026-12-10 (stickies)
lib/modules/stickies_format.dart: toStickies/fromStickies, stickiesHtml/Text/InHtml | lib/modules/item_sticky.dart: planner item <-> sticky text
lib/core/app_stickies.dart: stickFiles, file watch, stickItem, onArgs, setStickyVerb | native: setClipboardStickies, readStickies, stickyVerb, setStickyVerb, WM_COPYDATA 'args'
## data
%APPDATA%-side JsonStore files: notes.json, planner, config, teleprompter.json (+ 'agent' url) ...  (exact dir: App dataDir ?)
Documents\Notchy App - Profiles\<profile>\ : notes editor files; Notes\ holds migrated notes
