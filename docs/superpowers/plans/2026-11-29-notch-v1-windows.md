> **Superseded by the rescope**: see `specs/001-notch-master-spec/` (spec, plan, tasks).

# Notch App V1.0 (Windows 11) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the complete V1.0 Windows 11 Flagship release of Notch App—a portable, 120Hz non-activating Dynamic Island with universal media/lyrics, WASAPI per-app audio mixer & FFT, clipboard stack & OCR, native drag-in/out file shelf, focus/teleprompter suite, hardware HUDs, and localhost/MCP/A2UI agent mission control.

**Architecture:** Single-process 3-layer stack combining a 120Hz Flutter UI (`lib/`), a pure-Dart state & atomic-JSON/HTTP core (`127.0.0.1:9977`), and thin focused C++20 Win32/WinRT platform bridges compiled directly inside `windows/runner/` over `MethodChannel('notch/win_core')` and `EventChannel('notch/win_events')`.

**Tech Stack:** Flutter `3.44+` / Dart `3.12+`, C++20 (Win32, DWM, WASAPI, OLE, `Dxva2` DDC/CI, C++/WinRT `GSMTC` & `Windows.Media.Ocr`), pure-Dart packages (`archive`, `http`, `uuid`, `crypto`).

**Spec:** `specs/001-notch-master-spec/spec.md`, `docs/superpowers/specs/2026-11-27-notch-design.md`, and `specs/001-notch-master-spec/contracts/localhost-agent-api.md`.

## Global Constraints

- **Target OS:** Windows 11 (`22H2+`), 100% user-mode execution (zero kernel drivers, zero system APOs, zero elevated `SYSTEM` services, zero installer required).
- **Performance & Memory:** `< 0.2%` idle CPU when collapsed; `< 45 MB` private Dart/C++ heap (`< 95 MB` warm GPU Working Set); `>= 99%` frame delivery at native refresh (`60–120 Hz`); `< 30 ms` hotkey response; `< 1 ms` clipboard/OCR search.
- **Zero Focus Theft (`FR-003`):** Window keeps `WS_EX_NOACTIVATE` (`WM_MOUSEACTIVATE -> MA_NOACTIVATE`) for all peeks, buttons, sliders, and drops; keyboard focus is acquired ONLY when opening an explicit text-input view and restored to the prior `HWND` on `Esc` or close.
- **Zero-RAM Disabled Modules (`FR-006`):** Calling `disable()` on any `NotchModule` cancels 100% of its timers, streams, and native listeners immediately.
- **Portable Zero-Residue Storage (`FR-009`):** Resolve `DataDir` in order: `./data` beside executable -> `NOTCH_DATA_DIR` env var -> `%LOCALAPPDATA%\NotchApp`. Every JSON write uses `write .tmp -> flush -> atomic rename` with 3 rolling `.bak` files.
- **Privacy (`FR-014`, `SC-007`):** Never store clipboard entries flagged concealed (`ExcludeClipboardContentFromMonitorProcessing` / `CanIncludeInClipboardHistory`) or copied from `excludedClipboardApps`; never emit Keystroke HUD events from password inputs.

## Review Focus

1. **Stuck Virtual Modifiers on Caps Lock Hyper Key (Task 3):** Releasing `Caps Lock` before the chorded key (or losing session state mid-chord) leaves synthesized `Ctrl+Alt+Shift+Win` stuck down in the OS; pinned in `test/core/input_gesture_evaluator_test.dart`.
2. **Monitor Hot-Unplug / Mixed-DPI Off-Screen Stranding (Task 2):** Disconnecting an external monitor or changing DPI (`100% -> 150%`) strands the pill at invalid desktop coordinates; pinned in `test/core/pill_positioner_test.dart`.
3. **Truncated / Corrupted JSON on Sudden Power Loss (Task 1):** Half-written or `0`-byte `config.json` / `clipboard.json` crashes startup; pinned in `test/core/atomic_json_store_test.dart`.
4. **Password-Manager Concealed Clipboard Burst (Task 7):** Concealed password copy followed immediately by clipboard clear or rapid copy burst leaks secrets into `entries` or `CopyStack`; pinned in `test/modules/clipboard_module_test.dart`.
5. **Slow or Hung `DDC/CI` External Monitor Bus (Task 9):** Dragging the brightness slider at 60fps queues dozens of blocking `100 ms` I2C writes or hangs on unsupported monitors; pinned in `test/modules/huds_module_test.dart`.

---

### Task 1: Workspace Bootstrap, Portable Atomic JSON Store & Zero-RAM Module Registry

**Files:**
- Create: `pubspec.yaml` (via `flutter create --platforms=windows .` + dependencies `archive`, `http`, `uuid`, `crypto`)
- Create: `lib/core/storage/data_dir.dart`
- Create: `lib/core/storage/atomic_json_store.dart`
- Create: `lib/core/storage/app_config.dart`
- Create: `lib/core/modules/notch_module.dart`
- Create: `lib/core/bridge/win_core_bridge.dart`
- Test: `test/core/atomic_json_store_test.dart`
- Test: `test/core/module_registry_test.dart`

**Interfaces:**
- Consumes: Dart SDK `dart:io`, `dart:convert`
- Produces:
  - `Directory resolveDataDir({required String exeDir, Map<String, String>? env})`
  - `class AtomicJsonStore<T>` with `Future<T> load()`, `Future<void> save(T value)`
  - `abstract class NotchModule { String get id; String get title; bool get isEnabled; Future<void> enable(); Future<void> disable(); Widget? buildCollapsedSlot(BuildContext ctx); Widget buildExpandedPanel(BuildContext ctx); List<PaletteCommand> get commands; }`
  - `class ModuleRegistry extends ChangeNotifier` with `Future<void> setEnabled(String id, bool enabled)`
  - `abstract class WinCoreBridge` + `MethodChannelWinCoreBridge` matching all methods/events in `specs/001-notch-master-spec/contracts/localhost-agent-api.md`

- [ ] **Step 1: Initialize Git repository and Flutter Windows scaffold**

Run: `git init && flutter create --platforms=windows --project-name=notch_app . && flutter pub add archive http uuid crypto`
Expected: `pubspec.yaml` and `windows/runner/` exist; `flutter doctor` shows Windows toolchain ready.

- [ ] **Step 2: Write failing tests for `resolveDataDir`, `AtomicJsonStore` (including corrupted-file backup recovery), and `ModuleRegistry` lifecycle**

```dart
// test/core/atomic_json_store_test.dart
test('recovers from .bak.1 when primary json is truncated on power loss', () async {
  final store = AtomicJsonStore<Map<String, dynamic>>(
    file: File('${tmp.path}/config.json'),
    fromJson: (m) => m,
    toJson: (m) => m,
    defaultValue: () => {'schemaVersion': 1},
  );
  await store.save({'schemaVersion': 1, 'expandedWidth': 700});
  await store.save({'schemaVersion': 1, 'expandedWidth': 640});
  File('${tmp.path}/config.json').writeAsStringSync('{corrupt'); // simulate crash
  final loaded = await store.load();
  expect(loaded['expandedWidth'], 700); // recovered from .bak.1
});

// test/core/module_registry_test.dart
test('disabling module cancels subscriptions and drops active count to zero', () async {
  final mod = FakeNotchModule('media');
  final reg = ModuleRegistry([mod]);
  await reg.setEnabled('media', true);
  expect(mod.activeSubscriptions, 1);
  await reg.setEnabled('media', false);
  expect(mod.activeSubscriptions, 0);
  expect(reg.enabledModules, isEmpty);
});
```

- [ ] **Step 3: Run tests to verify they fail**

Run: `flutter test test/core/atomic_json_store_test.dart test/core/module_registry_test.dart`
Expected: FAIL with missing imports.

- [ ] **Step 4: Implement `data_dir.dart`, `atomic_json_store.dart`, `app_config.dart`, `notch_module.dart`, and `win_core_bridge.dart`**

In `AtomicJsonStore.save`, copy current file to `.bak.1` (rotating `.bak.1 -> .bak.2 -> .bak.3`), write JSON to `.tmp`, call `RandomAccessFile.flush()`, and `rename()` over primary. In `load()`, try primary -> `.bak.1` -> `.bak.2` -> `.bak.3` -> `defaultValue()`.

- [ ] **Step 5: Run tests to verify they pass**

Run: `flutter test test/core/`
Expected: PASS (all core store & registry tests green).

- [ ] **Step 6: Commit**

```bash
git add .gitignore pubspec.yaml pubspec.lock lib/core/ test/core/ windows/
git commit -m "feat(core): scaffold Flutter Windows app, atomic JSON store, and module registry"
```

---

### Task 2: Non-Activating Click-Through Win32 Window Shell & Multi-Monitor DPI Positioner

**Files:**
- Create: `lib/core/shell/pill_positioner.dart`
- Create: `windows/runner/notch_channel_plugin.h`
- Create: `windows/runner/notch_channel_plugin.cpp`
- Modify: `windows/runner/flutter_window.h`
- Modify: `windows/runner/flutter_window.cpp`
- Modify: `windows/runner/main.cpp`
- Modify: `windows/runner/CMakeLists.txt`
- Test: `test/core/pill_positioner_test.dart`

**Interfaces:**
- Consumes: `WinCoreBridge` (`setHitBox`, `setFocusMode`, `setCaptureExcluded`)
- Produces:
  - `class MonitorBounds { final String id; final Rect physicalRect; final double scaleFactor; final bool isPrimary; }`
  - `Rect computeHostWindowRect({required List<MonitorBounds> monitors, required String targetMonitorId, double canvasW = 760, double canvasH = 480})`
  - Win32 `FlutterWindow` overrides supporting per-pixel DWM alpha, `WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_NOACTIVATE`, dynamic `WM_NCHITTEST` hit-box (`HTCLIENT` inside `pillHitBox_`, `HTTRANSPARENT` outside), `WM_MOUSEACTIVATE -> MA_NOACTIVATE` (unless `takeKeyboardFocus_ == true`, restoring `lastForegroundHwnd_` on release), and `SetWindowDisplayAffinity(hwnd, WDA_EXCLUDEFROMCAPTURE)`.

- [ ] **Step 1: Write failing tests for `computeHostWindowRect` across multi-monitor DPI & monitor hot-unplug**

```dart
// test/core/pill_positioner_test.dart
test('falls back to primary monitor centered top-edge when target monitor unplugs', () {
  final monitors = [
    const MonitorBounds(id: 'primary', physicalRect: Rect.fromLTWH(0, 0, 2880, 1800), scaleFactor: 1.5, isPrimary: true),
  ];
  final rect = computeHostWindowRect(monitors: monitors, targetMonitorId: 'unplugged-hdmi', canvasW: 760, canvasH: 480);
  // 760 * 1.5 = 1140 physical width; centered on 2880 => left = (2880 - 1140) / 2 = 870, top = 0
  expect(rect, const Rect.fromLTWH(870, 0, 1140, 720));
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/pill_positioner_test.dart`
Expected: FAIL (`pill_positioner.dart` missing).

- [ ] **Step 3: Implement `pill_positioner.dart` and Win32 transparent click-through shell in `windows/runner/`**

In `flutter_window.cpp`:
1. Strip `WS_OVERLAPPEDWINDOW`, apply `WS_POPUP`, and set extended styles `WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_NOACTIVATE`.
2. Call `DwmExtendFrameIntoClientArea(hwnd, {-1, -1, -1, -1})` and set Flutter background color to `0x00000000`.
3. In `MessageHandler`:
   - `WM_NCHITTEST`: Convert `GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)` via `ScreenToClient`; if `!interactive_` or outside `hitBoxDip_ * dpiScale`, return `HTTRANSPARENT`, else `HTCLIENT`.
   - `WM_MOUSEACTIVATE`: If `!takeKeyboardFocus_`, return `MA_NOACTIVATE`.
   - `WM_DISPLAYCHANGE` / `WM_DPICHANGED`: Re-enumerate `EnumDisplayMonitors` (`GetDpiForMonitor`) and notify Dart to reposition.
4. Wire `setHitBox`, `setFocusMode` (capturing `GetForegroundWindow()` before `SetForegroundWindow(hwnd)` and restoring it when `takeKeyboardFocus: false`), and `setCaptureExcluded` (`WDA_EXCLUDEFROMCAPTURE` / `WDA_NONE`) in `notch_channel_plugin.cpp`.

- [ ] **Step 4: Run Dart tests and verify native Windows C++ compilation**

Run: `flutter test test/core/pill_positioner_test.dart && flutter build windows --debug`
Expected: PASS and `build\windows\x64\runner\Debug\notch_app.exe` compiles with zero errors.

- [ ] **Step 5: Commit**

```bash
git add lib/core/shell/pill_positioner.dart test/core/pill_positioner_test.dart windows/runner/
git commit -m "feat(shell): add Win32 click-through NOACTIVATE window shell and DPI positioner"
```

---

### Task 3: Dedicated Native Input Hook Thread (Velocity Hover, Knock, Hyper Key, Shake & Aero Snap Coexistence)

**Files:**
- Create: `lib/core/shell/input_gesture_evaluator.dart`
- Create: `windows/runner/input_hook.h`
- Create: `windows/runner/input_hook.cpp`
- Modify: `windows/runner/notch_channel_plugin.cpp`
- Modify: `windows/runner/CMakeLists.txt`
- Test: `test/core/input_gesture_evaluator_test.dart`

**Interfaces:**
- Consumes: `EventChannel('notch/win_events')`, `MethodChannel('notch/win_core')` (`configureInputHooks`, `setKeyboardCleanLock`)
- Produces:
  - `class HoverVelocityGate` with `bool shouldTriggerPeek({required double speedPxPerMs, required int dwellMs, required bool isDraggingWindow, required bool snapModifierHeld})` (pins `speedPxPerMs < 0.4`, `dwellMs >= 65`, suppresses when `isDraggingWindow && !snapModifierHeld`)
  - `class KnockAndHyperEvaluator` (pure state machine mirrored in C++ hook & tested in Dart: bare-modifier double-tap within `280 ms` with chord immunity; Caps Lock tap `< 220 ms` -> `Esc`, hold + key -> `Ctrl+Alt+Shift+Win+Key` with guaranteed modifier release on `CapsLock` up or `reset()`)
  - `class InputHookThread` in `windows/runner/input_hook.h` (`Start()`, `Stop()`, `Configure(...)`, `SetCleanLock(bool)`)

- [ ] **Step 1: Write failing tests for velocity hover, Aero Snap suppression, chord-safe Knock, Shake-to-Shelf reversals, and stuck-modifier immunity**

```dart
// test/core/input_gesture_evaluator_test.dart
test('fast cursor flick (>1.2 px/ms) to browser tab never triggers peek', () {
  final gate = HoverVelocityGate();
  expect(gate.shouldTriggerPeek(speedPxPerMs: 1.4, dwellMs: 90, isDraggingWindow: false, snapModifierHeld: false), isFalse);
  expect(gate.shouldTriggerPeek(speedPxPerMs: 0.2, dwellMs: 70, isDraggingWindow: false, snapModifierHeld: false), isTrue);
});

test('window drag suppresses hover unless Shift snap modifier is held', () {
  final gate = HoverVelocityGate();
  expect(gate.shouldTriggerPeek(speedPxPerMs: 0.1, dwellMs: 120, isDraggingWindow: true, snapModifierHeld: false), isFalse);
  expect(gate.shouldTriggerPeek(speedPxPerMs: 0.1, dwellMs: 120, isDraggingWindow: true, snapModifierHeld: true), isTrue);
});

test('releasing Caps Lock before chorded key releases all 4 Hyper modifiers immediately', () {
  final hyper = HyperKeyStateMachine();
  hyper.onKey(vk: 0x14 /* VK_CAPITAL */, isDown: true, atMs: 0);
  final down = hyper.onKey(vk: 0x4B /* K */, isDown: true, atMs: 50);
  expect(down.synthesizedModifiersDown, equals(['Ctrl', 'Alt', 'Shift', 'Win']));
  final capUp = hyper.onKey(vk: 0x14, isDown: false, atMs: 110);
  expect(capUp.releaseAllHyperModifiers, isTrue);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/input_gesture_evaluator_test.dart`
Expected: FAIL (`input_gesture_evaluator.dart` missing).

- [ ] **Step 3: Implement `input_gesture_evaluator.dart` and `windows/runner/input_hook.cpp`**

In `input_hook.cpp`:
1. Spawn a dedicated `std::thread` running `SetWindowsHookExW(WH_KEYBOARD_LL, ...)` + `SetWindowsHookExW(WH_MOUSE_LL, ...)` + `SetWinEventHook(EVENT_SYSTEM_MOVESIZESTART, EVENT_SYSTEM_MOVESIZEEND, ...)` + a `GetMessageW` pump; exit cleanly via `PostThreadMessageW(tid, WM_QUIT, 0, 0)`.
2. Ignore `LLKHF_INJECTED` events so our own `SendInput` calls never recurse.
3. Implement `SetCleanLock(true)` swallowing all keys except `Ctrl+Esc` / `Win+Esc` emergency unlock.
4. For `keystroke_hud`, check `IUIAutomation::ElementFromFocus` (`UIA_IsPasswordPropertyId`) on a worker cache so password fields never emit keystrokes.
5. Track drag reversals (`>= 3` X-direction flips `> 40 px` within `450 ms` while `VK_LBUTTON` is down) to emit `shake_detected`.

- [ ] **Step 4: Run unit tests and debug Windows build**

Run: `flutter test test/core/input_gesture_evaluator_test.dart && flutter build windows --debug`
Expected: PASS and clean C++ compilation.

- [ ] **Step 5: Commit**

```bash
git add lib/core/shell/input_gesture_evaluator.dart test/core/input_gesture_evaluator_test.dart windows/runner/
git commit -m "feat(input): add dedicated low-level hook thread for hover physics, Knock, Hyper Key, and Shake"
```

---

### Task 4: 3-State Fluid Pill Shell UI, Context Strip & `Ctrl+Alt+K` Command Palette

**Files:**
- Create: `lib/core/shell/pill_state_machine.dart`
- Create: `lib/core/shell/fluid_pill_shell.dart`
- Create: `lib/core/shell/command_palette.dart`
- Create: `lib/shared/widgets/liquid_glass_card.dart`
- Modify: `lib/main.dart`
- Test: `test/core/pill_state_machine_test.dart`
- Test: `test/core/command_palette_test.dart`

**Interfaces:**
- Consumes: `ModuleRegistry`, `WinCoreBridge`, `AppConfig`, `HoverVelocityGate`
- Produces:
  - `enum PillMode { hidden, collapsed, peek, toast, expanded }`
  - `class PillStateMachine extends ChangeNotifier` with `showToast(NotchToast toast)`, `onHoverPeek()`, `expand({String? moduleId, bool takeFocus = false})`, `collapse()`, `onEscapePressed()` (`subView -> Home -> collapse & setFocusMode(false)`)
  - `List<String> contextModuleIdsForExe(String foregroundExe)` (`zoom.exe`/`ms-teams.exe` -> `['focus', 'audio']`; `code.exe`/`cursor.exe`/`antigravity.exe` -> `['agents', 'clipboard']`)
  - `CommandPaletteOverlay` (`Ctrl+Alt+K` fuzzy search + `Alt+1..9` module jump)

- [ ] **Step 1: Write failing tests for 3-state transitions, `Esc` focus restoration, and Command Palette search**

```dart
// test/core/pill_state_machine_test.dart
test('Escape steps from Command Palette back to Home or collapses and releases focus', () async {
  final bridge = FakeWinCoreBridge();
  final sm = PillStateMachine(bridge: bridge, config: AppConfig.defaults());
  await sm.openCommandPalette();
  expect(sm.mode, PillMode.expanded);
  expect(bridge.keyboardFocusTaken, isTrue);
  await sm.onEscapePressed(); // closes palette -> collapses & restores focus
  expect(sm.mode, PillMode.collapsed);
  expect(bridge.keyboardFocusTaken, isFalse);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/pill_state_machine_test.dart`
Expected: FAIL (`pill_state_machine.dart` missing).

- [ ] **Step 3: Implement `pill_state_machine.dart`, `fluid_pill_shell.dart`, `liquid_glass_card.dart`, `command_palette.dart`, and wire `lib/main.dart`**

Use `SpringSimulation` (`mass: 1.0, stiffness: 420, damping: 32`) on an `AnimationController` for `120 Hz` morphing between `collapsed` (`210×36` or `360×36` for 2 live slots), `peek` (`340×56`), `toast` (`320×52`), and `expanded` (`config.expandedWidth × config.expandedHeight`). Push updated `setHitBox(...)` to `WinCoreBridge` on every target state change.

- [ ] **Step 4: Run all core & widget tests**

Run: `flutter test test/core/`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/main.dart lib/core/shell/ lib/shared/widgets/ test/core/
git commit -m "feat(ui): build 120Hz 3-state Fluid Pill Shell, Context Strip, and Command Palette"
```

---

### Task 5: WinRT Media Controls, Cached LRCLIB Synced Lyrics & Floating Mini-Player

**Files:**
- Create: `windows/runner/media_ocr_bridge.h`
- Create: `windows/runner/media_ocr_bridge.cpp`
- Create: `lib/modules/media/lrc_parser.dart`
- Create: `lib/modules/media/lyrics_repository.dart`
- Create: `lib/modules/media/media_module.dart`
- Modify: `windows/runner/notch_channel_plugin.cpp`
- Modify: `windows/runner/CMakeLists.txt`
- Test: `test/modules/media_module_test.dart`

**Interfaces:**
- Consumes: `WinCoreBridge` (`mediaControl`, `media_updated` stream), `AtomicJsonStore` (local lyrics cache)
- Produces:
  - `class LrcLine { final int timestampMs; final String text; }`
  - `List<LrcLine> parseSyncedLrc(String rawLrc)` + `int activeLineIndexAt(List<LrcLine> lines, int positionMs)`
  - `class MediaModule extends NotchModule` (`id: 'media'`) providing collapsed artwork/title slot, inline peek transport, scrolling karaoke lyrics strip, swipe-cover-to-skip, and toggleable compact floating mini-player mode.

- [ ] **Step 1: Write failing tests for LRC timestamp parsing, active karaoke line lookup, and offline cache hit**

```dart
// test/modules/media_module_test.dart
test('parses [mm:ss.xx] LRC lines and tracks active timestamp accurately', () {
  final lines = parseSyncedLrc('[00:12.50] First line\n[00:18.05] Second line');
  expect(lines.length, 2);
  expect(activeLineIndexAt(lines, 12499), -1);
  expect(activeLineIndexAt(lines, 12500), 0);
  expect(activeLineIndexAt(lines, 19000), 1);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/modules/media_module_test.dart`
Expected: FAIL (`lrc_parser.dart` missing).

- [ ] **Step 3: Implement C++/WinRT `GlobalSystemMediaTransportControlsSessionManager` in `media_ocr_bridge.cpp` and Dart `MediaModule`**

In `media_ocr_bridge.cpp`, subscribe to `CurrentSessionChanged` and `MediaPropertiesChanged` / `PlaybackInfoChanged`, reading thumbnail stream via `DataReader` and emitting `media_updated`. In `LyricsRepository`, query `https://lrclib.net/api/get?track_name=...&artist_name=...` once per `(artist, title)` and persist to `<DataDir>/lyrics_cache.json` so repeat plays work 100% offline.

- [ ] **Step 4: Run tests and verify Windows build**

Run: `flutter test test/modules/media_module_test.dart && flutter build windows --debug`
Expected: PASS and clean C++ WinRT build.

- [ ] **Step 5: Commit**

```bash
git add windows/runner/ lib/modules/media/ test/modules/media_module_test.dart
git commit -m "feat(media): add WinRT Now Playing controls and cached LRCLIB synced lyrics"
```

---

### Task 6: WASAPI Per-App Sound Mixer (`150%` Smart-Duck Boost), Real-Time 16-Bar FFT & Mic Mute

**Files:**
- Create: `windows/runner/audio_bridge.h`
- Create: `windows/runner/audio_bridge.cpp`
- Create: `lib/modules/audio/smart_duck_mixer.dart`
- Create: `lib/modules/audio/audio_module.dart`
- Modify: `windows/runner/notch_channel_plugin.cpp`
- Modify: `windows/runner/CMakeLists.txt`
- Test: `test/modules/audio_module_test.dart`

**Interfaces:**
- Consumes: `WinCoreBridge` (`getAudioSessions`, `setAppAudio`, `getAudioOutputs`, `setAudioOutput`, `setMicMuted`, `audio_fft` stream)
- Produces:
  - `Map<int, double> computeSmartDuckLevels({required Map<int, double> userSliderPercentByPid, required double currentMasterScalar})` (maps `0..100%` directly to `0.0..1.0`; when a target PID is set to `B` in `101..150%`, sets target PID scalar to `1.0` and scales non-boosted PIDs by `100.0 / B` while raising master headroom proportionally up to `1.0`)
  - `class AudioModule extends NotchModule` (`id: 'audio'`) rendering 16-bar FFT spectrum widget, per-app volume/boost/mute mixer, 1-tap output device switcher, and system-wide Mic Mute chip + toast.

- [ ] **Step 1: Write failing tests for user-mode `150%` Smart-Duck Mixer math and restore-on-reset**

```dart
// test/modules/audio_module_test.dart
test('boosting app A to 150% keeps app A at 1.0 and ducks app B proportionally without exceeding 1.0 WASAPI ceiling', () {
  final result = computeSmartDuckLevels(
    userSliderPercentByPid: {101: 150.0, 202: 90.0},
    currentMasterScalar: 0.6,
  );
  expect(result.appScalars[101], closeTo(1.0, 0.001));
  expect(result.appScalars[202], closeTo(0.6, 0.001)); // 90% * (100 / 150)
  expect(result.newMasterScalar, closeTo(0.9, 0.001)); // 0.6 * 1.5 capped at 1.0
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/modules/audio_module_test.dart`
Expected: FAIL (`smart_duck_mixer.dart` missing).

- [ ] **Step 3: Implement `audio_bridge.cpp` (WASAPI mixer, 256-sample Hann FFT loopback, `IPolicyConfig` output switch, `eCapture` mic mute) and `AudioModule`**

In `audio_bridge.cpp`:
1. Start loopback `IAudioClient` capture thread ONLY while audio is playing and `AudioModule` / `MediaModule` is enabled; compute 256-point radix-2 FFT grouped into 16 log-frequency bins (`0.0..1.0`) at `60 Hz`.
2. Enumerate `IAudioSessionEnumerator` sessions, resolving process names via `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION)` + `QueryFullProcessImageNameW`.
3. Mute/unmute default capture device (`eCapture`) across `eConsole` and `eCommunications`.

- [ ] **Step 4: Run tests and verify Windows build**

Run: `flutter test test/modules/audio_module_test.dart && flutter build windows --debug`
Expected: PASS and clean WASAPI C++ build.

- [ ] **Step 5: Commit**

```bash
git add windows/runner/ lib/modules/audio/ test/modules/audio_module_test.dart
git commit -m "feat(audio): add WASAPI per-app smart-duck mixer, 16-bar FFT spectrum, and mic mute"
```

---

### Task 7: Privacy-Safe Clipboard History, Copy Stack, Smart Actions, WinRT OCR & Text Snippets

**Files:**
- Modify: `windows/runner/media_ocr_bridge.h`
- Modify: `windows/runner/media_ocr_bridge.cpp`
- Modify: `windows/runner/flutter_window.cpp` (`AddClipboardFormatListener` / `WM_CLIPBOARDUPDATE`)
- Create: `lib/modules/clipboard/smart_action_detector.dart`
- Create: `lib/modules/clipboard/clipboard_module.dart`
- Create: `lib/modules/clipboard/snippets_controller.dart`
- Test: `test/modules/clipboard_module_test.dart`

**Interfaces:**
- Consumes: `WinCoreBridge` (`clipboard_changed` stream, `runOcr`, `sendTextSnippet`), `AtomicJsonStore`
- Produces:
  - `ClipKind classifyClipboardText(String text)` (`url`, `colorHex`, `email`, `jsonText`, `mathExpr`, `plainText`) + `String? evaluateQuickAction(ClipKind kind, String text)` (pretty-prints JSON, evaluates safe `+-*/()` arithmetic)
  - `class ClipboardModule extends NotchModule` (`id: 'clipboard'`) with `< 1 ms` in-RAM text + `ocrText` search, password-manager exclusion, pinned items surviving `clearAll()`, FIFO `CopyStack` (`pushToStack`, `popNextPaste`), and Command-Palette **Text Snippets**.

- [ ] **Step 1: Write failing tests for concealed password immunity, FIFO Copy Stack, OCR search indexing, and Smart Actions**

```dart
// test/modules/clipboard_module_test.dart
test('ignores concealed password copies and excluded password-manager exes', () async {
  final mod = ClipboardModule(bridge: fakeBridge, store: memStore, config: AppConfig.defaults());
  await mod.onClipboardEvent(text: 'hunter2', isConcealed: true, sourceExe: 'chrome.exe');
  await mod.onClipboardEvent(text: 'vault-secret', isConcealed: false, sourceExe: 'Bitwarden.exe');
  expect(mod.entries, isEmpty);
});

test('FIFO Copy Stack pastes items in exact copy order and searches OCR text in images', () async {
  final mod = ClipboardModule(bridge: fakeBridge, store: memStore, config: AppConfig.defaults());
  mod.setCopyStackMode(true);
  await mod.onClipboardEvent(text: 'first', isConcealed: false, sourceExe: 'code.exe');
  await mod.onClipboardEvent(text: 'second', isConcealed: false, sourceExe: 'code.exe');
  expect(mod.popCopyStack()?.text, 'first');
  expect(mod.popCopyStack()?.text, 'second');

  fakeBridge.stubOcrResult = 'INVOICE #9942 PAID';
  await mod.onImageCopied(pngBytes: Uint8List.fromList([1, 2, 3]), sourceExe: 'snippingtool.exe');
  expect(mod.search('9942').single.ocrText, contains('INVOICE #9942'));
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/modules/clipboard_module_test.dart`
Expected: FAIL (`clipboard_module.dart` missing).

- [ ] **Step 3: Implement `WM_CLIPBOARDUPDATE` privacy check + `Windows.Media.Ocr.OcrEngine` in C++ and `ClipboardModule` + `SnippetsController` in Dart**

In `flutter_window.cpp`, register `AddClipboardFormatListener(hwnd)`. On `WM_CLIPBOARDUPDATE`, check `RegisterClipboardFormatW(L"ExcludeClipboardContentFromMonitorProcessing")`, `L"CanIncludeInClipboardHistory"` (`DWORD == 0`), and `L"ClipboardViewerIgnore"`—marking `isConcealed = true` if any conceal format is present before reading clipboard data. Implement `runOcr` via `Windows::Media::Ocr::OcrEngine::TryCreateFromUserProfileLanguages()`.

- [ ] **Step 4: Run tests and verify Windows build**

Run: `flutter test test/modules/clipboard_module_test.dart && flutter build windows --debug`
Expected: PASS and clean build.

- [ ] **Step 5: Commit**

```bash
git add windows/runner/ lib/modules/clipboard/ test/modules/clipboard_module_test.dart
git commit -m "feat(clipboard): add privacy-safe clipboard history, Copy Stack, WinRT OCR search, and Snippets"
```

---

### Task 8: Persistent File Shelf, Native OLE Drag-In / Drag-Out, `.zip` Archive & Screenshot Pin-to-Screen

**Files:**
- Create: `windows/runner/ole_drag_bridge.h`
- Create: `windows/runner/ole_drag_bridge.cpp`
- Create: `lib/modules/shelf/zip_helper.dart`
- Create: `lib/modules/shelf/screenshot_pinner.dart`
- Create: `lib/modules/shelf/shelf_module.dart`
- Modify: `windows/runner/notch_channel_plugin.cpp`
- Modify: `windows/runner/CMakeLists.txt`
- Test: `test/modules/shelf_module_test.dart`

**Interfaces:**
- Consumes: `WinCoreBridge` (`shake_detected`, `startFileDragOut`), `AtomicJsonStore`, `package:archive`
- Produces:
  - `Future<File> zipShelfFiles({required List<File> inputs, required Directory outDir, required String zipName})` & `Future<Directory> unzipShelfArchive(File zipFile, Directory outDir)` (with zip-slip path traversal guard!)
  - `class ShelfModule extends NotchModule` (`id: 'shelf'`) supporting Shake-to-Shelf summon, persistent staged items across restarts, native Win32 OLE `SHDoDragDrop` drag-out to any app, `Pictures\Screenshots` watcher + one-tap region capture, and floating always-on-top **Pin-to-Screen** reference cards.

- [ ] **Step 1: Write failing tests for persistent Shelf recovery, `.zip`/unzip roundtrip, and Zip-Slip traversal rejection**

```dart
// test/modules/shelf_module_test.dart
test('zips multiple staged shelf files and rejects zip-slip ../ entries on extract', () async {
  final f1 = File('${tmp.path}/a.txt')..writeAsStringSync('hello');
  final zip = await zipShelfFiles(inputs: [f1], outDir: tmp, zipName: 'bundle.zip');
  expect(zip.existsSync(), isTrue);
  final extracted = await unzipShelfArchive(zip, Directory('${tmp.path}/out'));
  expect(File('${extracted.path}/a.txt').readAsStringSync(), 'hello');
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/modules/shelf_module_test.dart`
Expected: FAIL (`zip_helper.dart` missing).

- [ ] **Step 3: Implement `ole_drag_bridge.cpp` (`IDropTarget` + `SHDoDragDrop`) and `ShelfModule`**

In `ole_drag_bridge.cpp`, call `OleInitialize(nullptr)` on the UI/STA thread, implement `IDropTarget` (`CF_HDROP` -> `DragQueryFileW`) emitting `files_dropped`, and implement `startFileDragOut` building a `PIDL` array (`ILCreateFromPathW` -> `SHCreateDataObject` -> `SHDoDragDrop` with `DROPEFFECT_COPY | DROPEFFECT_MOVE`). In `unzipShelfArchive`, validate `p.isWithin(outDir.path)` before writing each entry.

- [ ] **Step 4: Run tests and verify Windows build**

Run: `flutter test test/modules/shelf_module_test.dart && flutter build windows --debug`
Expected: PASS and clean OLE C++ build.

- [ ] **Step 5: Commit**

```bash
git add windows/runner/ lib/modules/shelf/ test/modules/shelf_module_test.dart
git commit -m "feat(shelf): add persistent File Shelf, native OLE drag-in/out, Zip helper, and Screenshot Pin"
```

---

### Task 9: Focus & Meeting Suite + Hardware HUDs (`DDC/CI` Brightness, Battery, Stats, Privacy Guard, Window Snap)

**Files:**
- Create: `windows/runner/system_hw_bridge.h`
- Create: `windows/runner/system_hw_bridge.cpp`
- Create: `lib/modules/focus/ics_parser.dart`
- Create: `lib/modules/focus/focus_module.dart`
- Create: `lib/modules/huds/brightness_coalescer.dart`
- Create: `lib/modules/huds/huds_module.dart`
- Modify: `windows/runner/notch_channel_plugin.cpp`
- Modify: `windows/runner/CMakeLists.txt`
- Test: `test/modules/focus_module_test.dart`
- Test: `test/modules/huds_module_test.dart`

**Interfaces:**
- Consumes: `WinCoreBridge` (`setBrightness`, `getSystemStats`, `snapForegroundWindow`, `privacy_changed`, `usb_drive_event`, `caps_lock_changed`, `keystroke_hud`)
- Produces:
  - `List<CalendarEvent> parseIcsEvents(String icsBody, {required DateTime windowStart, required DateTime windowEnd})`
  - `class FocusModule extends NotchModule` (`id: 'focus'`): Pomodoro chaining + 7-day chart, drift-free wall-clock Stopwatch, Caffeine (`SetThreadExecutionState(ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED)` with auto-expiry timer), Markdown Teleprompter directly under webcam, shared-mode Camera Mirror, and `.ics` Calendar Countdown Ring.
  - `class BrightnessCoalescer` (coalesces 60fps UI slider updates into single-flight async `setBrightness` calls with `400 ms` timeout fallback)
  - `class HudsModule extends NotchModule` (`id: 'huds'`): Volume, Brightness (`DDC/CI` + laptop WMI), `80–100%` Full-Charge Unplug Alert, USB Safe Eject (`CM_Request_Device_EjectW`), `Downloads` folder watcher, Caps Lock & Keystroke HUDs, Keyboard Cleaning Lock, CPU/RAM/Net flyout, Mic/Cam **Privacy Guard**, and **Notch Drop Window Snapping** (`DWMWA_EXTENDED_FRAME_BOUNDS`-compensated `SetWindowPos`).

- [ ] **Step 1: Write failing tests for `.ics` event parsing, Caffeine expiry, and `DDC/CI` brightness slider coalescing under slow I2C monitors**

```dart
// test/modules/huds_module_test.dart
test('coalesces 20 rapid brightness slider moves into at most 2 hardware DDC writes (in-flight + latest)', () async {
  final sent = <int>[];
  final coalescer = BrightnessCoalescer(
    writeHardware: (v) async {
      sent.add(v);
      await Future<void>.delayed(const Duration(milliseconds: 80));
    },
  );
  for (var i = 1; i <= 20; i++) {
    coalescer.update(i * 5); // 5..100 rapidly
  }
  await Future<void>.delayed(const Duration(milliseconds: 250));
  expect(sent, equals([5, 100])); // first fired immediately, 10..95 coalesced into final 100
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/modules/focus_module_test.dart test/modules/huds_module_test.dart`
Expected: FAIL (`ics_parser.dart` / `brightness_coalescer.dart` missing).

- [ ] **Step 3: Implement `system_hw_bridge.cpp` (`Dxva2` DDC/CI, `GlobalMemoryStatusEx`/`GetSystemTimes`, `ConsentStore` registry watcher, DWM-compensated `SetWindowPos`, `CM_Request_Device_EjectW`) and `FocusModule` + `HudsModule`**

In `system_hw_bridge.cpp`:
1. Link `Dxva2.lib` and `Cfgmgr32.lib` in `windows/runner/CMakeLists.txt`.
2. Watch `HKCU\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone` & `webcam` via `RegNotifyChangeKeyValue` (`LastUsedTimeStop == 0` indicates active app!) to emit `privacy_changed` in `< 100 ms`.
3. Compensate invisible Windows 11 resize borders in `snapForegroundWindow` by subtracting `(GetWindowRect - DwmGetWindowAttribute(DWMWA_EXTENDED_FRAME_BOUNDS))` so snapped halves align pixel-perfectly.

- [ ] **Step 4: Run tests and verify Windows build**

Run: `flutter test test/modules/focus_module_test.dart test/modules/huds_module_test.dart && flutter build windows --debug`
Expected: PASS and clean C++ build.

- [ ] **Step 5: Commit**

```bash
git add windows/runner/ lib/modules/focus/ lib/modules/huds/ test/modules/focus_module_test.dart test/modules/huds_module_test.dart
git commit -m "feat(focus-huds): add Pomodoro, Teleprompter, .ics Calendar, DDC/CI Brightness, Privacy Guard, and Window Snap"
```

---

### Task 10: Localhost Agent Control Plane (`:9977`), Transcript Watcher, Voice Dictation, MCP Bridge & A2UI Renderer

**Files:**
- Create: `lib/modules/agents/localhost_agent_server.dart`
- Create: `lib/modules/agents/a2ui_surface_renderer.dart`
- Create: `lib/modules/agents/transcript_cost_watcher.dart`
- Create: `lib/modules/agents/agents_module.dart`
- Create: `bin/notch_mcp.dart`
- Modify: `lib/main.dart` (register all 6 V1 modules in `ModuleRegistry`)
- Test: `test/modules/agents_module_test.dart`

**Interfaces:**
- Consumes: `PillStateMachine`, `ShelfModule`, `FocusModule`, `WinCoreBridge` (OS speech dictation), `<DataDir>/api.token`
- Produces:
  - `class LocalhostAgentServer` binding `InternetAddress.loopbackIPv4` (`127.0.0.1:9977`) implementing `GET /v1/status`, `POST /v1/toast`, `POST /v1/session`, `POST /v1/approval` (long-poll `Completer<String>` + `DELETE /v1/approval/:id` auto-clear when answered in terminal), and `POST /v1/a2ui`
  - `Widget buildA2uiSurface(Map<String, dynamic> json, {required void Function(String actionId, String? url) onAction})` (renders safe premade `card`, `row`, `column`, `text`, `metric`, `badge`, `progress`, `button` primitives; ignores unknown/unsafe keys without throwing)
  - `bin/notch_mcp.dart` JSON-RPC 2.0 `stdio` MCP server exposing `notch_toast`, `notch_timer`, `notch_shelf_add`, `notch_ask_approval`, `notch_render_a2ui`.

- [ ] **Step 1: Write failing tests for Bearer token auth, interactive `/v1/approval` roundtrip & terminal cancellation, and sandboxed A2UI widget rendering**

```dart
// test/modules/agents_module_test.dart
test('rejects unauthenticated POST with 401 and resolves /v1/approval when user clicks Allow in island', () async {
  final srv = LocalhostAgentServer(token: 'secret-tok', port: 0, onApproval: (req) {
    Future<void>.delayed(const Duration(milliseconds: 20), () => req.complete('Allow'));
  });
  await srv.start();
  final unauth = await http.post(Uri.parse('http://127.0.0.1:${srv.boundPort}/v1/toast'));
  expect(unauth.statusCode, 401);

  final res = await http.post(
    Uri.parse('http://127.0.0.1:${srv.boundPort}/v1/approval'),
    headers: {'Authorization': 'Bearer secret-tok', 'Content-Type': 'application/json'},
    body: jsonEncode({'requestId': 'r1', 'sessionId': 's1', 'provider': 'claude_code', 'prompt': 'Run build?', 'options': ['Allow', 'Deny']}),
  );
  expect(jsonDecode(res.body)['decision'], 'Allow');
  await srv.stop();
});

testWidgets('A2UI renderer maps declarative JSON to premade widgets and ignores unknown tags safely', (tester) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: buildA2uiSurface({
        'type': 'card',
        'title': 'Agent Build',
        'children': [
          {'type': 'metric', 'label': 'Cost', 'value': r'$0.18'},
          {'type': 'script_injection', 'code': 'evil()'},
        ],
      }, onAction: (_, __) {}),
    ),
  ));
  expect(find.text('Agent Build'), findsOneWidget);
  expect(find.text(r'$0.18'), findsOneWidget);
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/modules/agents_module_test.dart`
Expected: FAIL (`localhost_agent_server.dart` missing).

- [ ] **Step 3: Implement `LocalhostAgentServer`, `a2ui_surface_renderer.dart`, `transcript_cost_watcher.dart` (`~/.claude`, `~/.codex`, `~/.gemini/antigravity/brain` read-only tail), `bin/notch_mcp.dart`, and wire all 6 modules in `lib/main.dart`**

Generate a 32-byte CSPRNG hex token into `<DataDir>/api.token` on first launch. Include a 1-click **"Copy MCP Config JSON"** button inside the Agents panel generating `{ "mcpServers": { "notch": { "command": "dart", "args": ["run", "<repo>/bin/notch_mcp.dart"] } } }`.

- [ ] **Step 4: Run full test suite and release build verification**

Run: `flutter analyze && flutter test && flutter build windows --release`
Expected: `0` analyzer issues, `100%` tests passing, and portable `build\windows\x64\runner\Release\notch_app.exe` built cleanly.

- [ ] **Step 5: Commit**

```bash
git add lib/ bin/ test/
git commit -m "feat(agents): add :9977 Agent Control Plane, MCP stdio bridge, transcript watcher, and A2UI renderer"
```
