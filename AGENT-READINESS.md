# Agent Readiness Report

**Repo:** conjurer-rich/skills (craft plugin), `main` at `a5b4076`
**Prepared for:** internal
**Prepared by:** Claude Code, `agent-readiness` skill, for Richard Allen
**Date:** 2026-12-14
**Stack:** Markdown skills (Claude Code / Codex plugin); Bash and Python scripts; JavaScript promptfoo evals; pnpm + Changesets; GitHub Actions

**Result:** 32 passed, 14 failed, 0 not applicable

---

**How to read this.** Every item is a numbered question about this repo, answered from evidence in this repo. `Proof` is what was actually found — a path, a file, a command and its output. An item with no proof is not an answer. The italic line under each question says how to check it; it stays in the report so the next run checks the same way.

**FAIL vs N/A.** `FAIL` means the practice would help here and it is missing — including when a whole artifact is missing, so several questions about it fail together with a one-line proof pointing at the item that found it missing. `N/A` means the question could never apply to a project of this kind, and the proof says why. "It does not exist" is a FAIL, never an N/A.

`Priority` is fixed by the template, not by the person filling it in. **High** means an agent working here will hit this on day one, or the risk is real. **Low** means it makes things better but nothing breaks without it.

---

## 1. Context

- [x] 1. Does an agent instruction file exist (AGENTS.md, CLAUDE.md, .cursorrules, .github/copilot-instructions.md, or this ecosystem's equivalent), and what does it point at?
  *Look for a file whose purpose is to be loaded into a coding agent's context at the start of every session. That file is the **entry point**. Then follow its pointers: instructions are commonly spread across several files, with the entry point routing to them — "commands are in docs/development.md", "conventions in .claude/rules/". The entry point plus every file it points at is the **instruction set**, and every other agent-instruction question is answered against that whole set, so list it here in the proof. Follow pointers as deep as they go, but a pointer only counts when it names a target and says what is in it: "test commands are in CONTRIBUTING.md" counts, a bare "see the docs" does not, and a file nothing points at is outside the set however good it is. A README is not an entry point, however good — it gets its credit at the README item and the specs-and-architecture item — but a README the entry point explicitly routes to is inside the set. Vendored skill libraries are not instructions either.*
  - Status: PASS
  - Proof: Entry point `CLAUDE.md` (3,086 bytes); `AGENTS.md` is a symlink to it. Pointers that name a target and its content: `upstream/` ("Upstream changes arrive as `upstream-watch` issues (see `upstream/`)" → `upstream/README.md`, which routes to `ROUTINE.md`, `sources.json`, `skill-map.json`), `ACKNOWLEDGEMENTS.md` and `references/source-notes.md` (borrowing rules), `.claude/settings.json` (SessionStart hook), `scripts/check-layout.py`, `scripts/check-licensing.py`, `scripts/check-portability.py`, `portability.json`. Instruction set = `CLAUDE.md` + `upstream/README.md` + `upstream/ROUTINE.md`. Outside the set: `.claude/delegation.md` (read by `/delegate`, not pointed at from `CLAUDE.md`) and `agent-notes/README.md` (nothing points at it).
  - Recommendation: —
  - Priority: High

- [x] 2. Do the agent instructions name the commands to build, test and check this project?
  *Answer this against the instruction set mapped at the entry-point item and nothing outside it. If no entry point exists, FAIL with a one-line proof pointing at that item. The commands may sit in a file the entry point routes to rather than in the entry point itself — that is progressive disclosure working as intended, and it passes. What fails is a command an agent would have to guess its way to: if the commands live only in the README or the manifest and nothing in the set points at them, that is a FAIL, because the question measures what an agent can reach without being told where to look. Name the file each command was found in.*
  - Status: PASS
  - Proof: `CLAUDE.md` → Bootstrap: `pnpm install --frozen-lockfile`; Before you push: `./test/run.sh`, `pnpm changeset`, `scripts/version.sh` ("never edit `version` by hand"); `scripts/install-global`. No build step exists for a Markdown plugin. `upstream/README.md` names `scripts/upstream-changes` with flags.
  - Recommendation: —
  - Priority: High

- [ ] 3. Does everything the agent instructions name still exist — the commands, the paths, the libraries, and the files they point at?
  *If no entry point exists, FAIL with a one-line proof pointing at the entry-point item. Verify, do not trust: check every named command against the manifest or build file, spot-check the paths, run the cheap read-only ones. Then resolve every pointer in every file of the set — a link to a moved or deleted file is the most common rot in a multi-file instruction set, and it fails silently: the agent reads the entry point, follows nothing, and carries on without the rules.*
  - Status: FAIL
  - Proof: Checked every path `CLAUDE.md` names: 24 exist. Two do not: `skills/in-progress/` ("holds drafts") and `commands/` ("`agents/` and `commands/` are discovered by default") — `ls` reports both missing on `a5b4076`; user-invoked commands now live as skills with `disable-model-invocation`. Commands checked: `test`, `changeset` and `version` scripts exist in `package.json`; `node_modules/.bin/changeset` present.
  - Recommendation: In `CLAUDE.md` → Layout, remove the `commands/` claim (or say slash commands are now skills with `disable-model-invocation: true`) and say `skills/in-progress/` is created on demand.
  - Priority: High

- [x] 4. Are the agent instructions specific to this repo, rather than advice that would read the same in any codebase?
  *If no entry point exists, FAIL with a one-line proof pointing at the entry-point item. The test: could this be pasted into another project unchanged? "Write clean code" and "add tests for new features" would fit anywhere and count for nothing. Judge the whole set, but weigh the files differently: an entry point that is mostly a routing table is fine, even good, when what it routes to is specific — while generic filler in the entry point costs more than generic filler three hops down, because it is loaded into every session whether it is needed or not. Say which files carried the specifics.*
  - Status: PASS
  - Proof: Specific throughout: the double-load trap of `.claude/skills/`, the two-place rule (`SKILL.md` + `plugin.json`), `scripts/version.sh` syncing both version fields, Codex reading only `allow_implicit_invocation`, the licence/`NOTICE`/`ACKNOWLEDGEMENTS.md` rules. None of it would paste into another repo.
  - Recommendation: —
  - Priority: High

- [ ] 5. Do the agent instructions explain where things live and how this project is laid out?
  *If no entry point exists, FAIL with a one-line proof pointing at the entry-point item. The map may live in a routed-to file. Judge coverage against the real tree, not against what the files mention: if the set maps one package well but is silent about sibling packages or directories an agent would land in, that is a FAIL with the omission named. In a multi-file set, check the routing too — a layout document nothing points at is a document the agent never opens.*
  - Status: FAIL
  - Proof: `CLAUDE.md` → Layout maps `skills/` buckets, `shelf/`, `agents/`, `global/`. Not mapped: `evals/` (501 of 1,024 tracked files, the largest directory), `test/` (named only via `./test/run.sh`), `hooks/`, `.changeset/`, `agent-notes/`, `upstream/` beyond its role. An agent asked to add an eval case or a hook has no map.
  - Recommendation: Add three lines to `CLAUDE.md` → Layout: `evals/skills/` (promptfoo suites; spend tokens, run by `pnpm eval:skills`, offline guards in `test/`), `test/` (one script per area, all run by `test/run.sh`), `hooks/` (the shipped Stop hook).
  - Priority: High

- [x] 6. Do the agent instructions state the rules that are not obvious from the code — the things never to do here?
  *If no entry point exists, FAIL with a one-line proof pointing at the entry-point item. These are the tribal-knowledge traps: the flag that must be exactly this string, the import that breaks the build, the directory that is generated and must not be edited. Rules in a routed-to file count. Two extra checks in a multi-file set: that the entry point signposts the rules clearly enough for an agent to open them *before* it needs them, since a trap found afterwards has already been sprung; and that the files do not contradict each other, because nothing tells the agent which one wins.*
  - Status: PASS
  - Proof: `CLAUDE.md`: never create `.claude/skills/` ("Claude Code would load every skill a second time"), never edit `version` by hand, shipped files must not route to shelved items, no copied text without a clear licence, CC BY-SA stays in its own folder. All in the entry point, so read before they bite. No contradictions found between `CLAUDE.md` and `upstream/README.md`.
  - Recommendation: —
  - Priority: Low

- [ ] 7. Has the agent instruction file been updated recently enough to still be true, given how active the repo is?
  *If no agent instruction file exists, FAIL with a one-line proof pointing at the entry-point item. Compare the last commit touching the file against the repo's tempo, then spot-check two or three of its claims against the code — a recently touched file can still lie.*
  - Status: FAIL
  - Proof: Last commit touching `CLAUDE.md`: `b85fbce` on 2026-10-19. The repo has 149 commits since 2026-10-08, most of them after that date. Spot-check found two stale claims (see the item on whether everything the instructions name still exists).
  - Recommendation: Fix the stale paths, then add a line to the PR checklist in `CLAUDE.md` → Before you push: a change to layout updates `CLAUDE.md` in the same PR.
  - Priority: Low

- [x] 8. Is the agent instruction file small enough to load into every session without crowding out the actual task?
  *If no agent instruction file exists, FAIL with a one-line proof pointing at the entry-point item. Measure it: `wc -c`, and bytes divided by four is a fair token estimate. Under ~5k tokens is comfortable; past ~10k it is eating the context window.*
  - Status: PASS
  - Proof: `wc -c CLAUDE.md` = 3,086 bytes ≈ 770 tokens. Well under ~5k.
  - Recommendation: —
  - Priority: Low

- [x] 9. Can a fresh session pick up a half-finished task — is there a file or convention where progress, decisions and what is left get written down?
  *This is not about the agent instruction file. Any durable place in-flight state gets written counts: a TODO.md, a plans or notes directory, task files, linked issues, a specs folder whose entries carry progress and open questions, an agent memory file or directory, a scratchpad or working-notes convention. The test is whether a fresh session could read it and know what was decided and what is left — not what the place is called. Git history alone does not count: it records what happened, not what was decided or what remains.*
  - Status: PASS
  - Proof: GitHub issues carry in-flight state: `agent-ready` issues (#118 open, with an acceptance-criteria checklist), weekly `upstream-watch` issues (#120, #125 open) with per-item checklists and a resume marker, and the delegator's claim comments. `.claude/delegation.md` holds delegation settings.
  - Recommendation: —
  - Priority: Low

- [x] 10. Is there a README that says what this project is and how to run it?
  *This is where a good README earns its credit. It needs three things: what the project is, how to run it, and how to check a change. Judge what is on the page, not the file's existence.*
  - Status: PASS
  - Proof: `README.md`: what it is (opening paragraph), how to install and run it (Install, Codex, One skill on its own), how to check a change (`pnpm install`, `./test/run.sh`, `pnpm changeset`, lines 237–243).
  - Recommendation: —
  - Priority: High

## 2. Specs

- [x] 11. Is the thinking behind this system written down somewhere durable — a specs, RFC, proposals, design-doc or ADR directory, or architecture notes that record not just what but why?
  *Look for the place and for the convention: `specs/`, `docs/adr/`, `rfcs/`, `proposals/`, `.specify/`, a docs or design folder, architecture notes anywhere in the tree, or this ecosystem's equivalent. Judge substance, not location: "we use X because Y" is a decision, a list of technologies is not, an essay about specs is not a spec, and a docs folder of usage guides with no reasoning is a FAIL whose proof says what was in there instead. Other items are answered against whatever this item finds, so name it precisely — and where forward-looking specs and after-the-fact architecture records live in different places, name both, since a decision log cannot answer a question about acceptance criteria.*
  - Status: PASS
  - Proof: Forward-looking specs: GitHub issues in the `to-tickets` shape (e.g. #118: What to build / Acceptance criteria / Not in this ticket / Dependencies / Source). After-the-fact why: each adapted skill's `references/source-notes.md` ("Changed … because"), `PROVENANCE.md`, `upstream/README.md`, rationale comments in `.github/workflows/*.yml`. Gap noted: the original design plan lives in another repo (`PROVENANCE.md` → `conjurer-rich/.dotfiles` `plans/skills-repo-extraction.md`; `portability.json` cites "plans D10").
  - Recommendation: —
  - Priority: High

- [x] 12. Does the specs directory hold recent entries, or is it an archive nobody has touched?
  *If no specs directory exists, FAIL with a one-line proof pointing at the specs-and-architecture item. Otherwise compare the newest entry's date against the repo's recent activity.*
  - Status: PASS
  - Proof: Newest spec issue #118 opened 2026-12-02; repo had 30 commits in the last 30 days.
  - Recommendation: —
  - Priority: Low

- [x] 13. Is there a spec template, or an SDD framework, so every spec comes out the same shape?
  *Scaffolding can exist even where no specs directory does — look for a TEMPLATE.md, a `.specify/` directory, or framework config. If neither a directory nor any scaffolding exists, FAIL.*
  - Status: PASS
  - Proof: `skills/delivery/to-tickets/SKILL.md` → "Issue template" fixes the shape (`## What to build`, `## Acceptance criteria`, `## Not in this ticket`, `## Dependencies`, `## Source`) that `delegating-github-issues` parses. No `.github/ISSUE_TEMPLATE/`.
  - Recommendation: —
  - Priority: Low

- [x] 14. Do the specs state acceptance criteria a machine could check?
  *If no specs exist, FAIL with a one-line proof pointing at the specs-and-architecture item. Otherwise open the two newest specs and quote a criterion: "the endpoint returns 403 for expired tokens" is checkable; "the feature works well" is not.*
  - Status: PASS
  - Proof: #118: "Exploring changes no code, pushes nothing, opens no PR, and adds no `agent-ready` label. A test or text check pins this." and "`./test/run.sh` passes" — both checkable.
  - Recommendation: —
  - Priority: High

- [x] 15. Open the newest spec: do its criteria go past the happy path — what happens when a step fails, and how the change gets undone?
  *If no specs exist, FAIL with a one-line proof pointing at the specs-and-architecture item. Look for error cases, edge inputs, and a rollback or undo story, not just the success flow.*
  - Status: PASS
  - Proof: #118 covers the failure path: "An issue it can't reproduce, or whose claims are wrong, is sorted as needing the human, not as ready." No undo story; for a Markdown plugin the undo is a revert, covered at the way-back item.
  - Recommendation: —
  - Priority: Low

- [x] 16. Do the specs state non-goals, so an agent knows where to stop?
  *If no specs exist, FAIL with a one-line proof pointing at the specs-and-architecture item. Non-goals written elsewhere (a README's "what this is not" list) are worth naming in the proof, but they do not turn this into a PASS — the question is whether specs carry them.*
  - Status: PASS
  - Proof: #118 has `## Not in this ticket` ("Labelling the issue `agent-ready` automatically. That stays a human decision.").
  - Recommendation: —
  - Priority: Low

- [ ] 17. Can recent shipped work be traced back to a spec?
  *If no specs exist, FAIL with a one-line proof pointing at the specs-and-architecture item. Otherwise take the last few substantial commits or PRs and look for a reference to a spec, an issue, or a design doc in the message or description.*
  - Status: FAIL
  - Proof: Last five substantial PRs: #121, #116, #114, #111, #105. Only #116 links an issue ("Closes"). Others describe the change but name no issue or spec.
  - Recommendation: Link the issue in every PR body (`Closes #n`), or `Source: <upstream-watch issue>` for watch adaptations; add it to `CLAUDE.md` → Before you push.
  - Priority: Low

## 3. Verification

- [x] 18. Does this project have an automated test suite, in whatever form this ecosystem uses?
  *Work out this ecosystem's convention before concluding anything is missing — check the manifest, the build file, the CI config, the README. A shell script that diffs output files is a test suite. If you find one, run it and record the result.*
  - Status: PASS
  - Proof: `./test/run.sh` (21 suites): ran on `a5b4076` — exit 0, 2,468 PASS, 0 FAIL, 5 m 17 s wall time.
  - Recommendation: —
  - Priority: High

- [x] 19. Can the test command be discovered without guessing — is it written down where an agent reads?
  *If no test suite exists, FAIL with a one-line proof pointing at the test-suite item. Otherwise check the places an agent looks: the agent instruction file, the README, the manifest's scripts or targets.*
  - Status: PASS
  - Proof: Named in `CLAUDE.md` ("`./test/run.sh` passes"), `README.md` line 238, `package.json` `scripts.test`.
  - Recommendation: —
  - Priority: High

- [x] 20. Do the tests assert real behaviour, rather than asserting that a mock was called?
  *If no test suite exists, FAIL with a one-line proof pointing at the test-suite item. Otherwise open the largest test files and read the assertions: calling real code on real inputs passes; `expect(mock).toHaveBeenCalled()` as the main dish fails.*
  - Status: PASS
  - Proof: `test/delegate-status.sh` (largest, 2,631 lines): 134 pass/fail assertions, 2 of which check a stubbed command was called; the rest assert real output and exit codes of `scripts/delegate-status` on fixtures. `test/architecture-guidance.sh` asserts skill text, which is this repo's behaviour.
  - Recommendation: —
  - Priority: High

- [ ] 21. Is there a linter or static analysis configured for this language, and does it pass on a clean checkout?
  *Configured is not enough — run it. A linter that exits non-zero on an untouched checkout is a FAIL with the error count in the proof, because an agent cannot tell its own damage from the baseline noise.*
  - Status: FAIL
  - Proof: Custom static checks exist and pass on a clean checkout (`check-layout.py`, `check-licensing.py`, `check-portability.py`, `test/skills-frontmatter.sh`). No linter is configured for the code: 34 shell scripts and 18 Python scripts, no `shellcheck`/`ruff` config or CI step. Baseline run by hand: `ruff check` → 10 findings; `shellcheck -S warning` → 5 warnings, 0 errors.
  - Recommendation: Add `shellcheck` and `ruff check` as a suite in `test/run.sh`, fix the 15 baseline findings first so it starts green.
  - Priority: High

- [ ] 22. Is there a formatter, so an agent's diffs do not churn on style?
  *Look for the config file and the dependency in this ecosystem's form — .prettierrc, rustfmt, gofmt, black, an .editorconfig doing real work. If the language ships one formatting standard with the toolchain, that is a PASS and the proof says so.*
  - Status: FAIL
  - Proof: No formatter config (no `.editorconfig`, Prettier, `shfmt`, `ruff format`/black). `.gitattributes` fixes line endings only.
  - Recommendation: Add `.editorconfig` and run `ruff format --check` and `shfmt -d` in the lint suite.
  - Priority: Low

- [ ] 23. Is there a compile-time or type-level gate, if this language offers one?
  *N/A only when the language genuinely has no such gate. If the language offers one and the repo does not use it — no strict mode, no typecheck script, no compiler step — that is a FAIL. Run the gate if it exists and record the result.*
  - Status: FAIL
  - Proof: Python offers a type gate; 18 Python scripts, no `mypy`/pyright config or step. JavaScript eval assertions (`evals/skills/*.js`) are unchecked. Shell and Markdown have none.
  - Recommendation: Add `mypy scripts/` (lenient settings) to the lint suite once it exists.
  - Priority: Low

- [ ] 24. Can an agent prove its own work before it pushes — one command, task-runner target or commit hook that runs every check this project has?
  *One command, not a list to remember: a `check` or `verify` target, a `precommit` script, a Makefile target that chains them. Separate commands documented side by side are close but FAIL — the question is whether the agent can run the whole gauntlet without knowing its parts.*
  - Status: FAIL
  - Proof: `./test/run.sh` runs 21 suites but not the other three CI checks: `node scripts/validate-plugin.mjs`, `scripts/check-codex-install.py`, `pnpm changeset status --since origin/main` (+ `scripts/version.sh` dry run). `CLAUDE.md` and `.claude/delegation.md` (`pre_pr_gate`) list them as separate commands.
  - Recommendation: Add a `pnpm check` script (or `test/check-all.sh`) that runs `./test/run.sh`, the plugin validator, the Codex install check and the changeset dry run, and name it in `CLAUDE.md`.
  - Priority: High

- [x] 25. Is there continuous integration, and does it run before a change lands rather than after?
  *A deploy pipeline that runs on push to the default branch runs after the change has landed — that is a FAIL with the trigger quoted, not a PASS with a caveat. Look for a pre-merge trigger: pull_request events, merge trains, or this forge's equivalent.*
  - Status: PASS
  - Proof: `.github/workflows/ci.yml`: `on: pull_request: branches: [main]`.
  - Recommendation: —
  - Priority: High

- [x] 26. Does CI actually run the tests and the checks that exist in this repo?
  *If no pipeline of any kind exists, FAIL with a one-line proof pointing at the CI item. Otherwise list what the pipeline runs and diff it against every check found in the Verification section — name each check that exists in the repo but is missing from the pipeline.*
  - Status: PASS
  - Proof: CI runs `./test/run.sh`, `validate-plugin.mjs`, `check-codex-install.py`, changeset status and the version dry run. Every check found in the repo is in the pipeline; the token-spending promptfoo evals run in `skill-evals.yml` on label, dispatch or weekly cron, by design.
  - Recommendation: —
  - Priority: High

- [x] 27. Does anything here get an LLM to read a change and go looking for problems — a review skill, a saved review prompt, or an AI reviewer on the pull requests?
  *Look for a committed review skill or slash command, a CI step calling an AI reviewer, or bot config. Human review rules are a Safety item; this one is specifically about machine review.*
  - Status: PASS
  - Proof: The repo ships and uses `review` and `double-check`; the delegator's Land step runs `/code-review` and `/simplify` before merging (`skills/delivery/delegating-github-issues/SKILL.md`).
  - Recommendation: —
  - Priority: Low

## 4. Tooling

- [x] 28. Can an agent reach the outside systems this project depends on, with that access committed to the repo rather than set up per laptop?
  *MCP servers are one form: look for a committed `.mcp.json` or this ecosystem's equivalent. A CLI is another and often the better one — `aws`, `gh`, `psql`, `kubectl`, `stripe`, a vendor's own tool — and it counts when the repo names which tools the work needs and how to authenticate, so an agent is not guessing at a tool it cannot see. Judge the axis, not the mechanism: access that exists only in someone's shell history or laptop config is a FAIL, and so is a committed config that turns out to be gitignored, with the distinction in the proof. Project task scripts have their own item; this one is about reaching past the repo's edge. If this project genuinely talks to nothing outside itself, N/A with that as the reason.*
  - Status: PASS
  - Proof: Outside systems: GitHub (`gh`, `jq` named in `delegating-github-issues` and `references/cloud-environment.md` with auth steps), Anthropic for evals (OIDC credential helper `evals/skills/ci-anthropic-token.sh`, or `ANTHROPIC_API_KEY` locally, `evals/skills/README.md`).
  - Recommendation: —
  - Priority: Low

- [x] 29. Is there a skills, commands or reusable-prompt library in the repo?
  *Look for .claude/skills, .agents/skills, .claude/commands, or a prompts directory. Committed and pinned beats committed; note whether anything ties the copies to a source.*
  - Status: PASS
  - Proof: The repo is the library (`skills/`, `agents/`, installed as the plugin). In-repo `.claude/skills/` is deliberately absent (`CLAUDE.md` explains why). Adapted copies are tied to sources by `upstream/sources.json` and pinned revisions in each `source-notes.md`.
  - Recommendation: —
  - Priority: Low

- [x] 30. Do the skills, servers and tools that exist cover the work this team plainly repeats?
  *First identify the repeated work from the README and the commit history. If skills, servers or documented tooling exist but miss it, FAIL naming the gap. If none exist at all and the repo plainly repeats work, FAIL pointing at the outside-systems item and the skills-library item. If the project is too small to repeat anything, N/A.*
  - Status: PASS
  - Proof: Repeated work from the history: upstream adaptations (`upstream/ROUTINE.md` + `scripts/upstream-changes`), version releases (`release.yml`), adding a skill (`check-layout.py`, `writing-for-agents`), delegated issues (`delegating-github-issues`). Each has tooling.
  - Recommendation: —
  - Priority: Low

- [x] 31. Are there project CLI scripts or task-runner targets for the common jobs?
  *Check the manifest's scripts, the Makefile, the justfile, or this ecosystem's equivalent. The test: does routine work need a raw multi-flag command that someone has to remember?*
  - Status: PASS
  - Proof: `package.json` scripts: `test`, `changeset`, `version`, `eval:skills`; `scripts/` holds `upstream-changes`, `install-global`, `version.sh`, the checks.
  - Recommendation: —
  - Priority: High

- [x] 32. Are those scripts named somewhere the agent will actually read them?
  *If no scripts exist, FAIL with a one-line proof pointing at the task-scripts item. Otherwise check the agent instruction file, the README, and whether the manifest itself is self-explanatory.*
  - Status: PASS
  - Proof: `CLAUDE.md` names `test/run.sh`, `pnpm changeset`, `scripts/version.sh`, `scripts/install-global` and the check scripts; `upstream/README.md` names `scripts/upstream-changes`. `eval:skills` is named only in `evals/skills/README.md`.
  - Recommendation: —
  - Priority: High

- [x] 33. Can an agent get this project running — is there a reproducible environment or a documented setup path?
  *Look for a pinned runtime (.nvmrc, .tool-versions, rust-toolchain), a lockfile, a container or nix file, and written setup steps. Try the first step if it is cheap and safe. This one bites hardest the moment work happens in a fresh git worktree or a new clone — the normal way to run agents in parallel. A new worktree has no installed dependencies, no `.env`, no build cache, so anything that works today only because of untracked state sitting on someone's machine simply does not run there. The test: would a bare checkout plus the written steps get this project up? Name any prerequisite nothing creates — an env file someone hand-made, a seeded database, a manual login — because each one is a wall a worktree hits on its first command.*
  - Status: PASS
  - Proof: `CLAUDE.md` → Bootstrap: `pnpm install --frozen-lockfile`, run automatically by the SessionStart hook; lockfiles at root and `evals/skills/`. This fresh cloud checkout ran the full suite with those steps alone. Not pinned: Node (CI uses 22 for tests, 20 for changesets and release), Python, pnpm (no `packageManager` field).
  - Recommendation: —
  - Priority: High

- [x] 34. Can an agent see the results of a failed run — do the tools here produce output it can read and act on?
  *Judge from the runs you already did in Verification: does a failure print a path, a line, a name — something actionable — or a wall of noise? If nothing could be run, FAIL saying why.*
  - Status: PASS
  - Proof: Failures print a named, actionable line, e.g. during this session: `agent-readiness: not listed in craft:ask (skills/delivery/ask/SKILL.md)`. The full suite is 2,468 lines with ANSI colour, so a failure needs `grep FAIL`.
  - Recommendation: —
  - Priority: Low

## 5. Safety

- [x] 35. Are credentials kept out of the repo — nothing secret committed, ignore rules in place, an example env file for the shape?
  *Three checks: grep tracked files for key-shaped strings, read the ignore rules for env and key patterns, and look for an example env file. Report each of the three separately.*
  - Status: PASS
  - Proof: (1) Tracked files grepped for Anthropic, GitHub, AWS, Slack keys and private-key headers: no hits. (2) `.gitignore` has no env or key patterns, but nothing here reads an env file. (3) No example env file; the only variable, optional `ANTHROPIC_API_KEY` for local evals, is documented in `evals/skills/README.md`.
  - Recommendation: —
  - Priority: High

- [ ] 36. Does anything scan for secrets automatically?
  *Look for gitleaks, trufflehog, detect-secrets or this ecosystem's equivalent, wherever it is wired in — a CI step, a pre-commit hook, or forge-level push protection visible from the repo. CI is where this normally lives, and that is a PASS; a local hook on top is better, because it catches the key before it is pushed rather than after, but its absence is a line in the proof, not a FAIL. Say where the scan runs. "Nothing secret exists today" does not make this N/A — the scan is for the day that changes.*
  - Status: FAIL
  - Proof: No gitleaks/trufflehog/detect-secrets in `.github/workflows/`, no pre-commit hook. Forge-level secret scanning is not visible to this token (`security_and_analysis` returned nothing); GitHub enables it on public repos by default, but nothing in the repo shows it.
  - Recommendation: Confirm secret scanning and push protection are on in GitHub → Settings → Code security; if so this becomes a PASS. Otherwise add a `gitleaks` step to `ci.yml`.
  - Priority: High

- [x] 37. Are dependencies pinned, so a build is reproducible?
  *Look for lockfiles in every package of the repo, exact versions for load-bearing dependencies, a pinned runtime, and an install command that respects the lock (npm ci, not npm install).*
  - Status: PASS
  - Proof: `pnpm-lock.yaml` and `evals/skills/pnpm-lock.yaml`; `--frozen-lockfile` in CI and the hook; CI CLIs pinned exactly (`@anthropic-ai/claude-code@2.1.294`, `@openai/codex@0.161.0`). Actions pinned by major tag (`@v4`), not SHA; runtime unpinned (see the environment item).
  - Recommendation: —
  - Priority: High

- [ ] 38. Is anything watching those dependencies for known vulnerabilities?
  *Look for dependabot or renovate config, an audit step in CI, or this ecosystem's equivalent. Check every lockfile in the repo is covered, not just the root one.*
  - Status: FAIL
  - Proof: No `.github/dependabot.yml`, no Renovate config, no audit step in CI. Two lockfiles uncovered.
  - Recommendation: Add `.github/dependabot.yml` covering `npm` at `/` and `/evals/skills`, and `github-actions`.
  - Priority: Low

- [x] 39. Are the review rules written down — who reads a change, and what they check?
  *Look for CONTRIBUTING, a PR template, or a review checklist in the agent instruction set. On a solo repo the "who" is N/A-shaped but the "what gets checked before it lands" still matters — judge that half.*
  - Status: PASS
  - Proof: Solo repo; what gets checked before landing is written in `CLAUDE.md` → Before you push (tests, changeset, version rule) and → Borrowing from elsewhere (licence, source notes, acknowledgements). No CONTRIBUTING or PR template.
  - Recommendation: —
  - Priority: Low

- [ ] 40. Are the operations that need a human named somewhere an agent will read them?
  *Look for a "never without asking" list in the agent instruction file or the README. Docs that hand out production commands with no fence around them count against, and the proof should quote one.*
  - Status: FAIL
  - Proof: `CLAUDE.md` has rules but no "never without asking" list. Operations that need a human are stated only in skill bodies: merging (`delegating-github-issues`: only a PR "the human marked Ready for review"), adding `agent-ready` (#118), merging the `chore: version packages` PR, starting paid eval runs.
  - Recommendation: Add a short "Ask first" list to `CLAUDE.md`: merging to `main`, merging the version PR, adding `agent-ready`, running `pnpm eval:skills` or labelling `run-evals`.
  - Priority: High

- [ ] 41. Does every action that spends money, destroys data or changes production have a human in the way?
  *Start from the damage, not from the tooling: list what in reach of this repo could charge a card, drop or overwrite data, or alter what users are running. Then trace the shortest route an agent could take to each one — a push that auto-deploys, a script carrying live credentials, a migration that runs on merge, an infrastructure apply with no plan-and-approve step. PASS when every route meets a human first, whether that is a review, a manual trigger or a protected environment. FAIL when even one route runs start to finish unattended, and quote that route in the proof so the fix is obvious.*
  - Status: FAIL
  - Proof: Production = what users install: `main` (fresh `claude plugin install`, `npx skills add`) and tagged releases. Route with no human: an agent with this repo's push token pushes to `main` → live for every new install. The only ruleset, "Main", has `enforcement: disabled` (it would block deletion and force-push only). Spend: weekly eval cron is human-configured; `run-evals` needs a label.
  - Recommendation: Enable a `main` ruleset that requires a pull request and the `Tests` check, so every route to users meets a human merge.
  - Priority: High

- [x] 42. If a prompt injection landed tonight, how far would it reach — are the credentials an agent can get to here scoped to the job, with nothing production-grade in reach?
  *Inventory what an agent in this repo can reach: env files, cloud CLI profiles, tokens named in docs or config, deploy commands that work from a laptop. Scoped-or-absent passes; production-grade reach fails with the item named.*
  - Status: PASS
  - Proof: Nothing credential-bearing is committed or named for local use. CI evals use short-lived OIDC tokens accepted from `main` only (`skill-evals.yml` comment); `delegate-fire` secrets are GitHub secrets. Agent sessions hold a GitHub token; its reach to production is the unprotected `main` (see the human-in-the-way item). Local machines not inspected.
  - Recommendation: —
  - Priority: High

- [ ] 43. Can a change reach production a slice at a time — a feature flag that defaults to off, a canary, a staged rollout — rather than everyone at once?
  *Look for a flag system and check the default, or canary and staged-rollout config in the deploy pipeline. Flags that need a rebuild to flip are worth naming in the proof — they gate exposure but they are not a kill switch.*
  - Status: FAIL
  - Proof: No canary, channel or flag. Every merge to `main` reaches new installs at once; Claude Code updates batch on the version PR, but still go to everyone together. No `next`/beta marketplace ref.
  - Recommendation: Offer a pinned install from release tags (`v6.8.1`) in `README.md`, and keep `main` as the early channel you use yourself.
  - Priority: High

- [x] 44. Once a change is live, can anyone see what it is doing — logs, metrics, traces, alerts that fire on their own, and can an agent read them too?
  *Look for logging setup, an error tracker, analytics, alerting config — and then ask the second half: could an agent reach any of it (a CLI, an MCP server, an API named in the docs), or does observability stop at a dashboard behind a login?*
  - Status: PASS
  - Proof: The weekly scheduled eval run (`skill-evals.yml`, cron `0 6 * * 1`) is a drift alarm that fails visibly; an agent reads it with `gh api repos/conjurer-rich/skills/actions/runs`. `scripts/skill-usage.py` reports local skill usage from transcripts. No telemetry from users, by design.
  - Recommendation: —
  - Priority: Low

- [ ] 45. Is there a way back — can a bad change be undone without a rebuild and a redeploy, including the ones that touched a database or a queue?
  *Look for a documented rollback path, a revert-and-redeploy story, down-migrations, or a flag that can turn the change off at runtime. Deployment docs that only say how to go forward are worth quoting.*
  - Status: FAIL
  - Proof: Tags exist per release (`git tag`), but no doc says how to go back. `README.md` → Updates only goes forward (`claude plugin update craft@conjurer`).
  - Recommendation: Add to `README.md` → Updates: revert on `main` with a changeset for a fix, and how to pin an install to an earlier tag meanwhile.
  - Priority: Low

- [x] 46. Does a past failure leave a check behind — is there a test or a rule in here that exists because something broke once?
  *Look for tests, lint rules or comments that name the incident they guard against — "regression", "this broke when", a linked issue. On a very young repo with no failures yet, N/A with the age as the reason.*
  - Status: PASS
  - Proof: `test/skills-frontmatter.sh`: "This is exactly what hid the `double-check` skill." `ci.yml`: changeset dry-run added "so the PR goes red instead of main". `.gitattributes`: CR-in-shebang breakage.
  - Recommendation: —
  - Priority: Low

