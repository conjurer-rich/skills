---
"@conjurer-rich/skills": minor
---

Add `/explore-issue`, a user-invoked skill that explores a raw GitHub issue before it is labelled for delegation: it checks the issue's claims against the code, reproduces what it reports, sorts it (ready, needs the human, duplicate or already fixed, too big) and leaves one comment. The comment opens in the shapes the delegator's Work already reads, so confirmed criteria promote into the issue body and open questions hold Work until the human answers. It never edits code, pushes, opens a PR or adds a label. Work now hands the explore findings to its implementer, and `delegate-status promote-criteria` copies only the lines above a comment's delegator marker.
