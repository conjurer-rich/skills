# Double-check: source notes

## Ideas from pstack (ideas only, no text copied)

- Repository: <https://github.com/cursor/plugins>, folder `pstack/`
- Pinned revision: `6ddd435`
- Licence: MIT, Copyright (c) 2026 Lauren Tan. No text was copied, so no
  notice is carried.

### Taken (as ideas, rewritten in craft's words)

- From the `interrogate` skill: a behaviour finding counts only when a run
  proves it, the coordinator reruns each finding's command before keeping
  it, findings with one root cause merge, and the report lists what was
  dropped and why so the user can overrule it.

### Changed (Richard Allen, 2026-12-18)

- Kept double-check's single independent reviewer, evidence tiers, ledger and
  convergence rules; pstack fans out several adversaries instead.
- A dropped finding goes back to the reviewer as contrary evidence and closes
  only when the reviewer cannot produce a failing run, so the existing
  push-back rules still hold.
- Style, naming and structure findings stay in scope without a run, because
  double-check also reviews refactoring opportunities and scope fidelity.
