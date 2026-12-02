# Work `#N`, steps 13–14: the CI wait and the cost note

Work's steps are numbered once across `work-intake.md` (steps 1–4), `work-implement.md` (5–6), `work-checks.md` (7–9), `work-ship.md` (10–12) and `work-ci.md` (13–14), so **Work** step N, and a bare "step N" below, name one place whichever file holds it.

13. **CI.** Wait for the checks on the head just pushed before this Work stops, so a red check is answered while the context is warm, not left for the human to notice. Run `timeout 2500 delegate-status checks <PR> --head <sha> --wait 2400 --table` as a background task that wakes you on exit, output to `<scratch>/<N>/checks.txt` (**Waiting** in `references/hand-back.md`); set nothing else to wake you. No checks yet is pending, never green. Read only its first line, the state:
    - `pass`: go on.
    - `fail`: run **Fix CI** (`references/fix-ci.md`) on the PR from its step 1. It takes its own claim on the PR and holds its subscription; this Work's claim on the issue is already released. When Fix CI pushes a fix, do not wait for that head's checks: the next Watch pass reads them (the digest reports `checks` changing), and a red one there is `ci-failing` again until `max_ci_fixes` runs out.
    - `pending` (the wait timed out), `none` with changed paths CI runs on, or `superseded`: say so in the report, flagged as `unavailable` (**Reporting rules** in `references/watch.md`), and go on; Watch takes the reading from here.
    - `none` when every changed path is one the project's CI ignores: go on.

    **Oracle.** If `oracle` is on, hand the wait to a runner, in the same turn as the CI wait: it waits up to 20 minutes, checking every 2 minutes, for the sticky comment, and returns its `preview-e2e:` line or `absent`. Then apply the Preview oracle rule. Otherwise say the oracle check will run on the next `Review`.
14. Write the cost note (`references/handoff.md`) last, after steps 11 and 13 have finished editing the body (a Fix CI that step 13 ran included). Report the PR URL and stop. This session has now worked its one issue: the **Stop rule**'s hand-off threshold is reached.
