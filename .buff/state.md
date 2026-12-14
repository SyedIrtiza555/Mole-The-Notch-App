# Buff State

- **Project**: Notch App | **Track**: feature | **Start**: scratch | **App Type**: single-instance
- **Reference**: none
- **Branch**: settings-tasks -> main | **Gate**: SPECIFY
- **Goal**: Maintain single-source-of-truth low-token codebase mapping
- **Active Specs**: none
- **Bound**: skills=buff | hooks=buff-lifecycle
- **Next**: SPECIFY

## 80/20 Core
- [ ] `S01`: Define core capability chunks in .buff/map.md

## Safety Floor
- Never mutate repository files passively without explicit user action.
- Use atomic writes with backups for persistent local state.

## Cut List
- Avoid speculative abstractions or full-repo context dumps.

## Decision Log
| Date | Gate | Decision | Reason | Approved By |
| :--- | :--- | :--- | :--- | :--- |
| - | INIT | Bootstrapped Buff state | Initialized project brain | owner |
