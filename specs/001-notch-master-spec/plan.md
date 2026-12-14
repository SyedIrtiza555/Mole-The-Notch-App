---
title: "Notch App V1: Implementation Plan"
type: 🧭 protocol
tags: [notch, plan]
status: 🟢 active
---

# Implementation Plan

**Stack**: Flutter 3.44+ with **no third-party Dart packages**; C++17 in `windows/runner/native/`.

| Thread | Work |
|---|---|
| **Hook** | Low-level hooks, pure state machine, dwell timers |
| **Action worker** | SendInput, window operations, volume |
| **Media worker** | WinRT media session events |
| **Platform/UI** | Flutter, clipboard listener, drag and drop |

- **Click-through**: `WS_EX_TRANSPARENT` while collapsed, `SetWindowRgn` clipped to the pill. `HTTRANSPARENT` is not used (same-thread only).
- **Hover**: the hook thread detects dwell, because a click-through window gets no hover.
- **Anchor**: button-down is held back, then replayed, chorded, or released natively after a timeout.
- **Pure logic** (`gesture_core.h`) has no Win32 dependency and its own test executable.
- **Reactivity**: one notifier per module; only the visible slot or panel listens.

```text
lib/core/             storage, config, bridge, shell
lib/modules/          launcher, clipboard, windows, manual, media, audio, timer, stats, shelf, settings
windows/runner/native/  gesture_core, input_engine, actions, audio, media, services
windows/native_test/    C++ unit tests
```

## Distill
- **Overwatch**: How V1 is put together.
- **Input**: [spec.md](spec.md), [data-model.md](data-model.md), [native-bridge.md](contracts/native-bridge.md).
- **Processing & Cost**: O(1) per input event.
- **Output & Goal**: One portable executable folder.
