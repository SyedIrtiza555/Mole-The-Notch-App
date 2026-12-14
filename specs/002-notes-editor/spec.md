---
title: "Notch: notes editor and workfolder"
type: 📄 note
tags: [notch, editor, markdown, journal, spec]
status: 🟡 draft
---

# Notes editor and workfolder

**Goal**: one **text engine** for every place Notch takes words, and one **workfolder** per profile that holds the files.

**Design boards**: row *Notes editor* on <https://claude.ai/artifact/JM8AjBHhdWRQ51uPvp6H4N>.

**Built (2026-12-02)**: FR-080, FR-081 (picked in the window, not yet following the home layout), FR-084 (except tags pane), FR-085, FR-088b (cache). **Not built**: FR-082, FR-083, FR-086, FR-087, FR-088, FR-088a (waits for stickies to read files), FR-090 onward.

## Clarifications

### Session 2026-12-02

- Q: Which look should the whole app take, given the light and dark "glass" bar picture? → A: Soft solid layers in light and dark, soft shadows, blue accent, no blur.
- Q: What should the first release open with a visual view? → A: Markdown only; every other format opens as coloured plain text until a later release.
- Q: What happens with embedded scripts and agent suggestions? → A: Agent suggestion cards only; no scripting inside Notch.
- Q: Should notes in notes.json move into the profile folder? → A: Move them completely, no backup; and keep recently edited files in a cache so reopening is instant.
- Q: Accept the four proposed defaults (font, folder name, Office files, PDF export)? → A: Yes: Caveat bundled for the journal, folder `Notchy App - Profiles`, Word and Excel open in their own apps, PDF export as page pictures.

## Look

- **FR-079 Look**: every surface, the editor included, uses soft solid layers in a light and a dark theme with soft shadows and a blue accent; no blur. Media and inputs sit in inset cards; main actions are round filled buttons.

## Requirements

- **FR-080 Workfolder**: `Documents\Notchy App - Profiles\<profile>\` for the signed-in Windows user. Plain files; Notch keeps nothing about them that the files do not hold, except an index it can rebuild.
- **FR-081 Profiles**: Work and Personal to start, more on demand. The profile follows the home layout of the same name; it can be pinned.
- **FR-082 Pill asks**: the resting pill becomes one input and shrinks back when answered: a line of text with a suggestion, a date, a time, one choice, several choices. Icons only; `Enter` accepts, `Esc` leaves.
- **FR-083 Peek editor**: three to eight lines with live render, for the journal entry of today and for editing a sticky.
- **FR-084 Window editor**: file tree, tabs, live render (the line being typed shows its marks, all others render), a floating icon menu on selection, raw and reading views, `[[links]]`, backlinks, tags, search, outline.
- **FR-085 Opening files**: Markdown edits with live render; other text formats (code, JSON, CSV, TOML, INI, ENV) edit as coloured plain text; pictures show; PDF pages show. Anything else opens in its own Windows app.
- **FR-086 Mind map**: any Markdown file as a tree of its headings and lists, folding, zoom and fit.
- **FR-087 Export**: a note or a mind map as PNG, JPEG or PDF; a note also as Markdown and HTML.
- **FR-088 Journal**: one file a day, `Journal\YYYY-MM-DD.md`; cards by week with the first picture, `==highlights==` and the days written.
- **FR-088a Moving old notes**: at the first start of the editor, every note in `notes.json` becomes `Notes\<title>.md` in the current profile; stickies stay pinned to their files. Each file is written and read back before `notes.json` is deleted; no backup is kept. If any note fails, nothing is deleted and Notch says which one.
- **FR-088b Recent files cache**: the 20 most recently edited files stay in memory with their text, parse, caret and scroll (at most 8 MB together, the oldest leaves first). Reopening one shows it in under 50 ms; open tabs come back after a restart. The cache never holds a file newer on disk than in memory: a change on disk replaces the cached copy.
- **FR-089 Memory**: the editor window reuses the Notes window's engine, so it costs no more than Notes does today.

### Projections (from the owner's editor specification, 2026-12-02)

**First release**: Markdown only (FR-091 for Markdown, FR-096 for front matter, FR-097, FR-099, FR-100). Every other format opens as coloured plain text. FR-092 to FR-095 and FR-098 come in a later release.


- **FR-090 Plain text is the truth**: files stay as they are on disk; no wrapper, no hidden metadata. Every visual view writes back to the same text.
- **FR-091 Two views of one file**: text, visual, or both side by side, kept in step both ways.
- **FR-092 Tables**: `.csv` and `.tsv` as a grid with fixed headers, sorting, filtering and cell editing; numbers align right; quotes and commas are escaped on save.
- **FR-093 Trees**: `.json`, `.jsonc` and `.jsonl` as folding trees with a path bar; comments and trailing commas in `.jsonc` survive a save; `.jsonl` as records.
- **FR-094 Settings forms**: `.toml`, `.ini`, `.env` and `.config` as sections with switches for true and false, colour pickers for hex colours and steppers for numbers.
- **FR-095 Diagrams**: Mermaid blocks and files as drawings; clicking a shape selects its line.
- **FR-096 Folding**: long arrays, sections and front matter fold into a small badge with a count.
- **FR-097 Hover**: paths, colours, times and picture links show a preview on hover.
- **FR-098 Command palette**: convert between formats (JSON to TOML, CSV to a Markdown table), check and fix structure.
- **FR-099 Search and outline**: full-text search across the profile; an outline of keys, sections or headings; a bar that names syntax errors and offers a fix.
- **FR-100 Link graph**: `[[links]]` as a graph of notes, in and out.
- **FR-101 Agent suggestions**: a program outside Notch proposes a change by writing `<name>.proposed<ext>` beside the file; Notch shows the difference as cards to accept or reject, and accepting replaces the file. Nothing runs inside Notch; extensions stay data only.

**Out of scope**: embedded scripting and parser plug-ins.

## Module design

Scored with the *Philosophy of Software Design* diagnostic: **8/8**. Each module hides one decision.

| Module | One sentence | Hides |
|---|---|---|
| `Workspace` | The files of one profile: list, read, write, move, search and link. | Folder layout, atomic saves, encodings, the link and tag index, file watching |
| `markdown.dart` | `parseMd(text)` gives blocks with their character ranges. | Every Markdown rule, `[[links]]`, `#tags`, `==highlights==`, tasks |
| `MdController` | A `TextEditingController` that draws Markdown live and applies formatting. | Which marks hide, caret rules, toggling bold or a list |
| `NoteEditor` | The one editor widget; its host picks `line`, `peek` or `full`. | Toolbars, shortcuts, saving through `Workspace` |
| `pill.ask(Ask)` | Asks one thing in the resting pill and returns the answer. | The six input kinds, sizes, focus and morphing |
| `FileView` | Shows any path in the view that suits it. | Type detection, PDF pages, tables, the hand-off to Windows |
| `MindMap` | Draws a block tree as a folding map. | Tree layout, zoom, fit |
| `exportView` | Saves what a view shows as PNG, JPEG or PDF. | Raster sizes, pages, the small PDF writer |

**Not shared**: the pill asks are not Markdown, so they do not use `MdController`; one rule each is simpler than one controller with modes.

## Order

1. `Workspace`, `parseMd`, `MdController`, the window editor and `FileView` (replaces the Notes window).
2. Journal, the peek editor, sticky editing.
3. Pill asks, used first by quick add, rename and the timer.
4. Mind map and export.

## Decided

- **Journal face**: Caveat (SIL Open Font License), downloaded once and bundled with the other fonts.
- **Folder**: `Documents\Notchy App - Profiles\<profile>\`.
- **Office files**: open in their own Windows apps; they stay in the tree and in search by name.
- **PDF export**: pages as pictures; text in the PDF is not selectable.

## Measurable outcomes

- Reopening a recent file: under 50 ms (FR-088b).
- Opening the editor window: as fast as the Notes window today, and no more memory (FR-089).
- Moving old notes: every note readable as a file before `notes.json` is deleted (FR-088a).

## Deferred

- **Cold start under 50 ms** from the owner's list: not met by any Flutter window; the measured targets above replace it.
- **Visual views for CSV, JSON, settings files and Mermaid** (FR-092 to FR-095, FR-098): next release.

## Distill
- **Overwatch**: What the editor does, how it is cut into modules, and what is still open.
- **Input**: The approved boards; the clarifications above.
- **Processing & Cost**: No new packages; the PDF writer and the Markdown parser are local code.
- **Output & Goal**: One editor in three sizes, plain files per profile, and exports anyone can open.
