# Routes from failed checks to craft skills

Use this only for the `with:` line of a HIGH PRIORITY fix in the chat
summary. The report file itself names no skills: it describes the repo, and
the repo may never have craft installed. Checks are named by subject, as the
report names them.

| Failed check (by subject) | Craft skill |
| --- | --- |
| Agent instruction file: missing, generic, stale, too large, no commands, no layout, no "never do" rules | `writing-for-agents` |
| Where a rule or gotcha should live so the next session sees it | `expectations` |
| README: what it is, how to run it, how to check a change | `technical-writing` |
| Specs or design records: missing, no acceptance criteria, no failure paths, no non-goals | `specification` |
| Recent work not traceable to a spec | `planning` |
| No automated test suite on existing code | `characterisation-tests` |
| No test suite on new work, or tests that assert on mocks | `testing` (and `tdd` for new work) |
| Tests that pass but would not catch a change in behaviour | `mutation-testing` |
| No type gate in a TypeScript project | `typescript-strict` |
| CI that is red, flaky, or does not run the repo's checks | `ci-debugging` |
| No machine review of a change | `review` |
| Credentials, environment config and setup that only work on one laptop | `twelve-factor` |
| Production behaviour that nothing (and no agent) can see | `observability` |
| No skills or reusable prompts for the work the team repeats | `find-skills` |
| Recurring agent mistakes that nothing turns into a check | `retro` |

No route: formatters, dependency pinning and scanning, secret scanning, review
rules, human gates on spend and production, credential scope, staged rollout
and rollback. Recommend the practice in the repo's own terms.
