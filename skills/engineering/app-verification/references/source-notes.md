# App verification: source notes

## Ideas from pstack (ideas only, no text copied)

- Repository: <https://github.com/cursor/plugins>, folder `pstack/`
- Pinned revision: `6ddd435`
- Licence: MIT, Copyright (c) 2026 Lauren Tan. No text was copied, so no
  notice is carried.

### Taken (as ideas, rewritten in craft's words)

- From `create-verification-skill`: interview the repository rather than the
  user; generate a project-local skill with launch, doctor, drive, evidence
  and cleanup sections; a feature map with one file per feature; prove the
  generated skill end to end, including that evidence survives cleanup,
  before handing it over.
- From `maintain-verification-skill`: a per-feature source audit and one
  live pass, ending in clean, changed or blocked, never editing product code
  and reporting regressions instead of hiding them.
- From the guide's *Verify and ship* page: the traits of a control command
  that agents use well.

### Changed (Richard Allen, 2026-12-18)

- One skill with a Create and a Maintain mode, instead of two.
- Harness-neutral: the generated skill goes wherever the harness loads
  project skills, with Claude Code's location in a labelled note.
- Feature files use craft's own section names, adding *What proves it works*
  as its own section.
- Maintain offers its corrections for review rather than opening a PR itself.
