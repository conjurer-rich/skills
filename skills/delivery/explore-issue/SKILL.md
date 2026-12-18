---
name: explore-issue
description: Explore a raw GitHub issue before it is labelled for delegation. Checks its claims against the code, reproduces what it reports, sorts it, and leaves one comment that the delegator's Work reads. Never edits code, pushes, opens a PR or labels. User-invoked.
argument-hint: "#<issue>"
disable-model-invocation: true
---

# Explore an issue

Explore one issue that is not yet labelled for delegation. You read the code
and run commands, then post one issue comment. The human who owns the
backlog reads the comment and decides whether to add the delegation label
(`agent-ready` unless the project's `.claude/delegation.md` names another).
`delegating-github-issues` takes only labelled issues and does no triage:
this is the step before it.

The argument is the issue number. Owner and repo come from `git remote
get-url origin`.

## Never

- Change a tracked file, commit, create a branch, push, or open a pull
  request.
- Add or remove a label, assign anyone, close the issue, or edit its body.
  The delegation label above all: eligibility is the human's decision.
- Post more than one comment, or run anything that reaches a deployed
  environment or spends money (paid APIs, evals that spend tokens).
- Use a GraphQL-backed `gh` command (`gh issue`, `gh pr`, `gh api graphql`).
  Use `gh api` REST endpoints.

Record `git status --porcelain` before step 1. Put every file you write
(scripts, the comment) in a new temporary directory outside the repository.
Before step 6, `git status --porcelain` must match the record. If it does
not, remove what you made; if something you did not make changed, tell the
human in the chat and post nothing.

## Steps

1. **Read.** `gh api repos/<owner>/<repo>/issues/N` for the title, body,
   state and labels, and `gh api --paginate
   repos/<owner>/<repo>/issues/N/comments` for the comments. If the issue is
   closed, say so and stop. Note whether the body has acceptance criteria: a
   heading matching `acceptance criteria` followed by a list.
2. **Check the claims.** List what the issue states as fact: a file,
   function, command, error message, version, "X happens when Y", "there is
   no Z". Run `git fetch origin <default branch>` and check each claim
   against `origin/<default branch>` with `git grep`, `git show` and `git
   log`, without checking anything out. Mark each one **holds**, **wrong**
   (say what is true) or **can't tell** (say why), with the `path:line` or
   command that shows it. Then search for a duplicate or a fix: `gh api -X
   GET search/issues -f q='repo:<owner>/<repo> <terms>'` over open and closed
   issues and pull requests, and `git log origin/<default branch> --grep` or
   `-S` for the terms.
3. **Reproduce.** For reported behaviour, run the smallest command that
   shows it on the default branch: an existing test, the project's CLI, a
   script in the temporary directory. Keep each command and the output lines
   that matter. A request for new behaviour has nothing to reproduce: show
   the current behaviour it would change, where a command can. When the
   setup cannot be built here (a service, a secret, a device), name what is
   missing. A step the **Never** list rules out is named as not run, with the
   reason.
4. **Sort.** Take the first outcome that holds:
   - **Duplicate or already fixed.** Another issue or a merged pull request
     covers it, or the behaviour no longer happens and a commit explains why.
   - **Too big.** It cannot ship as one pull request of the project's usual
     size. Sketch the split with `story-splitting`.
   - **Needs the human.** A claim is wrong or can't be told, reported
     behaviour did not reproduce, the intent has two plausible readings, or
     the outcome is not observable. An issue you could not reproduce or
     whose claims are wrong is never ready.
   - **Ready to implement.** Every claim holds, the behaviour reproduced or
     there was none to reproduce, there is one reading, and it fits one pull
     request.
5. **Draft.** For **Ready** with no criteria in the body, write 2 to 6
   acceptance criteria, each observable and testable. For any other
   outcome, write the questions: run `find-gaps` over the issue and your
   findings, and ask the round that depends on no unanswered question, as
   `grilling` formats it: numbered, each with your recommended answer,
   worded so that "yes" accepts it.
6. **Post.** Write the comment below to a file in the temporary directory
   and post it with `gh api repos/<owner>/<repo>/issues/N/comments -F
   body=@<file>`. In the chat, give the outcome and the comment's link, and
   say that labelling the issue is the human's call.

## The comment

The comment's first line tells the delegator's Work (step 3 of
`delegating-github-issues`) how to read it, so copy it exactly:

| Outcome | First line, then |
|---|---|
| Ready, criteria in the body | `**Explored: ready to implement.**` and one sentence saying the body's criteria stand |
| Ready, no criteria | `**Acceptance criteria (derived by the delegator; edit this comment to change them, then react 👍 to confirm)**` and the numbered criteria |
| Needs the human | `**Question before delegation**` and the numbered questions |
| Duplicate or already fixed | `**Question before delegation**` and `1. Close this as a duplicate of #<n>` (or `as fixed by <PR or commit>`)`? Recommended: yes.` |
| Too big | `**Question before delegation**` and `1. Split this into the issues below? Recommended: yes.`, then the children |

Duplicates and splits are questions so that, if the issue is labelled
anyway, Work waits for the human's reply instead of building it. A human's
👍 on the criteria lets Work promote them into the issue body.

After that block, a line holding only `<!-- delegator explore -->`, then the
findings:

````markdown
<!-- delegator explore -->

**Sorted:** <ready to implement | needs the human | duplicate or already fixed | too big>, because <one line>.

**Checked**
- <claim>: holds | wrong, <what is true> | can't tell, <why>. (<`path:line` or command>)

**Reproduction**
```sh
$ <command>
<the output lines that matter>
```
<or: none, because <reason>>

**Searched for duplicates and fixes:** <queries>; <what was found, or nothing>.
````

The marker line matters twice. Work's bookkeeping reads every comment that
contains `<!-- delegator` as not the human's, so the human's later reply
still counts as the answer. And when criteria are confirmed, only the lines
above the marker reach the issue body; the findings stay on the comment,
where Work hands them to its implementer.

If the issue already has an explore comment, explore again only when the
human asks; Work reads the latest one.
