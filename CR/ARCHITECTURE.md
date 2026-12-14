# 🏗️ Architecture
rev: 2026-12-12 · agent twin: [AR/MAP.md](../AR/MAP.md)

> **TL;DR** Flutter draws the island and its windows; C++ talks to Windows.
> The island owns all data; other windows only send requests.
> Nothing goes online unless you switched that feature on.

```mermaid
flowchart LR
  W[Windows: mouse, keys, media, power] --> N[C++ runner]
  N <--> I[Island: app + modules]
  T[Tool windows: planner, editor, settings, teleprompter] -->|requests| I
  I -->|saves| F[(Files on this PC)]
  I -->|only if switched on| Net[Internet or local agent]
```

| Part | Where |
|---|---|
| Island and its panels | `lib/core/`, `lib/*_panel.dart` |
| Tool windows | `lib/*_window.dart`, `lib/planner/`, `lib/settings/` |
| Data and rules | `lib/modules/` |
| Windows side | `windows/runner/` |
| Full file list | [AGENTS.md](../AGENTS.md) "Map" |
