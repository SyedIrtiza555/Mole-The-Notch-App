# Contract: Localhost Agent, Hook & A2UI API (`127.0.0.1:9977`) + Platform Channels

## 1. Localhost HTTP API (`127.0.0.1:9977`)
- **Authentication**: Header `Authorization: Bearer <token>` (read from `<DataDir>/api.token`). Requests without a valid token return `401 Unauthorized`.

### Endpoints
1. `GET /v1/status`
   - **Response `200`**: `{ "pillState": "collapsed", "enabledModules": [...], "activeSessions": [...] }`
2. `POST /v1/toast`
   - **Body**: `{ "title": "Build Passed", "subtitle": "42 tests green in 3.1s", "level": "success", "durationMs": 3000 }`
   - **Response `200`**: `{ "ok": true }`
3. `POST /v1/session`
   - **Body**: `{ "sessionId": "cc-1", "provider": "claude_code", "status": "running", "summary": "Refactoring audio mixer", "costUsd": 0.42, "budgetLimitUsd": 5.0 }`
   - **Response `200`**: `{ "ok": true, "budgetAlertTriggered": false }`
4. `POST /v1/approval` *(Long-poll up to `300s` until user clicks option or caller cancels via `DELETE /v1/approval/:requestId`)*
   - **Body**: `{ "requestId": "req-9", "sessionId": "cc-1", "provider": "claude_code", "prompt": "Allow rm -rf dist/?", "options": ["Allow", "Deny"] }`
   - **Response `200`**: `{ "requestId": "req-9", "decision": "Allow", "resolvedBy": "notch" }`
5. `POST /v1/a2ui`
   - **Body**: `{ "sessionId": "agy-1", "surface": { "type": "card", "title": "Deploy Preview", "children": [ { "type": "metric", "label": "Bundle", "value": "142 KB" }, { "type": "button", "id": "open_url", "label": "Open Preview", "actionUrl": "http://localhost:3000" } ] } }`
   - **Response `200`**: `{ "ok": true }`

---

## 2. MCP Stdio Bridge (`bin/notch_mcp.dart`)
Exposes JSON-RPC 2.0 MCP tools translating 1:1 to `127.0.0.1:9977`:
- `notch_toast(title, subtitle, level)`
- `notch_timer(action: "start"|"pause"|"stop", minutes)`
- `notch_shelf_add(filePaths: string[])`
- `notch_ask_approval(prompt, options: string[]) -> { decision }`
- `notch_render_a2ui(sessionId, surface: object)`

---

## 3. Native Windows Platform Channel (`notch/win_core` & `notch/win_events`)

### `MethodChannel('notch/win_core')` (Dart -> C++)
- `setHitBox({x, y, width, height, interactive: bool})` -> `void`
- `setFocusMode({takeKeyboardFocus: bool})` -> `void`
- `setCaptureExcluded({excluded: bool})` -> `void`
- `configureInputHooks({hotkeys: Map, knockModifier: String, hyperCapsLock: bool, snapModifier: String})` -> `void`
- `getAudioSessions()` -> `List<{pid, appName, volume, muted, peak}>`
- `setAppAudio({pid, volume, muted})` -> `void`
- `getAudioOutputs()` / `setAudioOutput({deviceId})` -> `void`
- `setMicMuted({muted: bool})` / `getMicMuted()` -> `bool`
- `mediaControl({command: "playPause"|"next"|"prev"|"seek", positionMs: int?})` -> `void`
- `runOcr({imagePath: String})` -> `String`
- `startFileDragOut({filePaths: List<String>})` -> `bool`
- `setBrightness({level: int})` / `getBrightness()` -> `{level: int, supportsDdc: bool}`
- `getSystemStats()` -> `{cpuPercent, ramUsedMb, ramTotalMb, netUpKbps, netDownKbps, batteryPercent, isCharging}`
- `snapForegroundWindow({zone: "left"|"right"|"topLeft"|"topRight"|"bottomLeft"|"bottomRight"|"maximize"})` -> `void`
- `sendTextSnippet({text: String})` -> `void`
- `setKeyboardCleanLock({locked: bool})` -> `void`

### `EventChannel('notch/win_events')` (C++ -> Dart Stream)
Emits typed maps `{ "type": "<event>", "payload": { ... } }`:
- `hover_edge` (`{ state: "peek"|"leave", cursorX, cursorY, isDraggingWindow, snapModifierHeld }`)
- `hotkey_pressed` (`{ id: "palette"|"micMute"|"knock"|... }`)
- `keystroke_hud` (`{ label: "Ctrl + Shift + P" }`) *(omitted when password control has focus)*
- `caps_lock_changed` (`{ isOn: bool }`)
- `shake_detected` (`{ cursorX, cursorY }`)
- `media_updated` (`{ title, artist, album, durationMs, positionMs, isPlaying, artworkBytes }`)
- `audio_fft` (`{ bars: List<double>[16] }`)
- `clipboard_changed` (`{ isConcealed: bool, sourceExe: String }`)
- `privacy_changed` (`{ micApps: List<String>, camApps: List<String> }`)
- `usb_drive_event` (`{ driveLetter, label, action: "mounted"|"removed" }`)
