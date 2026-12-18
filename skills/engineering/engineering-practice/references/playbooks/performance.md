# Playbook: performance

1. Restate the measured symptom: the number, the input, the environment.
   An impression is not a symptom; measure first.
2. Vet the baseline before planning from it (see *Vet a number* at the end of this file).
3. Profile to the cause, and map the hot spot to source. For React or
   Next.js, load `react-performance`.
4. Change one thing, re-measure, keep or revert. Never stack two unmeasured
   changes.
5. Vet the final number the same way as the baseline.

Done when the before-and-after numbers are vetted and the behaviour tests
are unchanged and green.

## Vet a number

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

When done, report as [*After any playbook*](README.md#after-any-playbook) says.
