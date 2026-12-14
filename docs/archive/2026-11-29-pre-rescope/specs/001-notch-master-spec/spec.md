# Feature Specification: Notch App — Context-Reactive Dynamic Island Platform

**Feature Branch**: `001-notch-master-spec`  
**Created**: 2026-11-29  
**Status**: Draft  
**Input**: User request: "Spec a Notch app with features like Notchy (`notchy.dev`), but better — targeting Windows 11 (V1) and Android (V2 + Local LAN Continuity Bridge), with a Full Master Spec + Phased V1/V2/V3 Rollout, ultra-low resource footprint, zero-glitch top-edge physics, context-reactive UI, premade components first, and A2UI as an agent extension."

---

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Zero-Glitch Context-Reactive Island & Command Hub (Priority: P1 — V1 Core)

A Windows 11 user works across fullscreen browsers, IDEs, and external monitors. A sleek pill rests at the top center of their active or chosen display (or stays invisible until needed). Flicking the cursor rapidly to click browser tabs or drag windows into native Windows Snap Layouts never triggers unwanted popups, while resting the cursor intentionally on the pill peeks active tools in `65 ms` and expands smoothly at `120 fps` without stealing keyboard focus from their active editor. Pressing `Ctrl+Alt+K` (or double-tapping a bare modifier key) summons an instant keyboard-first Command Palette.

**Why this priority**: Every feature module depends on a rock-solid, zero-annoyance island shell, low-level hotkey responsiveness, and focus-safe windowing. Without flawless top-edge physics, users uninstall notch apps within hours.

**Independent Test**: Launch the standalone app with zero optional modules enabled; verify `< 0.2%` idle CPU, verify rapid top-edge browser tab clicks and native Aero Snap never misfire, verify `Ctrl+Alt+K` and double-tap modifier open/close the island and restore focus on `Esc`, and verify disabling a module drops its memory/listeners completely.

**Acceptance Scenarios**:

1. **Given** the island is collapsed at the top edge above maximized browser tabs, **When** the user moves the cursor rapidly (`> 1.2 px/ms`) across the top edge to click a browser tab, **Then** the click passes directly to the browser tab with zero island expansion and zero focus loss.
2. **Given** the user is dragging an application window toward the top center of the screen without holding the Notch-Snap modifier, **When** the cursor reaches the top edge, **Then** the island stays out of the way and native Windows 11 Snap Layouts functions normally.
3. **Given** the user is typing in a code editor, **When** they hover the pill to skip a song or view system stats, **Then** keyboard focus remains uninterrupted inside the code editor (`Esc` or moving the cursor away auto-collapses the panel).
4. **Given** any screen-sharing session is active and "Hidden from Screen Capture" is enabled, **When** the user views and interacts with the island locally, **Then** remote viewers and recordings see only the underlying desktop without the island.

---

### User Story 2 - Universal Media, Karaoke Lyrics & Per-App Audio Mixer (Priority: P1 — V1 Media)

While listening to Spotify, Apple Music, YouTube, or local media, the user sees live album art and an audio-reactive spectrum visualizer inside the collapsed pill, with word-synced karaoke lyrics scrolling smoothly underneath. Hovering peeks transport controls; expanding opens a per-app volume mixer (with up to `150%` boost and per-app mute), a one-tap audio output switcher, and a universal hardware-level microphone mute button.

**Why this priority**: Media control and per-app audio mixing are the #1 daily touchpoint cited by Dynamic Island users and replace bulky OS volume flyouts and buried Windows Sound Mixer menus.

**Independent Test**: Play audio simultaneously from a browser and a music app; verify live spectrum bars react to real audio output, verify synced lyrics match track timestamps, adjust one app's volume independently without altering master volume, switch output devices in one click, and verify universal Mic Mute silences system input across call apps.

**Acceptance Scenarios**:

1. **Given** a song is playing in any system-registered media player or browser, **When** the island is collapsed, **Then** album art and real-time audio spectrum bars animate smoothly, and hovering for `65 ms` reveals Play/Pause and Skip controls.
2. **Given** synced lyrics exist for the active track, **When** Synced Lyrics is enabled, **Then** time-synced lines highlight in step with playback position and remain cached locally for offline replay.
3. **Given** multiple applications are outputting sound, **When** the user opens the Sound Mixer chip in the island, **Then** they can mute, lower, or boost (`up to 150%`) any individual app and switch output hardware in one tap.

---

### User Story 3 - Smart Clipboard History, Persistent File Shelf & Instant OCR (Priority: P1 — V1 Productivity)

Throughout the day, the user copies text, URLs, colors, and screenshots, and drags files between fullscreen apps. Shaking the cursor while dragging a file spawns a drop-target shelf that stashes files across restarts (with 1-click Zip/Unzip). Every copied item (except password-manager secrets) lands in a searchable history with a sequential **Copy Stack** (`copy A, B, C -> paste A, B, C` in order), one-tap smart actions (open link, color swatch, format JSON, evaluate math), automatic on-device OCR for copied images, screenshot pin-to-screen, and reusable text snippets.

**Why this priority**: Eliminates constant `Alt+Tab` juggling when moving files between windows, re-copying text, or retyping text locked inside screenshots.

**Independent Test**: Copy a password from a password manager (verify ignored), copy 3 text/image items into Copy Stack and paste them sequentially, search clipboard history by a word inside a screenshot (OCR), shake a dragged file to stash it on the Shelf, restart the app, verify Shelf items persist, and zip/drag them out.

**Acceptance Scenarios**:

1. **Given** a user copies a secret from a password manager marking clipboard data as concealed/excluded, **When** clipboard monitoring is active, **Then** the secret is never recorded in memory or disk history.
2. **Given** a user copies an image containing text or takes a screen capture via the island, **When** they type a word from inside that image into Clipboard Search, **Then** the matching image clip surfaces in `< 50 ms` with one-click "Copy Extracted Text".
3. **Given** a user drags one or more files and shakes the cursor (or drags to the pill), **When** dropped onto the File Shelf, **Then** the files stay staged across app restarts and can be dragged out into any target app or compressed into a `.zip` archive in one click.

---

### User Story 4 - Focus Sessions, Video-Call Teleprompter & System HUDs (Priority: P2 — V1 Focus & HUDs)

When joining a Zoom, Meet, or Teams call, the Context-Reactive Engine automatically surfaces a webcam **Mirror check**, a **Markdown Teleprompter** scrolling directly beneath the top-center webcam so eye contact stays natural, a **Meeting Countdown Ring**, and **System Mic Mute** (with **Privacy Guard** lighting up whenever any app activates the mic or webcam). Outside calls, the user runs chained **Pomodoro** focus timers, **Keep-Awake (Caffeine)** until a chosen time, **Notch Drop Window Snapping**, and sleek notch-native **Volume, Brightness (including external `DDC/CI` monitors), Battery, and Caps Lock HUDs**.

**Why this priority**: Replaces 6+ single-purpose utilities (Caffeine,MonitorControl/Twinkle Tray, Teleprompter, KeyCastr, Pomodoro, Privacy dot) with context-aware islands that appear only when relevant.

**Independent Test**: Start a video/mic stream and verify Privacy Guard + Call/Meeting context tools surface; run a Markdown script in the Teleprompter under the camera; adjust brightness via hotkey on an external `DDC/CI` monitor and verify the notch HUD drives actual hardware luminance; run a Pomodoro session and verify Focus/DND suppresses low-priority popups.

**Acceptance Scenarios**:

1. **Given** any application activates the microphone or webcam, **When** Privacy Guard is enabled, **Then** an unmistakable indicator lights up on the pill within `250 ms` naming the active application.
2. **Given** an external `DDC/CI`-capable monitor is connected, **When** the user presses Brightness Up/Down hotkeys or drags the notch Brightness slider, **Then** both built-in and external display brightness adjust smoothly via a unified notch HUD.
3. **Given** the user holds the configured Window-Snap modifier while dragging any window to the pill, **When** snap zones appear and the user releases the mouse over "Left Half" or "Right Half", **Then** the window tiles cleanly to the chosen screen region.

---

### User Story 5 - AI Agent Mission Control, MCP Server & A2UI Cards (Priority: P2 — V1 AI & Dev)

While AI coding agents (**Antigravity, Claude Code, Codex, Cursor**) run long background tasks in another workspace, the collapsed pill displays live turn progress, token/quota pace, and cost alerts. When an agent pauses on a tool permission or clarifying question, an interactive **Allow / Deny / Reply** island pops on the notch—answering there sends the response directly back to the agent (and answering in the terminal clears the island automatically). External agents can also connect via the built-in **MCP Server** and push rich declarative status/action cards through the **A2UI Extension**.

**Why this priority**: Directly leaps past `notchy.dev`'s unshipped roadmap by turning the notch into a live multi-agent cockpit for modern AI-assisted engineering.

**Independent Test**: Connect an MCP client or CLI hook script to the local token-signed API; trigger a simulated tool-permission prompt, budget warning, and A2UI JSON card; verify Allow/Deny returns the decision to the caller within `100 ms` and A2UI renders using safe premade Flutter primitives.

**Acceptance Scenarios**:

1. **Given** a connected coding agent blocks on a command/permission approval, **When** the hook fires, **Then** an Allow/Deny island surfaces on the notch; clicking Allow unblocks the agent, or resolving it in the terminal dismisses the island within `500 ms`.
2. **Given** an AI agent sends a valid declarative **A2UI** payload via MCP or localhost API, **When** the A2UI Extension is enabled, **Then** the card renders inside the island using native themed Flutter widgets without executing arbitrary scripts or breaking layout bounds.

---

### User Story 6 - Android Punch-Hole Dynamic Island & Encrypted PC Bridge (Priority: P3 — V2 Mobile & Continuity)

On their Android phone, the user gets the same 120Hz Dynamic Island around their front camera punch-hole (media, lyrics, timers, clipboard/share shelf, call/battery islands) with `0%` battery drain while the screen is off. Once paired via QR code over local Wi-Fi, their **Windows 11** and **Android** islands merge via an encrypted **Local LAN Continuity Bridge**: dropping a file into the PC notch makes it downloadable on the phone's notch, incoming phone calls pop an Answer/Mute/Decline island on Windows, and SMS 2FA verification codes surface a 1-click **Copy OTP** button on the PC notch.

**Why this priority**: Gives Windows + Android users the seamless cross-device magic that previously existed only for Mac + iPhone owners, with zero cloud servers or subscriptions.

**Independent Test**: Install on Android 10+ and pair via QR code with Windows over local Wi-Fi (internet unplugged to prove pure LAN); verify punch-hole alignment and zero CPU when screen is off; drop a file on Windows Shelf and open it on Android; send a test SMS containing a 6-digit OTP to Android and click "Copy Code" on the Windows notch.

**Acceptance Scenarios**:

1. **Given** the Android device screen turns off, **When** the overlay service receives screen-off state, **Then** all animations and sensors suspend immediately so background CPU drops to `0.0%`.
2. **Given** Windows and Android are paired on the same LAN, **When** an SMS or notification containing a one-time verification code arrives on Android, **Then** a transient 1-click "Copy OTP" island appears on Windows within `1 second` over mutual-TLS and expires automatically after `45 seconds`.
3. **Given** paired devices on the same LAN, **When** a user shares a file to "Notch Shelf" on Android (or drops it into the Windows Shelf), **Then** the file transfers directly peer-to-peer with live progress on both islands.

---

### User Story 7 - Power Developer & Media Pro Expansion Pack (Priority: P4 — V3 Ecosystem)

Power users optionally enable V3 expansion modules: an embedded `ConPTY` **Notch Terminal**, **Listening Ports & Process Killer**, **GitHub PR Monitor**, **Offline Image/Video/Audio Converter + Background Removal**, **Window Watch** (monitors a cropped region of any app via local OCR and alerts when a build `%` or status changes), **Ask About the Screen** (`Circle to Search`), **Desktop Widgets**, and an **Open Declarative Plugin SDK**.

**Why this priority**: Completes full 78+ feature parity-plus over `notchy.dev` cleanly inside the modular architecture without delaying the core Windows V1 and Android V2 launches.

**Independent Test**: Enable Port Killer, start a local server on `localhost:3000`, verify it appears in the island and terminates cleanly on click; crop a changing counter window with Window Watch and verify an alert island fires when the text updates.

**Acceptance Scenarios**:

1. **Given** a local process is listening on a TCP development port, **When** the user opens Ports in the island and clicks Kill, **Then** the process terminates and the port frees immediately.
2. **Given** the user selects a screen region with Window Watch, **When** the visible text in that region changes, **Then** an alert island notifies the user while retaining zero saved screenshots on disk.

---

### Edge Cases

- **Multi-Monitor, Mixed DPI & Hot-Unplug**: When an external monitor (`100%` DPI) is unplugged while a laptop panel (`150%`–`200%` DPI) remains active, the island MUST relocate cleanly to the primary display within `500 ms` with crisp per-monitor DPI scaling and never remain stranded off-screen.
- **Fullscreen Exclusive Games & Presentations**: When a fullscreen DirectX/Vulkan game or presentation app occupies the active monitor, passive hover expansion MUST auto-suppress (unless explicitly whitelisted or invoked via global hotkey).
- **Hook Timeout Resilience**: Even if the UI thread experiences heavy system load, low-level keyboard/mouse interception MUST respond in `< 1 ms` so the OS never experiences cursor stutter or silently drops hotkeys.
- **Corrupted Config / Sudden Power Loss**: If power fails mid-save, startup MUST detect an incomplete write and automatically restore the latest valid timestamped backup without losing settings or crashing.
- **Rapid Clipboard Bursts & Large Media**: Copying a `100 MB` bitmap or rapid bursts of 20 clips in `2 seconds` MUST enforce configurable size caps and deduplication without spiking RAM or freezing the UI.
- **LAN Disconnect Mid-Transfer (V2)**: If Wi-Fi drops while transferring a file between Windows and Android shelves, transfer state MUST fail gracefully with a clear "Retry" action and delete partial temp chunks cleanly.

---

## Requirements *(mandatory)*

### Functional Requirements

#### Core Shell, Physics & Lifecycle (V1)
- **FR-001**: System MUST render a floating, animated top-edge Dynamic Island pill on any chosen monitor (or follow the active monitor) at the display's native refresh rate (up to `120 Hz+`).
- **FR-002**: System MUST allow every pixel outside the currently visible pill/panel geometry to pass mouse clicks directly through to underlying windows with zero focus interception.
- **FR-003**: System MUST maintain foreground focus in the user's active application during passive peeks, button clicks, sliders, and drag-and-drop actions, requesting keyboard focus ONLY when an explicit text-input view inside the island is opened (and restoring prior window focus on `Esc` or close).
- **FR-004**: System MUST gate hover expansion using cursor velocity and dwell duration so fast cursor movements toward browser tabs or window controls never trigger expansion, and MUST suppress hover expansion during native OS window drags unless the user holds the configured Notch-Snap modifier.
- **FR-005**: System MUST support up to 3 concurrent Live Activities side-by-side in the collapsed pill ranked by urgency, and dynamically assemble expanded Home cards based on active foreground context (meetings, coding/agents, media, file drag).
- **FR-006**: System MUST load features through an isolated module lifecycle where disabled modules allocate zero background timers, zero OS listeners, and zero retained state.
- **FR-007**: System MUST provide a global keyboard-first **Command Palette** (`Ctrl+Alt+K` default), **Double-Tap Bare Modifier ("Knock")** triggers (with chord protection so `Ctrl+C` never misfires), and optional **Caps Lock Hyper Key** (`Hold = Ctrl+Alt+Shift+Win`, `Quick Tap = Esc`).
- **FR-008**: System MUST support a **Hidden from Screen Capture** privacy toggle that excludes the island from screen-recording and screen-sharing streams while remaining visible locally.
- **FR-009**: System MUST persist settings and local data in a single user-owned directory (supporting `NOTCH_DATA_DIR` override and `./data` portable mode) using atomic file writes and automatic timestamped config backups.

#### Media, Lyrics & Audio Engine (V1)
- **FR-010**: System MUST display universal Now Playing metadata, artwork, scrubbing, and transport controls for active system media sessions and browsers, including a pop-out floating mini-player option.
- **FR-011**: System MUST fetch, cache locally, and render time-synced lyrics matching current media playback timestamps.
- **FR-012**: System MUST render a real-time audio spectrum visualizer driven by actual system audio output FFT rather than synthetic animations.
- **FR-013**: System MUST provide a 100% user-mode **Per-App Sound Mixer** (`0–100%` per-app level, mute, plus up to `150%` perceived Focus Boost via smart ducking of non-boosted apps and master headroom—requiring zero kernel audio drivers), a one-tap **Audio Output Switcher**, and a universal hardware-level **System Mic Mute** toggle.

#### Clipboard, File Shelf, OCR & Snippets (V1)
- **FR-014**: System MUST record local Clipboard History (text, links, colors, images, files) with pinned favorites that survive history clearing, while strictly ignoring password-manager concealed/excluded clipboard entries and user-excluded apps.
- **FR-015**: System MUST provide a **Copy Stack** mode allowing users to copy multiple items sequentially and paste them out in FIFO order, plus one-tap **Smart Actions** for URLs, hex colors, emails, JSON formatting, and arithmetic expressions.
- **FR-016**: System MUST run automatic on-device OCR on copied images/screenshots so users can extract text in one tap and search clipboard history by words appearing inside images.
- **FR-017**: System MUST provide a persistent drag-and-drop **File Shelf** summonable at the top pill or mid-drag via **Shake-to-Shelf**, supporting multi-file drag-out, one-click `.zip` compression/extraction, and **Screenshot Auto-Staging + Pin-to-Screen** (floating reference image above windows).
- **FR-018**: System MUST provide **Text Snippets** insertable from the Command Palette or keyword triggers without overwriting clipboard history.

#### Focus, Meetings, Hardware HUDs & Windows (V1)
- **FR-019**: System MUST provide a **Pomodoro & Focus Timer** (chained intervals, streaks, 7-day focus summary), a zero-drift **Stopwatch**, and a **Keep-Awake (Caffeine)** toggle (indefinite, fixed duration, or until a target clock time), while respecting OS Focus / Do Not Disturb states.
- **FR-020**: System MUST provide a **Webcam Teleprompter** (Markdown rendering with adjustable scroll speed and font size positioned directly under the camera), a one-tap **Camera Mirror**, and an upcoming **Calendar Countdown Ring** powered by zero-login `.ics` / iCal feed URLs and local `.ics` files.
- **FR-021**: System MUST render compact user-mode island HUDs for **Volume, Brightness (including external `DDC/CI` monitors), Battery / Full-Charge Unplug Alert (`80–100%` threshold), Bluetooth Device Batteries, USB Drive Safe Eject, Download Completion, Caps Lock, Keyboard Cleaning Lock, Keystroke Visualizer (password-safe), and Live CPU/RAM/Network Stats**.
- **FR-022**: System MUST display an instant **Privacy Guard** indicator whenever any process activates the microphone or webcam, identifying the active application.
- **FR-023**: System MUST provide **Notch Drop Window Snapping** (tiling windows into halves, quarters, or fullscreen when dragged to the notch with modifier/dwell) plus modifier-drag window move/resize.

#### Agent Mission Control, MCP & A2UI Extension (V1)
- **FR-024**: System MUST provide an opt-in, token-authenticated localhost API and built-in **MCP Server** allowing CLI coding agents (**Claude Code, Codex, Gemini CLI**) via official hooks/transcripts and GUI IDEs (**Antigravity, Cursor**) via MCP tools / session-log watchers to publish live turn status, quota/budget pace alerts, and interactive **Allow / Deny / Reply** permission islands, plus hold-hotkey **Voice-to-Agent Dictation** via native OS speech recognition.
- **FR-025**: System MUST include a sandboxed **A2UI Extension Module** capable of rendering declarative JSON widget surfaces sent by authorized agents using native themed UI components without arbitrary script execution.

#### Android Overlay & Local Continuity Bridge (V2 — Deferred After V1 Ship)
- **FR-026**: On Android 10+, System MUST render a touch- and gesture-responsive Dynamic Island aligned to the device's physical camera cutout (`DisplayCutout`) as a non-dialer companion app (distributed via direct APK with `CompanionDeviceManager` pairing) featuring Media/Lyrics, Timer, Shelf, Call, and HUD islands, automatically suspending rendering and sensors (`0.0%` CPU) whenever the screen turns off.
- **FR-027**: System MUST provide serverless **QR-Paired Local LAN Continuity** (mDNS discovery + mutual-TLS encryption) between Windows and Android supporting **Cross-Notch File Shelf transfers**, opt-in **Encrypted Clipboard Sync**, **Android Call Island relay** (Answer/Decline on PC via non-dialer `TelecomManager`), and **1-Click 2FA OTP Code relay** (auto-expiring after `45 s`).

#### Power Expansion & Plugin Ecosystem (V3)
- **FR-028**: System MUST support V3 expansion modules through the same zero-RAM module contract: embedded **PTY Notch Terminal**, **Listening Ports & Process Killer**, **GitHub PR Island**, **Offline Media/Image Converter + Background Removal**, **Window Watch** (region OCR change alerts), **Ask About the Screen**, **Desktop Widgets**, and a **Declarative Custom Widget SDK**.

### Key Entities

- **`IslandActivity`**: A live or transient event surfaced in the pill (`id`, `sourceModule`, `priorityTier`, `urgencyScore`, `collapsedSlotData`, `autoDismissAfter`, `contextTags`).
- **`NotchModule`**: A toggleable capability unit (`id`, `phase`, `enabled`, `permissionsRequired`, `hotkeys`, `contextTriggers`).
- **`ClipboardItem`**: A locally stored copy entry (`id`, `timestamp`, `contentType`, `plainText`, `ocrText`, `previewMeta`, `isPinned`, `stackIndex`, `sourceApp`).
- **`ShelfItem`**: A staged file or screenshot reference (`id`, `filePath`, `mimeType`, `sizeBytes`, `createdAt`, `isPinnedOverlay`).
- **`AgentSession`**: Live telemetry and pending interactive state for an AI coding tool (`sessionId`, `provider`, `workspace`, `turnState`, `costSpent`, `budgetLimit`, `pendingApproval`, `a2uiSurface`).
- **`PairedPeer` (V2)**: Cryptographic identity and connection state for a linked Windows/Android device (`deviceId`, `displayName`, `publicKeyFingerprint`, `lastSeenIp`, `syncPolicies`).

---

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001 (Idle Efficiency)**: With the island collapsed and idle, the application consumes **`< 0.2%` CPU** on Windows 11, **`0.0%` CPU** on Android when the screen is off, and **`< 45 MB` private app heap (`< 95 MB` total OS Working Set including the warm 120Hz Direct3D11 GPU swapchain)** with default V1 modules active.
- **SC-002 (Zero-RAM Module Isolation)**: Disabling any optional module releases `100%` of its active listeners/timers and reduces its module heap footprint to zero within `2 seconds`.
- **SC-003 (Fluidity & Responsiveness)**: Expand, collapse, and Live Activity morph animations maintain **`>= 99%` frame delivery at native display refresh (`60–120 Hz`)**, and global hotkeys / Command Palette respond in **`< 30 ms`**.
- **SC-004 (Zero Top-Edge Misfires)**: Across 100 rapid cursor flicks (`> 1.2 px/ms`) to click maximized browser tabs or trigger native Windows Snap Layouts, **0 accidental island expansions (`0%` false-positive rate)** occur.
- **SC-005 (Zero Focus Theft)**: Across all passive hover peeks, transport clicks, volume/mixer adjustments, and shelf drops, the user's active text editor retains keyboard focus **`100%` of the time**.
- **SC-006 (Instant Search & OCR)**: Searching 5,000 local Clipboard History entries (including text extracted via on-device OCR from screenshots) returns matching results in **`< 50 ms`**.
- **SC-007 (Privacy Integrity)**: `100%` of clipboard copies flagged concealed/excluded by password managers and `100%` of keystrokes typed into password fields are omitted from storage and display, with **`0` unrequested outbound network calls** at baseline.
- **SC-008 (LAN Continuity Latency — V2)**: Over a standard local Wi-Fi network, Android 2FA OTP codes and Incoming Call islands appear on the paired Windows notch in **`< 1.0 second`**, and cross-notch file drops stream at **`>= 25 MB/s`** on 5 GHz Wi-Fi.

---

## Assumptions & Dependencies

- **Windows Baseline**: Targets **Windows 11 (`22H2+`, x64 & ARM64)** where modern DWM composition, WinRT `GlobalSystemMediaTransportControls`, `Windows.Media.Ocr`, and `WDA_EXCLUDEFROMCAPTURE` are guaranteed present out of the box.
- **Android Baseline (V2)**: Targets **Android 10+ (API 29+)** where official `DisplayCutout` geometry and `AudioPlaybackCapture` APIs exist; requires explicit user opt-in to Overlay (`SYSTEM_ALERT_WINDOW`) and Notification/Accessibility permissions per enabled module.
- **Optional External Services**: Synced lyrics query `LRCLIB` (public, no account) with local caching; weather/stocks (when enabled) query keyless public endpoints; no account or cloud login is ever required to run the app.
