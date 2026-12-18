# Playbook: unattended run

Work the user will not watch: "keep going while I'm away", an overnight run,
a loop that picks up the next item. The user reviews it later, so the run
must leave enough behind to be trusted without replaying it.

## Before starting

Do not start an unattended run without all four of these. Ask for whichever
is missing, once, before the user leaves.

- **Goal.** One sentence.
- **Finish condition.** A check every iteration can run that passes or
  fails: "zero callers of the old API and the parser fixtures pass", not
  "work on it for four hours". A duration is a time limit, not a finish
  condition.
- **Permissions given in advance.** What the run may do without asking:
  commit, push a branch, open a draft PR. Anything not named here still
  needs the user. Merging is never implied.
- **Escape hatch.** When to stop and write up instead of continuing: the
  same failure three times, a decision only the user can make, an action
  that cannot be undone. Stopping with a clear write-up beats hours of
  reinterpreting the goal.

Run in an isolated worktree or branch so the work cannot collide with
anything else the user has open.

## Each iteration

1. Run the finish condition. If it passes, stop and report.
2. Make the smallest change that moves towards it.
3. Verify the change on the real artifact.
4. Keep it (commit) if it helped; revert it if it did not. Never leave an
   unhelpful change in place for the next iteration to build on.
5. Log one row in the decision log.

The finish condition never relaxes. If progress stalls, change approach; do
not redefine done.

## Decision log

One tab-separated file, one row per decision. Default location
`decisions.tsv` in the run's working directory, or `.audit/<task>.tsv` when
several runs share one. Keep it out of version control unless the reviewer
needs the trail to trust the result.

Columns:

| Column | Holds |
| --- | --- |
| `ts` | UTC time, ISO 8601 |
| `phase` | The step or workstream |
| `decision` | What was chosen or done, one line |
| `why` | The reason, in plain words |
| `evidence` | A pointer, never prose: commit SHA, PR number, `file:line`, a path to output or a screenshot |
| `result` | The outcome: `kept`, `reverted`, `tests green`, `blocked`, `open` |

Log forks, completed units with their check result, reverts, pivots and
blockers. Do not log routine actions. Keep every cell on one line, with no
tabs.

Rows are only ever added. A wrong row is corrected by a later row that says
what really happened and points at the evidence, never by editing or
deleting.

Before handing back, read the log against what the run actually did: every
row is a real decision, every evidence pointer resolves, and every fork or
abandoned approach that shaped the work has a row. Add rows for what is
missing.

## Pausing

When the user says to pause, or the session must end (context nearly full,
restart, going offline):

1. Finish the current step, or revert it if it cannot finish cleanly.
2. Commit a work-in-progress checkpoint on the run's branch.
3. Write a resume note beside the decision log: the goal, the finish
   condition, the permissions, what is done, the exact next step, and
   anything left uncertain.
4. Log a `pause` row pointing at the note and the checkpoint.

"Keep going" never means pause.

## Picking up

A fresh session continuing a paused or abandoned run:

1. Read the resume note and the decision log first. Treat them as the
   record of what was decided; do not reopen settled decisions without new
   evidence.
2. Check the branch state matches the note: the checkpoint commit exists,
   the worktree is clean or holds what the note says.
3. Re-run the finish condition and any check the last rows claim passed.
   Trust a claim only once it is re-verified.
4. Log a `start` row naming the session and the range of rows it inherited,
   then continue from the note's next step.

## Handing back

The report leads with whether the finish condition passed. Then: what
changed (commits or PRs), what needs the user's decision, each with a
recommendation and its evidence, and the rows in the decision log that most
deserve scrutiny. Where the harness can run a reviewer on another model,
have it read the log and the diff first and list what looks weak; that list
goes at the top of the report.

The `delegate` and `delegating-github-issues` skills carry their own
claims, hand-offs and stop rules for GitHub issue work; use them for that,
and this file for any other unattended run.
