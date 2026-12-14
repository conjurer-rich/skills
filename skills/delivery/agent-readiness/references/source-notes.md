# agent-readiness: source notes

Adapted from Alfonso Graziano's `aine-readiness-analyzer`.

## Source

- Repository: <https://github.com/alfonsograziano/skills>
- Pinned revision: [`b933b341`](https://github.com/alfonsograziano/skills/tree/b933b341592338300e8feb45ae08f67f56cbaf5a)
- Folder: [`skills/aine-readiness-analyzer`](https://github.com/alfonsograziano/skills/tree/b933b341592338300e8feb45ae08f67f56cbaf5a/skills/aine-readiness-analyzer)
- Licence: MIT, Copyright (c) 2026 Alfonso Graziano. The full notice is in
  [`../LICENSE`](../LICENSE).

## Taken

- `SKILL.md`, near verbatim: the capability-not-tool principle, the hard
  constraints, the section-by-section workflow, the PASS/FAIL/N/A rules, the
  chat summary, tone, and the unusual-repo cases.
- `resources/REPORT-TEMPLATE.md` as `references/report-template.md`: all 46
  questions, steer lines and priorities verbatim.

## Changed (Richard Allen, 2026-12-14)

- Renamed `aine-readiness-analyzer` → `agent-readiness`, and the report file
  `AINE-REPORT.md` → `AGENT-READINESS.md`; "AINE" is the upstream author's
  brand. The template's title and the chat heading changed to match.
  `upstream/skill-map.json` maps the old name, so the upstream watch still
  reports upstream changes against this skill.
- Description shortened to craft's length budget.
- Step 1: asks before writing the report into a repo the user does not own
  (a client's), and offers a path outside it; adds `Prepared for` and
  `Prepared by` to the report header.
- Removed the closing promotional link to the upstream author's book, from
  both the chat summary and the template footer.
- Added step 6 and [`craft-routes.md`](craft-routes.md): each HIGH PRIORITY
  fix names the craft skill that does the work, and the close offers a
  client-facing write-up (`conjurer-client-docs`, when installed) and a
  re-run.
- Fenced the chat summary example, which upstream left unfenced.

## Upstream's other skills (as of `b933b341`)

Reviewed for this change; none adopted yet. The upstream watch reports
changes to all of them.

- `harness-audit`: the deeper follow-on to this audit (70 checks, a 0-100
  score, an approved plan, then applies and verifies fixes). The natural
  second engagement after this one. Overlaps `retro` and parts of
  `engineering-practice`.
- `harness-retro`: session-driven harness fixes with replay to prove them.
  Overlaps `retro`.
- `create-html-report`: client-ready HTML reports, but its pages load CSS and
  JavaScript from the upstream author's own site and carry their house style,
  so adopting it means re-hosting and restyling.
- `write-without-slop`, `remove-ai-slop`: overlap `technical-writing` and
  `clarity`.
- `node-cli-script`: zero-dependency Node CLIs; no craft counterpart.
