# Playbook: investigation

Read-only. No edits to tracked files.

1. Restate the question.
2. Trace the code path that answers it. Load `debugging` when the question is
   about a failure.
3. For "why is it like this?", read the history before guessing: `git log -L`
   or `git blame` on the lines, then the commits and pull requests that
   introduced and changed them. Quote what the authors wrote. Label your own
   inference as inference, and say plainly when the record does not answer
   the question.
4. Report: what is known, the evidence for each point (file and line,
   command and output, commit), what is still a hypothesis, and for a choice
   between options a recommendation with its trade-offs.

Done when every claim in the report points at its evidence. A fix is a new
task.

When done, report as [*After any playbook*](README.md#after-any-playbook) says.
