---
"@conjurer-rich/skills": minor
---

delegating-github-issues: red checks on a delegated PR no longer wait for the human to notice them. Before, Work opened the PR and stopped without waiting for CI. Watch also had no class for a failing check, so a draft PR with red CI and no comments counted as idle and nobody fixed it.

- **Work** step 13 now waits for the checks on the head it just pushed. When they go red, it runs the new **Fix CI** step before it stops.
- **Watch** has a new class, `ci-failing`: a draft PR (or any PR with `land` off) whose head's checks are complete and red, not covered by a `not-this-pr` marker, not titled `[blocked]`, and not yet tried on this head. Watch runs **Fix CI** on it (`references/fix-ci.md`).
- **Fix CI** applies **Not this PR's** first. When the failure names no file the diff touches, it re-runs the failed jobs once with the new `delegate-status rerun`, in case the failure is a flake. Otherwise it runs one repair round through the implementer and the independent checks, and never skips or weakens a test to get green.
- Each round leaves a `<!-- delegator ci-fix: <sha> <outcome> -->` marker on the PR, so a head is tried once. A new parameter, `max_ci_fixes` (default 2), caps the repair rounds per PR. Past it, a red head stays idle with `awaiting-review` and waits on the human.
- `delegate-status pr` and `status` now report each PR's head `checks`, `ci_marker` and `ci_rounds`. `next-action` sends a `ci-failing` PR to Watch. The Watch digest records each head's check state, so a CI result on an unchanged head counts as a change. `delegate-fire` and `delegate-loop` pass `max_ci_fixes` through.
