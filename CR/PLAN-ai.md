# 🤖 Plan: flutter_ai_toolkit, where it fits
rev: 2026-12-03 · agent twin: [AR/TODO.md](../AR/TODO.md) T-19

> **TL;DR** Only one place in Notch is a conversation: the teleprompter talking to an agent. Everything else that is AI-like is silent and stays out of chat widgets.
> flutter_ai_toolkit 1.2.0 does not list Windows, always pulls in `firebase_ai`, and fetches fonts online through `google_fonts`; each clashes with a Notch rule.
> Recommendation: a one-hour measured spike first; if it fails the gate, a small house chat pane on forui and Notch's own Markdown instead.

## Audit (3 Dec)
| Where | What it is | Conversation? | Toolkit fit |
|---|---|---|---|
| Teleprompter → agent (`lib/modules/agent_link.dart`) | phrase heard → A2A `message/send` → reply shown as one line | **yes**, but shown as a single line today | **good**: a transcript with history is the gap |
| Teleprompter voice follow (`voice.dart`, `prompt_follow.dart`) | speech → scroll position | no | none: keep as is |
| Agent suggestions for notes (`<name>.proposed<ext>`, owner decision 2 Dec) | files beside a note, shown as cards | no | none: stays file-based |
| Session triage (`tool/session.py`, inbox) | reports for a Claude session | no | none |
| Launcher / palette | commands and search | no today | possible later "Ask" mode (AI-5) |

**Backend configured:** none. The only path out is `A2aAgent` over `Net` (https, or http to localhost; off unless the person types an agent address). No Firebase, no Gemini, no API keys in the app.

## Fit and blockers
| Need | Toolkit | Notch rule it touches |
|---|---|---|
| Windows | not a listed platform on pub.dev | the app is Windows-only |
| Dependencies | `firebase_ai`, `google_fonts`, `image_picker`, `flutter_picture_taker`, `waveform_recorder`, `file_selector`, `flutter_markdown_plus`, `material_ui`, `cupertino_ui` and more | 95 MB budget; no download without a reason |
| Fonts | `google_fonts` fetches at run time unless turned off | nothing goes online unless switched on |
| Provider | a custom `LlmProvider` can wrap `AgentLink` (send text, stream reply, `history`) | fine |
| `responseBuilder` | renders app widgets in replies | fine: plan item and note cards |
| Voice | its own recorder | Notch already listens with `speech_to_text`; two microphones paths is one too many |
| Windows permissions | none in a manifest; the microphone follows Windows Settings › Privacy › Microphone (already true for the teleprompter) | none new |

## Tasks (inserted into the plan, none started)
| # | Task | Gate / done when |
|---|---|---|
| AI-1 | **Spike, 1 h, throwaway branch**: add flutter_ai_toolkit, build Windows release, run `live_check` with the recorder | builds on Windows; ≤ +10 MB at rest; no network at start (fonts off); `LlmChatView` renders under forui theme |
| AI-2 | If AI-1 passes: `A2aProvider implements LlmProvider` over `AgentLink` (stream the reply, keep `history`); else a house `ChatPane` on forui with `parseMd` | unit test: a sent line produces one user and one agent message |
| AI-3 | Teleprompter **Agent** pane: transcript replaces the single reply line; history saved in `teleprompter.json` as `agentHistory`, last 50 messages, cleared with the script | history survives a restart; test |
| AI-4 | Replies that carry a plan item or a note proposal render as Notch cards (`responseBuilder` or the house pane's equivalent) with **Accept**, sent as an `op` to the island | accepting adds the item once; undo works |
| AI-5 | Later: "Ask" in the launcher opens the same pane in a window (never in the island: memory) | owner yes first |

**Simplified or retired:** the teleprompter's one-line reply note (`_note` for replies) goes when AI-3 lands; nothing else is replaced, because nothing else is a conversation.

**Stays decoupled from chat widgets:** `PromptFollow`, voice follow, `A2aAgent` transport, `Net`, `.proposed` files, session triage.
