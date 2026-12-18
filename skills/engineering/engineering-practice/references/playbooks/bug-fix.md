# Playbook: bug fix

1. Restate the symptom.
2. Reproduce it before changing anything, with `debugging` (or `ci-debugging`
   when only the pipeline fails). No reproduction, no fix: report what was
   tried.
3. Find the cause, one hypothesis at a time. A fix at the first plausible
   spot is a guess until the trace reaches the owning boundary.
4. Write the failing test that captures the bug, with `tdd`. When a test
   would need brittle mocks or a broad harness, say so and use the closest
   executable check instead.
5. Fix at the cause, then rerun the reproduction from step 2 as well as the
   test.
6. For high-stakes fixes, `double-check`.

Done when the original reproduction no longer reproduces and the new test
fails without the fix.

When done, report as [*After any playbook*](README.md#after-any-playbook) says.
