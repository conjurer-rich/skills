# Retro: history mode

Session mode learns from one session. History mode learns from the
repository: the same mistake corrected again and again across sessions and
contributors. Its output is the same, a ranked list of proposed changes to
the environment, but each proposal comes with proof that it would have
caught a real past mistake.

Picture the next contributor as an agent that sees only the files it opens,
copies the nearest example, and takes the shortest path that compiles. A
good fix makes the change that looks right from one file the right change
for the whole repository.

## 1. Gather the evidence

Read, for a window the user names or the last few weeks by default:

- commit messages and diffs, especially reverts, "fix" commits that touch
  recent work, and follow-up commits on the same lines;
- review comments on merged and closed pull requests (`gh api` or the
  tracker's equivalent), human and bot;
- the repository's agent instruction files (`CLAUDE.md`, `AGENTS.md`, any
  rules files) and written standards;
- code comments that explain a workaround or say "do not".

When the user names a mistake, start from it and look for its other
occurrences.

## 2. Group into classes

Group the mistakes into classes: one underlying wrong move, however many
files it showed up in. A class counts once it has happened at least twice.
For each class, keep the evidence: commit SHAs, PR comments, `file:line`.

## 3. Pick the strongest fix for each class

Try each level in order and stop at the first that works. Say why each
higher level did not.

1. **Make it impossible by design.** One owner for each piece of state, one
   supported way to do each task, internals hidden so the wrong import does
   not resolve, one source of truth instead of lists kept in sync by hand.
   Delete the old way and the dead code an agent would copy.
2. **Make it fail to compile or lint.** A type that cannot hold the bad
   state; otherwise a lint rule or CI check whose error message names the
   right file, type or function to use. Where the bad pattern is already
   widespread, fail only on new occurrences.
3. **Catch it with a test** of the behaviour the mistake breaks. Fix or
   delete any existing test that passes while that behaviour is broken.
4. **Write it down**, only for a judgement call no check can make. Nothing
   fails when an agent skips a written rule, so this is the last resort.

Human review is not a level. A reviewer who has to catch the same mistake on
every PR is the problem this mode exists to remove.

## 4. Present the proposals

Most frequent class first. For each: the class, its evidence, the level
chosen and why higher levels did not work, and the proposed change. Apply
nothing until the user picks.

## 5. Apply what the user picks

One commit per class. For each new check, prove it by running it against a
real past mistake from the evidence (check out the commit, or replay the
bad change on a scratch branch) and show it fails, then show it passes on
the fixed code. A check never seen to fail proves nothing. The command must
be the same locally and in CI.

An exception to a new check goes on the offending line with a reason, and
the user approves it.

## 6. Keep the rule table

In the repository's agent instruction file, keep a short table pairing
each rule with what enforces it (a type, a lint rule, a test, or "written
only"). When a rule that is "written only" is broken again, that is a repeat:
move it up a level. Remove a row once its mistake can no longer happen.
Create the table only where the repository lets agents edit that file.
