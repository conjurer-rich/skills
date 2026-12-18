---
"@conjurer-rich/skills": minor
---

Ideas from pstack, rewritten in craft's words:

- `engineering-practice` gains workflow playbooks (bug fix, feature, refactor, performance, investigation) with a checklist for vetting a measured number, and rules for unattended runs: a finish condition, a decision log, pausing and picking up.
- `double-check` keeps a behaviour finding only when rerunning its command still shows the failure, and reports what it dropped and why.
- New user-invoked `app-verification` skill writes and maintains a project-local `verify-<app>` skill that launches the app, drives it like a user and captures proof.
- `retro history` mines commits, reverts and review comments for mistakes made twice and turns each into a check, keeping a rule-to-enforcer table.
