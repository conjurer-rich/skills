# Workflow playbooks

`routing.md` says which skill owns a kind of work. A playbook says the order
to run them in and where to stop and check. Match the request to one
playbook, read only that playbook's file, copy its steps into the task list,
and work them in order. A step that does not apply is marked `N/A` with the
reason, never skipped silently.

A playbook adds order to [`routing.md`](../routing.md); it never replaces it.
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
| A question, "don't change any code", "investigate", "why does" | [Investigation](investigation.md) |
| Something that worked no longer does, or does the wrong thing | [Bug fix](bug-fix.md) |
| New or changed behaviour | [Feature](feature.md) |
| Structure changes, behaviour must not | [Refactor](refactor.md) |
| A measured slowness, or a claim about speed | [Performance](performance.md) |
| "Keep going while I'm away", overnight, a queue of work | [Unattended run](unattended-run.md) |

When nothing fits, or the work spans several PRs, use `planning` to cut it
into slices and run one playbook per slice.

## After any playbook

The reply names the playbook followed, each step's result or `N/A` with the
reason, and the evidence for the done check. "It builds" or "tests pass" is
not evidence for behaviour the tests do not exercise.
