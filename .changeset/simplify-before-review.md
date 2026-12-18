---
"@conjurer-rich/skills": minor
---

`delegating-github-issues` now simplifies a diff before the human reviews it, not at Land. After the implementer passes, a fresh subagent that sees only the staged diff (no issue, plan or implementer report) applies `simplify`, and the independent checks then review the simplified diff. Review runs the same pass on its fixes before it pushes. Land no longer simplifies an approved PR, so it no longer pushes clean-up commits that send the PR back to its reviewer; it reviews only a conflict resolution it wrote itself, with Sync's resolution check. `review-pack` accepts a staged pack without `--implementer`.
