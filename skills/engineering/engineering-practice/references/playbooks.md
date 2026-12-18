# Workflow playbooks

`routing.md` says which skill owns a kind of work. A playbook says the order
to run them in and where to stop and check. Match the request to one
playbook, copy its steps into the task list, and work them in order. A step
that does not apply is marked `N/A` with the reason, never skipped silently.

A playbook adds order to [`routing.md`](routing.md); it never replaces it.
Before the first edit, also load every skill `routing.md` names for the code
and tests you will touch: `functional` when data is built, merged, reshaped
or mutated, `testing` when tests are written or restructured,
`typescript-strict` or `python` for the language, `xstate` for UI flow
state, and so on. The playbook's steps name only the skills that set the
order of work.

## Read the request first

A request that is ready to act on carries up to five things. Find each one
before the first edit:

1. **Goal.** What is wrong, or what should exist.
2. **Done check.** A command, artifact or observation that can pass or fail.
   "Make it better" and "work on it for an hour" are not done checks; ask for
   one, or propose one and say so.
3. **Proof wanted.** Command output, a stored value, a screenshot, a
   before-and-after number.
4. **What is already known.** A symptom, a log line, a failing job, a link.
5. **Constraints.** "Reproduce first", "no code changes yet", "no behaviour
   change", "let me review before you carry on". Each one changes the
   playbook; honour it over the playbook's default.

Restate the goal and the done check in one or two plain sentences before
acting. A misreading caught in the restatement costs one message; caught in
the diff, it costs the diff. For a noisy report (a long thread, a vague bug),
the restatement is the whole first step.

When the user says "new task", or the request changes subject, match a
playbook again instead of treating it as the next step of the last one.

When a fork in the work could be settled by running something (a layout, a
timing, two candidate algorithms), build a throwaway prototype of each option
and choose from what it shows. Ask the user only about product or preference
choices that no experiment can settle.

## Match the playbook

| The request | Playbook |
| --- | --- |
| A question, "don't change any code", "investigate", "why does" | Investigation |
| Something that worked no longer does, or does the wrong thing | Bug fix |
| New or changed behaviour | Feature |
| Structure changes, behaviour must not | Refactor |
| A measured slowness, or a claim about speed | Performance |
| "Keep going while I'm away", overnight, a queue of work | Unattended run |

When nothing fits, or the work spans several PRs, use `planning` to cut it
into slices and run one playbook per slice.

## Investigation

Read-only. No edits to tracked files.

1. Restate the question.
2. Trace the code path that answers it. Load `debugging` when the question is
   about a failure.
3. For "why is it like this?", read the history before guessing: `git log -L`
   or `git blame` on the lines, then the commits and pull requests that
   introduced and changed them. Quote what the authors wrote. Label your own
   inference as inference, and say plainly when the record does not answer
   the question.
4. Report: what is known, the evidence for each point (file and line,
   command and output, commit), what is still a hypothesis, and for a choice
   between options a recommendation with its trade-offs.

Done when every claim in the report points at its evidence. A fix is a new
task.

## Bug fix

1. Restate the symptom.
2. Reproduce it before changing anything, with `debugging` (or `ci-debugging`
   when only the pipeline fails). No reproduction, no fix: report what was
   tried.
3. Find the cause, one hypothesis at a time. A fix at the first plausible
   spot is a guess until the trace reaches the owning boundary.
4. Write the failing test that captures the bug, with `tdd`. When a test
   would need brittle mocks or a broad harness, say so and use the closest
   executable check instead.
5. Fix at the cause, then rerun the reproduction from step 2 as well as the
   test.
6. For high-stakes fixes, `double-check`.

Done when the original reproduction no longer reproduces and the new test
fails without the fix.

## Feature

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

## Refactor

1. Restate the structural goal and confirm behaviour must not change.
2. Pin current behaviour before moving code: existing tests where they
   cover the path, otherwise `characterisation-tests`. Record the output of
   the real command or a saved input where tests cannot reach.
3. Restructure with `refactoring`, or `reduce-system-complexity` when the goal
   is less mechanism.
4. Rerun the pins from step 2 and compare.

Done when every pin from step 2 gives the same result as before.

## Performance

1. Restate the measured symptom: the number, the input, the environment.
   An impression is not a symptom; measure first.
2. Vet the baseline before planning from it (see *Vet a number* below).
3. Profile to the cause, and map the hot spot to source. For React or
   Next.js, load `react-performance`.
4. Change one thing, re-measure, keep or revert. Never stack two unmeasured
   changes.
5. Vet the final number the same way as the baseline.

Done when the before-and-after numbers are vetted and the behaviour tests
are unchanged and green.

### Vet a number

Answer each from a run, not from reading the code:

- **What limits it?** Name the bottleneck. If you cannot, the number is
  unexplained.
- **Like for like?** Both sides built and configured the way production runs
  them: release build, real settings, same data, same cache state.
- **Physically possible?** Check it against disk, network and core limits,
  and against the share of the run the changed code took. Removing a piece
  that took 10% of the time cannot make the whole more than about 11% faster.
- **No errors?** Count failures and check outputs are correct, not just
  present. Fast failures look like speedups.
- **Repeatable?** At least five alternating runs per side; report the median
  and range. A gap inside the run-to-run range is no difference.
- **Does it matter?** Measure the path a user waits on, not only the micro
  result.
- **Did the work happen?** Confirm it ran inside the timed region: rows
  written, requests served, results used.

Report the verdict as faster, slower, no measurable difference or
inconclusive, with the number, run count, range and limiter.

## Unattended run

Read [`unattended-runs.md`](unattended-runs.md) before starting. It covers the
finish condition, the decision log, pausing and picking work back up.

## After any playbook

The reply names the playbook followed, each step's result or `N/A` with the
reason, and the evidence for the done check. "It builds" or "tests pass" is
not evidence for behaviour the tests do not exercise.
