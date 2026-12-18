# @conjurer-rich/skills

## 6.11.0

### Minor Changes

- 1295610: Add `/explore-issue`, a user-invoked skill that explores a raw GitHub issue before it is labelled for delegation: it checks the issue's claims against the code, reproduces what it reports, sorts it (ready, needs the human, duplicate or already fixed, too big) and leaves one comment. The comment opens in the shapes the delegator's Work already reads, so confirmed criteria promote into the issue body and open questions hold Work until the human answers. It never edits code, pushes, opens a PR or adds a label. Work now hands the explore findings to its implementer, and `delegate-status promote-criteria` copies only the lines above a comment's delegator marker.

## 6.10.0

### Minor Changes

- 0c203bc: Ideas from pstack, rewritten in craft's words:

  - `engineering-practice` gains workflow playbooks (bug fix, feature, refactor, performance, investigation) with a checklist for vetting a measured number, and rules for unattended runs: a finish condition, a decision log, pausing and picking up.
  - `double-check` keeps a behaviour finding only when rerunning its command still shows the failure, and reports what it dropped and why.
  - New user-invoked `app-verification` skill writes and maintains a project-local `verify-<app>` skill that launches the app, drives it like a user and captures proof.
  - `retro history` mines commits, reverts and review comments for mistakes made twice and turns each into a check, keeping a rule-to-enforcer table.

- 688cf6a: `delegating-github-issues` now simplifies a diff before the human reviews it, not at Land. After the implementer passes, a fresh subagent that sees only the staged diff (no issue, plan or implementer report) applies `simplify`, and the independent checks then review the simplified diff. Review runs the same pass on its fixes before it pushes. Land no longer simplifies an approved PR, so it no longer pushes clean-up commits that send the PR back to its reviewer; it reviews only a conflict resolution it wrote itself, with Sync's resolution check. `review-pack` accepts a staged pack without `--implementer`.
- ff4ef57: Add a token-budget hook, taken from fast-flow-board's pre-commit hook: in every repository, an agent's `git commit` is blocked when a staged file is over 5,000 tokens (bytes / 4), with instructions for splitting it. Binary files and files a merge inherits already over budget pass. Lockfiles and other generated files opt out with `<path> -token-budget` in `.gitattributes`; without that, a repository whose lockfile is over the budget will block agent commits that change it.

### Patch Changes

- d60a7b8: xstate's description now opens with the async UI symptoms that should load it (a double submit, a race, a stuck spinner), and tdd and react-testing name xstate as a companion for that kind of bug.

## 6.9.0

### Minor Changes

- a5b4076: Add `agent-readiness`, adapted from Alfonso Graziano's `aine-readiness-analyzer` (MIT): a read-only audit of how ready a repository is for AI coding agents, answering 46 evidence-backed checks into a report and ranking the fixes. It asks before writing into a repo you do not own, names the craft skill for each high-priority fix, and offers a client-facing write-up. The weekly upstream watch now follows `alfonsograziano/skills` too. The README now shows how to install one skill on its own, without the plugin.
- cb5b238: delegating-github-issues: a new `max_open_prs_per_login` setting caps the open PRs awaiting a first look per person, as `max_chains_per_login` caps chains. Each person's delegator counts only the delegated drafts its own login opened (not ready or `[blocked]` ones), and stops picking new work once it has that many; `max_open_prs` stays the cap for the whole repository. It applies to `/delegate`, `delegate-loop` and `delegate-fire`, whose gate names it in the idle reason (`2/2 of them opened by <login>`). Unset, nothing changes.

### Patch Changes

- f872040: Shorten the ten longest skill descriptions (xstate, tdd, react-performance, bff-entry-points, observability, refactoring, structure-codebase, specification, planning, refactor-scan) to under ~540 characters each, so the skill listing truncates less and keeps each skill's triggers in view. The detail that left the descriptions remains in each skill's body.

## 6.8.1

### Patch Changes

- fca9f8f: delegate-status no longer fails with 'Argument list too long' when a commit has many check runs. It passed GitHub payloads to jq as `--argjson` arguments, and Linux caps one argument at 128 KB: a head with a few dozen check runs, an issue with a very long body, or a repository with several hundred open PRs took down `status`, `pr`, `checks`, `rerun`, `watch-digest` and every `/delegate` pass that uses them. Those values now reach jq as files or on stdin, check runs are cut to the fields that are read, and `scripts/check-argjson.py` (run by the test suite) refuses a new `--argjson` that is not a named scalar. Output is unchanged.

## 6.8.0

### Minor Changes

- 076146e: delegating-github-issues: delegator sessions read less on every start, compaction and hand-off.

  - `references/work.md` (about 30 KB) is now split into five step-group files: `work-intake.md` (steps 1–4), `work-implement.md` (5–6), `work-checks.md` (7–9), `work-ship.md` (10–12) and `work-ci.md` (13–14). Step numbers are unchanged, so every "Work step N" still names one place. Review, Land and Sync now load only the files that hold the steps they run, and Land and Sync skip the intake, checks and CI steps.
  - New `delegate-status config`: it parses `.claude/delegation.md` once into one JSON line, with the Parameters table, the `preflight:` line, whether a Verification scope section exists, and `flags`, the `delegate-status` options those parameters set (`claim_ttl` converted to seconds). A session keeps that line in `run-state.json` as `config` and never re-reads the settings file, not even after a compaction.

  No rule changed. Every step's text is the same, only moved.

### Patch Changes

- 90e4bcb: Changes picked up from the 2026-11-30 upstream watch (#113):

  - **to-tickets:** `## Source` now names a parent issue by reference and title (`#<n>: <its title>`), the same way the `Blocked by` lines do. The pinned upstream revision moves to `255351f0`.
  - **ubiquitous-language:** new glossary rule: when a definition mentions another glossary term, write it by its canonical name and say how the two relate. The `Receipt` example now names its **Order**. Ideas only, taken from upstream's `domain-modeling`.

## 6.7.0

### Minor Changes

- 2c4df93: delegating-github-issues: red checks on a delegated PR no longer wait for the human to notice them. Before, Work opened the PR and stopped without waiting for CI. Watch also had no class for a failing check, so a draft PR with red CI and no comments counted as idle and nobody fixed it.

  - **Work** step 13 now waits for the checks on the head it just pushed. When they go red, it runs the new **Fix CI** step before it stops.
  - **Watch** has a new class, `ci-failing`: a draft PR (or any PR with `land` off) whose head's checks are complete and red, not covered by a `not-this-pr` marker, not titled `[blocked]`, and not yet tried on this head. Watch runs **Fix CI** on it (`references/fix-ci.md`).
  - **Fix CI** applies **Not this PR's** first. When the failure names no file the diff touches, it re-runs the failed jobs once with the new `delegate-status rerun`, in case the failure is a flake. Otherwise it runs one repair round through the implementer and the independent checks, and never skips or weakens a test to get green.
  - Each round leaves a `<!-- delegator ci-fix: <sha> <outcome> -->` marker on the PR, so a head is tried once. A new parameter, `max_ci_fixes` (default 2), caps the repair rounds per PR. Past it, a red head stays idle with `awaiting-review` and waits on the human.
  - `delegate-status pr` and `status` now report each PR's head `checks`, `ci_marker` and `ci_rounds`. `next-action` sends a `ci-failing` PR to Watch. The Watch digest records each head's check state, so a CI result on an unchanged head counts as a change. `delegate-fire` and `delegate-loop` pass `max_ci_fixes` through.

## 6.6.0

### Minor Changes

- d81e8d6: delegating-github-issues: the delegator now answers `review-requests` findings. Before, it skipped every comment with the Claude Code footer, and that included every `review-requests` review. A submitted review whose body carries the `review-requests head:` marker now counts. Each inline comment that opens a thread with a `blocking` or `should fix` finding needs an answer until someone replies to it. So does the review body, when its `## Not placed on a line` section lists such a finding. `delegate-status pr` lists these as `kind: thread` or `kind: review` items marked `review_requests: true`, and the Watch digest counts them as news. **Watch** therefore starts a Review on its own, and with `rereview` on that Review re-requests the reviewer. Every other agent's comment is still skipped.

  A new parameter, `answer_review_requests` (`blocking` by default, or `all`), decides whether `consider` findings count too. `delegate-fire` and `delegate-loop` pass it to the gate.

## 6.5.0

### Minor Changes

- f24aec3: ci-debugging: before naming a change as the live cause of a failure, confirm the symptom appears in the latest completed run. An absence counts only from a run that actually reached the failing step.
- a7e8199: expectations: tag each learning from experience with how often it was seen, `(seen 1×, unverified: …)` or `(seen 3×: …)`. Raise the count when it recurs, rather than writing a new entry. A single sighting stays local; promotion to a global skill needs occurrences across projects.
- 3dc4365: review-requests: a new `resolve_fixed_threads` setting (off by default) lets a re-review resolve the threads the skill opened once the new commits fix them. It resolves only when the code confirms the fix and no reply waits for an answer. It resolves on submit with `post: comment`, and under `post: pending` it lists what you would resolve. A re-review now opens with an **Earlier findings** section that marks each earlier finding fixed, still open or answered without a change. Where no route can resolve a thread (the GitHub MCP server, else `gh api graphql`), it reports "would resolve" and does not fail.

  delegating-github-issues: a new `rereview` parameter (off by default). After Review answers a blocking or should-fix thread from a `review-requests` review, it re-requests that reviewer (`delegate-status rereview --request`). With a roster, `delegate-fire` routes the `review_requested` event to the reviewer's optional `review_url` trigger. A re-review that leaves no blocking or should-fix thread open ends the exchange.

- bf98074: technical-writing: add a fresh-reader principle and checklist item — define nouns an outsider would not know, describe what the system did rather than naming chart shapes, and keep tool-internal labels out of prose for humans.
- 78cdaf6: delegating-github-issues: Watch gains four reporting rules. Messages go out only for named events. "Changed" compares against what the human last saw. A missing signal is reported as unavailable, never green. Any judgement call is flagged in the report line.

### Patch Changes

- deec17f: evals: document holdout cases, `harm-` metrics that block an `improved` or `max` grade, sceptical rubrics, and re-running suites when the model or harness changes.

## 6.4.0

### Minor Changes

- a504cd0: `delegate-fire` can route for a team in which each teammate runs the delegator under their own login with their own scheduled task. Set a `roster` in `.claude/delegation.md` and pass one `triggers` secret mapping each login to `{url, token, reserve_token?}`. Each event then wakes exactly one teammate's trigger:

  - a label event goes to the issue's one assignee, or assigns the sender first;
  - a delegated PR's Ready, close or review goes to its author;
  - a cron run gates each login as itself, after assigning each unassigned labelled issue to whoever labelled it.

  Assigning is the lock between logins. The new `max_chains_per_login` caps the slots one login may hold.

  The new `assignee_routing` parameter (`off` by default; `on` or `strict`) teaches `delegate-status` the same rule:

  - an issue assigned to another human reads `assigned` and is never picked, and `next-action` lists it under `skipped`;
  - a won claim assigns the delegator's login;
  - a `--delete` release unassigns the login only when that claim made the assignment.

  New read and write commands back this: `assignees`, `assign` and `unassigned`. Without a roster, and with routing off, every output is unchanged.

  The reusable workflow takes the routing fields from the event context and gains the `triggers` secret. Its job no longer declares its own permissions: it runs with the caller's, so a team caller must grant `issues: write`. A single-login caller with `fire-url` and `fire-token` works as before.

- 50aacba: Add the `delete-comment` skill. It classes every comment under a path as Tautology, Stale, Excuse or Decision Record. Tautology and Stale comments are deleted. Each Excuse is deleted and filed as an issue. Each Decision Record moves into an ADR. The skill then tightens the project's comment ratchet. `references/comment-ratchet.md` describes how to build a ratchet where none exists.
- 001e5cd: Add `to-tickets`: turn a sliced plan, child stories or a spec into tracker tickets, one per vertical slice, with acceptance criteria and blocking edges in the shape `/delegate` reads. Adapted from Matt Pocock's `to-tickets`. It publishes only after you approve the list and never applies the delegation label.

## 6.3.3

### Patch Changes

- d2ea3bb: `delegating-github-issues`: when the human unblocks an issue another chain holds as its ticket, by a 👍 on its derived criteria or a reply to its question, the ticket now lapses at once and Pick takes the issue. Previously a waiting web session woke only on its 240-minute safety net, and no other chain could take the approved work. `delegate-fire`'s next run reserves the issue for a fresh chain, and the owning chain takes the ticket back if it wakes first. `watch-digest` now reports a 👍 on the derived criteria of any issue carrying `needs-answer` (`issue #N: new 👍 on its derived criteria`), reading one comment list per waiting issue and no reactions.
- d2ea3bb: `delegating-github-issues`: issues whose blockers form a loop are now named as a cycle. `delegate-status status` gives each member a `cycle` field and lists each loop once under `cycles`, and `next-action` carries them, with an idle reason telling the human to remove one of the links. The members stay `blocked`, so labels and tickets behave as before. Previously Pick reported them as plain `blocked` on every pass, with nothing to say they could never free themselves.
- d2ea3bb: `delegate-fire` no longer starts a session for a PR another session has claimed. Just before a `watch` or `land` fire, and before the finishing fire under `--reserve`, it re-reads each PR's live claim with the new read-only `delegate-status holder <n>` and leaves out the claimed ones, reporting `claimed (PR #N by <session>)`. A Ready click wakes the PR's own session at the same moment it starts the workflow, so the gate's first read could be stale, and the session it started could only see the claim and stop.
- d2ea3bb: `delegating-github-issues`: a ticket marker that no delegator session ever claimed the issue under (an orphan, typically reserved by `delegate-fire` for a session that never started) now lapses after `claim_ttl` instead of holding the issue for the 12-hour `ticket_ttl`. The longer lifetime applies once a claim on the issue shows the chain worked it. Status names such an issue's lapsed marker as `lapsed_ticket`, and Pick reads the issue as `free`.
- d2ea3bb: `delegating-github-issues`: `--sync-labels` now puts `needs-answer` and `blocked` on issues another chain holds as its ticket, by the same rules as any other issue. Only an issue under another session's live claim is left alone. A ticketed issue's status keeps its `reason`, `criteria` and `blocked_by` beside its holder. Previously an issue whose chain was waiting on the human carried neither `in-progress` nor `needs-answer`, so it looked like nobody's work.

## 6.3.2

### Patch Changes

- 16e47cf: `delegate-fire` now uses the reserve token only for reservations: taking lease slots and setting tickets. The gate's reads stay on the workflow token. Previously the reusable workflow ran every call with the reserve token, so a token scoped to Issues failed with HTTP 403 when listing pull requests. The reserve token also needs **Pull requests: read-only**, because setting a ticket reads the open PRs, and the setup guide now says so.

## 6.3.1

### Patch Changes

- 248dc37: The reusable `delegate-fire` workflow no longer skips events the delegator's login caused unless the new `skip-own-events` input is on. A delegator that posts as the human, through the human's `gh` auth, shares that login, so the filter skipped the human's own labels, Ready clicks and reviews, and only PR closes and the cron woke the gate.

## 6.3.0

### Minor Changes

- 7a07e58: `delegate-fire` can now fill every free chain slot in one run. With a new optional `reserve-token` secret (a fine-grained token that writes issues as the delegator's login), the gate takes a lease slot and sets the ticket for each eligible issue in the name of a new session, then starts that session with a hand-off line. Sessions started together never compete for one issue, and an emptied lease refills in one run instead of one slot per run. One more session starts to finish any PRs that no session is working on. `delegate-status next-action` gains `--picks <n>`, which lists the issues and PRs to start sessions for, and a new `weekdays_only` setting stops the gate firing on weekends. The caller example now also runs on issue and PR events and every 15 minutes, and the reusable workflow skips events the delegator caused itself. Without the reserve token, behaviour is unchanged.

## 6.2.0

### Minor Changes

- fb6cb3e: Add `/review-requests`: drafts a review of every open pull request that asks for your review (or one named PR) on the `review` skill's Standards and Spec axes plus the harness's correctness reviewer, and leaves it on GitHub as your own pending review to edit and submit. It never approves, requests changes or pushes, treats PR content as untrusted data, and can keep the queue drafted under `/loop`.

## 6.1.0

### Minor Changes

- dd56120: delegating-github-issues: a PR the human marked Ready or answered is now finished whatever the lease holds. A Run that finds the lease `full` does a finish-only pass (Review, Land and Sync, never Pick or Work) instead of exiting, a session waiting on the human releases its lease slot, and `delegate-fire` fires for `watch` or `land` even when chains are live or the lease is full; only `pick` still needs a free slot. `max_open_prs` now counts the open PRs awaiting a first look: a delegated PR that is no longer a draft, or is titled `[blocked]`, is reported as `ready_prs` or `blocked_prs` and no longer stops new work.

### Patch Changes

- 3cfa13f: delegating-github-issues: `delegate-status lease take` now deletes every chain-slot claim on the lease tracking issue that has gone twice `claim_ttl` without a heartbeat, so dead and lost chains no longer leave their claims behind for good. REST lists are paged by hand instead of with `gh api --paginate`, whose `/repositories/<id>/` Link URLs the Claude Code on the web proxy refuses, so a list longer than 100 items no longer fails.
- 35c6f62: Upstream watch (mattpocock/skills, to `4ae2317d`). `review`, `grilling` and `improve-codebase-architecture` now start their subagents or explorers with a fresh context window instead of a fork of the session. `expectations` gains rules for learnings filed where they cannot track the code: date each entry, pin code claims to a `repo@commit`, and supersede rather than rewrite.

## 6.0.3

### Patch Changes

- 35f8361: delegate: a web hand-off no longer fails with "/loop isn't available to a relay participant". A session that another session starts is a relay participant, and Claude Code refuses `/loop` there, so the hand-off's `create_session` prompt and the `send_later` next-pass reminder now carry the new `loop` mode word (`/delegate loop`, `/delegate loop watch`) instead of `/loop /delegate`. A `loop` pass runs as if under a self-paced `/loop`. The `delegate-fire` scheduled task's prompt becomes `/delegate loop` too. You still start a loop with `/loop /delegate` in your own session.

## 6.0.2

### Patch Changes

- b03f44e: delegate: drop `disable-model-invocation`, so `/loop /craft:delegate` works again. `/loop` runs its prompt through the Skill tool, which the flag refused, though the skill's own description opens with "Keep delegating under /loop". Codex still never invokes it implicitly: `agents/openai.yaml` keeps `allow_implicit_invocation: false`, as every claude-only skill must.

## 6.0.1

### Patch Changes

- 4953a2d: `delegate-fire`'s reusable workflow failed on its first GitHub call: `delegate-status` asked `gh api user` for the delegator's login, and a GitHub Actions token is no user. `delegate-status` now takes the login from `DELEGATE_STATUS_LOGIN` when set, and says to set it when `gh api user` fails. The reusable workflow sets it from a new `delegator-login` input, which defaults to the calling repository's owner.

## 6.0.0

### Major Changes

- 9aa78b1: Remove `/delegate-spawn` and add `delegate-fire`. A session started by a scheduled task cannot call `create_session`, so `/delegate-spawn` could never start a chain from the host it was built for. `delegating-github-issues` now ships `scripts/delegate-fire` and a reusable GitHub Actions workflow, `.github/workflows/delegate-fire.yml`: on a cron it runs `next-action` and `lease status` with no model and, only while there is work and a free lease slot, fires a scheduled task's API trigger whose prompt is `/loop /delegate`. `references/delegate-fire.md` sets it up. A project that ran `/delegate-spawn` from a scheduled task should switch that task's prompt to `/loop /delegate`, give it an API trigger and call the workflow; the `spawn_per_fire` setting is no longer read.

## 5.10.1

### Patch Changes

- 4f7b6cc: `delegate-spawn` stops before taking a lease slot when the session has no `create_session` tool, instead of taking a slot it cannot hand to a new chain. Its Scheduling section now says to attach the repository and the Claude Code Remote connector to the scheduled task.

## 5.10.0

### Minor Changes

- e4b1dbb: Add `/delegate-spawn`, which a scheduled task runs to restart `/loop /delegate` chains in free lease slots while eligible issues wait, and `delegate-status lease status`, a read-only count of live and free chain slots.

## 5.9.1

### Patch Changes

- b45504d: delegating-github-issues: a PR the **Blocked** step opened no longer keeps its `[blocked]` title after it is unblocked. `delegate-status review-status` takes the prefix off in the same write as the status line, since a Review round only reaches it once the gate passed with no blocking finding left, and reports `unblocked: true` when it did. `delegate-status merge` drops the prefix from the squash subject and the merged PR, so it never reaches the default branch. Before this, nothing renamed the PR: merged and ready-for-review PRs still read `[blocked]`, while the derived labels said the opposite.

## 5.9.0

### Minor Changes

- 424fed5: delegating-github-issues: a delegator chain now owns one ticket until it is complete, by default. This changes the default behaviour of `/loop /delegate` and `scripts/delegate-loop`; there is no opt-out.

  - The ticket (issue and PR numbers) is kept as `ticket` in `run-state.json` and carried, with the chain's name, to the session a hand-off creates, which resumes it. While the ticket is open the chain never runs Pick, runs Review, Sync and Land only on its own PR and subscribes only to that PR. Once the PR merges or closes, or the human releases the ticket (by removing the eligibility label from its issue, or deleting its ticket marker), the next pass picks as before.
  - The ticket is also recorded on the issue as a ticket marker comment, which other chains honour whether or not the owning chain's lease slot is live: `delegate-status status` reads an issue another chain holds as `ticketed`, and Pick skips it. Only a marker posted by the delegator's own login counts. A marker with no PR lapses 12 hours (`--ticket-ttl`) after its last renewal. Only a chain sets a ticket: a Work started by hand (`/delegate #N`) posts no marker, and reports an issue another chain holds as its ticket. New `delegate-status ticket set|renew|heartbeat|release` commands and a `--chain` option manage it; `ticket renew` and `ticket heartbeat` refuse (exit 4, writing nothing) a marker that has lapsed or that another chain's ticket now stands beside.
  - `delegate-status next-action` takes `--ticket <n> [--pr <p>]`, or adopts a marker of this chain that `status` finds on an issue, with or without a PR (so a chain that lost `run-state.json` or `ticket.json` resumes its ticket), and then answers for that ticket alone: Watch work on its PR, a resumed Pick of its issue (idle at the budget limit), or idle while it waits. It reports the ticket as complete when its PR merges or closes or its issue leaves the label.
  - A chain about to wait on the human or on CI hands off first. On the CLI, where no hand-off is possible, it waits in place under the ticket's background poll instead of ending the loop. The waiting chain sets no scheduled wakeup, except on the web a 4-hourly safety-net reminder while the ticket has no PR yet, since nothing else wakes the session when the human answers on the issue.
  - `scripts/delegate-loop` keeps the chain's ticket in `ticket.json` in its state directory, hands it to each pass and to the gate, renews a PR-less ticket's marker, and drops it once the ticket is complete. Parallelism comes only from `max_chains`.

## 5.8.0

### Minor Changes

- 751a035: python: a new skill for writing, reviewing and refactoring Python 3.12+. It follows the repository's own tools first (with uv, ruff, pyright strict and pytest as defaults, and a complete `pyproject.toml` in `references/tooling.md`), and covers strict typing, parsing untrusted data into typed models at the boundary, one owner per value set, `NewType` identifiers, frozen dataclasses, Protocols, error handling, UTF-8 I/O and aware datetimes, async and pytest. `engineering-practice` gains a Python section that routes to it, and `ask` lists it beside `typescript-strict`. A `python` quality suite under `evals/skills` (four cases, proven against a reference solution) measures the skill; `run-quality.sh` now builds a fixture with `uv sync --locked` when it has a `uv.lock`.

### Patch Changes

- b85fbce: `scripts/install-global` now works from a clone without symlink support (Git Bash on Windows without developer mode). Codex's and OpenCode's `AGENTS.md` used to receive the single word `CLAUDE.md`, because such a clone checks the `global/AGENTS.md` symlink out as a plain file. Every target now comes from `global/CLAUDE.md`, and `global/AGENTS.md` is gone. The script checks once whether symlinks work and copies when they do not, so a re-run reports those copies as current instead of backing them up and copying them again; where symlinks work, a copy left by `--copy` is still replaced by a link. `scripts/*` is now checked out with LF endings, so a Windows clone keeps the CR out of their shebangs, and `test/run.sh` gets further on Windows: `check-portability.py` reports paths with `/`, the version-sync and eval checks pass paths to Node as arguments, and `upstream-changes` prints UTF-8.
- c5b5b04: `tdd-guardian` no longer forks when a subagent loads it, so a delegator's Process check reviews the pack it was briefed with instead of a PR it guessed. With no scope given, the skill asks or names the scope it chose on the first line of its report. The delegator's Process-check briefs now tell the reviewer to apply the checklist in its own context.

## 5.7.0

### Minor Changes

- ee6c2d7: delegating-github-issues: a `[blocked]` PR, and a failed repair round under Watch or Land, now writes each remaining blocking finding as **Fix options**: numbered options (`1a`, `1b`, …) with a one-line trade-off and one marked **(recommended)**, or `single fix:` when only one fix makes sense, plus a `defer to a follow-up issue` option where deferral is allowed (never for unmet acceptance criteria or `tdd-guardian` findings). The list ends with a ready-to-paste suggested reply such as `1a, 2, 3 defer`. Review treats a reply naming option ids, or "fix all" when every finding is a single fix, as actionable, and copies the chosen options verbatim into the implementer brief.
- 859c27b: delegating-github-issues: dispatches now use four narrow agent types shipped in `agents/` (`delegate-implementer`, `delegate-reviewer`, `delegate-walkthrough`, `delegate-mechanical`) instead of `general-purpose`. Each carries only the tools its role uses, so a subagent's first turn costs about half as many tokens; the reviewer has no edit tool and, by instruction, uses write only for its report. Where the types aren't installed, the skill falls back to `general-purpose` with the same brief and model.
- 281636b: delegating-github-issues: a Run now takes one of `max_chains` chain slots (new parameter, default 1) before anything else, and exits at once with a one-line report when every slot is held by a live chain, so only the intended number of delegator chains run per repository. A new `delegate-status lease` subcommand takes, renews, heartbeats, releases and hands over the slots as claims on a tracking issue labelled `delegator-lease`; a hand-off passes the slot to the session it creates, so no third session can take it in between.
- 79cc020: delegating-github-issues: a review round costs the delegator one wake. Work step 7 dispatches its checks (and the walkthrough) together in the foreground and resumes once, when all have returned, and the skill sets no wakeup or reminder while a foreground subagent runs. A new `scripts/review-pack` writes the staged diff, the diffstat and the implementer's summary once to `<scratch>/<N>/review-pack.md`, and every reviewer reads that file instead of running `git diff`; `--base` packs a branch's diff for Land's review and `--merge` a conflict resolution against both sides for Land's and Sync's checks, and the Whole diff check applies `<correctness_review>`'s recipe to the pack rather than recomputing the diff. The Acceptance check runs on a new `acceptance_model` parameter, default `sonnet`. The delegator never waits in a polling or `sleep` loop: suite, mutation-gate, CI and Preview oracle waits go to a background task that wakes it on exit, or to a runner subagent at `mechanical_model` that returns pass or fail with the failing lines.
- da8ae13: delegating-github-issues: the UX walkthrough now runs on a new `walkthrough_model` parameter (default `sonnet`) instead of the session's model. browser-ux-walkthrough walks each screen in one shell call, with the snapshot and screenshot written to files rather than printed, and keeps screenshots at most 1024 px wide (a 1024 px viewport at device scale 1, or a downscale when an image tool is present) before reading them.

### Patch Changes

- 49a3b9c: delegating-github-issues: a session subscribes only to the PRs it holds (the PR its Work opened, a PR it is running Review, Land or Sync on, and a PR a hand-off names to it) and unsubscribes when it stops holding the PR, or the PR merges or closes. Every other delegated PR is covered by the digest the next pass reads. The hand-off unsubscribes only the held PRs and names them in the new session's system prompt, so the new session subscribes to exactly those. This stops the subscription and notification floods that forced watcher compactions.
- 54bbb5a: delegating-github-issues: a new reference page, `references/cloud-environment.md`, says how to build a cloud environment the delegator works well in: only the GitHub connector, network access to `api.github.com`, a copy-paste setup script that checks `gh`, `jq`, `git` and `python3` and enables `pnpm` only when it is missing, and a GitHub access check with `gh api repos/<owner>/<repo>` rather than `gh auth status`. `references/session.md` links to it.
- dc3c920: delegating-github-issues: the hand-off names a fresh `claude/delegate-handoff-<8 hex>` outcome branch that is absent from `origin`, so the cloud harness's stop hook no longer reports default-branch commits as unpushed and loops. A new optional `environment_id` parameter (default none) is passed to the hand-off session when set.

## 5.6.7

### Patch Changes

- 9f33614: delegating-github-issues: the implementer brief now says to read each file once, run filtered quiet tests with output sent to a file, and wait on long runs as background tasks instead of a polling or sleep loop. The repair round dispatches a fresh implementer with a findings brief rather than messaging the first one. Subagents return `blocked` when the stack a full-suite run needs is not up.

## 5.6.6

### Patch Changes

- e007fb6: `delegating-github-issues`: delegated PRs now show when they are waiting on you. `status --sync-labels` keeps a derived `awaiting-review` label (`--review-label`) on each delegated PR that no session is working on, has nothing left to answer, and whose current head you have not approved, and takes it off as soon as you comment. After each Review round, the new `delegate-status review-status` writes one line at the top of the PR body: the round, how many comments it addressed, the head commit and a link to the changes since your last review. GitHub never notifies you of work done through your own login, so these replace hunting through comments.

## 5.6.5

### Patch Changes

- f2eb4a4: `delegating-github-issues`: when you start a Work yourself and the issue needs a chain of dependent decisions (or asks "grill me"), the delegator now runs `grilling` with you in the chat, then posts the decisions and derived criteria on the issue for your 👍. An unattended Work still asks on the issue, but a question comment now carries a whole round: every independent question, each with a recommended answer you can accept with "yes". Once you 👍 derived criteria, the new `delegate-status promote-criteria` appends them to the issue body under `## Acceptance criteria`, so they sit at the top of the issue; your text and the comment are kept.

## 5.6.4

### Patch Changes

- 9d6aed8: `delegating-github-issues`: Pick now classifies an issue `blocked` while an issue or PR it depends on is still open. Blockers come from GitHub's native "blocked by" dependencies, a `## Dependencies` section, or `Blocked by #N` lines. Pick skips a blocked issue, and the issue frees itself once every blocker closes or merges. `status --sync-labels` keeps two derived labels in step with the classification: `needs-answer` (`--answer-label`) while the delegator waits on the human, and `blocked` (`--blocked-label`) while an issue is blocked. Both are recomputed every pass and never read as state.

## 5.6.3

### Patch Changes

- e20a6d5: `delegating-github-issues`: an unanswered **Question before delegation** now keeps an issue `waiting-on-human` even when it has acceptance criteria in its body or confirmed derived criteria, so Pick no longer offers an issue whose question the delegator is still waiting on. A bot comment after the question no longer counts as the human's answer. The human answers by replying; editing the issue body is not an answer.

## 5.6.2

### Patch Changes

- 2d74540: `delegating-github-issues`: the `pre_pr_gate` default no longer points at a `/pr` command that craft does not ship. It is now the project's own pre-PR gate if it has one, else the `mutation-testing` skill's `references/pr-readiness.md`. The PR body's **Summary** also gains a short view of the change (pseudocode, a call tree, a file tree or a diff sketch) and a merge-danger line (one-way or two-way door, blast radius).

## 5.6.1

### Patch Changes

- 75a0481: delegate-status passes comments, threads, reviews and timelines to jq through files (`--slurpfile`), so a PR or issue with more than 128 KB of comments no longer fails with "Argument list too long".

## 5.6.0

### Minor Changes

- 1bd8553: delegating-github-issues: run outside Claude Code (Phase 7b).

  - **`references/harness.md`** names each Claude Code capability the skill uses, and what to do without it:
    - **Subagents:** in another harness, a headless `codex exec` or `claude -p` per brief, or the brief carried out in order.
    - **Models** and **reviewers:** set by parameters (below).
    - **Scheduling, PR subscriptions, session titles and Hand-off:** skipped outside Claude Code and under `delegate-loop`.
  - **New parameters:**
    - `review_model` (default `opus`) and `mechanical_model` (default `haiku`) replace the pinned models.
    - `correctness_review` (default `/code-review` at medium effort; `codex review` in Codex) and `simplify` (default `/simplify`) replace the named built-ins.
  - **`/delegate` is now a user-invoked skill,** `delegate`. In Claude Code it works as before: its context lines are still filled in before it loads. In another harness it says how to gather that context itself, and points to `scripts/delegate-loop`.

## 5.5.0

### Minor Changes

- 3a0bcd0: delegating-github-issues: a harness-neutral runner, `scripts/delegate-loop`, beside `/loop /delegate`.

  - **`delegate-status next-action`** prints `watch`, `land`, `pick` or `idle` with its reasons. It is the zero-token gate: plain `gh` and `jq`, in Watch's order and then Pick.
  - **`scripts/delegate-loop --agent claude|codex|opencode`** asks the gate, sleeps while idle, and otherwise starts the CLI once per pass with `prompts/delegate-run.md`, in a fresh context. It reads the project's `.claude/delegation.md`, and claims under a stable session name. It stops on a STOP file or after a run of failures, and caps agent passes per day. It logs each pass and its token use to `.delegate-loop/`.

## 5.4.0

### Minor Changes

- d342fcd: Codex support. Install with `codex plugin marketplace add conjurer-rich/skills` then `codex plugin add craft@conjurer`; Codex reads the same `.claude-plugin/` manifests.

  - Every skill has an `agents/openai.yaml`. User-invoked skills and the Claude Code-only ones (`delegating-github-issues`, `browser-ux-walkthrough`) turn off Codex's implicit invocation.
  - `/plan` and `/continue` are now user-invoked skills, `plan` and `continue`, so they work in both harnesses. `/delegate` stays a Claude Code command.
  - The `tdd-guardian` and `refactor-scan` agents are now skills of the same name. In Claude Code they run in a forked subagent (`context: fork`); elsewhere they run inline. The delegator uses a project's own `tdd-guardian` agent when it has one, and the skill otherwise.
  - Each item has a portability tier (portable, degrades, claude-only) in `portability.json`. `craft:ask` marks the items that do not run, or run differently, in Codex.
  - New checks: `scripts/check-portability.py` keeps portable skills free of Claude Code tool names and `~/.claude` paths, and `scripts/check-codex-install.py` installs craft into a throwaway Codex home in CI and checks which skills the model is offered.

- 9dfac9c: delegating-github-issues: cut the token cost of delegated runs, and hand off every run at its limit (ported from the `.dotfiles` fork, PRs 44 and 48).

  - **Tiers and verification scope** come from the project's delegation file: `tier_small_max_lines`, `tier_small_max_packages`, `risk_paths`, the new `full_suite_paths`, and a **Verification scope** section, which replaces the `/pr` gate's complete-suite rule. Tier S writes no plan document and gets one self-review. The rules live in the new `references/tiers.md`. The expected tier also picks the implementer's model (`implementer_model_small` / `implementer_model_large`), with one escalation as before.
  - **Short sessions.** The Stop rule hands off at 50 % context, 80 tool calls, or once the session's one issue has a PR, under `/loop` or not, and links the new session. A hand-off leaves a `<!-- delegator:handoff -->` PR comment; `delegate-status pr` returns it as `handoff`. See `references/handoff.md`.
  - **Lean subagents.** Commit, push, PR creation and the CI wait run inline, with output in a log file. Every subagent gets a self-contained brief. Mechanical steps run on `model: haiku`.
  - **Cheap Watch.** `delegate-status watch-digest` lets `/delegate` end an unchanged pass before loading the skill; the interval backs off from 10 to 60 minutes.
  - **Claims.** `claim` refuses with exit 4 when another session holds a live claim. A background `heartbeat` keeps a claim live, and `claim_ttl` drops to 45 minutes.
  - **CI.** `checks <pr> --head <sha>` waits on that exact commit; `--table` prints failing jobs' annotations and log tails.
  - **Preflight.** A `preflight:` line lists the project's drift fixers, run before a PR's first push.
  - **Measure.** Each delegated PR body ends with a `Delegation cost:` line; `delegate-status cost` sums it.

## 5.3.0

### Minor Changes

- bb7b199: New skills adapted from Matt Pocock's `mattpocock/skills@b0618bc4` (MIT):

  - `review`: reviews a branch, PR or work in progress against a fixed point on two separate axes. **Standards** covers the repository's written standards, up to three craft skills chosen from the diff, and Fowler's smell baseline. **Spec** runs `acceptance-review` against the originating issue. Bugs stay with the harness's own reviewer (`/code-review`, `codex review`). `tdd-guardian` and `refactor-scan` now point at it for whole-PR review.
  - `grilling` (model-invoked), with the user-invoked entry points `/grill-me` (writes nothing) and `/grill-with-docs` (records settled terms through `ubiquitous-language` and decisions through the `adr` agent). Skills that used to say "`grill-me` when installed" now load `grilling`.
  - `writing-for-agents`: the guide for writing skills and `CLAUDE.md` / `AGENTS.md`; `retro` now always loads it.
  - `teach`: learn a topic over several sessions in a workspace in the current directory. It **replaces `teach-me`**, which is removed from the shelf.

- 63aa484: `delegating-github-issues`: the implementer's model now follows the tier Work predicts from the issue before handoff. A predicted tier S (clearly one package, no `risk_paths`; any doubt is not S) runs on `sonnet`; anything else runs on `opus` as before. A Sonnet implementer that returns `blocked`, or whose diff measures not S, is re-dispatched once on `opus` in the same worktree, briefed with the first attempt's outcome; it never steps down. Projects can change the models with the new `implementer_model_small` (default `sonnet`) and `implementer_model_large` (default `opus`) parameters. Land's reviewer and Sync's resolution check stay on `opus`.

## 5.2.0

### Minor Changes

- 1fd6a5b: Two new user-invoked skills, adapted from Matt Pocock's `ask-matt` and `retro` (MIT, `mattpocock/skills@b0618bc4`):

  - `/craft:ask` maps every craft skill, agent and command into flows (idea to ship, plus on-ramps for bugs, legacy code, upkeep and deploys) and lists shelved skills with when to promote them. CI now fails if a shipped item is missing from it; it is the only shipped file allowed to name a shelved item.
  - `/craft:retro` reviews a session and proposes changes to the environment: navigation pointers, automated checks, coding standards, steering files, tooling, information access, and a new **missed skills** category that compares the session against `craft:ask`'s map.

## 5.1.0

### Minor Changes

- f01dffc: `engineering-practice` now carries the engineering guidelines itself instead of pointing at a copy of the old `CLAUDE.md`. Policy lives in its `SKILL.md`; which skill to load for which work lives in `references/routing.md`, merged from both old routing lists and limited to skills that are shipped or marked "when installed".

  New `global/CLAUDE.md` (with `global/AGENTS.md` linked to it) and `scripts/install-global`, which links it to `~/.claude/CLAUDE.md` and, when Codex or OpenCode are installed, to their `AGENTS.md`. It backs up any existing file and retires the old `~/.claude/base-CLAUDE.md`. Run it once from a clone; `--copy` where symlinks are unavailable.

## 5.0.0

### Major Changes

- 5d6ece3: craft moves to its own repository, `conjurer-rich/skills`, and its own marketplace, `conjurer`.

  Reinstall it: `claude plugin uninstall craft@conjurer-dotfiles`, then `claude plugin marketplace add conjurer-rich/skills` and `claude plugin install craft@conjurer`. Skill, agent and command names are unchanged (`craft:<name>`).

  - Skills are grouped into `skills/engineering`, `architecture`, `delivery` and `writing`. Eleven unused items move to `shelf/`, which is kept in the repository but not installed: `bff-design`, `cli-design`, `graph-engineering`, `panel-review`, `production-parity-skill-builder`, `render-code-shape`, `teach-me`, the `docs-guardian`, `progress-guardian`, `ts-enforcer` and `use-case-data-patterns` agents, and `/setup`. `folder-structure` is deprecated.
  - The PR-readiness evidence model moves from `panel-review` to `mutation-testing/references/pr-readiness.md`.
  - `engineering-practice` reads its guidelines from its own `references/guidelines.md`.
  - The Stop hook ships with the plugin (`hooks/hooks.json`) instead of being installed into `settings.json`.
  - `LICENSE` keeps Paul Hammond's notice and adds Richard Allen's; `ACKNOWLEDGEMENTS.md` lists every adapted source.
