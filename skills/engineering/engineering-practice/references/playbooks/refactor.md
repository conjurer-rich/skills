# Playbook: refactor

1. Restate the structural goal and confirm behaviour must not change.
2. Pin current behaviour before moving code: existing tests where they
   cover the path, otherwise `characterisation-tests`. Record the output of
   the real command or a saved input where tests cannot reach.
3. Restructure with `refactoring`, or `reduce-system-complexity` when the goal
   is less mechanism.
4. Rerun the pins from step 2 and compare.

Done when every pin from step 2 gives the same result as before.

When done, report as [*After any playbook*](README.md#after-any-playbook) says.
