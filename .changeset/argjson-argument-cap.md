---
"@conjurer-rich/skills": patch
---

delegate-status no longer fails with 'Argument list too long' when a commit has many check runs. It passed GitHub payloads to jq as `--argjson` arguments, and Linux caps one argument at 128 KB: a head with a few dozen check runs, an issue with a very long body, or a repository with several hundred open PRs took down `status`, `pr`, `checks`, `rerun`, `watch-digest` and every `/delegate` pass that uses them. Those values now reach jq as files or on stdin, check runs are cut to the fields that are read, and `scripts/check-argjson.py` (run by the test suite) refuses a new `--argjson` that is not a named scalar. Output is unchanged.
