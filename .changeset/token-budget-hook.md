---
"@conjurer-rich/skills": minor
---

Add a token-budget hook, taken from fast-flow-board's pre-commit hook: in every repository, an agent's `git commit` is blocked when a staged file is over 5,000 tokens (bytes / 4), with instructions for splitting it. Binary files and files a merge inherits already over budget pass. Lockfiles and other generated files opt out with `<path> -token-budget` in `.gitattributes`; without that, a repository whose lockfile is over the budget will block agent commits that change it.
