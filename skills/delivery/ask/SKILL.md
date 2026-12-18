---
name: ask
description: Ask which craft skill, agent, command or flow fits your situation, including shelved skills worth promoting. A router over everything in craft. User-invoked.
disable-model-invocation: true
---

# Ask

You don't remember every skill, so ask. Describe the situation; this map names
the skill or the path through several.

Before stating what a skill does or recommending a step be skipped, read that
skill's `SKILL.md`: the summaries here are for orientation only. In Claude Code
every name below is `craft:<name>`; in Codex it is `$<name>`.

**Harness notes.** Items marked *(Claude Code)* rely on Claude Code tools or
agent files and do not run elsewhere; in Codex, do the step by hand. Items marked *(subagents)* run their parts in parallel
where the harness has subagents, and one after another where it does not.

A **flow** is a path through the skills. Most work travels the main flow; the
on-ramps join it; everything else is standalone or a vocabulary layer
underneath.

## The main flow: idea → ship

1. **Sharpen the idea.** `/grill-with-docs` interviews you relentlessly in
   rounds and records the terms (`ubiquitous-language`) and hard-to-reverse
   decisions (the `adr` agent *(Claude Code)*) it settles. With no repository to write into,
   `/grill-me` runs the same interview and writes nothing; both run the
   `grilling` skill underneath *(subagents)*. Then `specification` turns the conversation
   into acceptance criteria. Visual work with several
   screens: `storyboard` puts every mock on one reviewable page first.
2. **Tighten what you wrote.** `find-gaps` interrogates an existing spec, story
   or plan one question at a time and writes each answer back.
3. **Make it small.** `story-splitting` cuts an epic or feature into thin,
   end-to-end child stories. Do this before planning, never after.
4. **Plan.** `planning` turns one child story into small, known-good
   increments (`/plan` starts it). When one slice is too big to review, add
   `stack-pull-requests`; `/continue` advances the stack after a merge.
   `to-tickets` files the slices on the tracker, one ticket each, with
   acceptance criteria and blocking edges, once you approve the list.
5. **Build.** `tdd` drives every behaviour change, with `testing` for the
   test design and `refactoring` after each green. `typescript-strict` (or
   `python`) and `functional` apply to every line. `tdd-guardian` checks the
   process and `refactor-scan` judges whether a refactor earns its
   place *(subagents)*. To prove behaviour in the running app, not only in
   tests, `/app-verification` writes the project a `verify-<app>` skill that
   launches it, drives it like a user and captures evidence.
   - **Hand it off instead:** first run `/explore-issue #<n>` on a raw
     issue: it checks the claims, reproduces the report, sorts the issue and
     leaves one comment for you to read before you label it. Then
     label the issue and run `/delegate` (the
     `delegating-github-issues` skill) to take it from issue to reviewable PR
     in its own worktree, with `browser-ux-walkthrough` for UI changes
     *(Claude Code)*. It dispatches its subagents as narrow agents
     (`delegate-implementer` for code; `delegate-reviewer` for the checks;
     `delegate-walkthrough` for the browser walk; `delegate-mechanical` for
     fixed commands) *(Claude Code)*.
     In Codex or OpenCode, run the skill's `scripts/delegate-loop` instead:
     a shell loop that starts one fresh agent pass whenever there is work.
     To restart chains that ended while work waits, run the skill's
     `delegate-fire` workflow on a GitHub Actions cron *(Claude Code)*.
6. **Check it before the PR.** `mutation-testing` runs once, at PR
   readiness; its `references/pr-readiness.md` is the evidence gate.
   `review` checks the diff on two separate axes, the repository's standards
   and the spec (it runs `acceptance-review` for the second) *(subagents)*.
   For bugs in the diff, use the harness's own reviewer (`/code-review` in
   Claude Code, `codex review` in Codex). For high
   stakes, `double-check` gets an independent second opinion, preferably from
   another provider *(subagents)*.
   - **Someone else's PR:** `/review-requests` drafts a review of each pull
     request waiting on you and leaves it as your own pending review, for you
     to edit and submit *(Claude Code)*.
7. **Close the loop.** `retro` looks back over the session and suggests
   changes to the environment: checks, standards, navigation pointers, and
   skills you could have used but didn't *(subagents)*. Run it in the session
   it reviews. When the same correction keeps coming back across sessions,
   `/retro history` mines commits and review comments for it and turns each
   repeated mistake into a check.

## On-ramps

- **Something's broken.** `debugging` for a local or runtime failure;
  `ci-debugging` when the pipeline is red. Both refuse to guess: evidence
  first, one hypothesis at a time. Then `retro` asks what would have
  prevented it.
- **A new repository, or a client's.** `agent-readiness` audits how ready it
  is for coding agents, read-only, and writes one report of 46 checks with
  the fixes ranked; re-run it after the fixes to show the difference.
- **Legacy code with no tests.** `characterisation-tests` pins what the code
  does today; `finding-seams` makes it testable without editing every caller.
  Then join the main flow at step 5.
- **A spare afternoon for upkeep.** `improve-codebase-architecture` surveys the
  codebase and ranks improvement candidates *(subagents)*; pick one and design
  it with `codebase-design` *(subagents)*. `reduce-system-complexity` removes mechanism from
  a chosen path without changing behaviour. `delete-comment` clears a
  folder's comments, keeping decisions in ADRs and filing hacks as issues
  *(subagents)*.
- **About to deploy a service.** `twelve-factor` for the design; run the
  `twelve-factor-audit` agent *(Claude Code)* before the first production deploy or when it
  works in one environment but not another. `observability` when you cannot
  tell what production is doing.
- **Leaving it running.** Before handing work to an unattended run,
  `engineering-practice`'s `references/playbooks/unattended-run.md` sets the finish
  condition, the decision log, and how to pause and pick up.
- **About to add a dependency or build something generic.**
  `evaluate-existing-solutions` checks what already exists first.

## By area

| Area | Skills |
| --- | --- |
| The rules every task follows | `engineering-practice` (load first; its `references/routing.md` is the model-facing version of this map, and its `references/playbooks/` gives the order of work for a bug fix, feature, refactor, performance change or investigation) |
| Testing | `tdd`, `testing`, `test-design-reviewer`, `mutation-testing`, `front-end-testing`, `react-testing`, `app-verification` (prove it in the running app) |
| Code | `typescript-strict`, `python`, `functional`, `refactoring`, `reduce-system-complexity` |
| Front end | `xstate` (before reaching for `useState`), `react-performance`, `browser-ux-walkthrough` |
| Architecture | `codebase-design`, `structure-codebase`, `improve-codebase-architecture`, `hexagonal-architecture`, `domain-driven-design`, `event-sourcing` |
| Services and APIs | `api-design`, `bff-entry-points`, `secure-oauth-oidc`, `twelve-factor`, `observability` |
| Writing and knowledge | `technical-writing`, `diagrams`, `ubiquitous-language`, `expectations` (where a learning should live), the `adr` agent *(Claude Code)* (record a decision), the `learn` agent *(Claude Code)* (capture a lesson), `writing-for-agents` (skills, `CLAUDE.md` / `AGENTS.md`) |
| Learning something new | `/teach` builds a workspace in the current directory (mission, lessons, reference sheets, learning records) and teaches over several sessions |
| When an answer didn't land | `/wtf` re-explains the last answer in plain UK English |
| Finding more skills | `find-skills`, when a kind of task keeps coming up with no skill behind it, or `retro` reports one missing |

## Phase boundaries

At the boundary between two phases (grilling → planning → building → review),
choose deliberately:

- **Continue** when what you have in context is what the next phase needs.
- **Clear** when nothing here matters to what comes next.
- **Hand off** to a subagent or a fresh session for a tightly scoped side task,
  and take back only its report.
- **Compact** when you must keep going but the context is getting long; do it
  at a boundary, not mid-phase.

Keep sharpening, splitting and planning in one unbroken context so each step
builds on the last; start each build from the plan.

## On the shelf

These are kept in the repository but not installed, so they cost nothing in
every session. When one fits, say so and offer to promote it: move its folder
from `shelf/` into the plugin and list it in `.claude-plugin/plugin.json`.

| Shelved item | Reach for it when… |
| --- | --- |
| `production-parity-skill-builder` | the first time a bug shows up only in production; it builds a per-app parity skill once |
| `bff-design` | deciding whether to add a backend-for-frontend, or splitting one |
| `cli-design` | building a command-line tool (CC BY-SA 4.0) |
| `render-code-shape` | you want a cited map of existing code's modules and types before changing it |
| `panel-review` with `graph-engineering` | a large structural change needs review through several craft skills at once *(Claude Code)* |
| `docs-guardian`, `progress-guardian`, `ts-enforcer`, `use-case-data-patterns` agents | documentation upkeep, long-running plan tracking, a TypeScript-only review, or tracing a use case through the code |
| `/setup` | onboarding a new project's `CLAUDE.md`, hooks and commands in one go |
