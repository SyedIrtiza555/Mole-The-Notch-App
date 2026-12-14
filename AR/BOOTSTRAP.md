# BOOTSTRAP: make any project folder CR+AR ready | rev: 2026-12-12 | pair: CR/GUIDE.md
owner prefs (apply to every project):
- one project = one folder; inside: AR/ (agent-readable, source of truth) + CR/ (Control Room, human, skimmable, visual) kept in sync
- root CLAUDE.md = <=15-line pointer to AR/README.md + non-negotiables. nothing long at root
- trigger phrase "Read the repos" => follow AR/README.md protocol, reply: live version, changes since last session, blockers, top 3 todos
- never commit/push/release/deploy-to-users unless owner asks; owner decides, agent states recommendation + does everything else
- concise replies, lead with result, plain commands in their own fenced block, copy-paste ready
- state unverified facts as `?`; verify claims before recording them

## one command (this repo has the tool)
node scripts/cr-ar-init.mjs <dir> --name "<Project>"   # creates missing AR/CR files, pairs.json, docs-check, CLAUDE.md pointer; never overwrites existing files
then: agent fills AR/STATE,MAP,RULES,TODO from the code (read manifest, CI, tests, git log), mirrors to CR, `node scripts/docs-check.mjs <dir> --bump`.

## skeleton
AR/README.md protocol+pairs+checklist | STATE.md now | TODO.md T-n | RULES.md | MAP.md | DATA.md? | DOMAIN.md? | OPS.md | SESSIONS.md | BOOTSTRAP.md (this) | pairs.json | archive/
CR/README.md entry | STATUS.md | NEXT.md | TIMELINE.md | ARCHITECTURE.md | HOWTO.md | GUIDE.md
omit DATA/DOMAIN (and their pair rows) when the project has none.

## filling procedure for an existing project (do not guess)
1 read manifest(package.json/Cargo/pyproject), README, CI files, tree depth 2, last 20 commits, test dir
2 STATE: versions, deploy state, secrets names (never values), unverified list
3 MAP: dirs->purpose, entry points, data flow   4 RULES: commands, conventions, pitfalls seen
5 TODO ranked P1..P3 with owner/agent + blocker   6 SESSIONS: first entry = this setup
7 old long instruction files -> AR/archive/ verbatim, root CLAUDE.md -> pointer
8 mirror into CR (tables, mermaid, status icons OK/WAIT/BLOCK, 3-line TL;DR atop each page)
9 docs-check --bump; report to owner what is `?`.

## style
AR: key:value, ids T-n/D-n, ISO dates, relative paths, <=150 lines/file, no prose.
CR: plain words, tables>paragraphs, mermaid for flows, links to AR twin, glossary any jargon.

## session end (every session)
SESSIONS prepend <=8 lines | STATE | TODO | domain files | mirror CR | `npm run docs:check` (or node scripts/docs-check.mjs) | no commit unless asked
- every project also gets AR/UNKNOWNS.md + CR/UNKNOWN.md (classes C1-C7: drift, never-run-for-real, remote state, owner-only, agent env, missing detail, hygiene); agents log gaps and record cheap details (sha, run id, UTC time, cmd+result) as they go
