# OPS | rev: 2026-12-12 | pair: CR/HOWTO.md
CI: none
deploy: none; local release build only
secrets (names only): calendar-keys.json (owner writes; not in repo). no tokens in repo
network: everything through lib/core/net.dart Net (feature gate; https, or http only to localhost)
verifier: none yet (T-4, CR/PLAN-verifier.md)
