> **Superseded in part by the rescope.** Current decisions are in `plan.md`. Section 1's `HTTRANSPARENT` approach does not work across processes; section 6's agent plane is out of scope.

# Phase 0 Technical Research: Notch App V1.0 (Windows 11)

**Date**: 2026-11-29  
**Feature**: [spec.md](file:///c:/Users/Irtiza/Documents/Projects/Notch%20App/specs/001-notch-master-spec/spec.md)

## 1. Non-Activating, Click-Through Transparent Flutter Window (`WS_EX_NOACTIVATE`)
- **Decision**: Host Flutter inside a fixed-canvas (`760 × 480` logical px) borderless topmost layered window (`WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_NOACTIVATE`) with `DwmExtendFrameIntoClientArea({-1,-1,-1,-1})`, returning `MA_NOACTIVATE` on `WM_MOUSEACTIVATE` and `HTTRANSPARENT` on `WM_NCHITTEST` whenever `(cursorX, cursorY)` falls outside the active `pillBounds` pushed from Dart on state transitions.
- **Rationale**: Resizing an OS `HWND` at 120fps causes DWM jitter and texture reallocation; keeping one transparent canvas and dynamically hit-testing only the active pill rectangle delivers `120 Hz` spring overshoot with zero click interception outside the visible pill and zero keyboard focus theft.
- **Alternatives Considered**: Per-frame `SetWindowPos` window resizing (rejected: DWM flicker); `WS_EX_TRANSPARENT` toggled globally on timer (rejected: race condition on rapid clicks).

## 2. Eager Low-Level Input Interception + Caps Lock Hyper Key + Shake-to-Shelf
- **Decision**: Run a dedicated native C++ thread inside `windows/runner/input_hook.cpp` owning `WH_KEYBOARD_LL` and `WH_MOUSE_LL` with its own `GetMessage` pump:
  - **Velocity + Dwell Gate**: Tracks `(dx, dy, dt)` near the monitor top center; suppresses hover events when `speed > 0.4 px/ms` or when `EVENT_SYSTEM_MOVESIZESTART` is active without `Shift`.
  - **Double-Tap Modifier ("Knock")**: Detects two bare `VK_LCONTROL` key-ups within `280 ms` with zero intervening non-modifier keys.
  - **Caps Lock Hyper Key**: Swallows `VK_CAPITAL`; if released within `220 ms` with no chord key pressed, synthesizes `VK_ESCAPE` via `SendInput`; if held alongside key `K`, synthesizes `Ctrl+Alt+Shift+Win+K` and tracks modifier release state cleanly on `WM_ACTIVATEAPP` / hook teardown so modifiers never stick.
  - **Shake-to-Shelf**: During `VK_LBUTTON` held drag, detects `>= 3` horizontal direction reversals (`> 40 px` amplitude within `450 ms`) and checks `GUIThreadInfo` / cursor drag state to summon the File Shelf.
- **Rationale**: Windows unhooks any `WH_*_LL` callback exceeding `LowLevelHooksTimeout` (`~200 ms`). Isolating hook logic in lock-free C++ guarantees `< 0.05 ms` callback return even during heavy UI work.
- **Alternatives Considered**: `RegisterHotKey` alone (rejected: cannot detect bare modifier double-taps, Caps Lock tap-vs-hold, or cursor velocity).

## 3. WASAPI Per-App Audio Mixer, Real-Time FFT Spectrum & Hardware Mic Mute
- **Decision**: Implement `windows/runner/audio_bridge.cpp` using Windows Core Audio (`IMMDeviceEnumerator`):
  - **FFT Spectrum**: Loopback capture (`AUDCLNT_STREAMFLAGS_LOOPBACK`) on default render endpoint feeding a 256-sample Hann-windowed radix-2 FFT (`16` logarithmic visual bars pushed at `60 Hz` only while audio is playing and pill is visible).
  - **Per-App Mixer + `150%` Focus Boost**: Enumerates `IAudioSessionManager2` sessions per PID (`ISimpleAudioVolume` for `0–100%` + mute); above `100%`, proportionally ducks non-boosted active sessions while scaling master endpoint headroom (`IAudioEndpointVolume`)—100% user-mode, zero kernel APO drivers.
  - **System Mic Mute**: Toggles `IAudioEndpointVolume::SetMute` on `eCapture` (`eCommunications` + `eConsole`).
- **Rationale**: Achieves real music-reactive visuals and universal meeting mute without requiring driver installation or admin privileges.
- **Alternatives Considered**: Virtual Audio Cable / APO driver (rejected: requires Admin installer + reboot, violating zero-residue portability).

## 4. Native OLE File Shelf Drag-In / Drag-Out (`IDropTarget` / `SHDoDragDrop`)
- **Decision**: Register Win32 OLE `RegisterDragDrop` (`CF_HDROP`) for incoming file drops and invoke `SHCreateDataObject` + `SHDoDragDrop` on a dedicated STA helper thread when the user drags staged items *out* of the File Shelf or Screenshot Shelf into Explorer, browsers, or chat apps.
- **Rationale**: Standard cross-platform drop plugins only accept incoming drops and cannot initiate native outbound OS file drags.
- **Alternatives Considered**: Copy-file-to-clipboard only (rejected: breaks Notchy's core drag-into-browser/Slack shelf workflow).

## 5. External Monitor Brightness (`DDC/CI`) & Native HUD Coexistence
- **Decision**: Use `Dxva2.lib` (`GetPhysicalMonitorsFromHMONITOR`, `GetMonitorBrightness`, `SetMonitorBrightness`) on an async worker queue with coalesced slider updates (`max 8 Hz` I2C writes, `400 ms` timeout) paired with `WmiMonitorBrightnessMethods` fallback for internal laptop panels.
- **Rationale**: `DDC/CI` I2C bus transactions block for `40–150 ms` per call; async coalescing keeps UI at 120fps and prevents cheap monitor firmware lockups.
- **Alternatives Considered**: Synchronous UI-thread `SetMonitorBrightness` (rejected: freezes animations).

## 6. Storage, Privacy & Localhost Agent Plane
- **Decision**: Pure Dart atomic JSON storage (`./data/*.json` or `%LOCALAPPDATA%\NotchApp`) + in-RAM search index (`< 1 ms` over 500–1,000 items), ignoring `ExcludeClipboardContentFromMonitorProcessing` / `CanIncludeInClipboardHistory` formats; single `dart:io` HTTP server on `127.0.0.1:9977` with Bearer token (`api.token`) + thin `bin/notch_mcp.dart` stdio-to-HTTP bridge.
- **Rationale**: Zero SQLite/FTS5 native DLLs, zero migration failures, instant human inspectability, and clean single-instance agent communication.
- **Alternatives Considered**: Embedded SQLite FTS5 + dual-mode GUI/stdio executable (rejected: unnecessary complexity for V1).
