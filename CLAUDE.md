# Notch: agent entry

**Read `AR/README.md` first** (compact agent context). `CR/` is the human twin. `AGENTS.md` holds the hard rules and the owner's decisions; it wins over anything here.

Non-negotiables:
- Never capture the owner's desktop or send input to it. Never name the tool that inspired the mouse features.
- Commit only when the owner asks, on a branch, never push.
- Keep AR and CR in step: at session end update AR/SESSIONS.md, STATE.md, TODO.md, UNKNOWNS.md, mirror to CR, run `node scripts/docs-check.mjs --bump`.
