---
"@conjurer-rich/skills": minor
---

delegating-github-issues: delegator sessions read less on every start, compaction and hand-off.

- `references/work.md` (about 30 KB) is now split into five step-group files: `work-intake.md` (steps 1–4), `work-implement.md` (5–6), `work-checks.md` (7–9), `work-ship.md` (10–12) and `work-ci.md` (13–14). Step numbers are unchanged, so every "Work step N" still names one place. Review, Land and Sync now load only the files that hold the steps they run, and Land and Sync skip the intake, checks and CI steps.
- New `delegate-status config`: it parses `.claude/delegation.md` once into one JSON line, with the Parameters table, the `preflight:` line, whether a Verification scope section exists, and `flags`, the `delegate-status` options those parameters set (`claim_ttl` converted to seconds). A session keeps that line in `run-state.json` as `config` and never re-reads the settings file, not even after a compaction.

No rule changed. Every step's text is the same, only moved.
