# 💤 Plan: sleeping features and switches
rev: 2026-12-03 · agent twin: [AR/TODO.md](../AR/TODO.md) T-5

> **TL;DR** Heavy parts of Notch are off, asleep or awake. They wake only when you ask or when a condition you set allows it, and give their memory back when they sleep. Settings has one switch per feature, with conditions under "More".

**Goal**: Notch at rest is small and predictable. Everything heavy is a **feature** that is **off**, **asleep** or **awake**, that wakes only when the person asks or when a condition they set allows it, and that gives back what it took when it sleeps.

## User scenarios and testing

### Story 1: Notch is light out of the box (P1)

A person installs Notch and uses the island for a day: clock, timer, launcher, quick note, clipboard, shelf. They never open a heavy part.

**Why this priority**: the at-rest footprint is the promise everything else rests on.

**Independent test**: start Notch with default settings, use only the core actions for 10 minutes, read the memory and processor use.

**Acceptance scenarios**:

1. **Given** a first start with default settings, **When** Notch has been at rest for 1 minute, **Then** every heavy feature is off or asleep and Notch uses no more than the at-rest budget (SC-001).
2. **Given** every heavy feature is off, **When** the person uses the clock, timer, launcher, quick note, clipboard and shelf, **Then** each works fully, with no network and no prompt to turn anything on.

### Story 2: A heavy feature sleeps and gives memory back (P1)

The person opens the planner window, works for a while, closes it and goes back to other work.

**Why this priority**: today a closed tool window keeps 25 to 60 MB until Notch restarts; this is the largest leak of footprint.

**Independent test**: read memory at rest, open and close a heavy window three times, read memory again after the sleep delay.

**Acceptance scenarios**:

1. **Given** a heavy window is open, **When** the person closes it, **Then** within the sleep delay the feature is asleep and memory returns to the at-rest budget (SC-002).
2. **Given** a heavy feature is asleep, **When** the person opens it again, **Then** it shows the same content it had, and opens within the wake time (SC-003).
3. **Given** a heavy feature is awake but has not been used for its idle time, **When** that time passes, **Then** it saves its work and falls asleep without the person doing anything.

### Story 3: Switches in Settings, simple first (P2)

The person opens Settings, Features. They see one switch per feature, grouped as **Always on** and **Heavy**. A "More" control on a feature shows when it may run.

**Why this priority**: control and trust; the person decides what may run.

**Independent test**: turn one heavy feature off, check that it cannot be woken by anything but its switch, turn it back on.

**Acceptance scenarios**:

1. **Given** Settings, Features, **When** it opens, **Then** only names, a short line of what each does, its state (off, asleep, awake) and a switch show; conditions stay hidden until "More" is chosen.
2. **Given** a heavy feature is switched off, **When** anything tries to start it (a shortcut, a tray action, a rule, an extension), **Then** it does not start, and the person is told in one line that it is off, with a way to turn it on.
3. **Given** a heavy feature is switched on, **When** the person chooses "More", **Then** they can set its conditions (Story 4) and its idle time.

### Story 4: Conditions keep features from running unexpectedly (P2)

The person allows speech following in the teleprompter only while plugged in and not while presenting.

**Independent test**: set two conditions, unplug, try to wake the feature by its automatic trigger, check it stays asleep; plug in, check it wakes.

**Acceptance scenarios**:

1. **Given** a feature with conditions, **When** any condition is not met, **Then** it does not wake by itself, and an awake feature falls asleep within 5 seconds of a condition ending.
2. **Given** a feature whose conditions are not met, **When** the person turns it on by hand, **Then** it runs this one time and the island says which condition was not met.
3. **Given** a full-screen program or a presentation is in front, **When** a feature has "not while presenting", **Then** it stays asleep and shows nothing.

### Story 5: The island never freezes (P1)

While a heavy feature wakes, sleeps or fails, the person keeps using the island.

**Independent test**: wake and sleep a heavy feature 20 times in a row while hovering and clicking the island; measure the island's response.

**Acceptance scenarios**:

1. **Given** a heavy feature is waking or falling asleep, **When** the person hovers or clicks the island, **Then** it answers within 100 ms.
2. **Given** a heavy feature does not answer within 10 seconds, **When** that time passes, **Then** it is stopped, put to sleep, and the person is told in one line, with "Try again".

### Edge cases

- **Unsaved work at sleep**: a feature never sleeps before its work is saved; if saving fails it stays awake and says so.
- **Wake during sleep**: a request to wake a feature that is falling asleep waits for the sleep to finish, then wakes it once.
- **Two triggers at once**: a shortcut and a rule both waking the same feature wake it once.
- **Low memory on the PC**: when Windows reports low memory, every asleep feature drops its caches at once.
- **Condition flapping**: a condition that changes back within 5 seconds (for example a dropped Wi-Fi) does not wake or sleep a feature.
- **A hand-edited settings file**: an unknown feature or condition is ignored, and Notch still starts.
- **Features that others need**: switching off a feature that another one needs (calendars for the planner) says which one depends on it and asks once.

## Requirements

### Functional requirements

- **FR-110 Two kinds of feature**: every part of Notch is **always on** (light, predictable, works offline: clock, timer, launcher, quick note, clipboard, shelf, input engine, stickies) or **heavy** (planner window, notes editor, calendars sync, teleprompter voice, agent link, media cover art, widgets with live data, extensions). Heavy is the default for anything that keeps a window, a second engine, a listener or the network.
- **FR-111 States**: a heavy feature is **off** (holds nothing; only its saved files remain), **asleep** (stopped; holds no timers, listeners, windows or caches; wakes on use) or **awake**. Its state is visible in Settings and, while awake, as a small mark on the island.
- **FR-112 Switch**: one switch per heavy feature in Settings, Features. Off is final: nothing but that switch wakes it.
- **FR-113 Progressive disclosure**: the Features page shows name, one line, state and switch. "More" on a feature shows its conditions, idle time and what it depends on. Defaults are safe, so a person who never opens "More" gets predictable behaviour.
- **FR-114 Sleep by itself**: an awake feature with no use for its idle time (default 5 minutes, 1 to 60) saves its work and falls asleep. Closing a heavy window starts that feature's sleep at once.
- **FR-115 Give memory back**: falling asleep returns everything the feature took, including all a closed window held, so memory goes back to the at-rest budget.
- **FR-116 Bounded caches**: each feature keeps a cache with a fixed limit while awake; asleep, it keeps only what can be rebuilt from saved files, or nothing. Caches are dropped first when Windows reports low memory.
- **FR-117 Conditions**: a heavy feature may wake by itself only while all its conditions hold. Available conditions: plugged in; not in battery saver; not while a full-screen program or a presentation is in front; within chosen hours; while a chosen program is in front; only with network consent (FR-061).
- **FR-118 What may wake a feature**: only the person (its switch, opening it, a shortcut, a tray action) or a condition they set. Extensions, agents and other features cannot wake a feature that is off.
- **FR-119 Never freeze**: waking, sleeping and failing never block the island; a feature that does not answer in 10 seconds is stopped and the person is told.
- **FR-120 Features as data**: each heavy feature is described as data (name, line, kind, default conditions, idle time, what it depends on), like extensions (FR-057), so a new feature gets its switch, conditions and sleep without new Settings code.
- **FR-121 Nothing lost**: sleep, off, a failed wake and a crash never lose saved work; a feature's files are the same before and after it sleeps.

### Key entities

- **Feature**: a named part of Notch with a kind (always on or heavy), a state, a switch, conditions, an idle time, and the features it depends on.
- **Condition**: a fact about the PC or the person (power, battery saver, presenting, hours, program in front, network consent) that is true or false now.
- **Feature state**: off, asleep or awake, with the time it last changed and why.

## Success criteria

- **SC-001**: At rest with default settings, Notch stays within its budget of **95 MB** and under **1%** of one processor core, measured after 1 minute without use.
- **SC-002**: After a heavy window is closed and the sleep delay has passed, memory is within **5 MB** of what it was before the window opened.
- **SC-003**: An asleep feature is usable again within **1.5 seconds** of the person asking for it.
- **SC-004**: In 20 wake and sleep cycles, the island never takes longer than **100 ms** to answer the pointer.
- **SC-005**: In a week of normal use, **no** heavy feature wakes without the person's action or a condition they set (checked from the feature state log).
- **SC-006**: A person new to Notch can find and turn off a heavy feature in Settings in under **30 seconds**.

## Assumptions

- "Always on" features are already light today (they meet SC-001 together); this work does not slim them further.
- The at-rest budget stays the one in `AGENTS.md` (95 MB); measuring uses `tool/live_check.py` with throwaway data.
- A condition not met blocks only waking by itself; the person's own action always runs the feature once (Story 4, scenario 2).
- The default idle time is 5 minutes; heavy features start **asleep** on a fresh install, except extensions and the agent link, which start **off** (FR-057, FR-061).
- Windows tells Notch about power, battery saver, full screen and low memory; no polling faster than the island already does.

## Decided

- **Wake time against memory**: heavy windows may take up to **1.5 seconds** to open from sleep (SC-003) in exchange for giving all their memory back when closed (SC-002). Agent proposal; the owner can change it.

## Out of scope

- Slimming the always-on features.
- Cloud sync and two-way calendars (already deferred).
- A per-feature memory graph; Settings shows state, not history.

