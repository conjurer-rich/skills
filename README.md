# craft

Engineering skills, agents and commands for coding agents: test-driven
development, testing, refactoring, architecture, delivery and technical writing.
craft is a Claude Code plugin, and Codex installs it from the same
manifests.

It grew out of Paul Hammond's [`citypaul/.dotfiles`](https://github.com/citypaul/.dotfiles)
and borrows from Matt Pocock's [`mattpocock/skills`](https://github.com/mattpocock/skills)
and others — see [ACKNOWLEDGEMENTS.md](ACKNOWLEDGEMENTS.md).

## Install

```sh
claude plugin marketplace add conjurer-rich/skills
claude plugin install craft@conjurer
```

Skills load as `craft:<name>` (for example `craft:tdd`), agents as
`craft:<name>` in the agent list. User-invoked skills such as `/delegate`,
`/review-requests`, `/explore-issue`, `/plan` and `/continue` run as slash commands. The plugin also installs two hooks:
a Stop hook that warns about uncommitted or unpushed work, and a token-budget
hook that blocks an agent's `git commit` when a staged file is over 5,000
tokens (bytes / 4). Opt a generated file out with `<path> -token-budget` in
`.gitattributes`.

### Codex

```sh
codex plugin marketplace add conjurer-rich/skills
codex plugin add craft@conjurer
```

Codex reads the same `.claude-plugin/` manifests and each skill's
`agents/openai.yaml`. Mention a skill as `$<name>` (for example `$tdd`), or
pick one from `/skills`. Every skill is tagged with a portability tier in
[`portability.json`](portability.json), and `$ask` marks the ones that do not
run in Codex:

| Tier | In Codex | Items |
| --- | --- | --- |
| **portable** | works as in Claude Code | every skill not listed below |
| **degrades** | runs its subagent parts one after another | `review`, `double-check`, `retro`, `grilling`, `codebase-design`, `improve-codebase-architecture`, `tdd-guardian`, `refactor-scan`, `delete-comment` |
| **claude-only** | not available | `delegating-github-issues`, `/delegate`, `/review-requests`, `browser-ux-walkthrough`, the `adr`, `learn`, `twelve-factor-audit` and `delegate-*` agents, the Stop and token-budget hooks |

`scripts/check-portability.py` keeps portable and degrades skills free of
Claude Code tool names and `~/.claude` paths.

### One skill on its own

You don't need the whole plugin to use a skill. A skill whose folder stands
alone, such as `agent-readiness`, installs by itself with the
[`skills`](https://github.com/vercel-labs/skills) CLI (needs Node):

```sh
npx skills add conjurer-rich/skills --skill agent-readiness -g -a claude-code -a codex
```

`-g` installs it for you (`~/.claude/skills/` and Codex's equivalent), so
running it against a client's repository adds nothing to their tree. Use `-p`
in place of `-g` only when the client's team wants the skill committed to
their repository; that writes `.claude/skills/`, `.agents/skills/` and a
`skills-lock.json` there. `npx skills update agent-readiness` and
`npx skills remove agent-readiness` keep it current or take it away.

Without Node, copy the folder straight from GitHub:

```sh
mkdir -p ~/.claude/skills
curl -fsSL https://codeload.github.com/conjurer-rich/skills/tar.gz/refs/heads/main \
  | tar -xz --strip-components=3 -C ~/.claude/skills --wildcards '*/skills/delivery/agent-readiness'
```

The skill then loads as `agent-readiness`, not `craft:agent-readiness`. Don't
install a skill this way alongside the full plugin, or it loads twice.

### Global instructions

The plugin cannot write your global `CLAUDE.md`, so a short script does. From a
clone of this repository:

```sh
scripts/install-global
```

It links `~/.claude/CLAUDE.md` to [`global/CLAUDE.md`](global/CLAUDE.md), and
`AGENTS.md` for Codex and OpenCode when they are installed, backing up any
existing file. Where symlinks are unavailable (Git Bash without developer
mode) it copies instead; re-run it after a `git pull`. The file is short on purpose: it tells every session to load
`engineering-practice`, which carries the guidelines, and holds a few personal
preferences. `git pull` updates it.

### Updates

Claude Code offers an update when the plugin's version changes. To update by
hand: `claude plugin marketplace update conjurer`, then
`claude plugin update craft@conjurer`.

**Moving from `craft@conjurer-dotfiles`:** uninstall that first
(`claude plugin uninstall craft@conjurer-dotfiles`), so the two copies do not
load every skill twice. The names are unchanged.

## What is in it

| Folder | Holds |
| --- | --- |
| `skills/engineering/` | day-to-day code work: `tdd`, `testing`, `refactoring`, `typescript-strict`, `python`, `debugging`, `mutation-testing`, … |
| `skills/architecture/` | design and structure: `hexagonal-architecture`, `domain-driven-design`, `codebase-design`, `api-design`, `observability`, … |
| `skills/delivery/` | getting work shipped: `delegating-github-issues`, `planning`, `specification`, `story-splitting`, `to-tickets`, `acceptance-review`, `agent-readiness`, … |
| `skills/writing/` | knowledge and prose: `technical-writing`, `diagrams`, `ubiquitous-language`, `expectations`, … |
| `agents/` | `twelve-factor-audit`, `adr`, `learn`, and the delegator's `delegate-implementer`, `delegate-reviewer`, `delegate-walkthrough`, `delegate-mechanical` (Claude Code only) |
| `shelf/` | skills, agents and commands kept in the repository but **not installed** |
| `skills/deprecated/` | aliases kept for one release, then deleted |
| `global/` | the global `CLAUDE.md` that `scripts/install-global` puts in place, also as `AGENTS.md` for Codex and OpenCode |

Not sure which skill fits? Run `/craft:ask` and describe the situation; it
maps every skill, agent and command into flows, and points at shelved skills
worth promoting. After a session, `/craft:retro` turns what went wrong into
changes to checks, standards and steering files.

Start with `craft:engineering-practice`: it carries the engineering guidelines,
and its `references/routing.md` says which skill to load for which kind of
work.

### Unattended `/delegate` runs

`/delegate` pre-approves its own tools, but a `/loop /delegate` session still
stops at a permission prompt when a project's settings ask before
`git worktree` commands, and nobody is there to answer. The delegator creates,
lists, removes and prunes worktrees from the main checkout, so allow those four
in the project's `.claude/settings.json`:

```json
{
  "permissions": {
    "allow": [
      "Bash(git worktree list:*)",
      "Bash(git worktree add:*)",
      "Bash(git worktree remove:*)",
      "Bash(git worktree prune:*)"
    ]
  }
}
```

`git worktree remove` takes `--force` only for a merged worktree whose sole
leftovers are agent scratch (`AGENTS.md`, untracked files under `.claude/`),
which `delegate-status` checks first. The delegator also commits and pushes
from the main checkout with `git -C <worktree> commit` and
`git -C <worktree> push`; a project that narrows `Bash(git:*)` allows those two
as well.

Running `/loop /delegate` in Claude Code on the web needs an environment set up
first: only the GitHub connector, network access to `api.github.com`, a setup
script that checks the tools `delegate-status` needs, and a GitHub access check.
[`cloud-environment.md`](skills/delivery/delegating-github-issues/references/cloud-environment.md)
walks through each.

A chain that ends (every lease slot `full`, a failed hand-off, a closed
session) starts no successor. The reusable `delegate-fire` GitHub Actions
workflow restarts one: on a cron it runs `next-action` and `lease status` with
no model, and only while there is work and a free slot does it fire a scheduled
task whose prompt is `/loop /delegate`, at most once per run.
[`delegate-fire.md`](skills/delivery/delegating-github-issues/references/delegate-fire.md)
sets it up.

Settings a project can add to `.claude/delegation.md` to keep delegated runs
cheap, each optional:

| Setting | Effect |
|---|---|
| `tier_small_max_lines`, `tier_small_max_packages`, `risk_paths` | A diff under the limits that touches no risk path is tier S: no plan document, one self-review instead of a review panel, and the implementer starts on `implementer_model_small` |
| `implementer_model_small`, `implementer_model_large` | The implementer's model for an expected tier S (default `sonnet`) and otherwise (default `opus`) |
| `walkthrough_model` | The browser walkthrough's model (default `sonnet`) |
| `full_suite_paths` | Paths whose change makes the implementer run the complete suite locally |
| **Verification scope** section | Replaces the pre-PR gate's complete-suite rule with the project's own scope |
| `preflight:` line | Drift fixers run before a PR's first push, in order |

A project that sets none of them keeps the skill's defaults. Every delegated PR
body ends with a `Delegation cost:` line, and
`delegate-status cost --repo <owner>/<repo> --limit 10` sums it across recent
merged delegated PRs.

### Delegating without Claude Code: `delegate-loop`

`/loop /delegate` keeps one Claude Code session alive between passes. The
skill also ships a harness-neutral runner, a shell loop that starts a fresh
agent process for each pass and spends no tokens while there is nothing to do:

```sh
# from the project's main checkout, on an always-on machine
<craft>/skills/delivery/delegating-github-issues/scripts/delegate-loop --agent codex   # or claude, opencode
```

Each iteration runs `delegate-status next-action`, which is plain `gh` and
`jq`. It answers `watch`, `land`, `pick` or `idle`:

- **`idle`:** the loop sleeps (`--idle`, 15 minutes by default).
- **Anything else:** the loop starts the CLI once with
  [`prompts/delegate-run.md`](skills/delivery/delegating-github-issues/prompts/delegate-run.md),
  in an empty context, and then pauses.

It reads the same `.claude/delegation.md` as `/delegate`, and claims with a
stable session name (`loop-<host>`), so a restarted runner resumes its own
claims.

Safety:

- **Stopping:** `touch .delegate-loop/STOP`, or Ctrl-C.
- **Limits:** it stops after `--max-failures` failed passes in a row (3 by
  default), and it runs at most `--max-passes` agent passes per UTC day (20 by
  default).
- **Logs:** each pass's output is kept under `.delegate-loop/passes/`, and its
  token use (and cost, where the CLI reports it) is appended to
  `.delegate-loop/usage.jsonl`.

The CLIs run with unattended flags:

| CLI | Default flags | Replace with |
| --- | --- | --- |
| Claude Code | `claude -p --output-format json --permission-mode acceptEdits --allowedTools …` (the `/delegate` tool list plus Edit and Write) | `DELEGATE_LOOP_CLAUDE_ARGS` |
| Codex | `codex exec --json --sandbox workspace-write`, network on, never ask, the worktrees folder writable | `DELEGATE_LOOP_CODEX_ARGS` |
| OpenCode | `opencode run` (permissions come from `opencode.json`) | `DELEGATE_LOOP_OPENCODE_ARGS` |

Headless runs may bill by API usage rather than a subscription, depending on
the CLI and plan.

### The shelf

A shelved item costs nothing at runtime: it is not listed in
`.claude-plugin/plugin.json`, so its description does not load into every
session. Promote one by moving its folder into a `skills/<bucket>/` (or
`agents/`, `commands/`) and, for a skill, adding its path to `plugin.json`.
`scripts/skill-usage.py` shows which items you actually use; re-run it now and
then to decide what ships.

## Working on craft

```sh
pnpm install
./test/run.sh          # layout, licensing, skill guidance and delegation tests
```

- Repository conventions for people and agents: [CLAUDE.md](CLAUDE.md)
  (`AGENTS.md` points at the same file).
- Every change that users would notice gets a changeset: `pnpm changeset`.
  Merging to `main` opens a "chore: version packages" PR; merging that tags the
  release and bumps `plugin.json`.
- Skill evaluations (promptfoo, real tokens) live in `evals/skills/`; see its
  README.

## Upstream watch

craft borrows from [`citypaul/.dotfiles`](https://github.com/citypaul/.dotfiles)
and [`mattpocock/skills`](https://github.com/mattpocock/skills) without merging
them. A weekly routine files one `upstream-watch` issue listing what changed
there and whether craft should adopt, adapt or ignore it. See
[`upstream/`](upstream/README.md).

## Licence

MIT, except where a nested `LICENSE` or `NOTICE` says otherwise
(`shelf/skills/cli-design/` is CC BY-SA 4.0). See [LICENSE](LICENSE),
[ACKNOWLEDGEMENTS.md](ACKNOWLEDGEMENTS.md) and [PROVENANCE.md](PROVENANCE.md).
