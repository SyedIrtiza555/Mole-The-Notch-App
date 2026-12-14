> **Superseded by the rescope**: see `specs/001-notch-master-spec/` (spec, plan, tasks).

# System & Product Design: Notch App (Windows 11 + Android Dynamic Island)

- **Date**: 2026-11-29
- **Status**: Validated via Builder Check — Awaiting User Sign-Off
- **Target Platforms**: **Windows 11 (V1 Flagship)** & **Android 10+ (V2 + Local Continuity Bridge)**
- **Reference Benchmark**: `notchy.dev` (`v2.0.14`, 78 features) — redesigned to eliminate macOS lock-in, WebView bloat, top-edge hover misfires, and static tab clutter.

---

## 1. Intent & Why

MacBook users have `notchy.dev` and Apple Continuity, while **Windows 11 + Android** power users and developers are stuck with fragmented tray utilities or laggy WebView "Dynamic Island" clones (`100–180 MB` RAM) that stutter on hover, break Windows 11 **Aero Snap**, and offer only shallow media widgets.

We are building a **120Hz GPU-rendered, near-zero-idle-CPU Dynamic Island & Agent Mission Control** for **Windows 11** and **Android**, linked by an **encrypted, serverless Local LAN Continuity Bridge**. Every daily micro-workflow—music & synced lyrics, per-app volume mixing, clipboard stack & OCR, drag-and-drop file shelf, webcam teleprompter, system HUDs, and live AI coding agent approvals—lives in one calm, context-aware pill at the top of the screen.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
1. **Unbreakable 120Hz Fluidity, Tiny Footprint**: `< 0.2%` idle CPU, `< 45 MB` private app heap (`< 95 MB` total OS Working Set including warm Direct3D11/Impeller 120Hz GPU swapchain on Windows; `< 85 MB` PSS on Android when screen is on, `0%` CPU when screen is off), zero frame drops during spring morphing, and **zero RAM/CPU allocated to disabled modules**.
2. **Zero-Glitch Top-Edge Physics**: Never misfire when flicking the mouse to browser tabs, window close buttons, or Windows 11 **Snap Layouts**.
3. **Context-Reactive Zero-Clutter UI**: Automatically surface the 1–3 tools relevant to what is happening right now (meeting tools during calls, build/agent islands during coding, media/lyrics during playback) instead of forcing users through 78 static tabs.
4. **Eager Low-Level OS Interception**: Sub-millisecond global hotkeys, double-tap modifier ("Knock"), Caps Lock Hyper Key, media/brightness HUD capture, and mouse-drag tracking on a dedicated native thread that never blocks OS input.
5. **Premade UI First + A2UI Extension**: Ship rock-solid, strongly typed premade Flutter components for all built-in modules, while exposing an **A2UI declarative JSON extension surface** + **MCP Server** for AI agents (**Antigravity, Claude Code, Codex, Cursor**).
6. **Serverless Windows ↔ Android Continuity (V2)**: Instant peer-to-peer LAN File Shelf sync, encrypted Clipboard/OTP forwarding, and Android Incoming Call islands on Windows—with zero cloud accounts.
7. **Zero-Residue User-Mode Portability**: 100% user-mode execution (**zero kernel drivers, zero system APOs, zero elevated `SYSTEM` daemons**), portable local data directory (`%LOCALAPPDATA%\NotchApp` or `./data` / `NOTCH_DATA_DIR`), atomic file saves, timestamped automatic config backups, and clean exit with console/OS state fully restored.

### Non-Goals
- **macOS / iOS / Linux builds**: Explicitly out of scope; 100% engineering focus goes to **Windows 11** and **Android**.
- **Cloud accounts, paid relay servers, or telemetry**: All features run locally on-device or peer-to-peer over the user's LAN (optional user-supplied API keys only if they invoke cloud LLM queries).
- **Replacing full desktop apps**: The Notch is for **< 10-second glanceable & transient actions** (e.g., quick note, quick mix, quick file drop, agent approve/deny), not writing long documents or editing timelines.

### Anti-Goals (Failure Conditions Even If It "Works")
- **Focus Theft**: Clicking or hovering a passive HUD or media peek must **never** steal keyboard focus (`Alt+Tab` order or active editor cursor) from the user's foreground window.
- **Input Lag**: A UI frame stall must **never** delay mouse movement or keystrokes (`WH_KEYBOARD_LL` / `WH_MOUSE_LL` timeout hazard).
- **78-Tab Dashboard Slop**: Never render a dense grid of unrelated widgets simultaneously; calm, minimal resting state wins every time.
- **Password Leakage**: Clipboard history and Keystroke HUD must **never** record password-manager copies or secure password fields.

---

## 3. Architectural Approaches Considered

| Approach | Summary | Trade-offs | Verdict |
| :--- | :--- | :--- | :--- |
| **A. Flutter GPU UI + Thin Native Platform Cores (Win32/WinRT C++ FFI + Android Kotlin)** | Shared 120Hz Flutter UI engine paired with native C++20 DLL (`dart:ffi`) on Windows and Kotlin services on Android; A2UI via native Flutter widget catalog. | **Pros**: One unbreakable GPU layout engine across Windows & Android; zero WebView2/Chromium RAM bloat (`~30–45 MB`); first-class `genui`/A2UI fit.<br>**Cons**: UI written in Dart/Flutter rather than React/TSX. | **SELECTED (User Approved)** |
| **B. Hybrid Native Micro-Pill + React Expanded Panel (`Wails+Go` + `Kotlin WebView`)** | `< 10 MB` native Direct2D/Kotlin Canvas draws collapsed pill; React WebView wakes on expand. | **Pros**: Keeps React + Go; tiny idle RAM.<br>**Cons**: Two separate rendering engines to style/sync; cold-wake seams between collapsed pill and expanded panel; Wails doesn't run on Android. | Rejected |
| **C. Always-On React WebView (`Wails` / `Tauri v2`)** | Single React app always mounted inside WebView2 (Windows) and System WebView (Android overlay). | **Pros**: Fastest React UI reuse.<br>**Cons**: `90–180 MB` idle RAM; high risk of Android OEM battery killer terminating an always-on WebView overlay. | Rejected |

---

## 4. Simplified 3-Layer Architecture

To keep V1 lean, debuggable, and fast to ship, we strip out external DLL builds, native database engines, and multi-daemon IPC in favor of **3 clean layers inside one single executable**:

```mermaid
flowchart LR
  subgraph App["Single Process: NotchApp.exe (Windows V1) / APK (Android V2)"]
    UI["1. Flutter 120Hz UI\n(3-State Pill + Premade Cards + A2UI Card)"]
    State["2. Pure Dart Core\n(Module Registry + Atomic JSON Store + 127.0.0.1 HTTP)"]
    Native["3. Thin Runner Bridge (~500 LOC)\n(windows/runner C++ OR Android Kotlin)"]
  end

  Agents["CLI Hooks & Thin MCP Script"] -->|"HTTP JSON :9977"| State
  UI <--> State
  State <-->|"Platform Channels"| Native
```

### 4.1 Thin Native Runner Bridge (No Separate DLL Project)
Instead of maintaining a separate `dart:ffi` C++20 library with shared-memory structs and lock-free ring buffers, **all Windows OS hooks live directly inside Flutter's built-in `windows/runner/` (~500 lines of C++)** communicating over standard Flutter `MethodChannel` / `EventChannel`:
- **Window Shell (`flutter_window.cpp`)**: Sets `WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_NOACTIVATE` + `WM_MOUSEACTIVATE -> MA_NOACTIVATE` + `WDA_EXCLUDEFROMCAPTURE`. Flutter sends the pill's current `[x, y, width, height]` only when state changes (Collapsed, Peek, Expanded), and `WM_NCHITTEST` returns `HTTRANSPARENT` outside that box—**zero 120Hz shared-memory polling needed**.
- **Dedicated Input Thread**: Runs `WH_KEYBOARD_LL` and `WH_MOUSE_LL` on one lightweight C++ message-loop thread so OS mouse/keyboard input never stalls, forwarding only matched hotkeys and top-edge hover enter/leave events to Dart.
- **4 Focused Native Helpers**:
  1. **Audio (`WASAPI`)**: Per-app volume/mute, master mic mute, and lightweight audio meter/FFT samples.
  2. **Media & OCR (`WinRT`)**: `GlobalSystemMediaTransportControls` (Now Playing) + `Windows.Media.Ocr`.
  3. **Monitor & Power**: Async `DDC/CI` brightness + battery state.
  4. **Privacy & Window Bounds**: Reads Windows 11 `CapabilityAccessManager\ConsentStore` registry notifications for instant Mic/Webcam active app detection (zero invasive hooks!) + `SetWindowPos` for window tiling.

### 4.2 Predictable 3-State Pill Engine (Replaces Complex Scoring Router)
Instead of a complex multi-tier urgency scoring algorithm that constantly rearranges UI, the island runs a **deterministic 3-State Machine**:
1. **Collapsed Pill**: Shows at most **2 side-by-side live slots** (e.g., *Media/Lyrics* on left + *Timer/Agent* on right). Hovering (`< 0.4 px/ms` for `65 ms`) peeks inline controls; dragging a window without holding `Shift` keeps the pill dormant so **Windows 11 Aero Snap** never collides.
2. **Toast Overlay (`2.5 s`)**: Brief self-dismissing pill for Volume, Brightness, Mic Mute, Battery Alert, or Agent Approval—then snaps right back to State 1.
3. **Expanded Panel**: Fixed, muscle-memory icon bar of enabled modules at the top + **one Context Strip** matched by foreground `.exe` name (e.g., `Zoom.exe` → Teleprompter + Mic Mute; `Code.exe`/`Cursor.exe` → Agent Status + Clipboard). Everything else opens via **`Ctrl+Alt+K` Command Palette**.

### 4.3 Module Contract & Zero-RAM Lifecycle
Every feature implements a 4-method `NotchModule` class (`enable()`, `disable()`, `buildPillSlot()`, `buildPanel()`). Turning a module off calls `disable()`, cancelling its subscription and freeing its state cleanly.

### 4.4 Zero-Database Storage (`./data/*.json` + In-Memory Index)
- **No SQLite / FTS5 / Credential Manager bloat in V1**: Searching 1,000 clipboard items + OCR text in pure Dart RAM takes **`< 1 ms`**.
- All state lives in `%LOCALAPPDATA%\NotchApp` (or `./data` beside the `.exe` for portable mode):
  - `config.json`, `clipboard.json` (capped at e.g. 500 text items + `./data/clips/` images), `snippets.json`, `shelf.json`, and `api.token` (protected by current-user Windows file ACLs).
  - Every write uses a 20-line helper (`write temp -> flush -> atomic rename` + 3 rolling `.bak` files).
- **Privacy**: Ignores Windows concealed clipboard formats (`ExcludeClipboardContentFromMonitorProcessing`, `CanIncludeInClipboardHistory`) and suppresses Keystroke HUD in password inputs.

### 4.5 Single Localhost JSON Endpoint (`127.0.0.1:9977`) for Agents, MCP & A2UI
- Instead of embedding dual HTTP + stdio MCP servers inside the GUI binary, the Flutter app runs **one tiny `dart:io` `HttpServer` on `127.0.0.1:9977`** (`POST /notify`, `POST /approval`, `POST /a2ui`, `GET /status`).
- CLI hooks (`Claude Code`, `Codex`) post JSON directly via `curl`, and a **30-line standalone MCP bridge script** forwards MCP tool calls (`notch.*`) to `:9977`—eliminating single-instance lock conflicts.
- **A2UI Extension**: Maps incoming declarative JSON (`Card`, `Row`, `Text`, `Badge`, `Button`, `Progress`) straight onto premade Flutter widgets.

### 4.6 Windows ↔ Android Local Continuity Bridge (V2)
- **Distribution & Non-Dialer Companion Model**: Targets direct **sideloaded APK** distribution (GitHub Releases / Obtainium) paired via Android `CompanionDeviceManager` so `NotificationListenerService` and Android 15 sensitive OTP notifications work cleanly (with a Play-Store-compatible reduced-permission build flavor kept modular). Runs strictly as a **non-dialer companion** (never replaces the user's Default Phone app).
- **Discovery & Pairing**: Advertises `_notchapp._tcp.local.` via mDNS on local Wi-Fi/LAN. One-time pairing scans a **QR code** displayed inside the Windows notch containing the device public key fingerprint + ephemeral pairing PIN.
- **Transport**: Direct peer-to-peer **TLS 1.3** socket with pinned Ed25519/X25519 device certificates. Zero internet/cloud dependency.
- **Synced Capabilities**:
  1. **Cross-Notch File Shelf**: Drop files on PC → instant notification/download on Android shelf (chunked streaming up to multi-GB LAN speeds), and Android Share Sheet → *"Send to PC Notch"*.
  2. **Encrypted Clipboard & Copy Stack Sync** (opt-in toggle, ignores password manager clips).
  3. **Call Island Relay**: Android `NotificationListenerService` + `TelecomManager` streams caller name + state to Windows pill with **Answer / Decline** actions (matching non-dialer Android OS boundaries cleanly without `ROLE_DIALER`).
  4. **1-Click 2FA OTP Relay**: Regex + heuristic OTP detector on Android notifications pushes a transient `Copy 6-Digit Code` island to Windows that auto-clears after `45 s` or first paste.

---

## 5. Phased Delivery Roadmap & Planning Boundary (User Approved)

> **Immediate Implementation Plan Horizon**: The upcoming implementation plan (`writing-plans` / Phase 1 execution) builds **Phase 1 (`V1.0` Windows 11 Flagship) ONLY**, while keeping `NotchModule` and `ContinuityBridge` interfaces clean so Phase 2 and Phase 3 attach with zero core rewrites.

| Phase | Target | Included Pillars & Milestones |
| :--- | :--- | :--- |
| **Phase 1 (`V1.0`)** | **Windows 11 Flagship *(Active Build Target)*** | **Core Shell & Top-Edge Physics** + **Media & Audio** (Now Playing, LRCLIB synced lyrics, WASAPI FFT & user-mode per-app mixer, mic mute) + **Clipboard, File Shelf & OCR** (History, Copy Stack, Smart Actions, Shake-to-Shelf, Zip, Screenshot Pin, WinRT OCR, Snippets) + **Focus & Meetings** (Pomodoro, Stopwatch, Caffeine, Webcam Teleprompter, Camera Mirror, `.ics` Calendar countdown) + **System HUDs & Window Tools** (Volume/Brightness/Battery alert islands, `DDC/CI` brightness, CPU/RAM stats, Privacy Guard, Command Palette, Knock, Hyper Key, Notch Drop Window Snapping) + **Agent Mission Control & A2UI Extension**. |
| **Phase 2 (`V2.0`)** | **Android 10+ Overlay & LAN Bridge** | **Android Punch-Hole Dynamic Island** (Kotlin cutout overlay, Media/Lyrics, Shelf, Timer, HUDs, zero-drain screen-off sleep) + **Encrypted Windows ↔ Android Continuity Bridge** (LAN File Drop, Clipboard Sync, Call Answer/Decline Island Relay, 1-Click 2FA OTP Relay). |
| **Phase 3 (`V3.0`)** | **Power Pro & Open Ecosystem** | **ConPTY Notch Terminal**, **Listening Ports & Process Killer**, **GitHub PR Island**, **Offline Image/Audio/Video Converter + Background Removal**, **Window Watch** (region OCR change monitor), **Ask About the Screen** (`Circle to Search`), **Desktop Widgets**, and **Open Declarative Plugin SDK**. |

---

## 6. Explicit Architect Calls (Simplified)

1. **In-Runner C++ (`windows/runner`) Instead of External FFI DLL**: Keeping ~500 lines of Win32/WinRT C++ directly inside Flutter's built-in runner over `MethodChannel`/`EventChannel` eliminates separate CMake DLL builds, C-struct marshaling, and 120Hz shared-memory synchronization.
2. **Atomic JSON + In-Memory Search (Zero SQLite in V1)**: Dart searches 1,000 clipboard + OCR items in `< 1 ms` in RAM, eliminating native SQLite/FTS5 binaries and schema migrations while keeping `./data/*.json` 100% portable and human-readable.
3. **100% User-Mode Audio Boost & Battery Alert (Zero Drivers)**: `100–150%` Focus Boost uses smart ducking of non-boosted apps + master headroom, and `80–100%` Full-Charge runs as an unplug alert HUD—preserving zero-installer portability.
4. **Single Localhost HTTP API (`:9977`) + Thin MCP Script**: Avoids dual-mode GUI/stdio process collisions while supporting Claude Code, Codex, Cursor, and Antigravity cleanly.
5. **Zero-Login `.ics` Calendar Source & Non-Dialer Android V2**: V1 Calendar reads `.ics` URLs/files without OAuth bloat; V2 Android runs as a sideloaded non-dialer APK companion.
6. **Navigation Consistency (`<development_style>`)**: `Esc` steps back (`sub-view -> Home -> collapse & restore focus`); `Ctrl+C` copies the active item cleanly.
