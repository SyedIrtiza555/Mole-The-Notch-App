# AR: agent context (Notch) | rev: 2026-12-12 | pair: CR/GUIDE.md
trigger: user says "Read the repos"
## protocol (in order, stop when you have enough)
1 STATE.md (now)  2 TODO.md  3 RULES.md before editing (+ ../AGENTS.md hard rules)  4 MAP.md / OPS.md on demand
5 UNKNOWNS.md before claiming "verified"  6 SESSIONS.md history only  7 BOOTSTRAP.md = how this layout works
verify: AR/VERIFY.md (plan for an outside agent; its report goes to reports/verify/)
plans: CR/PLAN-*.md (one per feature; replaces specs/ for new work; specs/001,002 stay as history)
reply: branch + last commit, what changed since last SESSIONS entry, blockers, top 3 todos
## pairs (AR truth, CR view, equal rev:)
STATE<->STATUS TODO<->NEXT SESSIONS<->TIMELINE MAP<->ARCHITECTURE OPS+RULES<->HOWTO README+BOOTSTRAP<->GUIDE UNKNOWNS<->UNKNOWN
## session end
SESSIONS prepend <=8 lines | STATE | TODO | UNKNOWNS | mirror CR | node scripts/docs-check.mjs --bump | commit only if owner asks, never push
entry: `## YYYY-MM-DD <topic> | commit | did: a;b | decided: x | open: y | files: p,q`
## capture rule
unverified / guessed / gap => row in UNKNOWNS.md (U-n, class, resolve by). record cheap details now: sha, cmd + result, MB, test counts, UTC time.
## style
AR key:value, T-n/D-n ids, ISO dates, <=150 lines/file. CR tables, mermaid, 3-line TL;DR.
