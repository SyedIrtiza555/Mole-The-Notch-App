# VERIFY: intense verification plan for an outside agent | rev: 2026-12-04
for: opencode (or any coding agent) testing Notch on the owner's PC, then writing one report that Claude acts on.
scope: branch `settings-tasks`, from the commit you start on (record its sha). Windows 11, Flutter 3.44+, Dart 3.12.2.

## 0. Rules (break one = stop and report)
- R1 **Never capture the owner's desktop** (no screenshots, screen recording, OCR of the screen) and **never send input to it** (no mouse/keyboard automation, SendInput, AutoHotkey, UI automation). Everything below is headless: tests, renders into `build/renders`, and `tool/live_check.py`, which reads only Notch's own windows and counters with every input hook off.
- R2 **Do not stop a running `notch_app.exe`** you did not start. If one runs, the live checks refuse to start: mark them BLOCKED and ask the owner to quit Notch from its tray icon.
- R3 **Read-only on the product.** Do not edit `lib/`, `windows/`, `test/`, `tool/`, `pubspec.*`, `AR/`, `CR/`, `AGENTS.md`. You may create scratch files only under `reports/verify/scratch/` (git-ignored by you: do not commit them). No commits, no pushes, no branch changes.
- R4 **No downloads** beyond what `flutter pub get` already has locked. No new packages, no SDK upgrade, no `flutter upgrade`.
- R5 **No secrets.** Never type, ask for or write a password, token or API key. Throwaway data only: live checks already run on a temp data folder (`NOTCH_DATA_DIR`).
- R6 **Nothing online.** Do not enable any online feature or agent address. Network use by the app is itself a finding (see P0-08).
- R7 One heavy command at a time (the PC has little memory). Give each command up to 10 minutes.
- R8 Record facts, not impressions: the command, its exit code, the exact output lines, the file:line. A claim without evidence is reported as UNVERIFIED, not PASS.

## 1. Setup (run once, record every output)
```powershell
git rev-parse --short HEAD
git status --short
flutter --version
dart --version
flutter pub get
```
- S1: `git status --short` must be empty. If not, record the list and continue (do not clean it).
- S2: `Get-Process notch_app -ErrorAction SilentlyContinue` must show nothing, else live checks are BLOCKED (R2).

## 2. Suites (each is one evidence source; record pass/fail counts and every failing test name)
| ID | Command | Pass when |
|---|---|---|
| E1 | `dart analyze lib test tool` | "No issues found!" |
| E2 | `flutter test` (run 3 times) | all pass in all 3 runs; a test failing in any run is a FLAKY finding with its name and message |
| E3 | `windows\native_test\run.cmd` | "96 checks, 0 failed" (or more checks, 0 failed), "sticky tests passed", "dock: all passed", "files: all passed" |
| E4 | `python tool/session_test.py` | prints "session.py ok" |
| E5 | `flutter test --update-goldens tool/render_test.dart` | all pass; then inspect PNGs in `build/renders` (section 5) |
| E6 | `flutter test --update-goldens tool/clutter_test.dart` | all pass; copy every `CLUTTER` line into the report |
| E7 | `node scripts/docs-check.mjs` | "docs in sync" |
| E8 | `flutter build windows --release --dart-define=NOTCH_TRACE=1` | "Built build\windows\x64\runner\Release\notch_app.exe" |
| E9 | `python tool/live_check.py <mode> <stickies>` for: `plain 0`, `planner 0`, `settings 0`, `notes 3`, `editor 0`, `teleprompter 0`, `setup 0` | each prints `exit 0` and a `trace:` line; record working set, private, CPU, errors, slow frames |
| E10 | `flutter build windows --release` then `python tool/live_check.py plain 0` | release without the recorder: memory and CPU at rest |

Run E9 and E10 only when S2 is clear. Each live check opens a real Notch window for ~20 s on throwaway data with every hook off; that is allowed (R1 covers capture and input, not running the app).

## 3. Specs by priority
Severity of a FAIL: **P0** blocks release (data loss, privacy, crash, cannot quit); **P1** core feature broken or budget missed; **P2** a feature partly wrong or rough; **P3** polish.
Each spec says how to verify it. "Test" names an existing test you must see pass; "Probe" is a check you do yourself with the suites above or by reading code (cite file:line). Where a spec has no automated check, say so (NOT-AUTOMATED) and describe what a human must do; do not do it yourself if it needs desktop input (R1).

### P0: safety, data, privacy, quitting
| ID | Spec | Verify |
|---|---|---|
| P0-01 | Saving a notes file is atomic: a crash never leaves half a file (temp write, then swap) | Probe `lib/modules/workspace.dart` `_write` + `lib/core/store.dart` `swapIn`; Test `editor_test.dart` "writes safely" |
| P0-02 | Two saves of one file land in order, the last wins, none fails with "file in use" | Test `editor_test.dart` "two quick saves of one file land in order"; run it 10 times alone (`--plain-name`), 0 failures |
| P0-03 | A failed settings save does not stop later saves | Test `store_config_test.dart` "one failed save does not stop the next ones" |
| P0-04 | A corrupt or truncated settings file never stops Notch from starting; backups are used | Tests `store_config_test.dart` "truncated file falls back", "a corrupt primary never overwrites good backups" |
| P0-05 | Old notes move into files only after each file is written and read back; if any fails, no note is changed and made files are removed | Tests `verify_test.dart` "each plain note is written…", "if a later note cannot be written…" |
| P0-06 | Taking a file's sticky off the desktop never deletes the file | Test `verify_test.dart` "a file goes on the desktop…" (last expect) |
| P0-07 | Quit from the tray icon saves settings first, then closes | Test `verify_test.dart` "Quit saves the settings first"; E9 every run prints `exit 0` (not DID NOT EXIT) |
| P0-08 | Nothing goes online unless that feature was switched on: every request goes through `Net`, which refuses features not allowed. Two features are switched on by the person's own act, by design: `calendars` (only calendars the person added from the planner) and the teleprompter agent (only the address the person typed). Report them only if they go online without that act | Probe: `rg "HttpClient\(|http\.|Socket\.connect|WebSocket" lib` must find only `lib/core/net.dart`; read `net.dart` gate; list every caller of `Net.send` with its feature id |
| P0-09 | No password, token or API key is stored in the repo | Probe: `rg -i "api[_-]?key|secret|token|password" lib windows tool --glob "!*.lock"` and judge each hit; `git log -p --all -S"Bearer "` |
| P0-10 | Paths from tool windows cannot escape the profile folder | Test `editor_test.dart` "never leaves the profile"; `verify_test.dart` escape write |
| P0-11 | No uncaught error in normal use | E9: every `trace:` line shows `0 errors`; E2 output has no "EXCEPTION CAUGHT" outside expected tests |

### P1: core features and budgets
| ID | Spec | Verify |
|---|---|---|
| P1-01 | Memory at rest ≤ 95 MB working set, CPU < 1% of one core | E10 `plain 0`: record working set; FAIL if > 95 MB |
| P1-02 | A tool window open stays under 160 MB; closing it gives memory back toward rest | E9 planner/settings/notes: record open and "after closing" numbers (known: ~15 MB comes back; report the numbers, severity P2 unless > 200 MB) |
| P1-03 | No frame slower than 50 ms after a window's first paint | E9 `trace:` worst slow frame; first paint of a tool window is allowed up to 300 ms, record it |
| P1-04 | Island modes: rest, peek, open panel; Esc closes a keyboard-opened panel; the row under the island is identical in peek and open and never moves sideways | Tests `shell_test.dart` "Esc closes…", "the row under the island is the same peeking and open", `pill_test.dart` |
| P1-05 | Every island tooltip fits inside the window region (never cut) | Test `shell_test.dart` "every tooltip fits the window region: peek/home/notes/media/more" |
| P1-06 | Tray icon: click opens Home, menu has Open, Settings, Quit | Tests `verify_test.dart` "tray icon" group; Probe `windows/runner/flutter_window.cpp` kMsgTray handler and TaskbarCreated re-add |
| P1-07 | Apps: seven apps (Home, Plan, Notes, Focus, Media, Clipboard, Windows); every panel belongs to one except Notch tools; a card opens its app; switched-off apps hide | Tests `tray_test.dart` "every panel belongs to an app…", `verify_test.dart` "Apps grid" group |
| P1-08 | Start here: one step at a time; ticks itself; hides; comes back from Settings | Tests `start_here_test.dart` (all 3) |
| P1-09 | Panel headers: actions show words; one main + up to five, the rest under More; never overflow | Tests `head_test.dart` (all 3) |
| P1-10 | Notes and stickies: new sticky, pin/unpin, file stickies write back to the file, editor edits update the sticky | Tests `notes_test.dart`, `verify_test.dart` "editor stickies" |
| P1-11 | Planner: quick add, repeats, reminders, undo; the ticking timer does not rebuild the whole window | Tests `plan_test.dart`, `planner_test.dart` incl. "the ticking timer does not rebuild the whole planner" |
| P1-12 | Settings: every section lays out at 1080x720 and 720x480; bindings record, clash warning, reset to default | Tests `settings_test.dart` |
| P1-13 | Themes: five (Night, Graphite, Terminal, Day, Warm studio), text ≥ 4.5:1 and accents ≥ 3:1 with every accent; removed looks map (slate→graphite, paper→warm, outline→bezel) | Tests `settings_test.dart` "five, each readable…", `verify_test.dart` "saved looks…" |
| P1-14 | Default bindings are few (9) and cover chords, gestures, left edge, top-left corner, Caps hold | Probe `lib/core/config.dart` `defaultBindings` |
| P1-15 | Profiles and Home layouts start as Home, Work, Vibe Coding | Probe `lib/modules/workspace.dart` `starterProfiles`, `lib/modules/widgets_doc.dart` `defaultLayouts` |
| P1-16 | Teleprompter scrolls by words a minute, pauses on hover, follows the voice through a fake voice | Tests `windows_test.dart` teleprompter group |
| P1-17 | Recorder (NOTCH_TRACE builds only) writes taps, errors, slow frames, memory to `<data>/sessions/*.jsonl`; normal builds record nothing | Tests `trace_test.dart`, `verify_test.dart` "recorder"; E9 prints a `trace:` line, E10 does not |

### P2: partly wrong or rough
| ID | Spec | Verify |
|---|---|---|
| P2-01 | Every island view: controls on screen (excluding the 8-icon row) ≤ 6 visible actions + More in headers | E6: for each `CLUTTER` line, controls − 8; list views above 10. Content lists (app cards in Apps, notes, clips) are content, not actions: FAIL only when a header holds more than 6 + More |
| P2-02 | Empty views say what they are for and offer the first step | E5/E6 renders: Notes, Clipboard, Shelf empty views show a sentence and a button |
| P2-03 | Shelf tools appear only with files, each named | Probe `lib/shelf_panel.dart` (`s.paths.isEmpty && s.drag == null`); render `clutter_shelf.png` shows no tool grid |
| P2-04 | Side docks (left/right) render without overflow in every mode | E5 renders `dock_left_*`, `dock_right_*`; note any clipped or overlapping element |
| P2-05 | No test depends on fixed sleeps for real file work (flake source) | Probe: `rg "Future<void>.delayed\(const Duration\(milliseconds" test` and judge each; E2 three runs |
| P2-06 | Icons: Hugeicons Stroke Rounded for 154 icons, licence shipped | Probe `rg -c "; // Hugeicons" lib/core/icons.dart` = 154; `assets/licenses/hugeicons.txt` listed in `pubspec.yaml` |
| P2-07 | Known open items still open or fixed: U-2 tooltips on a real screen, U-3 real notes migration, U-4 mic, U-5 real agent, U-9 3 px overflow | Read `AR/UNKNOWNS.md`; for U-9 search E2/E9 output for "overflowed by 3.0 pixels" |

### P3: polish
| ID | Spec | Verify |
|---|---|---|
| P3-01 | Words only on buttons inside panels; resting island and the row stay icons | Renders `dock_*_peek.png`, `dock_*_home.png` |
| P3-02 | Long button words are short (one or two words) | Probe every `word:` and `Btn('…')` in `lib/`; list any over 3 words |
| P3-03 | Copy is plain (no "Oops", no exclamation marks, no em dashes in UI strings) | Probe: `rg "—|!'" lib` in string literals; list hits |

## 4. Fault and stress probes (intense; still headless)
- F1 Flake hunt: `flutter test test/verify_test.dart` 10 times, `flutter test test/editor_test.dart` 10 times. Record each failure with its message.
- F2 Locked temp file: in a scratch Dart test under `reports/verify/scratch/`, create a folder at `<file>.tmp`, call `JsonStore.save`, expect a `FileSystemException`, remove the folder, save again, expect success (mirrors P0-03 from outside).
- F3 Corrupt config: copy `tool/live_check.py` to `reports/verify/scratch/live_check_corrupt.py`, change only the line that writes `config.json` so it writes the text `{broken`, and run the copy with `plain 0`. Pass: `exit 0`, `trace: 0 errors`, and the island window is listed.
- F4 Many stickies: `python tool/live_check.py notes 12` (the maximum). Record memory, CPU, errors.
- F5 Repeated windows: run `live_check.py planner 0` three times in a row; memory per run should not climb run over run by more than 10 MB.
- F6 Mutation spot-check (proves tests guard the code): pick 3 specs from P0, break the line the test guards in a scratch copy of the repo (`git worktree add reports/verify/scratch/wt HEAD`, edit only there), run that one test there, confirm it fails, then `git worktree remove`. Never edit the main checkout.

## 5. Render review (E5, E6; look at PNGs only, never the desktop)
For each image in `build/renders` (docks × skins × rest/peek/home/apps, Settings sections, setup, editor, planner views, `clutter_*`), check and record:
- cut text, overflow stripes (yellow/black), overlapping elements, an icon missing or drawn as a square
- text that renders as blocks is the test font, not a bug, except in live checks
- contrast that looks low in Day or Warm studio
Name each problem as `RENDER <file>: <what> at <where in the image>`.

## 6. Report (write exactly this; Claude reads it to fix)
Save as `reports/verify/<YYYY-MM-DD>-opencode.md`. Do not commit it.

```markdown
# Notch verification report | <date> | sha <short sha> | agent <name and model>
## Summary
P0: <pass>/<total> pass, FAIL <ids> | P1: … | P2: … | P3: … | BLOCKED: <ids and why> | NOT-AUTOMATED: <ids>
Suites: E1 <ok|n issues> · E2 <pass/fail counts per run> · E3 <checks/failed> · E4 · E5 · E6 · E7 · E8 · E9 <per mode> · E10
Budgets: rest <MB> ws / <%> CPU · planner open/closed <MB>/<MB> · worst slow frame <ms>

## Findings (one block per FAIL, FLAKY, UNVERIFIED or RENDER; most severe first)
### <ID or NEW-n> | <P0..P3> | <FAIL|FLAKY|UNVERIFIED|RENDER>
- spec: <the spec line, or "new" with the expected behaviour>
- evidence: `<command>` → exit <n>; <exact output lines, max 15>; <file:line>
- reproduce: <the shortest steps, commands only>
- suspected cause: <file:line and one sentence, or "unknown">
- suggested fix area: <file or function; no patch>

## Passed specs
<ID list, comma-separated, each with its evidence source (E2/E3/Test name)>

## Numbers
<every CLUTTER line> <every live_check block verbatim> <E2 timing per run>

## Machine-readable
```json
{"sha":"…","date":"…","findings":[{"id":"P0-02","severity":"P0","status":"FAIL","evidence":"…","file":"lib/…:123","suggest":"…"}],"passed":["P0-01"],"blocked":[],"budgets":{"rest_ws_mb":0,"rest_cpu_pct":0,"worst_frame_ms":0}}
```
```

Report rules: every spec ID from section 3 appears once, in Findings or Passed or as BLOCKED/NOT-AUTOMATED. A FAIL without a command and its output is downgraded to UNVERIFIED. New problems not covered by a spec get `NEW-n` with a priority by the definitions in section 3.

## 7. Hand checks for the owner (agents must not do these: R1)
List these in the report as NOT-AUTOMATED with the exact steps, for the owner to run:
- H1 Hover every button in the row under the island and in each panel header, on top, bottom, left and right docks: no tooltip is cut (U-2).
- H2 Alt + drag the island to each edge and to float; it docks within 56 px of an edge and keeps 40 px from corners.
- H3 Full-screen video: the island hides; leave full screen: it returns.
- H4 Two screens: the island follows the chosen screen.
- H5 Teleprompter mic: read a script aloud; the text follows (U-4).
- H6 Start Notch once with real notes in `%LOCALAPPDATA%\NotchApp\notes.json`; they appear as files in `Documents\Notchy App - Profiles\Work\Notes` (U-3).
- H7 A recorded session: `flutter run -d windows --dart-define=NOTCH_TRACE=1`, use every app for 5 minutes, then `python tool/session.py report`; attach the report path (finds U-9).
