---
"@conjurer-rich/skills": minor
---

delegating-github-issues: a new `max_open_prs_per_login` setting caps the open PRs awaiting a first look per person, as `max_chains_per_login` caps chains. Each person's delegator counts only the delegated drafts its own login opened (not ready or `[blocked]` ones), and stops picking new work once it has that many; `max_open_prs` stays the cap for the whole repository. It applies to `/delegate`, `delegate-loop` and `delegate-fire`, whose gate names it in the idle reason (`2/2 of them opened by <login>`). Unset, nothing changes.
