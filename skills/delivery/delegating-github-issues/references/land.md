# Land `#PR`

Bring up to date and merge a PR the human marked Ready for review. Land may merge only what the human approved plus a merge of the default branch. Anything else goes to **Bail-out**.

Land can resume. Steps 1–3 always run, including on resume. `delegate-status pr <PR> --land on` reports the latest land marker as `land_marker`: when its `verified` is true, its SHA equals the PR's current `headRefOid` and Land already verified this head: after step 3, go to step 7.

1. **Eligibility.** If `land` is off, say so and stop. The head branch must start with `<branch_prefix>`; if not, say so and stop. Then claim the PR (**Claims**); if another session holds it, stop. The PR must be **Ready** as **Watch** step 3 defines it (`delegate-status pr <PR> --land on` prints `class: ready`); if not, say so and stop. Once the claim is yours, set the **Session title** to `Land PR #P <PR title>`. Then start its heartbeat, subscribe the PR as **Watch** step 6 says, and read the `handoff` of `delegate-status pr` when it has one. Unless the land marker names the current head, `latest` must be `ReadyForReviewEvent`. A commit after the human's last Ready was not approved, so go to **Bail-out** with the reason `commits after Ready`.
2. **Worktree.** Find or create the branch's worktree as in **Review** step 2.
3. **Open review first.** If step 1's `items` is not empty, a thread or top-level comment needs an answer: run **Review** steps 4–6, committing without asking. The human marked the PR ready with it open, so a clear request is a request to address. An ambiguous comment gets its single question and then **Bail-out** with the reason `question pending`.
4. **Bring up to date.** Dispatch one sync subagent (`craft:delegate-implementer`, default model, `run_in_background: false`) briefed with the worktree path, "work only inside `<path>`", the Hand-back contract and these instructions. A review interrupted by a restart leaves staged changes: discard them first (`git restore --staged --worktree .`). Then `git fetch origin`, then `git merge --no-edit origin/<default branch>`. Resolve a conflict in place only when it is one of these textual kinds:
   - import order;
   - a migration-prefix collision (renumber to the next free prefix);
   - a generated file that the project regenerates (for Flow Canvas, `openapi.json` via `pnpm openapi:generate`);
   - lockfile churn (re-run the install);
   - edits to adjacent lines that do not overlap in what they do.

   Any other conflict is semantic: `git merge --abort`. The sync subagent returns at most ten lines: `merged`, `resolved` with the files, or `conflict` with the conflicting files, in which case **Bail-out** naming them.
5. **Check Land's own merge.** The human approved the diff when they marked it ready, and Work and Review simplified it before then (**Simplify** in `references/work-implement.md`), so Land neither reviews nor simplifies it: any change after Ready would send the PR back to its reviewer. Land reviews only what it wrote itself, a conflict resolution from step 4. When step 4 returned `merged`, go to step 6. When it returned `resolved`, run **Sync** step 4's resolution check (`references/sync.md`) on the worktree with its brief unchanged: `scripts/review-pack --worktree <worktree path> --merge --out <scratch>/pr-<PR>/review-pack.md`, then one `craft:delegate-reviewer` subagent, `model: <review_model>`, `run_in_background: true`. Any non-zero exit of `review-pack`, any finding not listed under the PR body's `## Found on the way, not fixed here`, or failing checks go to **Bail-out**. A check can take half an hour. Its completion notice resumes this Land, and other PRs are free to move in the meantime.

   Set no wakeup or reminder while it runs (**Waiting** in `references/hand-back.md`): its completion notice is the wake.
6. **Commit and push.** Commit without asking. Renew the claim. Step 4's merge is Land's one commit; git made it already on `merged`. After a resolved conflict the merge is staged: dispatch the ship subagent (`craft:delegate-mechanical`, `model: <mechanical_model>`, the exact commands), which commits it with the project's co-author trailer, then `git push`, with no force flag; it returns the new head SHA. On `merged`, ship inline as the **Hand-back contract** says, then `git -C <worktree> push -q`, with no force flag, and `git -C <worktree> rev-parse HEAD` for the new head SHA. Post a PR comment (`delegate-status comment <PR> --body-file <file>`) whose body is `Reviewed <sha> for landing.`, followed by the line `<!-- delegator land: reviewed <sha> -->` and the delegator marker, where `<sha>` is the new `headRefOid`.
7. **Wait for CI.** Renew the claim, then run `timeout 2500 delegate-status checks <PR> --head <verified SHA> --wait 2400 --table` as a background task; never a CI wait that is not pinned to the head SHA, which returned before any check had started and read as green. It reads that exact commit's check runs and commit statuses through REST, waits while no check has reported yet, returns once checks exist and none is pending (or when the wait runs out), and its exit resumes this Land. Set nothing else to wake you meanwhile (**Waiting** in `references/hand-back.md`). Its first line carries the `state`, then one row per check and, for each failing Actions job, the failure annotations and the last 60 lines of its log:
   - `fail`: first apply **Not this PR's** (`references/review.md`) to each failing check; a check that fails on the default branch too does not stop the Land. Otherwise **Bail-out**, naming each failing check with its row, annotations and log tail. Where the log host is unreachable (Claude Code on the web), the table says `log unavailable` once; it is not retried.
   - `superseded`: the head moved past the verified SHA; stop without merging, and the next Watch pass picks it up.
   - `pending` when the wait times out, or the session restarted mid-wait: leave the PR as it is. The next Watch pass resumes at this step through the land marker.
   - `none`, no checks reported: never green; continue only when every changed path is one the project's CI ignores (for Flow Canvas, `docs/**`, `**/*.md`, `.claude/**`), and then run the wait with `--wait 300`; otherwise wait as for pending.
   - Preview E2E is a merge gate only when `oracle` is on, and then by the Preview oracle rule.
8. **Merge.** Check `isDraft` again with `delegate-status pr <PR> --land on`, which also re-reads the comments as in **Review** step 3. If the PR is now a draft, its head is no longer the verified SHA, or a comment needs an answer, stop without merging. The next Watch pass picks it up. Otherwise confirm the claim is still yours and run `delegate-status merge <PR> --sha <verified SHA>`, which squash-merges only while the head is still that SHA. The human's Ready click approved the PR, so a title that still says `[blocked]` loses the prefix, in the squash subject and on the merged PR. If `merge` exits non-zero or prints `refused`, go to **Bail-out** with its error output.
9. **After merge.** Reclaim this worktree at once as `references/reclaim.md` says. Comment `Merged in <merge sha> via Land.` on the PR and `Landed in <PR URL>.` on the issue with `delegate-status comment`, each ending with the delegator marker. Report the merge SHA and stop.

## Bail-out

1. `delegate-status to-draft <PR>`.
2. Clean up the worktree through one subagent (`craft:delegate-mechanical`, `model: <mechanical_model>`), briefed with the exact commands; the delegator runs no other git command in it. Before step 6, abort any in-progress merge (`git merge --abort`). A merge commit that step 4 completed stays: removing it would rewrite history. At step 7, the pushed commits stay. Push nothing new.
3. Post one PR comment with `delegate-status comment`, ending with the delegator marker, containing:
   - the Land step that stopped;
   - the reason, in one sentence;
   - any findings, as a list;
   - any commits that stay pushed;
   - `Fix or answer, then mark the PR ready again.`
   - `To accept a finding instead, ask for it as a follow-up.`
   - When step 4 returned `conflict`, the line `<!-- delegator sync: conflict <sha> -->` with the PR's current `headRefOid`, so the next Watch pass does not run **Sync** on the same conflict.
4. Stop Land for this PR. The next Watch pass sees a draft. A new Ready click makes a new ready event and a new Land.
