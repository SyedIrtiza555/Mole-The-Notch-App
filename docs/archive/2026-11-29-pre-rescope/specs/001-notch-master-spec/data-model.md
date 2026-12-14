# Phase 1 Data Model: Notch App V1.0 (Windows 11)

**Date**: 2026-11-29  
**Storage Engine**: Atomic JSON files in `DataDir` (`./data` if present beside `NotchApp.exe`, else `%NOTCH_DATA_DIR%`, else `%LOCALAPPDATA%\NotchApp`) with 3 rolling `.bak` snapshots per file.

---

## 1. Core Runtime State (`PillShellState`)

| State | Dimensions (Logical px) | Focus Policy | Description |
| :--- | :--- | :--- | :--- |
| `hidden` | `0 × 0` (top-edge `6 px` sensor strip) | `NOACTIVATE` | Invisible until top-edge dwell or hotkey |
| `collapsed` | `210 × 36` (1–2 slots: up to `360 × 36`) | `NOACTIVATE` | Resting pill + up to 2 side-by-side Live Slots |
| `peek` | `340 × 56` | `NOACTIVATE` | `65 ms` slow-hover inline transport / timer controls |
| `toast` | `320 × 52` (`2500 ms` TTL) | `NOACTIVATE` | Transient HUD (Volume, Brightness, Mic, Battery, Approval) |
| `expanded` | `620 × 340` (user-resizable) | `NOACTIVATE` default; `ACTIVATE` on text input | Module icon bar + foreground Context Strip + active Module Panel |

---

## 2. Persistent Entities

### 2.1 `AppConfig` (`config.json`)
- `schemaVersion`: `int` (`1`)
- `targetMonitorId`: `String` (`"active"` | monitor device ID)
- `invisibleUntilHover`: `bool` (`false`)
- `hideFromScreenCapture`: `bool` (`true`)
- `expandedWidth`: `double` (`620.0`), `expandedHeight`: `double` (`340.0`)
- `enabledModules`: `List<String>` (module IDs)
- `hotkeys`: `Map<String, String>` (`palette`: `"Ctrl+Alt+K"`, `micMute`: `"Ctrl+Alt+M"`, `knockModifier`: `"LControl"`, `hyperCapsLock`: `true`, `snapModifier`: `"Shift"`)
- `excludedClipboardApps`: `List<String>` (`["1Password.exe", "Bitwarden.exe", "KeePassXC.exe"]`)
- `calendarIcsUrls`: `List<String>`
- `batteryAlertThreshold`: `int` (`80`, range `80..100`)

### 2.2 `ClipboardEntry` (`clipboard.json`, max `500` non-pinned + unlimited pinned)
- `id`: `String` (UUIDv4)
- `createdAtMs`: `int`
- `kind`: `enum { plainText, url, colorHex, email, jsonText, mathExpr, imagePath, filePaths }`
- `text`: `String` (raw text or file list; empty only for pure un-OCR'd image)
- `ocrText`: `String?` (populated asynchronously via `Windows.Media.Ocr` for images)
- `imageRelPath`: `String?` (`clips/<id>.png`)
- `sourceExe`: `String`
- `isPinned`: `bool` (`false`)
- `stackOrder`: `int?` (non-null while queued in FIFO Copy Stack)

### 2.3 `ShelfItem` (`shelf.json`)
- `id`: `String`
- `stagedPath`: `String` (copied or linked path inside `shelf/` or original path reference)
- `displayName`: `String`
- `sizeBytes`: `int`
- `isScreenshot`: `bool`
- `isPinnedToScreen`: `bool`
- `addedAtMs`: `int`

### 2.4 `SnippetEntry` (`snippets.json`)
- `id`: `String`
- `trigger`: `String` (e.g., `;sig`, `;addr`)
- `title`: `String`
- `body`: `String`
- `updatedAtMs`: `int`

### 2.5 `FocusStats` (`focus.json`)
- `workMinutes`: `int` (`25`), `breakMinutes`: `int` (`5`)
- `currentStreakDays`: `int`
- `dailyMinutesByIsoDate`: `Map<String, int>` (rolling 30 days)
- `teleprompterMarkdown`: `String`
- `teleprompterWpm`: `int` (`140`)

### 2.6 `AgentSession` (In-Memory + `~/.gemini` / CLI Log Watchers)
- `sessionId`: `String`
- `provider`: `String` (`"antigravity"` | `"claude_code"` | `"codex"` | `"cursor"` | `"custom"`)
- `status`: `enum { idle, running, awaitingApproval, completed, error }`
- `summary`: `String`
- `costUsd`: `double`, `budgetLimitUsd`: `double?`
- `pendingApproval`: `ApprovalPrompt?` (`requestId`, `question`, `options`, `completer`)
- `a2uiPayload`: `Map<String, dynamic>?`
