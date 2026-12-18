---
name: app-verification
description: Write, or bring up to date, a project-local verify-<app> skill that launches the real app, drives it the way a user does and captures proof, for any language or surface (web, CLI, TUI, service, desktop). Use when a project has no scripted way to prove behaviour in the running app, or its verify skill has drifted. User-invoked.
disable-model-invocation: true
---

# App verification

Tests prove what they exercise. Agents also need to prove behaviour in the
running app, the way a user meets it. This skill writes that proof path into
the project as a skill of its own, `verify-<app>`, so any later agent can
launch the app, drive one feature and capture evidence with no setup
conversation.

Two modes:

- **Create** (default): no verify skill exists yet. Steps 1 to 5.
- **Maintain** (`/app-verification maintain`): one exists. See *Maintain*.

The generated skill is read cold, mid-task, by an agent that has never seen
the app. Load `writing-for-agents` before writing it.

## 1. Find the answers in the repository

Answer each question from the code, scripts, docs and CI. Ask the user only
what the repository cannot answer, and say which question it was.

- **Surface.** What does a user touch: a web UI, a CLI or TUI, an API, a
  desktop or mobile app, a library? Pick the main one; list the others.
- **Launch.** The project's own documented start command (package scripts,
  Makefile, README). Ports, environment variables, seed data, sign-in.
  What says it is ready to use, not merely running: a database can answer a
  health check while its setup scripts still run.
- **Drive.** How an agent can operate it. Existing harnesses first:
  Playwright or Cypress specs, expect scripts, a debug port, documented
  HTTP endpoints. Only then a generic route: a browser driver for web and
  Electron, a PTY or tmux session for CLI and TUI, plain HTTP for a service.
- **Evidence.** What can be captured: screenshots, terminal transcripts,
  response bodies, logs, exit codes, stored rows or files.
- **Isolation.** Can two instances run side by side (ports, data
  directories, profiles)? If not, the generated skill must refuse to drive
  an instance it did not start.

If the app does not build or start as checked out, fix that first or report
exactly what fails. A skill written against a broken start teaches wrong
steps.

## 2. Write the skill

Write `verify-<app>/SKILL.md` into the project's skills directory.

Claude Code: `.claude/skills/verify-<app>/`. Elsewhere, wherever the
harness loads project skills from.

Frontmatter `name: verify-<app>` and a `description` that names the app, its
surface and when to use it. Then these sections, every one filled from
step 1, with no placeholders left:

- **Launch.** The exact commands, from an empty data directory (migrations,
  seed data, sign-in included), and the signal that it is ready to use.
  For a short-lived CLI: build once, then start each run in its own PTY.
- **Doctor.** One read-only check that this instance is worth driving: the
  process is up, it is the expected build, the port belongs to it, sign-in
  works. Run it first, and whenever something looks wrong.
- **Drive.** The real selectors, commands and routes from this repository.
  Prefer stable handles (accessible names, data attributes, prompt strings,
  route paths) to coordinates or tab order.
- **Evidence.** What to capture and where it is saved. The proof standard:
  go through the path a user takes, not internal setters or test-only
  endpoints; capture the action and the resulting state; check side effects
  (rows, files, messages sent) as well as the screen; mock only at a boundary
  production already isolates. If a dry-run or test mode is the safe path,
  check by observation what it really skips.
- **Cleanup.** Stop what this run started, by process id, never by name.
  Remove scratch state. Never remove the evidence.
- **Helpers.** Any script the skill ships is executable, and the skill shows
  how to call it.

## 3. Write the feature map

Write `verify-<app>/features/README.md` as an index, and one file per
user-facing feature, starting with the three to five most important (from
routes, commands, menus or docs). Each feature file has these sections:

- **What it does**, in the user's words, with its sub-features.
- **How a user reaches it.**
- **How to drive it**, with the harness from *Drive*.
- **What proves it works**: the observable end state.
- **Gotchas.**

If the seed data lacks something a journey needs, the journey fails and
the reason goes under *Gotchas*. Never weaken a journey to make it pass.

## 4. Prove the skill before handing it over

Follow the generated skill once, end to end: launch, doctor, drive one
mapped feature, capture evidence, clean up. Then confirm the evidence still
exists where the skill says. Run cleanup after every failed attempt too, so
broken attempts leave no processes or ports behind. A verify skill that has
never run is a draft.

If you proved it somewhere other than the real target (a container instead
of a developer machine, a local stack instead of a remote one), list every
setup step that differs. Those steps stay unproven.

## 5. Hand over

Report: the surface and harness chosen and why, the features mapped, the
evidence path from step 4, and anything the user must supply (secrets, a
service the agent cannot start). Suggest committing the skill so every
person and agent drives the app the same way, and running *Maintain* on a
schedule or after large changes.

When agents keep writing one-off scripts to drive the same flows, propose a
small control command for the app instead, and have the skill call it: a few
commands that each do real work, `--dry-run` on anything destructive,
machine-readable output, `--help` that teaches, and errors that say what to
do next.

## Maintain

Apps change; feature maps go stale. Maintenance edits only the verify
skill's own directory, never product code.

1. Read the verify skill and every feature file.
2. For each feature, check the source still matches: routes, selectors,
   commands, prompts. Read-only; use one subagent per feature where the
   harness has them.
3. Run the skill: launch, doctor, then drive every mapped feature and
   capture evidence. Clean up.
4. Add a feature file for any user-facing feature the source shows that the
   map lacks.
5. End in exactly one outcome:
   - **clean** — every feature drove and proved; nothing to change.
   - **changed** — corrections to the verify skill, each proven by a run,
     offered as one change for the user to review.
   - **blocked** — what stopped the run, and what is needed.

If a feature fails because the app is broken, not the skill, report it as a
product regression. Never edit the skill to hide one.
