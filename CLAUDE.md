# Working on craft

This repository is the `craft` plugin. `AGENTS.md` is a symlink to this file.

## Layout

- A shipped skill lives at `skills/<bucket>/<name>/SKILL.md` (buckets:
  `engineering`, `architecture`, `delivery`, `writing`) **and** is listed in
  `.claude-plugin/plugin.json` → `skills`. Both, or CI fails.
- `skills/in-progress/` (create it when a draft needs it) holds drafts and
  `skills/deprecated/` holds aliases; neither is listed in `plugin.json`.
- `shelf/{skills,agents,commands}/` holds items kept but not installed.
  Shipped files must not route to a shelved item; promote it first.
- `agents/` is discovered by default; do not list it in `plugin.json`. There
  is no top-level `commands/`: a slash command is a user-invoked skill (see
  Writing skills).
- `hooks/` holds the hooks the plugin installs: a Stop hook (commit and
  push reminder) and a PreToolUse hook that blocks an agent's `git commit`
  when a staged file is over 5,000 tokens.
- `test/` holds one script per area; `test/run.sh` runs them all.
- `evals/skills/` holds promptfoo suites that spend tokens (`pnpm
  eval:skills`); offline guards in `test/` keep them wired. Its `fixtures/`
  are eval inputs: edit them only to change an eval.
- `global/CLAUDE.md` is the user's global instruction file (installed by
  `scripts/install-global`, as `CLAUDE.md` for Claude Code and `AGENTS.md`
  for Codex and OpenCode). Keep it short:
  guidelines belong in `engineering-practice`, routing in its
  `references/routing.md`.
- Never create a `.claude/skills/` inside this repository: Claude Code would
  load every skill a second time. The eval harness builds its workspaces in a
  temp directory for that reason.

## Bootstrap

A fresh worktree needs `pnpm install --frozen-lockfile` and
`python3 -m pip install -r requirements-lint.txt` (the pinned linters) before
any test or changeset command. The SessionStart hook in
`.claude/settings.json` runs both for sessions started in this repository.

## Before you push

- `./test/run.sh` passes. It includes `scripts/check-layout.py` (manifest ↔
  folders, links, no references to shelved items),
  `scripts/check-licensing.py` and `test/lint.sh` (shellcheck, shfmt, ruff;
  fix with `shfmt -i 2 -ci -sr -bn -w <file>`, `ruff format`,
  `ruff check --fix`).
- A changeset (`pnpm changeset`) for anything a user would notice. Never edit
  `version` in `package.json` or `plugin.json` by hand; `scripts/version.sh`
  does both.
- A change to the layout updates this file in the same PR.
- The PR body links its issue (`Closes #n`), or the `upstream-watch` issue
  it acts on.

## Ask first

- Merging to `main`, including the `chore: version packages` PR: a merge
  reaches every new install.
- Adding the `agent-ready` label: it hands the issue to the delegator.
- Running `pnpm eval:skills` or adding the `run-evals` label: both spend
  tokens.

## Writing skills

- Name capabilities, not one harness's tools: "spawn a subagent", not "use
  the Agent tool". Where only a Claude Code tool will do, say so in a note
  labelled "Claude Code:" with what to do elsewhere.
- Refer to files inside a skill relatively. Do not name `~/.claude/...` paths.
- Keep `description` front-loaded with when to use the skill; it is loaded
  into every session.
- Give every skill an `agents/openai.yaml` (Codex's display name, short
  description and policy), and list a skill in `portability.json` unless it
  is portable. A user-invoked skill sets `disable-model-invocation: true` in
  `SKILL.md` and `allow_implicit_invocation: false` in `openai.yaml`: Codex
  reads only the second. `scripts/check-portability.py` enforces all three.

## Borrowing from elsewhere

Upstream changes arrive as `upstream-watch` issues (see `upstream/`). Acting
on one is an ordinary PR under the rules below.

- Copying text from another project: put its licence verbatim in the skill's
  folder as `LICENSE` (and its `NOTICE`, for Apache 2.0), record the pinned
  commit and what changed in `references/source-notes.md`, and add a row to
  `ACKNOWLEDGEMENTS.md`.
- Taking ideas without text: cite them in `source-notes.md` and say
  "ideas only, no text copied".
- No clear licence, no copied text. CC BY-SA material stays in its own folder
  under its own licence.
