# Playbook: feature

1. Restate the behaviour and what must not change.
2. Rules or examples still fuzzy: `specification` first. More than one PR of
   work: `story-splitting`, then `planning`.
3. Name the data shape (types, schema, owner of each piece of state) before
   writing logic. Crossing a module boundary: `codebase-design`.
4. Build each increment with `tdd`; `refactoring` after each green.
5. Prove the behaviour on the real artifact: run the command, drive the UI
   (with the project's `verify-<app>` skill where `app-verification` has
   made one, or `browser-ux-walkthrough`), read back the stored value.
6. Before the PR: `mutation-testing`'s PR-readiness gate, then `review`.

Done when the done check passes on the real artifact and what must not
change is shown unchanged.

When done, report as [*After any playbook*](README.md#after-any-playbook) says.
