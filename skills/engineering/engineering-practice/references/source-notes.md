# Engineering practice: source notes

## Ideas from pstack (ideas only, no text copied)

- Repository: <https://github.com/cursor/plugins>, folder `pstack/`
- Pinned revision: `6ddd435`
- Licence: MIT, Copyright (c) 2026 Lauren Tan. No text was copied, so no
  notice is carried.

### Taken (as ideas, rewritten in craft's words)

- [`playbooks/`](playbooks/README.md): the `poteto-mode` router's playbooks (one
  sequence of skills per kind of work, matched from the user's goal), the
  five parts of a good request from the guide's *Route work* page, "new task"
  re-matching, settling a fork by prototype rather than by asking, `/why`'s
  history-first answers, and `benchmark-checklist`'s questions for vetting a
  measured number.
- [`playbooks/unattended-run.md`](playbooks/unattended-run.md): the guide's *Run work while you
  sleep* contract (goal, finish condition, permissions, escape hatch), the
  one-change-one-check-one-row loop, `show-me-your-work`'s decision log, and
  the *Pause safely* and *Session pickup* playbooks.

### Changed (Richard Allen, 2026-12-18)

- Playbooks route to craft's own skills (`debugging`, `tdd`,
  `specification`, `planning`, `characterisation-tests`, `mutation-testing`,
  `review`, `double-check`) and keep craft's TDD rule; pstack lets a playbook
  skip the test more freely.
- They live in one reference file under `engineering-practice` instead of a
  user-invoked mode, so no new description loads into every session. Each
  playbook is its own file, so a task reads only the one it matched.
- No playbook merges. Unattended runs never imply permission to merge.
- The decision log has no helper script and no required cross-model review;
  a reviewer on another model is used where the harness has one.
