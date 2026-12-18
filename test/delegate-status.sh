#!/usr/bin/env bash
#
# Test the delegating-github-issues bookkeeping script against recorded gh
# REST JSON. A fake gh and git (test/fixtures/delegate-status/bin) serve the
# fixtures, apply writes to the recorded comments, and log every call, so a
# test can check both what the script printed and what it wrote to GitHub.
#
# Claude Code on the web blocks GitHub GraphQL, so the script reaches GitHub
# through `gh api` REST calls only, plus the session proxy's /ccr/ routes for
# review threads and draft state; these tests pin that, and the GraphQL
# fallback the CLI takes when a /ccr/ route answers 404.
#
# Covers the races the Claims protocol exists for (a live claim refused with
# exit 4, two claims at once, a lapsed claim with the lower id, renewing a
# lapsed claim, the heartbeat, a stale progress label), squash-merged worktree
# reclaim with agent scratch, the needs-an-answer rules (marker, Claude Code
# footer, [bot] and Bot authors, preview stickies, reply-to), PR
# classification, Land markers, hand-off comments, CI checks pinned to a head
# SHA, the Watch digest and its backoff, follow-up issues, cost notes, the
# Pick skip cache, the chain's ticket (next-action answering for it alone, the
# ticket marker on the issue: forged, lapsed, raced, renewed, released) and
# the chain lease (take, full, lapsed, swept, release, hand-over), and lists
# paged by hand, since the agent proxy refuses the /repositories/<id>/ Link
# URLs that `gh api --paginate` follows.
#

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
STATUS="$REPO_ROOT/skills/delivery/delegating-github-issues/scripts/delegate-status"
FIXTURES="$SCRIPT_DIR/fixtures/delegate-status"
FAILURES=0

RED='\033[0;31m'
GREEN='\033[0;32m'
NC='\033[0m'

fail() {
  echo -e "${RED}FAIL${NC}: $1"
  FAILURES=$((FAILURES + 1))
}

pass() {
  echo -e "${GREEN}PASS${NC}: $1"
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 2026-10-02T12:00:00Z
NOW=1790942400
OURS=a1b2c3d4
OTHER=e5f6a7b8

# Fresh copy of a scenario, so writes from one test never leak into the next.
use() {
  export FAKE_STATE="$TMP/$1-$RANDOM$RANDOM"
  cp -R "$FIXTURES/$1" "$FAKE_STATE"
  : > "$FAKE_STATE/calls.log"
}

run() {
  PATH="$FIXTURES/bin:$PATH" DELEGATE_STATUS_NOW="${RUN_NOW:-$NOW}" "$STATUS" "$@" \
    --repo acme/widgets --session "$OURS" --claim-ttl 14400
}

# check <label> <json> <jq expression that must be true>
check() {
  local label="$1" json="$2" expr="$3"

  if printf '%s' "$json" | jq -e "$expr" > /dev/null 2>&1; then
    pass "$label"
  else
    fail "$label"
    printf '      got: %s\n' "$(printf '%s' "$json" | head -c 600)"
  fi
}

called() {
  grep -Fq -- "$1" "$FAKE_STATE/calls.log"
}

check_called() {
  if called "$1"; then pass "$2"; else fail "$2"; fi
}

check_not_called() {
  if called "$1"; then fail "$2"; else pass "$2"; fi
}

if [ ! -x "$STATUS" ]; then
  fail "scripts/delegate-status exists and is executable"
  echo -e "${RED}$FAILURES test(s) failed${NC}"
  exit 1
fi

# ---------------------------------------------------------------- usage

if PATH="$FIXTURES/bin:$PATH" "$STATUS" > /dev/null 2>&1; then
  fail "no command is a usage error"
else
  pass "no command is a usage error"
fi
if PATH="$FIXTURES/bin:$PATH" "$STATUS" status > /dev/null 2>&1; then
  fail "status without --repo is a usage error"
else
  pass "status without --repo is a usage error"
fi

# ---------------------------------------------------------------- config

# A session re-read .claude/delegation.md after every compaction and hand-off.
# config parses it once into one JSON line the session keeps in
# run-state.json, with the delegate-status flags its parameters set.
cat > "$TMP/delegation.md" << 'MD'
# Delegation settings

## Parameters

| Parameter | Value |
|---|---|
| `label` | `agent-ready` |
| `rank_labels` | `p1`, `p2` |
| `max_worktrees` | 2 |
| `max_open_prs_per_login` | 3 |
| `claim_ttl` | 45 minutes |
| `land` | on |
| `walkthrough` | off |

preflight: `pnpm lint --fix`

## Verification scope

- Run `./test/run.sh` once.

## Project rules

| `label` | `not-a-parameter` |
MD
out="$(PATH="$FIXTURES/bin:$PATH" "$STATUS" config --settings "$TMP/delegation.md")"
check "config prints the Parameters table as one JSON object" "$out" \
  '.parameters == {"label": "agent-ready", "rank_labels": "p1, p2", "max_worktrees": "2", "max_open_prs_per_login": "3", "claim_ttl": "45 minutes", "land": "on", "walkthrough": "off"}'
check "config reads only the Parameters section" "$out" '.parameters.label == "agent-ready"'
check "config carries the preflight line and whether a Verification scope section exists" "$out" \
  '.preflight == "pnpm lint --fix" and .verification_scope == true'
check "config turns the parameters it knows into delegate-status flags" "$out" \
  '.flags == ["--label", "agent-ready", "--rank-labels", "p1,p2", "--max-worktrees", "2", "--max-open-prs-per-login", "3", "--claim-ttl", "2700", "--land", "on"]'
if [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" -eq 1 ]; then pass "config prints one line"; else fail "config prints one line"; fi
rc=0
PATH="$FIXTURES/bin:$PATH" "$STATUS" config --settings "$TMP/missing.md" > /dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "config without a settings file exits 2"; else fail "config without a settings file exits 2 (exit $rc)"; fi
printf '## Parameters\n\n| `claim_ttl` | soon |\n' > "$TMP/bad.md"
rc=0
PATH="$FIXTURES/bin:$PATH" "$STATUS" config --settings "$TMP/bad.md" > /dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "config refuses a claim_ttl that is not a duration"; else fail "config refuses a claim_ttl that is not a duration (exit $rc)"; fi

# ---------------------------------------------------------------- claim

# Another session holds a live claim on issue 7: the claim is refused before
# anything is posted, names the holder and exits 4, so the caller stops.
use claims
status=0
out="$(run claim 7 2> "$FAKE_STATE/stderr")" || status=$?
check "a claim refused by a live claim reports lost and the holder" "$out" \
  '.result == "lost" and .item == 7 and .holder == "'"$OTHER"'"'
if [ "$status" -eq 4 ]; then pass "a refused claim exits 4"; else fail "a refused claim exits 4 (got $status)"; fi
if grep -Fq "claimed by delegator session $OTHER" "$FAKE_STATE/stderr"; then pass "a refused claim names the holder on stderr"; else fail "a refused claim names the holder on stderr"; fi
check_not_called "-X POST repos/acme/widgets/issues/7/comments" "a refused claim posts nothing"
check_not_called "-X DELETE repos/acme/widgets/issues/comments/100" "a refused claim leaves the holder's claim alone"
check_not_called "issues/7/labels" "a refused claim adds no label"

# Two sessions claimed issue 13 at once: both saw no claim, both posted,
# theirs has the lower id, so we withdraw ours and exit 4.
use claims
jq '[.[] | select(.id == 99)]' "$FAKE_STATE/comments-7.json" > "$FAKE_STATE/comments-13.json"
cp "$FAKE_STATE/comments-7.json" "$FAKE_STATE/comments-13.json.next"
status=0
out="$(run claim 13 2> /dev/null)" || status=$?
check "a claim that loses the race reports lost and the holder" "$out" \
  '.result == "lost" and .item == 13 and .holder == "'"$OTHER"'"'
if [ "$status" -eq 4 ]; then pass "a claim that loses the race exits 4"; else fail "a claim that loses the race exits 4 (got $status)"; fi
check_called "-X DELETE repos/acme/widgets/issues/comments/900" "the losing session deletes its own claim"
check_not_called "-X DELETE repos/acme/widgets/issues/comments/100" "the losing session leaves the winner's claim alone"
check_not_called "issues/13/labels" "the losing session adds no label"

# A lapsed claim keeps its lower id but no longer counts.
use claims
out="$(run claim 8)"
check "a claim beats a lapsed claim with a lower id" "$out" '.result == "won" and .id == 900'
check_called "-X POST repos/acme/widgets/issues/8/labels -f labels[]=in-progress" "a winning claim adds the progress label"
check_not_called "comments/200" "a lapsed claim of another session is not touched"

# Holding a live claim already: use it, post nothing new.
use claims
out="$(run claim 9)"
check "a live claim of our own is reused" "$out" '.result == "won" and .id == 300'
check_not_called "-X POST repos/acme/widgets/issues/9/comments" "no second claim is posted"

# The label is created when the repository lacks it, never with --force.
use claims
echo '[]' > "$FAKE_STATE/labels.json"
run claim 8 > /dev/null
check_called "api -X POST repos/acme/widgets/labels -f name=in-progress" "a missing progress label is created"
check_not_called "--force" "the label is never created with --force"

# An open delegated PR for the issue is reported on a won claim.
use claims
out="$(run claim 12)"
check "a won claim names an open delegated PR for the issue" "$out" '.result == "won" and .open_pr == 40'

# holder: the live claim on an item, read-only, by the rule claim uses. The
# gate re-reads it just before it fires, so it never starts a session for a
# PR another session has claimed since its first read.
use claims
check "holder names the session with the live claim" \
  "$(PATH="$FIXTURES/bin:$PATH" DELEGATE_STATUS_NOW="$NOW" "$STATUS" holder 7 --repo acme/widgets --claim-ttl 14400)" \
  ".item == 7 and .holder == \"$OTHER\" and .id == 100"
check "a lapsed claim is no holder" "$(run holder 8)" '.item == 8 and .holder == null and .id == null'
check "holder reads the claim our session holds too" "$(run holder 9)" ".holder == \"$OURS\""
if grep -E -- '-X (POST|PATCH|DELETE)' "$FAKE_STATE/calls.log" > /dev/null; then fail "holder writes nothing"; else pass "holder writes nothing"; fi

# ---------------------------------------------------------------- confirm and renew

use claims
check "confirm: our live, lowest claim is live" "$(run confirm 9 300)" '.result == "live"'
check "confirm: a claim outranked by a lower live claim is lost" "$(run confirm 7 99)" '.result == "lost"'
check "confirm: a lapsed claim is lost" "$(run confirm 10 400)" '.result == "lost" and .holder == "'"$OTHER"'"'
use claims
touch "$FAKE_STATE/comments-9.json.fail"
status=0
out="$(run confirm 9 300 2> /dev/null)" || status=$?
if [ "$status" -ne 0 ] && [ -z "$out" ]; then
  pass "confirm: a failed gh call exits non-zero and prints no result"
else
  fail "confirm: a failed gh call exits non-zero and prints no result (got $status: $out)"
fi

use claims
out="$(run renew 10 400)"
check "renew refuses a lapsed claim another session has since outranked" "$out" '.result == "lost"'
check_not_called "-X PATCH" "renewing a lapsed claim writes nothing"

use claims
out="$(run renew 9 300)"
check "renew rewrites a live claim" "$out" '.result == "renewed" and .id == 300'
body="$(jq -r '.[] | select(.id == 300) | .body' "$FAKE_STATE/comments-9.json")"
check "the renewed claim's first line ends with the renewal time" "$(jq -n --arg b "$body" '$b')" \
  '(split("\n")[0] | endswith("renewed 2026-10-02T12:00:00Z")) and (split("\n")[1] == "<!-- delegator claim: '"$OURS"' -->")'
run renew 9 300 > /dev/null
body="$(jq -r '.[] | select(.id == 300) | .body' "$FAKE_STATE/comments-9.json")"
check "a second renewal replaces the first timestamp" "$(jq -n --arg b "$body" '$b')" \
  '(split("\n")[0] | [scan("renewed")] | length) == 1'

# A heartbeat renews the claim at once and on every beat, and exits 4 the
# moment the claim is lost.
use claims
out="$(DELEGATE_STATUS_BEATS=2 DELEGATE_STATUS_POLL=0 run heartbeat 9 300 --every 600 || true)"
check "heartbeat renews the claim on each beat" "$out" '.result == "renewed"'
if [ "$(grep -c -- "-X PATCH repos/acme/widgets/issues/comments/300" "$FAKE_STATE/calls.log")" -eq 2 ]; then
  pass "heartbeat renews once per beat"
else
  fail "heartbeat renews once per beat"
fi
use claims
status=0
out="$(DELEGATE_STATUS_BEATS=3 DELEGATE_STATUS_POLL=0 run heartbeat 10 400 2> /dev/null)" || status=$?
if [ "$status" -eq 4 ]; then pass "heartbeat exits 4 when the claim is lost"; else fail "heartbeat exits 4 when the claim is lost (got $status)"; fi
check_not_called "-X PATCH" "a lost heartbeat writes nothing"
if run heartbeat 9 300 --every 20000 > /dev/null 2>&1; then
  fail "a heartbeat slower than claim_ttl is a usage error"
else
  pass "a heartbeat slower than claim_ttl is a usage error"
fi
use claims
out="$(PATH="$FIXTURES/bin:$PATH" DELEGATE_STATUS_NOW="$NOW" "$STATUS" claim 8 --repo acme/widgets --session "$OURS" || true)"
check "the default claim_ttl is 45 minutes" "$(jq -n --arg b "$(jq -r '.[] | select(.id == 900) | .body' "$FAKE_STATE/comments-8.json")" '$b')" \
  'startswith("Claimed by delegator session `'"$OURS"'` until released, or 45 minutes without a heartbeat.")'

# ---------------------------------------------------------------- release

use claims
out="$(run release 9 300 --reason 'PR opened')"
check "release reports released" "$out" '.result == "released"'
check_called "-X DELETE repos/acme/widgets/issues/9/labels/in-progress" "release removes the label first"
body="$(jq -r '.[] | select(.id == 300) | .body' "$FAKE_STATE/comments-9.json")"
check "release rewrites the claim as released" "$(jq -n --arg b "$body" '$b')" \
  '. == "Released by delegator session `'"$OURS"'`: PR opened.\n<!-- delegator claim-released: '"$OURS"' -->"'

use claims
run release 9 300 --delete > /dev/null
check "release --delete deletes the claim" "$(cat "$FAKE_STATE/comments-9.json")" 'all(.[]; .id != 300)'

use claims
touch "$FAKE_STATE/labels-404"
check "a label already gone does not fail the release" "$(run release 9 300 --delete)" '.result == "released"'

use claims
if run release 11 500 --delete > /dev/null 2>&1; then
  fail "release refuses another session's claim"
else
  pass "release refuses another session's claim"
fi
check_not_called "-X DELETE repos/acme/widgets/issues/comments/500" "another session's claim is never deleted"
check_not_called "-X DELETE repos/acme/widgets/issues/11/labels" "another session's label is never removed"

# Release touches only the item it names, and leaves the label to a session
# that has since won the item.
use claims
if run release 11 300 --delete > /dev/null 2>&1; then
  fail "release refuses a claim comment that belongs to another item"
else
  pass "release refuses a claim comment that belongs to another item"
fi
check_not_called "-X DELETE repos/acme/widgets/issues/comments/300" "a claim on another item is never deleted"
use claims
out="$(run release 10 400 --reason 'lapsed' || true)"
check "releasing a lapsed claim reports released" "$out" '.result == "released"'
check_not_called "-X DELETE repos/acme/widgets/issues/10/labels" "releasing a lapsed claim leaves the new holder's label"

# ---------------------------------------------------------------- clear-label

use claims
if run clear-label 7 > /dev/null 2>&1; then
  fail "clear-label refuses an item with a live claim"
else
  pass "clear-label refuses an item with a live claim"
fi
check "clear-label removes a label left by a lapsed claim" "$(run clear-label 8)" '.result == "cleared"'
check_called "-X DELETE repos/acme/widgets/issues/8/labels/in-progress" "clear-label deletes the label"

# ---------------------------------------------------------------- status

use status
out="$(run status --max-worktrees 5 --max-open-prs 6 --land on)"

check "status prints one JSON object" "$out" 'type == "object"'

# Worktrees and budget
check "a squash-merged, clean worktree at the PR's head is reclaimable" "$out" \
  '.worktrees.reclaim == [{"path": "/wt/2-merged", "branch": "delegated/2-merged", "pr": 30}]'
check "worktrees that must stay are reported with a reason" "$out" \
  '[.worktrees.keep[] | [.branch, .reason]] == [["delegated/3-dirty", "uncommitted"], ["delegated/4-open", "pr-open"], ["delegated/5-nopr", "no-pr"], ["delegated/6-unpushed", "unpushed"]]'
check "the main worktree is ignored" "$out" 'all(.worktrees.keep[]; .branch != "main")'
# Of the six open PRs, #21 and #22 are delegated and no longer drafts: the
# human has looked at them, so they do not hold back new work.
check "budget counts worktrees after reclaim and the open PRs awaiting a first look" "$out" \
  '.budget == {"worktrees": 4, "max_worktrees": 5, "open_prs": 4, "max_open_prs": 6, "ready_prs": 2, "blocked_prs": 0, "at_limit": false}'
out="$(run status --max-worktrees 5 --max-open-prs 4 --land on)"
check "the counted PRs reach the limit" "$out" '.budget.open_prs == 4 and .budget.at_limit'

# A [blocked] draft waits on the human's answer, not on a first look.
use status
jq '(.[] | select(.number == 20) | .title) |= "[blocked] " + .' "$FAKE_STATE/prs.json" > "$FAKE_STATE/prs.tmp"
mv "$FAKE_STATE/prs.tmp" "$FAKE_STATE/prs.json"
out="$(run budget --max-worktrees 5 || true)"
check "a [blocked] delegated PR is not counted" "$out" '.budget.open_prs == 3 and .budget.blocked_prs == 1 and .budget.ready_prs == 2'
jq '(.[] | select(.number == 25) | .title) |= "[blocked] " + .' "$FAKE_STATE/prs.json" > "$FAKE_STATE/prs.tmp"
mv "$FAKE_STATE/prs.tmp" "$FAKE_STATE/prs.json"
out="$(run budget --max-worktrees 5 || true)"
check "a PR from another author is counted whatever its title or draft state" "$out" '.budget.open_prs == 3 and .budget.blocked_prs == 1'
# max_open_prs_per_login: each login's delegator counts only the delegated
# drafts it opened; ready, [blocked] and other logins' PRs do not count.
use status
jq '(.[] | select(.number == 20 or .number == 23 or .number == 21) | .user) |= {login: "mallory"}
    | (.[] | select(.number == 24) | .user) |= {login: "trent"}' "$FAKE_STATE/prs.json" > "$FAKE_STATE/prs.tmp"
mv "$FAKE_STATE/prs.tmp" "$FAKE_STATE/prs.json"
out="$(DELEGATE_STATUS_LOGIN=mallory run budget --max-worktrees 5 --max-open-prs-per-login 3)"
check "max_open_prs_per_login counts only the login's own delegated drafts" "$out" \
  '.budget.login == "mallory" and .budget.login_open_prs == 2 and .budget.max_open_prs_per_login == 3 and .budget.open_prs == 4 and (.budget.at_limit | not)'
out="$(DELEGATE_STATUS_LOGIN=mallory run budget --max-worktrees 5 --max-open-prs-per-login 2)"
check "the login's own PRs reach max_open_prs_per_login" "$out" '.budget.login_open_prs == 2 and .budget.at_limit'
out="$(DELEGATE_STATUS_LOGIN=trent run budget --max-worktrees 5 --max-open-prs-per-login 2)"
check "another login's delegator is not held back by them" "$out" '.budget.login_open_prs == 1 and (.budget.at_limit | not)'
: > "$FAKE_STATE/calls.log"
out="$(run budget --max-worktrees 5)"
check "without max_open_prs_per_login the budget has no per-login fields" "$out" '.budget | has("login_open_prs") | not'
check_not_called "api user" "budget without max_open_prs_per_login never asks for the login"
out="$(DELEGATE_STATUS_LOGIN=mallory run status --max-worktrees 5 --max-open-prs-per-login 2 --land on)"
check "status counts the per-login cap too" "$out" '.budget.login_open_prs == 2 and .budget.at_limit'

use status
out="$(run status --max-worktrees 5 --max-open-prs 6 --land on)"

# Untracked agent scratch does not keep a merged worktree; Reclaim deletes it.
use status
printf '%s\n' '?? AGENTS.md' '?? .claude/notes.md' > "$FAKE_STATE/status-2-merged.txt"
out="$(run status --max-worktrees 5 || true)"
check "agent scratch does not block reclaim, and is named for deletion" "$out" \
  '.worktrees.reclaim == [{"path": "/wt/2-merged", "branch": "delegated/2-merged", "pr": 30, "scratch": ["AGENTS.md", ".claude/notes.md"]}]'
printf '%s\n' '?? AGENTS.md' '?? src/new.ts' > "$FAKE_STATE/status-2-merged.txt"
out="$(run status --max-worktrees 5 || true)"
check "an untracked source file still keeps a merged worktree" "$out" \
  'any(.worktrees.keep[]; .branch == "delegated/2-merged" and .reason == "uncommitted")'
printf '%s\n' ' M .claude/settings.json' > "$FAKE_STATE/status-2-merged.txt"
out="$(run status --max-worktrees 5 || true)"
check "a modified tracked file under .claude/ still keeps a merged worktree" "$out" \
  'any(.worktrees.keep[]; .branch == "delegated/2-merged" and .reason == "uncommitted")'

use status
out="$(run status --max-worktrees 5 --max-open-prs 6 --land on)"

# Issues, in the skill's sort order
check "issues come in rank order, oldest first within a rank" "$out" \
  '[.issues[].number] == [14, 32, 31, 38, 33, 36, 37, 34, 35]'
issue() { printf '.issues[] | select(.number == %s)' "$1"; }
check "an issue with an open delegated PR is delegated" "$out" "$(issue 14) | .state == \"delegated\" and .pr == 20"
check "criteria in the body make an issue free" "$out" "$(issue 31) | .state == \"free\" and .criteria == \"body\""
check "a criteria heading with no list is not criteria" "$out" "$(issue 32) | .criteria != \"body\""
check "derived criteria without the human's thumbs-up wait on the human" "$out" \
  "$(issue 32) | .state == \"waiting-on-human\" and .reason == \"criteria-unconfirmed\""
check "derived criteria with the human's thumbs-up are confirmed" "$out" "$(issue 33) | .state == \"free\" and .criteria == \"confirmed\""
check "an answered question leaves criteria to derive" "$out" "$(issue 34) | .state == \"free\" and .criteria == \"none\""
check "an agent's reply does not answer a delegator question" "$out" \
  "$(issue 35) | .state == \"waiting-on-human\" and .reason == \"question-unanswered\""
check "an issue another session holds is claimed, with the holder" "$out" "$(issue 36) | .state == \"claimed\" and .holder == \"$OTHER\""
check "a progress label with no live claim is stale and the issue is free" "$out" \
  "$(issue 37) | .state == \"free\" and .stale_label == true"
check "an issue this session holds is held" "$out" "$(issue 38) | .state == \"held\""
check "a claimed issue's label is not stale" "$out" "$(issue 36) | .stale_label == false"

# Pick reads .pick instead of filtering .issues itself: a filter on a key that
# does not exist yields nothing, and reads as "no issue to pick".
check "pick is the first free issue in rank order" "$out" '.pick.number == 31 and (.pick | keys) == ["number", "title"]'
check "counts tallies the issues by state" "$out" \
  '.counts == {"claimed": 1, "delegated": 1, "free": 4, "held": 1, "waiting-on-human": 2}'

# PRs
pr() { printf '.prs[] | select(.number == %s)' "$1"; }
check "only delegated PRs are classified" "$out" '[.prs[].number] == [20, 21, 22, 23, 24]'
check "an unresolved thread whose last comment is the human's needs an answer" "$out" \
  "$(pr 20) | .needs_answer.threads == [{\"id\": 600, \"comment\": 601}]"
check "marker, footer, bot, preview and reply-to comments need no answer" "$out" \
  "$(pr 20) | .needs_answer.comments == [505]"
check "an unanswered review body needs an answer; an answered or bot one does not" "$out" \
  "$(pr 20) | .needs_answer.reviews == [701]"
check "a draft with comments to answer needs review" "$out" "$(pr 20) | .class == \"needs-review\""
check "a non-draft PR marked ready is Ready" "$out" "$(pr 21) | .class == \"ready\" and .latest == \"ReadyForReviewEvent\""
check "the latest land marker is reported and matched to the head" "$out" \
  "$(pr 21) | .land_marker == {\"sha\": \"h21\", \"verified\": true}"
check "a non-draft PR never marked ready is idle with land on" "$out" "$(pr 22) | .class == \"idle\""
check "a PR another session holds is claimed" "$out" "$(pr 23) | .class == \"claimed\" and .holder == \"$OTHER\""
check "a PR with a stale label is flagged and classified" "$out" "$(pr 24) | .stale_label == true and .class == \"idle\""

out="$(run status --land off)"
check "with land off, a non-draft PR with a comment to answer needs review" "$out" "$(pr 22) | .class == \"needs-review\""
check "with land off, nothing is Ready" "$out" 'all(.prs[]; .class != "ready")'
check "the default budget limits are the skill's" "$out" '.budget.max_worktrees == 1 and .budget.max_open_prs == 6'

if grep -E -- '-X (POST|PATCH|DELETE)' "$FAKE_STATE/calls.log" > /dev/null; then
  fail "status writes nothing"
else
  pass "status writes nothing"
fi

# ---------------------------------------------------------------- budget and one issue

# A hand-started Work needs the budget and its own issue, not a full pass.
use status
out="$(run budget --max-worktrees 5 || true)"
check "budget prints the worktrees and the counts status prints" "$out" \
  '.worktrees.reclaim[0].branch == "delegated/2-merged" and .budget.worktrees == 4 and .budget.open_prs == 4 and .budget.ready_prs == 2 and (.budget.at_limit | not)'
if grep -Fq "issue list" "$FAKE_STATE/calls.log"; then
  fail "budget reads no issues"
else
  pass "budget reads no issues"
fi

out="$(run issue 31 || true)"
check "issue classifies one eligible issue as status does" "$out" '.number == 31 and .eligible and .state == "free" and .criteria == "body"'
out="$(run issue 32 || true)"
check "issue reports why an issue waits on the human" "$out" '.state == "waiting-on-human" and .reason == "criteria-unconfirmed"'
out="$(run issue 14 || true)"
check "issue reports an issue that already has a delegated PR" "$out" '.state == "delegated" and .pr == 20'
out="$(run issue 50 || true)"
check "a closed issue is not eligible" "$out" '.eligible == false and .state == "not-eligible"'
out="$(run issue 51 || true)"
check "an issue without the label is not eligible" "$out" '.eligible == false and .state == "not-eligible"'

# Claude Code on the web answers every GraphQL request with 403, and `gh pr`,
# `gh issue` and `gh label` are GraphQL underneath, so the first status call
# of 4.26.0 failed there and nothing was ever delegated. Every call is `gh
# api` against this repository's REST endpoints.
use status
run status --land on > /dev/null
run pr 20 --land on > /dev/null
run issue 31 > /dev/null
run budget > /dev/null
if grep -v '^git ' "$FAKE_STATE/calls.log" | grep -Ev '^api (--paginate |-X [A-Z]+ )?(repos/acme/widgets/|user$)'; then
  fail "status, pr, issue and budget call only gh api REST endpoints of the repository"
else
  pass "status, pr, issue and budget call only gh api REST endpoints of the repository"
fi
check_not_called "graphql" "no GraphQL request is made while the /ccr/ routes answer"
check_called "api --paginate repos/acme/widgets/pulls/20/ccr/review_threads" "review threads come from the /ccr/ route"
check_called "api repos/acme/widgets/issues/20/timeline?per_page=100&page=1" "Ready comes from the issue timeline"
check_called "repos/acme/widgets/pulls?state=all&per_page=1&head=acme%3Adelegated%2F2-merged" "a worktree's PR is found by owner:branch"
check_called "repos/acme/widgets/issues?state=open&per_page=100&labels=agent-ready" "eligible issues are listed by label"

# A pull request is an issue to the REST API; it is never an eligible issue.
use status
jq '. + {pull_request: {}}' "$FAKE_STATE/issue-31.json" > "$FAKE_STATE/issue-31.tmp" && mv "$FAKE_STATE/issue-31.tmp" "$FAKE_STATE/issue-31.json"
check "issue refuses a pull request" "$(run issue 31 || true)" '.eligible == false'
jq '. + [{number: 60, title: "A PR", state: "open", labels: [{name: "agent-ready"}], created_at: "2026-09-01T09:00:00Z", updated_at: "2026-09-01T09:00:00Z", body: "", pull_request: {}}]' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
check "status lists no pull request as an issue" "$(run status || true)" 'all(.issues[]; .number != 60)'

# On the CLI, github.com has no /ccr/ routes: threads fall back to GraphQL and
# classify exactly as they do through the proxy.
use status
ccr_out="$(run pr 20 --land on || true)"
touch "$FAKE_STATE/ccr-404"
gql_out="$(run pr 20 --land on || true)"
check "a 404 from /ccr/review_threads falls back to GraphQL with the same result" "$(jq -n --argjson a "$ccr_out" --argjson b "$gql_out" '[$a, $b]')" \
  '.[0] == .[1] and .[0].needs_answer.threads == [{"id": 600, "comment": 601}]'
check_called "-f owner=acme -f repo=widgets" "the GraphQL fallback sends owner and repo as strings"

# A commit after the human's Ready leaves the PR Ready but tells Land so.
use status
printf '%s' '[{"event":"committed"},{"event":"ready_for_review"},{"event":"committed"}]' > "$FAKE_STATE/timeline-21.json"
out="$(run pr 21 --land on || true)"
check "a commit after the last ready event is reported as latest" "$out" '.class == "ready" and .ready == 1 and .latest == "PullRequestCommit"'

# A held issue still says how its criteria stand.
use status
out="$(run status --land on || true)"
check "a held issue reports its criteria" "$out" "$(issue 38) | .state == \"held\" and .criteria == \"none\""

# With nothing free, a held issue with criteria is the pick.
use status
jq '[.[] | select(.number == 14 or .number == 36 or .number == 38)]' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.next"
mv "$FAKE_STATE/issues.next" "$FAKE_STATE/issues.json"
out="$(run status --land on || true)"
check "with nothing free, pick is a held issue with criteria" "$out" '.pick.number == 38'

# Nothing to pick is null, and counts still says why.
use status
jq '[.[] | select(.number == 14 or .number == 32 or .number == 36)]' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.next"
mv "$FAKE_STATE/issues.next" "$FAKE_STATE/issues.json"
out="$(run status --land on || true)"
check "with nothing free or held, pick is null" "$out" '.pick == null'
check "counts names what every skipped issue is waiting on" "$out" \
  '.counts == {"claimed": 1, "delegated": 1, "waiting-on-human": 1}'

# No eligible issues at all: pick is null and counts is empty, not null.
use status
echo '[]' > "$FAKE_STATE/issues.json"
out="$(run status --land on || true)"
check "with no issues, pick is null and counts is empty" "$out" '.pick == null and .counts == {}'

# One jq argument may not exceed 128 KB (Linux caps a single process argument),
# and a busy PR's or issue's comments pass that. Status, pr and issue must
# still classify them.
use status
head -c 200000 /dev/zero | tr '\0' x > "$TMP/big.txt"
big_comment() {
  jq --rawfile b "$TMP/big.txt" '. + [{id: 590, body: $b, created_at: "2026-10-01T10:00:00Z", updated_at: "2026-10-01T10:00:00Z", user: {login: "rich"}}]' \
    "$FAKE_STATE/$1" > "$FAKE_STATE/$1.tmp" && mv "$FAKE_STATE/$1.tmp" "$FAKE_STATE/$1"
}
big_comment comments-21.json
big_comment comments-31.json
big_comment review-comments-20.json
jq --rawfile b "$TMP/big.txt" '.body = $b' "$FAKE_STATE/pull-21.json" > "$FAKE_STATE/pull-21.tmp" && mv "$FAKE_STATE/pull-21.tmp" "$FAKE_STATE/pull-21.json"
out="$(run status --land on 2> /dev/null || true)"
check "status classifies a PR whose comments and body exceed one jq argument" "$out" "$(pr 21) | .class == \"ready\""
check "status classifies a PR whose review comments exceed one jq argument" "$out" "$(pr 20) | .class == \"needs-review\""
check "status classifies an issue whose comments exceed one jq argument" "$out" "$(issue 31) | .state == \"free\" and .criteria == \"body\""
out="$(run pr 21 --land on 2> /dev/null || true)"
check "pr reports a PR whose comments exceed one jq argument" "$out" '.number == 21 and .class == "ready" and any(.items[]; .id == 590)'
out="$(run issue 31 2> /dev/null || true)"
check "issue classifies an issue whose comments exceed one jq argument" "$out" '.number == 31 and .eligible and .state == "free"'

# ---------------------------------------------------------------- merge conflicts

# The list endpoint carries no mergeability, so status reads each delegated PR
# on its own. A conflicted PR that nothing else claims is Conflicted, so Watch
# syncs it; one whose conflict Sync already reported for this head is idle
# until the head moves.
use status
jq '. + {mergeable: false, mergeable_state: "dirty"}' "$FAKE_STATE/pull-22.json" > "$FAKE_STATE/pull-22.tmp" && mv "$FAKE_STATE/pull-22.tmp" "$FAKE_STATE/pull-22.json"
jq '. + {mergeable: false, mergeable_state: "dirty"}' "$FAKE_STATE/pull-20.json" > "$FAKE_STATE/pull-20.tmp" && mv "$FAKE_STATE/pull-20.tmp" "$FAKE_STATE/pull-20.json"
jq '. + {mergeable: true, mergeable_state: "clean"}' "$FAKE_STATE/pull-21.json" > "$FAKE_STATE/pull-21.tmp" && mv "$FAKE_STATE/pull-21.tmp" "$FAKE_STATE/pull-21.json"
out="$(run status --land on || true)"
check_called "api repos/acme/widgets/pulls/22" "status reads each delegated PR for its mergeability"
check "a conflicted PR nothing else claims is Conflicted" "$out" "$(pr 22) | .class == \"conflicted\" and .mergeable == false and .conflicted"
check "a conflicted PR with comments to answer still needs review first" "$out" "$(pr 20) | .class == \"needs-review\" and .conflicted"
check "a mergeable PR is not conflicted" "$out" "$(pr 21) | .mergeable == true and (.conflicted | not)"
check "unknown mergeability is not a conflict" "$out" "$(pr 24) | .mergeable == null and (.conflicted | not) and .class == \"idle\""
out="$(run pr 22 --land on || true)"
check "pr reports Conflicted as status does" "$out" '.class == "conflicted" and .sync_marker == null'

printf '%s' '[{"id": 530, "body": "Sync stopped: conflict in src/a.ts.\n<!-- delegator sync: conflict h22 -->\n<!-- delegator -->", "created_at": "2026-10-01T10:00:00Z", "updated_at": "2026-10-01T10:00:00Z", "user": {"login": "rich"}}]' > "$FAKE_STATE/comments-22.json"
out="$(run pr 22 --land on || true)"
check "a conflict Sync reported for this head leaves the PR idle" "$out" \
  '.class == "idle" and .conflicted and .sync_marker == {"sha": "h22", "current": true}'
jq '.head.sha = "h22b"' "$FAKE_STATE/pull-22.json" > "$FAKE_STATE/pull-22.tmp" && mv "$FAKE_STATE/pull-22.tmp" "$FAKE_STATE/pull-22.json"
out="$(run pr 22 --land on || true)"
check "a new head after a reported conflict is Conflicted again" "$out" \
  '.class == "conflicted" and .sync_marker == {"sha": "h22", "current": false}'

# ---------------------------------------------------------------- failing CI

# A draft PR whose head's checks went red was idle, so nothing fixed it until
# the human noticed. Now it is ci-failing, once per head and --max-ci-fixes
# times per PR, and a Fix CI marker on the head or a not-this-pr marker for
# the check leaves it idle.
ci_comment() {
  jq --arg b "$1" '. + [{"id": (600 + length), "body": $b, "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}}]' \
    "$FAKE_STATE/comments-24.json" > "$FAKE_STATE/comments-24.tmp" && mv "$FAKE_STATE/comments-24.tmp" "$FAKE_STATE/comments-24.json"
}
use status
cp "$FAKE_STATE/check-runs-h21.json" "$FAKE_STATE/check-runs-h24.json"
out="$(run status --land on || true)"
check_called "commits/h24/check-runs" "status reads each delegated PR's head checks"
check "a draft whose head's checks failed is CI failing" "$out" \
  "$(pr 24) | .class == \"ci-failing\" and .checks.state == \"fail\" and .checks.complete and .checks.red == [\"test\"] and .ci_marker == null and .ci_rounds == 0"
check "a draft with comments to answer and pending checks still needs review" "$out" "$(pr 20) | .class == \"needs-review\" and .checks.state == \"pending\""
check "a Ready PR with failing checks stays Ready: Land waits on CI" "$out" "$(pr 21) | .class == \"ready\" and .checks.state == \"fail\""
out="$(run pr 24 --land on || true)"
check "pr reports CI failing as status does" "$out" '.class == "ci-failing" and .checks.red == ["test"]'
printf '%s' "$out" > "$TMP/ci-pr.json"
jq -n --slurpfile p "$TMP/ci-pr.json" '{worktrees: {keep: [], reclaim: []}, budget: {at_limit: false, open_prs: 1, max_open_prs: 6}, issues: [], pick: null, prs: $p, counts: {}}' > "$TMP/status.json"
check "next-action sends a CI-failing PR to Watch" "$(run next-action --from "$TMP/status.json" --picks 1)" \
  '.action == "watch" and (.reasons | index("PR #24 has failing checks")) != null and .finish == [24]'

out="$(DELEGATE_STATUS_POLL=0 run pr 24 --land off || true)"
check "with land off, a CI-failing PR is CI failing" "$out" '.class == "ci-failing"'
jq '.draft = false' "$FAKE_STATE/pull-24.json" > "$FAKE_STATE/pull-24.tmp" && mv "$FAKE_STATE/pull-24.tmp" "$FAKE_STATE/pull-24.json"
check "with land on, a non-draft PR is the human's: failing checks leave it idle" "$(run pr 24 --land on || true)" '.class == "idle" and .checks.state == "fail"'
check "with land off, a non-draft PR with failing checks is CI failing" "$(run pr 24 --land off || true)" '.class == "ci-failing"'
jq '.draft = true | .title = "[blocked] PR 24"' "$FAKE_STATE/pull-24.json" > "$FAKE_STATE/pull-24.tmp" && mv "$FAKE_STATE/pull-24.tmp" "$FAKE_STATE/pull-24.json"
check "a [blocked] PR waits on the human, red or not" "$(run pr 24 --land on || true)" '.class == "idle"'
jq '.title = "PR 24"' "$FAKE_STATE/pull-24.json" > "$FAKE_STATE/pull-24.tmp" && mv "$FAKE_STATE/pull-24.tmp" "$FAKE_STATE/pull-24.json"

ci_comment 'Re-ran the failed jobs of test. <!-- delegator ci-fix: h24 rerun --> <!-- delegator -->'
check "a re-run on the head does not stop a red result: it is the new reading" "$(run pr 24 --land on || true)" \
  '.class == "ci-failing" and .ci_marker == {"sha": "h24", "outcome": "rerun", "current": true} and .ci_rounds == 0'
ci_comment 'CI fix needs the human. <!-- delegator ci-fix: h24 failed --> <!-- delegator -->'
check "a failed round on the head leaves it idle, awaiting the human" "$(run pr 24 --land on || true)" \
  '.class == "idle" and .awaiting_review and .ci_marker == {"sha": "h24", "outcome": "failed", "current": true} and .ci_rounds == 1'
jq '.head.sha = "h24b"' "$FAKE_STATE/pull-24.json" > "$FAKE_STATE/pull-24.tmp" && mv "$FAKE_STATE/pull-24.tmp" "$FAKE_STATE/pull-24.json"
cp "$FAKE_STATE/check-runs-h21.json" "$FAKE_STATE/check-runs-h24b.json"
check "a new red head after a round is CI failing again" "$(run pr 24 --land on || true)" \
  '.class == "ci-failing" and .ci_marker.current == false and .ci_rounds == 1'
ci_comment 'Fixed test in h24b. <!-- delegator ci-fix: h23x fixed --> <!-- delegator -->'
check "after --max-ci-fixes rounds a red head waits on the human" "$(run pr 24 --land on || true)" '.class == "idle" and .ci_rounds == 2'
check "--max-ci-fixes raises the cap" "$(run pr 24 --land on --max-ci-fixes 3 || true)" '.class == "ci-failing"'
rc=0
run pr 24 --max-ci-fixes two > /dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then pass "--max-ci-fixes takes a whole number"; else fail "--max-ci-fixes takes a whole number (exit $rc)"; fi

use status
cp "$FAKE_STATE/check-runs-h21.json" "$FAKE_STATE/check-runs-h24.json"
ci_comment 'test fails on main too. <!-- delegator not-this-pr: check:test --> <!-- delegator -->'
check "a check a not-this-pr marker covers leaves the PR idle" "$(run pr 24 --land on || true)" '.class == "idle" and .checks.state == "fail" and .checks.red == []'

use status
cp "$FAKE_STATE/check-runs-h20.json" "$FAKE_STATE/check-runs-h24.json"
check "a red check with others pending is not CI failing yet" "$(run pr 24 --land on || true)" '.class == "idle" and (.checks.complete | not)'
check "no checks reported is not CI failing" "$(run pr 22 --land on || true)" '.checks.state == "none" and .class != "ci-failing"'

use status
cp "$FAKE_STATE/check-runs-h21.json" "$FAKE_STATE/check-runs-h24.json"
out="$(run rerun 24 --head h24 || true)"
check "rerun re-runs each failing Actions run on the head once" "$out" '.result == "rerun" and .runs == [9100]'
check_called "-X POST repos/acme/widgets/actions/runs/9100/rerun-failed-jobs" "rerun posts to the run's rerun-failed-jobs endpoint"
: > "$FAKE_STATE/calls.log"
check "rerun on a head the PR moved past is superseded" "$(run rerun 24 --head h24old || true)" '.result == "superseded" and .runs == []'
check_not_called "rerun-failed-jobs" "a superseded rerun re-runs nothing"
check "rerun with nothing red re-runs nothing" "$(run rerun 22 --head h22 || true)" '.result == "nothing"'

use status
DIGEST="$FAKE_STATE/digest.json"
run watch-digest --state "$DIGEST" --record > /dev/null || true
check "the digest records each PR's head check state" "$(cat "$DIGEST")" '.digest.prs["24"].checks == "none" and .digest.prs["21"].checks == "fail"'
cp "$FAKE_STATE/check-runs-h21.json" "$FAKE_STATE/check-runs-h24.json"
check "a CI result on an unchanged head is news to the digest" "$(run watch-digest --state "$DIGEST" || true)" \
  '.changed and .reasons == ["PR #24: checks fail"]'

# ---------------------------------------------------------------- one PR

# Review and Land read one PR: its class, and the bodies of what needs an
# answer, so the delegator can classify each request.
use status
out="$(run pr 20 --land on || true)"
check "pr reports the same class as status" "$out" '.number == 20 and .class == "needs-review"'
check "pr lists each comment needing an answer with its body" "$out" \
  '[.items[] | [.kind, .id]] == [["thread", 601], ["comment", 505], ["review", 701]]'
check "a thread item carries its thread id, path and line" "$out" \
  '.items[0] == {"kind": "thread", "id": 601, "thread": 600, "path": "src/import.ts", "line": 42, "login": "rich", "body": "Rename this please"}'
out="$(run pr 21 --land on || true)"
check "pr reports Ready, the head and the verified land marker" "$out" \
  '.class == "ready" and .head == "h21" and .isDraft == false and .land_marker.verified and .items == []'

# ---------------------------------------------------------------- writes

# The references' writes go through the script, never through GraphQL-backed
# gh commands. Each takes its text from a file, verbatim.
use claims
BODY="$FAKE_STATE/body.md"
printf '%s\n' 'Opened `#40` for this issue.' '@not-a-file' '<!-- delegator -->' > "$BODY"
out="$(run comment 12 --body-file "$BODY" || true)"
check "comment posts the file and reports the new comment" "$out" '.item == 12 and .result == "commented" and .id == 900 and (.url | endswith("#issuecomment-900"))'
check "the comment body is the file's text, a leading @ included" "$(jq '.[] | select(.id == 900)' "$FAKE_STATE/comments-12.json")" \
  '.body == "Opened `#40` for this issue.\n@not-a-file\n<!-- delegator -->"'
if run comment 12 > /dev/null 2>&1; then fail "comment without --body-file is a usage error"; else pass "comment without --body-file is a usage error"; fi

use status
BODY="$FAKE_STATE/body.md"
echo 'Renamed in abc123. <!-- delegator -->' > "$BODY"
out="$(run reply 20 600 --body-file "$BODY" || true)"
check "reply answers a thread by its first comment" "$out" '.result == "replied" and .id == 950'
check_called "-X POST repos/acme/widgets/pulls/20/comments/600/replies -F body=@$BODY" "reply posts to the thread's replies endpoint"

out="$(run pr-create --head delegated/12-fix-thing --title 'fix(web): thing (#12)' --body-file "$BODY" --draft || true)"
check "pr-create opens the PR and reports its number, URL and head" "$out" '.item == 99 and .result == "created" and .isDraft and .head == "h99"'
check_called "-f head=delegated/12-fix-thing -f base=main -f title=fix(web): thing (#12) -F body=@$BODY -F draft=true" "pr-create targets the default branch as a draft"
out="$(run pr-create --head delegated/12-fix-thing --title t --body-file "$BODY" --base release || true)"
check "pr-create opens a ready PR without --draft" "$out" '.isDraft == false'
check_called "-f base=release" "pr-create honours --base"
if run pr-create --title t --body-file "$BODY" > /dev/null 2>&1; then fail "pr-create without --head is a usage error"; else pass "pr-create without --head is a usage error"; fi

check "pr-edit rewrites the body" "$(run pr-edit 20 --body-file "$BODY" || true)" '.item == 20 and .result == "edited"'
check_called "-X PATCH repos/acme/widgets/pulls/20 -F body=@$BODY" "pr-edit patches the PR"

check "to-draft on a PR already a draft reports draft" "$(run to-draft 20 || true)" '.item == 20 and .result == "draft"'
check_not_called "pulls/20/ccr/convert_to_draft" "to-draft writes nothing to a PR already a draft: the proxy refuses that"
check "to-draft returns a PR to draft" "$(run to-draft 21 || true)" '.item == 21 and .result == "draft"'
check_called "-X POST repos/acme/widgets/pulls/21/ccr/convert_to_draft" "to-draft uses the /ccr/ route"
check_not_called "ready_for_review" "the script never marks a PR ready"
touch "$FAKE_STATE/ccr-404"
check "to-draft falls back to gh pr ready --undo where /ccr/ is absent" "$(run to-draft 21 || true)" '.result == "draft"'
check_called "pr ready --undo 21 -R acme/widgets" "the CLI fallback names the repository"

out="$(run merge 21 --sha h21 || true)"
check "merge squashes the verified head" "$out" '.item == 21 and .result == "merged" and .sha == "m1"'
check_called "-X PUT repos/acme/widgets/pulls/21/merge -f merge_method=squash -f sha=h21" "merge pins the head SHA, as --match-head-commit did"
if run merge 21 --sha h21old > /dev/null 2>&1; then
  fail "merge refuses a head that moved since it was verified"
else
  pass "merge refuses a head that moved since it was verified"
fi
if run merge 21 > /dev/null 2>&1; then fail "merge without --sha is a usage error"; else pass "merge without --sha is a usage error"; fi
check_not_called "commit_title" "merge leaves GitHub's squash subject alone for an unblocked title"

# A PR the Blocked step opened keeps its [blocked] title until something takes
# it off; the human's Ready click is the last word, so the squash subject never
# carries it into the default branch.
jq '.title = "[blocked] fix(web): thing (#12)"' "$FAKE_STATE/pull-21.json" > "$FAKE_STATE/p.tmp" && mv "$FAKE_STATE/p.tmp" "$FAKE_STATE/pull-21.json"
out="$(run merge 21 --sha h21 || true)"
check "merge squashes a PR whose title still says blocked" "$out" '.result == "merged"'
check_called "-f commit_title=fix(web): thing (#12) (#21)" "the squash subject drops the [blocked] prefix"
check "the merged PR's title drops the prefix" "$(cat "$FAKE_STATE/pull-21.json")" '.title == "fix(web): thing (#12)"'

# ---------------------------------------------------------------- checks

use status
cp "$FIXTURES/status/check-runs-passed.json" "$FAKE_STATE/check-runs-h20.json.next"
out="$(run checks 20 || true)"
check "checks reports pending runs and statuses on the PR head" "$out" \
  '.item == 20 and .head == "h20" and .state == "pending" and .pending == ["test"] and .failing == [] and .total == 3'
out="$(DELEGATE_STATUS_POLL=0 run checks 20 --wait 60 || true)"
check "checks --wait polls until nothing is pending" "$out" '.state == "pass"'
check "a re-run check counts by its latest run" "$out" '.failing == [] and .total == 3'
out="$(run checks 21 || true)"
check "a failing run or status fails the checks" "$out" '.state == "fail" and ([.failing[].name] | sort) == ["deploy", "test"]'
check "a failing run names its Actions run and its failure annotations" "$out" \
  '.failing[] | select(.name == "test") | .run == 9100 and .summary == "2 tests failed" and .annotations == [{"path": "src/import.test.ts", "line": 12, "message": "expected [] to equal [1]"}]'
check "a skipped run does not fail the checks" "$out" 'all(.failing[]; .name != "lint")'
check "a status counts by its latest report" "$out" '.failing[] | select(.name == "deploy") | .summary == "Deploy failed"'
check "no checks reported is none, not pass" "$(run checks 22 || true)" '.state == "none" and .total == 0'
: > "$FAKE_STATE/calls.log"
start=$(date +%s)
out="$(DELEGATE_STATUS_POLL=0 run checks 21 --wait 60 || true)"
if [ $(($(date +%s) - start)) -lt 5 ] && [ "$(printf '%s' "$out" | jq -r .state)" = fail ]; then
  pass "checks --wait stops at the first failure"
else
  fail "checks --wait stops at the first failure"
fi

# A bare `gh pr checks --wait` returned before any check had started, and
# read as green. checks pins the exact head SHA, waits through "no checks
# yet", and names every failing job with its log tail.
use status
cp "$FIXTURES/status/check-runs-passed.json" "$FAKE_STATE/check-runs-h20.json.next"
out="$(run checks 20 --head h20old || true)"
check "checks on a head the PR has moved past is superseded" "$out" \
  '.state == "superseded" and .head == "h20old" and .current_head == "h20" and (.complete | not)'
out="$(DELEGATE_STATUS_POLL=0 run checks 20 --head h20 --wait 60 || true)"
check "checks --head waits until the exact head's checks complete" "$out" '.state == "pass" and .complete and .head == "h20"'
out="$(run checks 22 --head h22 || true)"
check "no checks yet is none and not complete, never pass" "$out" '.state == "none" and (.complete | not)'
cp "$FIXTURES/status/check-runs-passed.json" "$FAKE_STATE/check-runs-h22.json.next"
: > "$FAKE_STATE/calls.log"
out="$(DELEGATE_STATUS_POLL=0 run checks 22 --head h22 --wait 60 || true)"
check "checks --wait keeps waiting while no check has reported" "$out" '.state == "pass" and .complete'
if [ "$(grep -c 'commits/h22/check-runs' "$FAKE_STATE/calls.log")" -ge 2 ]; then
  pass "checks --wait polled again after none"
else
  fail "checks --wait polled again after none"
fi
printf 'line %s\n' $(seq 1 100) > "$FAKE_STATE/job-log-811.txt"
out="$(run checks 21 --head h21 --table || true)"
first="$(printf '%s\n' "$out" | head -n 1)"
if [ "$first" = "PR #21 head h21: fail (1 pass, 2 fail, 0 pending)" ]; then pass "the table opens with the head and the tally"; else fail "the table opens with the head and the tally (got: $first)"; fi
if printf '%s\n' "$out" | grep -Fxq 'fail     test  2 tests failed  https://github.com/acme/widgets/actions/runs/9100/job/7'; then
  pass "the table names each failing check"
else
  fail "the table names each failing check"
fi
if printf '%s\n' "$out" | grep -Fxq 'src/import.test.ts:12 expected [] to equal [1]'; then pass "the table carries failure annotations"; else fail "the table carries failure annotations"; fi
tail_lines="$(printf '%s\n' "$out" | sed -n '/^--- test: last 60 log lines$/,$p' | tail -n +2)"
if [ "$(printf '%s\n' "$tail_lines" | wc -l | tr -d ' ')" -eq 60 ] && [ "$(printf '%s\n' "$tail_lines" | head -n 1)" = "line 41" ]; then
  pass "a failing Actions job's log is cut to its last 60 lines"
else
  fail "a failing Actions job's log is cut to its last 60 lines"
fi
rm "$FAKE_STATE/job-log-811.txt"
out="$(run checks 21 --head h21 --table || true)"
if printf '%s\n' "$out" | grep -Fq '(log unavailable: gh: blob host unreachable (HTTP 403))'; then
  pass "an unreachable log is reported in one line, not retried"
else
  fail "an unreachable log is reported in one line, not retried"
fi
out="$(run checks --ref h21 || true)"
check "checks --ref reads a branch or commit without a PR" "$out" '.item == null and .head == "h21" and .state == "fail"'

# Watch digest. Idle /loop passes cost almost as much as working ones; the
# digest tells a pass whether anything changed since the last full pass.
use status
DIGEST="$FAKE_STATE/digest.json"
out="$(run watch-digest --state "$DIGEST" || true)"
check "with no baseline the digest says changed" "$out" '.changed and .reasons == ["no baseline yet"] and .next_interval_minutes == 10'
out="$(run watch-digest --state "$DIGEST" --record || true)"
check "--record makes the current state the baseline" "$out" '.result == "recorded" and .next_interval_minutes == 10'
check "the baseline holds every delegated PR and eligible issue" "$(cat "$DIGEST")" \
  '(.digest.prs | keys) == ["20", "21", "22", "23", "24"] and (.digest.issues | has("31")) and .digest.prs["20"].comment == 505'
out="$(run watch-digest --state "$DIGEST" || true)"
check "an unchanged repository is idle, and the next pass backs off" "$out" '.changed == false and .idle_passes == 1 and .next_interval_minutes == 20'
out="$(run watch-digest --state "$DIGEST" || true)"
check "a second idle pass doubles the interval" "$out" '.idle_passes == 2 and .next_interval_minutes == 40'
out="$(run watch-digest --state "$DIGEST" || true)"
check "the interval is capped at 60 minutes" "$out" '.idle_passes == 3 and .next_interval_minutes == 60'
if grep -E -- '-X (POST|PATCH|DELETE)' "$FAKE_STATE/calls.log" > /dev/null; then fail "watch-digest writes nothing to GitHub"; else pass "watch-digest writes nothing to GitHub"; fi

jq '. + [{"id": 590, "body": "Claimed by delegator session `e5f6a7b8`.\n<!-- delegator claim: e5f6a7b8 -->", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}},
         {"id": 591, "body": "Renamed in abc. <!-- delegator -->", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}}]' \
  "$FAKE_STATE/comments-20.json" > "$FAKE_STATE/comments-20.tmp" && mv "$FAKE_STATE/comments-20.tmp" "$FAKE_STATE/comments-20.json"
out="$(run watch-digest --state "$DIGEST" || true)"
check "the delegator's own comments and claims are not news" "$out" '.changed == false'
jq '. + [{"id": 592, "body": "One more thing", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}}]' \
  "$FAKE_STATE/comments-20.json" > "$FAKE_STATE/comments-20.tmp" && mv "$FAKE_STATE/comments-20.tmp" "$FAKE_STATE/comments-20.json"
jq '.draft = false' "$FAKE_STATE/pull-23.json" > "$FAKE_STATE/pull-23.tmp" && mv "$FAKE_STATE/pull-23.tmp" "$FAKE_STATE/pull-23.json"
out="$(run watch-digest --state "$DIGEST" || true)"
check "a human comment and a Ready click are news" "$out" \
  '.changed and (.reasons | index("PR #20: new comment or review")) and (.reasons | index("PR #23: marked ready")) and .next_interval_minutes == 10'
check "a change leaves the baseline for the full pass to record" "$(cat "$DIGEST")" '.idle_passes == 4'
run watch-digest --state "$DIGEST" --record > /dev/null
out="$(RUN_NOW=$((NOW + 14400)) run watch-digest --state "$DIGEST" || true)"
check "a full pass is due once claim_ttl has passed since the last one" "$out" \
  '.changed and .reasons == ["full pass due: claim_ttl since the last one"]'
jq 'map(if .number == 31 then .comments = 3 else . end)' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
out="$(run watch-digest --state "$DIGEST" || true)"
check "a new comment on an eligible issue is news to a Run pass" "$out" '.reasons == ["issue #31 changed"]'
run watch-digest --state "$DIGEST" --record --prs-only > /dev/null
check "a --prs-only baseline carries no issues" "$(cat "$DIGEST")" '.digest.issues == {}'
check "a --prs-only pass after a --prs-only baseline is idle" "$(run watch-digest --state "$DIGEST" --prs-only || true)" '.changed == false'

# Hand-off and findings the PR did not cause, read with the PR.
use status
jq '. + [{"id": 595, "body": "<!-- delegator:handoff -->\n**Done:** tests green.\n<!-- delegator -->", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}},
         {"id": 596, "body": "`e2e` fails on main too.\n<!-- delegator not-this-pr: check:e2e -->\n<!-- delegator -->", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}}]' \
  "$FAKE_STATE/comments-20.json" > "$FAKE_STATE/comments-20.tmp" && mv "$FAKE_STATE/comments-20.tmp" "$FAKE_STATE/comments-20.json"
out="$(run pr 20 --land on || true)"
check "pr carries the latest hand-off comment" "$out" '.handoff.id == 595 and (.handoff.body | contains("**Done:** tests green."))'
check "pr lists the findings already reported as not this PR's" "$out" '.not_this_pr == ["check:e2e"]'
check "a hand-off comment needs no answer" "$out" 'all(.items[]; .id != 595 and .id != 596)'
check "status leaves hand-off bodies out" "$(run status --land on || true)" 'all(.prs[]; has("handoff") | not)'

# Follow-up issues are filed once.
use status
BODY="$FAKE_STATE/body.md"
echo 'Fails on main too.' > "$BODY"
out="$(run issue-create --title 'e2e fails on main' --body-file "$BODY" || true)"
check "issue-create files a follow-up issue" "$out" '.result == "created" and .item == 77'
check_called "-X POST repos/acme/widgets/issues -f title=e2e fails on main -F body=@$BODY -f labels[]=follow-up" "a follow-up issue carries the follow-up label"
jq '. + [{number: 70, title: "e2e fails on main", state: "open", labels: [{name: "follow-up"}], created_at: "2026-09-01T09:00:00Z", updated_at: "2026-09-01T09:00:00Z", body: "", html_url: "https://github.com/acme/widgets/issues/70"}]' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
: > "$FAKE_STATE/calls.log"
out="$(run issue-create --title 'e2e fails on main' --body-file "$BODY" || true)"
check "an open follow-up with the same title is reused" "$out" '.result == "exists" and .item == 70'
check_not_called "-X POST repos/acme/widgets/issues " "no duplicate follow-up is filed"

# Cost notes: one entry per session, summed into one line at the end.
use status
jq '.body = "## Summary\nCloses #14\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)"' "$FAKE_STATE/pull-20.json" > "$FAKE_STATE/pull-20.tmp" && mv "$FAKE_STATE/pull-20.tmp" "$FAKE_STATE/pull-20.json"
out="$(run cost-note 20 --tool-calls 57 || true)"
check "cost-note reports the PR's totals" "$out" '.result == "noted" and .sessions == 1 and .tool_calls == 57 and .handoffs == 0'
last="$(jq -r '.body | split("\n") | last' "$FAKE_STATE/pull-20.json")"
if [ "$last" = "Delegation cost: 1 session, 57 tool calls, 0 hand-offs. <!-- delegator:cost $OURS=57/0 -->" ]; then
  pass "the cost note is the body's last line"
else
  fail "the cost note is the body's last line (got: $last)"
fi
run cost-note 20 --tool-calls 64 --handoff > /dev/null
out="$(PATH="$FIXTURES/bin:$PATH" DELEGATE_STATUS_NOW="$NOW" "$STATUS" cost-note 20 --tool-calls 40 --repo acme/widgets --session "$OTHER" || true)"
check "a second session adds its entry; a session's own note is replaced, not added" "$out" '.sessions == 2 and .tool_calls == 104 and .handoffs == 1'
check "the body keeps one cost line" "$(jq '.body' "$FAKE_STATE/pull-20.json")" \
  '([split("\n")[] | select(contains("<!-- delegator:cost "))] | length) == 1 and endswith("Delegation cost: 2 sessions, 104 tool calls, 1 hand-off. <!-- delegator:cost '"$OURS"'=64/1 '"$OTHER"'=40/0 -->") and contains("Closes #14")'
if run cost-note 20 > /dev/null 2>&1; then fail "cost-note without --tool-calls is a usage error"; else pass "cost-note without --tool-calls is a usage error"; fi

printf '%s' '[{"number": 19, "merged_at": "2026-09-30T09:00:00Z", "head": {"ref": "delegated/9-a"}, "body": "x\n\nDelegation cost: 2 sessions, 100 tool calls, 1 hand-off. <!-- delegator:cost a=60/1 b=40/0 -->"},
  {"number": 18, "merged_at": null, "head": {"ref": "delegated/8-b"}, "body": "Delegation cost: 1 session, 9 tool calls, 0 hand-offs. <!-- delegator:cost a=9/0 -->"},
  {"number": 17, "merged_at": "2026-09-29T09:00:00Z", "head": {"ref": "feature/human"}, "body": "Delegation cost: 1 session, 9 tool calls, 0 hand-offs. <!-- delegator:cost a=9/0 -->"},
  {"number": 16, "merged_at": "2026-09-28T09:00:00Z", "head": {"ref": "delegated/6-c"}, "body": "Delegation cost: 1 session, 50 tool calls, 0 hand-offs. <!-- delegator:cost c=50/0 -->"},
  {"number": 15, "merged_at": "2026-09-27T09:00:00Z", "head": {"ref": "delegated/5-d"}, "body": "Older, before cost notes."}]' > "$FAKE_STATE/closed-prs.json"
out="$(run cost --limit 3 || true)"
check "cost sums the newest merged delegated PRs' notes" "$out" \
  '[.prs[].number] == [19, 16] and .measured == 2 and .unmeasured == [15] and .totals == {"sessions": 3, "tool_calls": 150, "handoffs": 1} and .mean.tool_calls == 75'

check "merged-sizes reads the newest merged PRs' sizes" "$(run merged-sizes || true)" \
  '.prs == [{"number": 19, "additions": 190, "deletions": 19, "changedFiles": 3}, {"number": 17, "additions": 170, "deletions": 17, "changedFiles": 3}]'

# ---------------------------------------------------------------- an open question wins

# A delegator question with no human reply after it waits on the human,
# whatever criteria the issue has: the delegator itself is waiting on the
# answer. Each case is one eligible issue and its comments.
CRITERIA_BODY='Fix it.\n\n## Acceptance criteria\n\n1. It works\n'
QUESTION='{"id": 1, "body": "**Question before delegation**\nA or B?\n<!-- delegator -->", "created_at": "2026-09-20T09:00:00Z", "updated_at": "2026-09-20T09:00:00Z", "user": {"login": "rich"}}'
DERIVED='{"id": 2, "body": "**Acceptance criteria (derived by the delegator; edit this comment to change them, then react 👍 to confirm)**\n1. It works\n<!-- delegator -->", "created_at": "2026-09-19T09:00:00Z", "updated_at": "2026-09-19T09:00:00Z", "user": {"login": "rich"}}'
reply_by() { # login, type, body -> a comment after the question
  jq -nc --arg l "$1" --arg t "$2" --arg b "$3" \
    '{id: 3, body: $b, created_at: "2026-09-21T09:00:00Z", updated_at: "2026-09-21T09:00:00Z", user: {login: $l, type: $t}}'
}
# question_case <n> <body> <comments json array> [confirmed]: writes issue <n>
# and its comments into the scenario; ids are prefixed with <n>.
question_case() {
  local n="$1"
  jq -n --argjson n "$n" --arg b "$(printf '%b' "$2")" \
    '{number: $n, title: "Issue \($n)", state: "open", labels: [{name: "agent-ready"}],
      created_at: "2026-09-01T09:00:00Z", updated_at: "2026-09-21T09:00:00Z", body: $b}' > "$FAKE_STATE/issue-$n.json"
  jq --argjson n "$n" 'map(.id = $n * 100 + .id)' <<< "$3" > "$FAKE_STATE/comments-$n.json"
  if [ "${4:-}" = confirmed ]; then
    echo '[{"content": "+1", "user": {"login": "rich"}}]' > "$FAKE_STATE/reactions-$((n * 100 + 2)).json"
  fi
}

use status
question_case 61 "$CRITERIA_BODY" "[$QUESTION]"
check "body criteria do not free an issue with an open question" "$(run issue 61 || true)" \
  '.state == "waiting-on-human" and .reason == "question-unanswered"'
question_case 62 'Fix it.' "[$DERIVED, $QUESTION]" confirmed
check "confirmed derived criteria do not free an issue with an open question" "$(run issue 62 || true)" \
  '.state == "waiting-on-human" and .reason == "question-unanswered"'
question_case 63 'Fix it.' "[$DERIVED, $QUESTION]"
check "an open question outranks unconfirmed derived criteria" "$(run issue 63 || true)" \
  '.state == "waiting-on-human" and .reason == "question-unanswered"'
question_case 64 'Fix it.' "[$QUESTION]"
check "an open question alone waits on the human" "$(run issue 64 || true)" \
  '.state == "waiting-on-human" and .reason == "question-unanswered"'
question_case 65 "$CRITERIA_BODY" "[$QUESTION, $(reply_by rich User 'A, please.')]"
check "a human reply after the question leaves the body criteria in force" "$(run issue 65 || true)" \
  '.state == "free" and .criteria == "body"'
question_case 66 'Fix it.' "[$QUESTION, $(reply_by github-actions[bot] Bot 'Preview deployed.')]"
check "a bot comment after the question is no answer" "$(run issue 66 || true)" \
  '.state == "waiting-on-human" and .reason == "question-unanswered"'
question_case 67 'Fix it.' "[$QUESTION, $(reply_by renovate Bot 'Dependency dashboard.')]"
check "a Bot-typed author after the question is no answer" "$(run issue 67 || true)" \
  '.state == "waiting-on-human" and .reason == "question-unanswered"'
question_case 68 'Fix it.' "[$QUESTION, $(reply_by rich User 'Still looking.\n<!-- delegator -->')]"
check "a delegator-marked comment after the question is no answer" "$(run issue 68 || true)" \
  '.state == "waiting-on-human" and .reason == "question-unanswered"'

# Pick's skip cache keeps an issue with an open question, and the human's
# reply moves its updatedAt, so the next pass re-reads it and frees it.
use status
question_case 61 "$CRITERIA_BODY" "[$QUESTION]"
jq --slurpfile i "$FAKE_STATE/issue-61.json" '. + $i' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
CACHE="$FAKE_STATE/pick-cache.json"
out="$(run status --cache "$CACHE")"
check "status skips an issue with body criteria and an open question" "$out" \
  "$(issue 61) | .state == \"waiting-on-human\" and .reason == \"question-unanswered\""
check "the open question is cached as a skip" "$(cat "$CACHE")" 'any(.[]; .number == 61 and .detail == "question-unanswered")'
jq --argjson r "$(reply_by rich User 'A, please.' | jq '.id = 6103')" '. + [$r]' "$FAKE_STATE/comments-61.json" > "$FAKE_STATE/c.tmp" && mv "$FAKE_STATE/c.tmp" "$FAKE_STATE/comments-61.json"
jq 'map(if .number == 61 then .updated_at = "2026-10-02T11:00:00Z" else . end)' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
: > "$FAKE_STATE/calls.log"
out="$(run status --cache "$CACHE")"
check_called "issues/61/comments" "the human's reply moves updatedAt, so the cached question is re-read"
check "an answered question frees the issue on the next pass" "$out" "$(issue 61) | .state == \"free\" and .criteria == \"body\""

# ---------------------------------------------------------------- blocked

# An issue that depends on an open issue or PR is blocked: Pick skips it until
# every blocker has closed or merged. Blockers come from GitHub's native
# "blocked by" dependencies and from the body: a `## Dependencies` section or
# `Blocked by #N` lines. Only the blockers still open are listed.
blocker() { # number, state, [pull_request json]
  jq -n --argjson n "$1" --arg s "$2" --argjson pr "${3:-null}" \
    '{number: $n, title: "Blocker \($n)", state: $s, labels: [], created_at: "2026-09-01T09:00:00Z", updated_at: "2026-09-01T09:00:00Z", body: ""}
     + (if $pr == null then {} else {pull_request: $pr} end)' > "$FAKE_STATE/issue-$1.json"
}
blockers() {
  blocker 80 open
  blocker 81 closed
  blocker 82 closed '{"merged_at": "2026-09-20T09:00:00Z"}'
  blocker 83 open '{"merged_at": null}'
}
CLAIM_OTHER='{"id": 5, "body": "Claimed by delegator session `'"$OTHER"'`.\n<!-- delegator claim: '"$OTHER"' -->", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}}'
CLAIM_OURS='{"id": 5, "body": "Claimed by delegator session `'"$OURS"'`.\n<!-- delegator claim: '"$OURS"' -->", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}}'

use status
blockers
question_case 71 'Fix it.\n\nBlocked by #80' '[]'
check "an open blocker blocks the issue" "$(run issue 71 || true)" '.state == "blocked" and .blocked_by == [80]'
question_case 72 'Fix it.\n\nBlocked by #81' '[]'
check "a closed blocker does not block" "$(run issue 72 || true)" '.state == "free" and .criteria == "none" and (has("blocked_by") | not)'
question_case 73 'Fix it.\n\nblocked by #80\nBLOCKED BY #81\n' '[]'
check "only the open blockers are listed" "$(run issue 73 || true)" '.state == "blocked" and .blocked_by == [80]'
question_case 74 'Fix it.\n\nBlocked by #82' '[]'
check "a merged PR does not block" "$(run issue 74 || true)" '.state == "free"'
question_case 75 'Fix it.\n\nBlocked by PR #83 and #80' '[]'
check "an open PR blocks, and one line may name several blockers" "$(run issue 75 || true)" '.state == "blocked" and .blocked_by == [80, 83]'
question_case 76 'Fix it.\n\n## Dependencies\n\n- #81\n- #83 (the API)\n\n## Notes\n\nSee #80 for history.\n' '[]'
check "a Dependencies section lists blockers, and a mention elsewhere does not" "$(run issue 76 || true)" '.state == "blocked" and .blocked_by == [83]'
question_case 77 'Fix it. Related to #80, see acme/other#80.' '[]'
check "an issue with neither source has no blockers" "$(run issue 77 || true)" '.state == "free" and (has("blocked_by") | not)'
question_case 78 'Fix it.' '[]'
jq -s '.' "$FAKE_STATE/issue-80.json" > "$FAKE_STATE/blocked-by-78.json"
check "a native blocked-by dependency blocks" "$(run issue 78 || true)" '.state == "blocked" and .blocked_by == [80]'
question_case 79 'Fix it.\n\nBlocked by #80' "[$CLAIM_OTHER]"
check "a live claim on a blocked issue still reads as claimed" "$(run issue 79 || true)" '.state == "claimed" and .holder == "'"$OTHER"'"'
question_case 69 'Fix it.\n\nBlocked by #80' "[$CLAIM_OURS]"
check "a held blocked issue names its blockers and no criteria" "$(run issue 69 || true)" '.state == "held" and .blocked_by == [80] and (has("criteria") | not)'
question_case 70 "$CRITERIA_BODY"'\nBlocked by #80' "[$QUESTION]"
check "blocked outranks an open question and body criteria" "$(run issue 70 || true)" '.state == "blocked" and (has("reason") | not)'
check_called "repos/acme/widgets/issues/70/dependencies/blocked_by" "native dependencies are read over REST"

use status
blockers
touch "$FAKE_STATE/deps-404"
question_case 71 'Fix it.\n\nBlocked by #80' '[]'
check "without the native API, the body still blocks" "$(run issue 71 || true)" '.state == "blocked" and .blocked_by == [80]'

# status: blocked is counted, skipped by Pick, and the native route is asked
# once per pass when it answers 404.
use status
blockers
touch "$FAKE_STATE/deps-404"
question_case 71 "$CRITERIA_BODY"'\nBlocked by #80' '[]'
question_case 72 "$CRITERIA_BODY"'\nBlocked by #83' '[]'
jq --slurpfile a "$FAKE_STATE/issue-71.json" --slurpfile b "$FAKE_STATE/issue-72.json" \
  '[$a[0] + {labels: [{name: "agent-ready"}, {name: "p1"}], created_at: "2026-08-01T00:00:00Z"}, $b[0]] + .' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
CACHE="$FAKE_STATE/pick-cache.json"
out="$(run status --cache "$CACHE")"
check "status classifies a blocked issue" "$out" "$(issue 71) | .state == \"blocked\" and .blocked_by == [80]"
check "Pick skips a blocked issue" "$out" '.pick.number == 31'
check "counts tallies blocked issues" "$out" '.counts.blocked == 2'
if [ "$(grep -c "dependencies/blocked_by" "$FAKE_STATE/calls.log")" -eq 1 ]; then
  pass "a 404 from the native route is asked once per pass"
else
  fail "a 404 from the native route is asked once per pass"
fi
check "a blocked issue is cached with its blockers" "$(cat "$CACHE")" \
  'any(.[]; .number == 71 and .reason == "blocked" and .blocked_by == [80])'

: > "$FAKE_STATE/calls.log"
out="$(run status --cache "$CACHE")"
check_not_called "issues/71/comments" "a blocked issue whose blockers have not moved is not re-read"
check "a cached blocked issue keeps its blockers" "$out" "$(issue 71) | .state == \"blocked\" and .blocked_by == [80] and .cached == true"

jq '.state = "closed" | .updated_at = "2026-10-02T11:30:00Z"' "$FAKE_STATE/issue-80.json" > "$FAKE_STATE/i.tmp" && mv "$FAKE_STATE/i.tmp" "$FAKE_STATE/issue-80.json"
: > "$FAKE_STATE/calls.log"
out="$(run status --cache "$CACHE")"
check_called "issues/71/comments" "a blocker closing re-checks the issue though its own updatedAt did not move"
check "the issue frees itself once its blocker closes" "$out" "$(issue 71) | .state == \"free\" and .criteria == \"body\""
check "a freed blocked issue is picked in its turn" "$out" '.pick.number == 71'

# Blocker cycles: issues whose blockers form a loop never free themselves.
# Status names each cycle once; its members stay blocked.
add_issue() { # n
  jq --slurpfile a "$FAKE_STATE/issue-$1.json" '. + $a' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
}
use status
question_case 85 'Fix it.\n\nBlocked by #86' '[]'
question_case 86 'Fix it.\n\n## Dependencies\n\n- #85\n' '[]'
question_case 87 'Fix it.\n\nBlocked by #85 and #86' '[]'
for n in 85 86 87; do add_issue "$n"; done
CACHE="$FAKE_STATE/pick-cache.json"
out="$(run status --cache "$CACHE")"
check "two issues blocking each other are named as a cycle" "$out" \
  "$(issue 85) | .state == \"blocked\" and .blocked_by == [86] and .cycle == [85, 86]"
check "each member of the cycle names it" "$out" "$(issue 86) | .cycle == [85, 86]"
check "an issue blocked by a cycle is plain blocked" "$out" "$(issue 87) | .state == \"blocked\" and (has(\"cycle\") | not)"
check "status lists each cycle once" "$out" '.cycles == [[85, 86]]'
out="$(run status --cache "$CACHE")"
check "a cycle is named from cached skips too" "$out" '.cycles == [[85, 86]] and ([.issues[] | select(.number == 85) | .cached] == [true])'
use status
question_case 85 'Fix it.\n\nBlocked by #86' '[]'
question_case 86 'Fix it.\n\nBlocked by #87' '[]'
question_case 87 'Fix it.\n\nBlocked by #85' '[]'
for n in 85 86 87; do add_issue "$n"; done
check "a longer loop is one cycle" "$(run status)" '.cycles == [[85, 86, 87]]'
use status
check "no blockers, no cycles" "$(run status)" '.cycles == []'

cycle_status='{"prs": [], "issues": [{"number": 85, "state": "blocked", "blocked_by": [86], "cycle": [85, 86]}, {"number": 86, "state": "blocked", "blocked_by": [85], "cycle": [85, 86]}, {"number": 1, "state": "blocked", "blocked_by": [2], "cycle": [1, 2, 3]}],
  "cycles": [[1, 2, 3], [85, 86]], "pick": null, "counts": {"blocked": 3},
  "budget": {"worktrees": 0, "max_worktrees": 1, "open_prs": 0, "max_open_prs": 6, "at_limit": false}}'
printf '%s' "$cycle_status" > "$TMP/status.json"
out="$(run next-action --from "$TMP/status.json")"
check "next-action carries the cycles" "$out" '.cycles == [[1, 2, 3], [85, 86]]'
check "an idle gate tells the human to break each cycle, once" "$out" \
  '.action == "idle" and (.reasons | index("issues #85 and #86 block each other: remove one of the links")) and (.reasons | index("issues #1, #2 and #3 block each other in a loop: remove one of the links"))'
check "next-action without cycles carries no cycles key" \
  "$(
    printf '%s' "$cycle_status" | jq '.cycles = []' > "$TMP/status.json"
    run next-action --from "$TMP/status.json"
  )" 'has("cycles") | not'

# ---------------------------------------------------------------- derived labels

# With --sync-labels, status recomputes needs-answer (waiting on the human)
# and blocked from the classification on every pass, and never reads either
# label to decide a state.
use status
blockers
question_case 71 'Fix it.\n\nBlocked by #80' '[]'
jq --slurpfile a "$FAKE_STATE/issue-71.json" '. + $a' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
# 31 is free but a human put both labels on it; 35 already carries
# needs-answer; 36 is another session's; 32 and 71 lack theirs.
jq 'map(if .number == 31 then .labels += [{name: "needs-answer"}, {name: "blocked"}]
        elif .number == 35 or .number == 36 then .labels += [{name: "needs-answer"}] else . end)' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
out="$(run status --sync-labels)"
check "the labels never decide state: a free issue carrying them stays free" "$out" "$(issue 31) | .state == \"free\""
check "a waiting issue without needs-answer gets it" "$out" '.labels_synced["needs-answer"].added == [32]'
check_called "-X POST repos/acme/widgets/issues/32/labels -f labels[]=needs-answer" "needs-answer is added over REST"
check_not_called "issues/35/labels" "an issue already labelled correctly is not written"
check_not_called "issues/36/labels" "another session's claimed issue is left alone"
check "a free issue loses needs-answer, even one a human added" "$out" '.labels_synced["needs-answer"].removed == [31]'
check_called "-X DELETE repos/acme/widgets/issues/31/labels/needs-answer" "needs-answer is removed over REST"
check "a blocked issue gets the blocked label and a free one loses it" "$out" \
  '.labels_synced.blocked == {"added": [71], "removed": [31]}'
check_not_called "-X POST repos/acme/widgets/issues/71/labels -f labels[]=needs-answer" "a blocked issue is not also asking the human"
if [ "$(grep -c -- "-X POST repos/acme/widgets/labels -f name=needs-answer" "$FAKE_STATE/calls.log")" -eq 1 ]; then
  pass "a missing needs-answer label is created once"
else
  fail "a missing needs-answer label is created once"
fi
check_called "-X POST repos/acme/widgets/labels -f name=blocked" "a missing blocked label is created"
: > "$FAKE_STATE/calls.log"
run status --sync-labels > /dev/null
check_not_called "-X POST repos/acme/widgets/labels " "a label that exists is not created again"

use status
out="$(run status --sync-labels --answer-label waiting-on-you --blocked-label on-hold)"
check "the label names are parameters" "$out" '.labels_synced | has("waiting-on-you") and has("on-hold")'
check_called "issues/32/labels -f labels[]=waiting-on-you" "--answer-label names the label written"

use status
check "status without --sync-labels reports no label sync" "$(run status)" 'has("labels_synced") | not'
if grep -E -- '-X (POST|PATCH|DELETE)' "$FAKE_STATE/calls.log" > /dev/null; then
  fail "status without --sync-labels writes nothing"
else
  pass "status without --sync-labels writes nothing"
fi

# The derived labels are the delegator's own writes, so the Watch digest
# ignores them: syncing them must not make the next pass look changed.
use status
DIGEST="$FAKE_STATE/digest.json"
run watch-digest --state "$DIGEST" --record > /dev/null
jq 'map(if .number == 32 then .labels += [{name: "needs-answer"}, {name: "blocked"}] else . end)' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
check "the digest ignores the derived labels" "$(run watch-digest --state "$DIGEST" || true)" '.changed == false'

# ---------------------------------------------------------------- awaiting review

# The delegator posts and pushes through the human's login, so GitHub never
# tells the human a delegated PR is ready for them again. A PR awaits review
# when nothing on it waits on the delegator: no session holds it, nothing
# needs an answer, it is not Ready for Land, and the human has not approved
# its current head.
use status
pr() { printf '.prs[] | select(.number == %s)' "$1"; }
out="$(run status --land on)"
check "an idle delegated PR awaits review" "$out" "$(pr 22) | .awaiting_review == true"
check "a PR with a comment to answer does not await review" "$out" "$(pr 20) | .awaiting_review == false"
check "a Ready PR waits on Land, not on review" "$out" "$(pr 21) | .awaiting_review == false"
check "a PR another session holds does not await review" "$out" "$(pr 23) | .awaiting_review == false"
check "a PR never reviewed has no review base" "$out" "$(pr 22) | .review_base == null"

echo '[{"id": 801, "state": "APPROVED", "commit_id": "h22", "body": "", "user": {"login": "rich", "type": "User"}}]' > "$FAKE_STATE/reviews-22.json"
check "a PR the human approved at its head does not await review" "$(run status --land on)" "$(pr 22) | .awaiting_review == false"
echo '[{"id": 801, "state": "APPROVED", "commit_id": "h21old", "body": "", "user": {"login": "rich", "type": "User"}},
       {"id": 802, "state": "COMMENTED", "commit_id": "bot1", "body": "LGTM", "user": {"login": "copilot[bot]", "type": "Bot"}}]' > "$FAKE_STATE/reviews-22.json"
out="$(run status --land on)"
check "a push after the approval makes the PR await review again" "$out" "$(pr 22) | .awaiting_review == true"
check "the review base is the head of the human's last review, not a bot's" "$out" "$(pr 22) | .review_base == \"h21old\""

use status
jq --argjson c "$CLAIM_OURS" '. + [$c | .id = 2205]' "$FAKE_STATE/comments-22.json" > "$FAKE_STATE/c.tmp" && mv "$FAKE_STATE/c.tmp" "$FAKE_STATE/comments-22.json"
check "a PR this session is working on does not await review" "$(run status --land on)" "$(pr 22) | .held and .awaiting_review == false"

# --sync-labels keeps <review_label> on exactly the PRs awaiting review.
use status
jq 'map(if .number == 20 or .number == 23 then .labels += [{name: "awaiting-review"}] else . end)' \
  "$FAKE_STATE/prs.json" > "$FAKE_STATE/prs.tmp" && mv "$FAKE_STATE/prs.tmp" "$FAKE_STATE/prs.json"
out="$(run status --land on --sync-labels)"
check "awaiting-review is added to PRs awaiting review and removed from the rest" "$out" \
  '.labels_synced["awaiting-review"] == {"added": [22, 24], "removed": [20]}'
check_called "-X POST repos/acme/widgets/issues/22/labels -f labels[]=awaiting-review" "the PR label is added over REST"
check_called "-X POST repos/acme/widgets/labels -f name=awaiting-review" "a missing awaiting-review label is created"
check_not_called "issues/23/labels" "another session's PR keeps its labels"
check_not_called "repos/acme/widgets/issues/25/labels" "a PR the delegator did not open is never labelled"
use status
check "--review-label names the PR label" "$(run status --land on --sync-labels --review-label ready-for-rich)" \
  '.labels_synced | has("ready-for-rich")'

# ---------------------------------------------------------------- review-status

# After a Review round, one line at the top of the PR body says the PR is
# ready again and links the changes since the human's last review.
use status
jq '.body = "## Summary\n\nFixes it.\n\nDelegation cost: 1 session. <!-- delegator:cost a=1/0 -->"' "$FAKE_STATE/pull-20.json" > "$FAKE_STATE/p.tmp" && mv "$FAKE_STATE/p.tmp" "$FAKE_STATE/pull-20.json"
jq 'map(if .id == 703 then .commit_id = "c19" else . end)' "$FAKE_STATE/reviews-20.json" > "$FAKE_STATE/r.tmp" && mv "$FAKE_STATE/r.tmp" "$FAKE_STATE/reviews-20.json"
out="$(run review-status 20 --addressed 4)"
check "review-status reports the round" "$out" '.item == 20 and .result == "noted" and .round == 1'
body="$(jq -r '.body' "$FAKE_STATE/pull-20.json")"
check "the status line opens the body and links the changes since the last review" "$(jq -n --arg b "$body" '$b')" \
  'split("\n")[0] == "**Ready for re-review (round 1):** addressed 4 comments in `h20`. [Changes since your last review](https://github.com/acme/widgets/compare/c19...h20) <!-- delegator:status round=1 -->"'
check "the rest of the body, cost line included, is kept" "$(jq -n --arg b "$body" '$b')" \
  'split("\n")[2:] | join("\n") == "## Summary\n\nFixes it.\n\nDelegation cost: 1 session. <!-- delegator:cost a=1/0 -->"'
run review-status 20 --addressed 1 > /dev/null
body="$(jq -r '.body' "$FAKE_STATE/pull-20.json")"
check "a second round replaces the line and counts up" "$(jq -n --arg b "$body" '$b')" \
  '(split("\n")[0] | startswith("**Ready for re-review (round 2):** addressed 1 comment in `h20`.")) and ([scan("delegator:status")] | length) == 1'

out="$(run review-status 22 --addressed 2)"
body="$(jq -r '.body' "$FAKE_STATE/pull-22.json")"
check "with no earlier review there is no compare link" "$(jq -n --arg b "$body" '$b')" \
  '. == "**Ready for re-review (round 1):** addressed 2 comments in `h22`. <!-- delegator:status round=1 -->"'
check "review-status leaves a title that is not blocked alone" "$(cat "$FAKE_STATE/pull-22.json")" '.title == "PR 22"'
check "review-status says it unblocked nothing" "$out" '.unblocked == false'

# A round that got this far passed the gate with no blocking finding left, so
# the PR is no longer blocked: the title stops saying it is.
jq '.title = "[blocked] fix(web): thing (#12)"' "$FAKE_STATE/pull-22.json" > "$FAKE_STATE/p.tmp" && mv "$FAKE_STATE/p.tmp" "$FAKE_STATE/pull-22.json"
out="$(run review-status 22 --addressed 1)"
check "review-status reports that it unblocked the title" "$out" '.unblocked == true'
check "review-status drops the [blocked] prefix from the title" "$(cat "$FAKE_STATE/pull-22.json")" '.title == "fix(web): thing (#12)"'
if run review-status 20 > /dev/null 2>&1; then fail "review-status without --addressed is a usage error"; else pass "review-status without --addressed is a usage error"; fi
# ---------------------------------------------------------------- promote-criteria

# Confirmed derived criteria are appended to the issue body, so they sit at
# the top of the issue; the human's text is kept and the comment stays.
use status
question_case 62 'Fix the import.\n\nIt is slow.' "[$DERIVED]" confirmed
out="$(run promote-criteria 62 6202)"
check "promote-criteria appends confirmed criteria to the body" "$out" '.item == 62 and .result == "promoted" and .comment == 6202'
check_called "-X PATCH repos/acme/widgets/issues/62 " "the body is written over REST"
body="$(jq -r '.body' "$FAKE_STATE/issue-62.json")"
check "the human's text is kept and the criteria follow it, tagged with their comment" "$(jq -n --arg b "$body" '$b')" \
  '. == "Fix the import.\n\nIt is slow.\n\n## Acceptance criteria\n\n1. It works\n\n<!-- delegator: criteria from comment 6202 -->"'
check "the issue then reads as criteria in the body" "$(run issue 62 || true)" '.state == "free" and .criteria == "body"'
check_not_called "-X DELETE repos/acme/widgets/issues/comments/6202" "the criteria comment stays"

# An explore-issue comment opens with the same criteria, then its findings
# after the delegator marker; only the criteria reach the body.
use status
EXPLORED='{"id": 2, "body": "**Acceptance criteria (derived by the delegator; edit this comment to change them, then react 👍 to confirm)**\n1. It works\n2. It is fast\n\n<!-- delegator explore -->\n\n**Checked**\n- the import is slow", "created_at": "2026-09-19T09:00:00Z", "updated_at": "2026-09-19T09:00:00Z", "user": {"login": "rich"}}'
question_case 66 'Fix the import.' "[$EXPLORED]" confirmed
out="$(run promote-criteria 66 6602)"
check "promote-criteria promotes an explore comment's criteria" "$out" '.result == "promoted" and .comment == 6602'
body="$(jq -r '.body' "$FAKE_STATE/issue-66.json")"
check "the findings after the marker stay on the comment, out of the body" "$(jq -n --arg b "$body" '$b')" \
  '. == "Fix the import.\n\n## Acceptance criteria\n\n1. It works\n2. It is fast\n\n<!-- delegator: criteria from comment 6602 -->"'

use status
question_case 61 "$CRITERIA_BODY" "[$DERIVED]" confirmed
out="$(run promote-criteria 61 6102)"
check "a body that already has criteria is left alone" "$out" '.result == "exists"'
check_not_called "-X PATCH" "nothing is written over existing criteria"

use status
question_case 63 'Fix it.' "[$DERIVED]"
status=0
run promote-criteria 63 6302 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "unconfirmed criteria are refused (exit 3)"; else fail "unconfirmed criteria are refused (exit 3, got $status)"; fi
check_not_called "-X PATCH" "unconfirmed criteria are never written to the body"

use status
question_case 62 'Fix it.' "[$DERIVED]" confirmed
question_case 64 'Fix it.' '[]'
status=0
run promote-criteria 64 6202 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "a criteria comment from another issue is refused"; else fail "a criteria comment from another issue is refused (got $status)"; fi
question_case 65 'Fix it.' "[$QUESTION]"
status=0
run promote-criteria 65 6501 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "a comment that is not derived criteria is refused"; else fail "a comment that is not derived criteria is refused (got $status)"; fi
check_not_called "-X PATCH" "a refused promotion writes nothing"

# ---------------------------------------------------------------- Pick skip cache

use status
CACHE="$FAKE_STATE/pick-cache.json"
run status --cache "$CACHE" > /dev/null
check "the cache records each skipped issue with its reason, but not unconfirmed criteria" "$(cat "$CACHE")" \
  '[.[] | [.number, .reason]] | sort == [[35, "waiting-on-human"], [36, "claimed"]]'

: > "$FAKE_STATE/calls.log"
out="$(run status --cache "$CACHE")"
check_called "issues/32/comments" "unconfirmed criteria are re-read every pass: a thumbs-up does not bump updatedAt"
check_not_called "issues/35/comments" "an unchanged unanswered question is not re-read"
check_not_called "issues/36/comments" "a recently claimed issue is not re-read"
check "a cached skip keeps its state" "$out" "$(issue 35) | .state == \"waiting-on-human\" and .cached == true"

jq 'map(if .number == 32 then .updated_at = "2026-10-02T11:59:00Z" else . end)' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
jq 'map(if .number == 35 then .updated_at = "2026-10-02T11:59:00Z" else . end)' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
: > "$FAKE_STATE/calls.log"
run status --cache "$CACHE" > /dev/null
check_called "issues/35/comments" "an issue updated since it was cached is re-read"

: > "$FAKE_STATE/calls.log"
RUN_NOW=$((NOW + 14401)) run status --cache "$CACHE" > /dev/null
check_called "issues/36/comments" "a claimed issue is re-read once claim_ttl has passed"

# ---------------------------------------------------------------- next-action
#
# The runner's zero-token gate: what one Run pass would do, in Watch's order.

use status
out="$(run next-action --max-worktrees 5 --max-open-prs 6 --land on)"
check "next-action reads GitHub like status and names Watch work first" "$out" \
  '.action == "watch" and (.reasons | index("PR #20 needs review")) != null'
check "next-action lists every reason, not only the first" "$out" \
  '(.reasons | index("PR #21 is marked ready")) != null'
check "next-action writes nothing to GitHub" "$(grep -c -- ' -X ' "$FAKE_STATE/calls.log" || true)" '. == 0'

from_status() { # json -> next-action --from on it
  printf '%s' "$1" > "$TMP/status.json"
  run next-action --from "$TMP/status.json"
}
budget_ok='{"worktrees": 0, "max_worktrees": 1, "open_prs": 1, "max_open_prs": 6, "at_limit": false}'
budget_full='{"worktrees": 1, "max_worktrees": 1, "open_prs": 1, "max_open_prs": 6, "at_limit": true}'

check "a conflicted PR is Watch work" \
  "$(from_status "{\"prs\": [{\"number\": 4, \"class\": \"conflicted\"}], \"pick\": null, \"budget\": $budget_ok, \"counts\": {}}")" \
  '.action == "watch" and .reasons == ["PR #4 has a merge conflict"]'
check "a Ready PR with nothing to review is Land work" \
  "$(from_status "{\"prs\": [{\"number\": 5, \"class\": \"ready\"}], \"pick\": {\"number\": 9}, \"budget\": $budget_ok, \"counts\": {}}")" \
  '.action == "land" and .reasons == ["PR #5 is marked ready", "issue #9 is eligible"]'
check "an eligible issue with budget left is Pick work" \
  "$(from_status "{\"prs\": [{\"number\": 6, \"class\": \"idle\"}], \"pick\": {\"number\": 9}, \"budget\": $budget_ok, \"counts\": {\"free\": 1}}")" \
  '.action == "pick" and .issue == 9'
check "an eligible issue over budget is idle, and says why" \
  "$(from_status "{\"prs\": [], \"pick\": {\"number\": 9}, \"budget\": $budget_full, \"counts\": {\"free\": 1}}")" \
  '.action == "idle" and (.reasons[0] | startswith("budget at limit"))'
check "claimed and idle PRs with no issue to pick are idle" \
  "$(from_status "{\"prs\": [{\"number\": 7, \"class\": \"claimed\", \"holder\": \"$OTHER\"}, {\"number\": 8, \"class\": \"idle\"}], \"pick\": null, \"budget\": $budget_ok, \"counts\": {\"waiting-on-human\": 2}}")" \
  ".action == \"idle\" and .reasons == [\"no eligible issue\", \"PR #7 is claimed by $OTHER\"] and .counts == {\"waiting-on-human\": 2}"
# --picks lists the issues a spawner may start chains for (delegate-fire).
picks_status='{"prs": [{"number": 4, "class": "ready"}, {"number": 5, "class": "claimed", "holder": "x"}, {"number": 6, "class": "needs-review"}],
  "issues": [{"number": 9, "state": "free"}, {"number": 10, "state": "ticketed"}, {"number": 11, "state": "held", "criteria": "c"},
             {"number": 12, "state": "waiting-on-human"}, {"number": 13, "state": "free"}, {"number": 14, "state": "free"}],
  "pick": {"number": 9}, "budget": {"worktrees": 0, "max_worktrees": 1, "open_prs": 3, "max_open_prs": 6, "at_limit": false}, "counts": {}}'
printf '%s' "$picks_status" > "$TMP/status.json"
check "--picks lists eligible issues in rank order, cut to the room under max_open_prs" \
  "$(run next-action --from "$TMP/status.json" --picks 10)" '[.picks[].number] == [9, 11, 13]'
check "--picks lists no more than asked" "$(run next-action --from "$TMP/status.json" --picks 2)" '[.picks[].number] == [9, 11]'
check "--picks lists the PRs a chain-less session would finish" \
  "$(run next-action --from "$TMP/status.json" --picks 2)" '.finish == [4, 6]'
check "--picks leaves the action as it was" "$(run next-action --from "$TMP/status.json" --picks 2)" '.action == "watch"'
printf '%s' "$picks_status" | jq '.budget += {login: "mallory", login_open_prs: 2, max_open_prs_per_login: 3}' > "$TMP/status-login.json"
check "--picks is cut to the room under max_open_prs_per_login too" \
  "$(run next-action --from "$TMP/status-login.json" --picks 10)" '[.picks[].number] == [9]'
printf '%s' "$picks_status" | jq '.budget += {login: "mallory", login_open_prs: 3, max_open_prs_per_login: 3, at_limit: true}' > "$TMP/status-login.json"
check "a login at max_open_prs_per_login has no picks" \
  "$(run next-action --from "$TMP/status-login.json" --picks 10)" '.picks == []'
check "a login at max_open_prs_per_login is idle and the reason names it" \
  "$(from_status '{"prs": [], "pick": {"number": 9}, "counts": {}, "budget": {"worktrees": 0, "max_worktrees": 1, "open_prs": 3, "max_open_prs": 6, "login": "mallory", "login_open_prs": 3, "max_open_prs_per_login": 3, "at_limit": true}}')" \
  '.action == "idle" and .reasons[0] == "budget at limit: 0/1 worktrees, 3/6 open PRs awaiting a first look, 3/3 of them opened by mallory"'
check "without --picks there are no picks" "$(run next-action --from "$TMP/status.json")" 'has("picks") | not'
printf '%s' "$picks_status" | jq '.budget.at_limit = true' > "$TMP/status.json"
check "--picks lists none at the budget limit" "$(run next-action --from "$TMP/status.json" --picks 5)" '.picks == []'

if run next-action --from "$TMP/missing.json" > /dev/null 2>&1; then
  fail "next-action --from a missing file is a usage error"
else
  pass "next-action --from a missing file is a usage error"
fi

# ---------------------------------------------------------------- next-action with a ticket
#
# A chain owns one ticket until it is complete (#37): with --ticket, or with a
# ticket marker of this chain in the status, next-action answers for that
# ticket alone and never picks another issue while it is open.

ticket_status() { # prs-json issues-json [budget] -> status json with an eligible issue #9
  printf '{"prs": %s, "issues": %s, "pick": {"number": 9}, "budget": %s, "counts": {}}' "$1" "$2" "${3:-$budget_ok}"
}
waiting31='[{"number": 31, "state": "waiting-on-human", "reason": "question-unanswered"}, {"number": 9, "state": "free"}]'
other_review='{"number": 20, "class": "needs-review"}'

check "a conflicted ticket PR is Watch work, and no other PR is" \
  "$(
    printf '%s' "$(ticket_status "[$other_review, {\"number\": 4, \"class\": \"conflicted\"}]" '[{"number": 31, "state": "delegated", "pr": 4}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  '.action == "watch" and .reasons == ["PR #4 has a merge conflict"] and .ticket == {"issue": 31, "pr": 4}'
check "a ticket PR another session holds is idle, and says who holds it" \
  "$(
    printf '%s' "$(ticket_status "[$other_review, {\"number\": 4, \"class\": \"claimed\", \"holder\": \"$OTHER\"}]" '[{"number": 31, "state": "delegated", "pr": 4}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  ".action == \"idle\" and .reasons == [\"PR #4 is claimed by $OTHER\"]"
check "a ticket issue another session holds is idle, and says who holds it" \
  "$(
    printf '%s' "$(ticket_status "[$other_review]" "[{\"number\": 31, \"state\": \"claimed\", \"holder\": \"$OTHER\"}, {\"number\": 9, \"state\": \"free\"}]")" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  ".action == \"idle\" and .reasons == [\"issue #31 is claimed by $OTHER\"] and .ticket == {\"issue\": 31, \"pr\": null}"
check "a ticket issue waiting on the human is idle: the chain waits on its ticket, never picks" \
  "$(
    printf '%s' "$(ticket_status "[$other_review]" "$waiting31")" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.action == "idle" and .reasons == ["waiting on ticket #31"]'
check "an idle ticket PR waits on its ticket" \
  "$(
    printf '%s' "$(ticket_status '[{"number": 4, "class": "idle"}]' '[{"number": 31, "state": "delegated", "pr": 4}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  '.action == "idle" and .reasons == ["waiting on ticket #31"]'
check "a ticket PR that needs review is Watch work" \
  "$(
    printf '%s' "$(ticket_status '[{"number": 4, "class": "needs-review"}]' '[{"number": 31, "state": "delegated", "pr": 4}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  '.action == "watch" and .reasons == ["PR #4 needs review"]'
check "a Ready ticket PR is Land work" \
  "$(
    printf '%s' "$(ticket_status "[$other_review, {\"number\": 4, \"class\": \"ready\"}]" '[{"number": 31, "state": "delegated", "pr": 4}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  '.action == "land" and .reasons == ["PR #4 is marked ready"]'
check "a ticket issue the human answered is resumed as Pick work on that issue" \
  "$(
    printf '%s' "$(ticket_status '[]' '[{"number": 31, "state": "free", "criteria": "body"}, {"number": 9, "state": "free"}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.action == "pick" and .issue == 31 and .reasons == ["ticket #31 can be resumed"]'
check "a held ticket issue with criteria is resumed" \
  "$(
    printf '%s' "$(ticket_status '[]' '[{"number": 31, "state": "held", "criteria": "confirmed"}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.action == "pick" and .issue == 31'
check "a resumable ticket over budget is idle, and says why" \
  "$(
    printf '%s' "$(ticket_status '[]' '[{"number": 31, "state": "free", "criteria": "body"}]' "$budget_full")" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.action == "idle" and (.reasons[0] | startswith("budget at limit"))'
check "a ticket whose issue gained its PR records the PR" \
  "$(
    printf '%s' "$(ticket_status '[{"number": 4, "class": "idle"}]' '[{"number": 31, "state": "delegated", "pr": 4}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.ticket == {"issue": 31, "pr": 4} and .action == "idle"'
check "a ticket whose PR merged or closed is complete, and the chain picks again" \
  "$(
    printf '%s' "$(ticket_status '[]' '[{"number": 31, "state": "free", "criteria": "body"}, {"number": 9, "state": "free"}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  '.ticket == null and .action == "pick" and .issue == 9'
check "a ticket whose issue left the label is released, and the chain picks again" \
  "$(
    printf '%s' "$(ticket_status '[]' '[{"number": 9, "state": "free"}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.ticket == null and .action == "pick"'
check "a PR-less ticket whose issue is blocked is complete: it was never startable" \
  "$(
    printf '%s' "$(ticket_status '[]' '[{"number": 31, "state": "blocked", "blocked_by": [3]}, {"number": 9, "state": "free"}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.ticket == null and .action == "pick" and .issue == 9'
check "a ticket with an open PR stays open whatever its issue reads" \
  "$(
    printf '%s' "$(ticket_status '[{"number": 4, "class": "idle"}]' '[{"number": 31, "state": "blocked", "blocked_by": [3]}, {"number": 9, "state": "free"}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  '.ticket == {"issue": 31, "pr": 4} and .action == "idle"'
check "next-action takes the ticket's id from its issue" \
  "$(
    printf '%s' "$(ticket_status '[{"number": 4, "class": "idle"}]' '[{"number": 31, "state": "delegated", "pr": 4, "ticket_id": 3190}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31 --pr 4
  )" \
  '.ticket == {"issue": 31, "pr": 4, "id": 3190}'
check "a PR-less ticket another chain now holds is complete for this chain" \
  "$(
    printf '%s' "$(ticket_status '[]' "[{\"number\": 31, \"state\": \"ticketed\", \"holder\": \"$OTHER\"}, {\"number\": 9, \"state\": \"free\"}]")" > "$TMP/status.json"
    run next-action --from "$TMP/status.json" --ticket 31
  )" \
  '.ticket == null and .action == "pick" and .issue == 9'
check "without a ticket, next-action carries no ticket key" \
  "$(
    printf '%s' "$(ticket_status '[]' '[{"number": 9, "state": "free"}]')" > "$TMP/status.json"
    run next-action --from "$TMP/status.json"
  )" \
  'has("ticket") | not'
check "a left-over marker of this chain with no PR is adopted as the ticket" \
  "$(
    printf '{"prs": [], "issues": %s, "pick": {"number": 9}, "budget": %s, "counts": {}, "ticket": {"issue": 31, "pr": null, "id": 3190}}' "$waiting31" "$budget_ok" > "$TMP/status.json"
    run next-action --from "$TMP/status.json"
  )" \
  '.action == "idle" and .reasons == ["waiting on ticket #31"] and .ticket == {"issue": 31, "pr": null, "id": 3190}'
for bad in "--ticket x" "--ticket 31 --pr x"; do
  status=0
  # shellcheck disable=SC2086
  run next-action --from "$TMP/status.json" $bad > /dev/null 2>&1 || status=$?
  if [ "$status" -eq 2 ]; then pass "next-action $bad is a usage error"; else fail "next-action $bad is a usage error (got $status)"; fi
done

# ---------------------------------------------------------------- ticket markers
#
# The ticket is also recorded on the issue, as a marker comment Pick honours
# whether or not the chain's lease slot is live: until its PR merges or
# closes, the human deletes it, or (with no PR) ticket_ttl passes without a
# renewal. Only a marker the delegator's own login posted counts.

# ticket_comment <id> <chain> <pr|none> <updated_at> [login]
ticket_comment() {
  jq -nc --argjson id "$1" --arg c "$2" --arg p "$3" --arg at "$4" --arg l "${5:-rich}" \
    '{id: $id, body: "Ticket held by delegator chain `\($c)` until its PR merges or closes.\n<!-- delegator ticket: \($c) pr=\($p) -->",
      created_at: $at, updated_at: $at, user: {login: $l}}'
}
on_issue() { # n, comment json objects -> appended to comments-n.json
  local n="$1"; shift
  [ -f "$FAKE_STATE/comments-$n.json" ] || echo '[]' > "$FAKE_STATE/comments-$n.json"
  jq -s '.[0] + .[1:]' "$FAKE_STATE/comments-$n.json" <(printf '%s\n' "$@") > "$FAKE_STATE/comments.tmp"
  mv "$FAKE_STATE/comments.tmp" "$FAKE_STATE/comments-$n.json"
}
T_LIVE=2026-10-02T06:00:00Z   # 6 hours old
T_LAPSED=2026-10-01T23:00:00Z # 13 hours old
T_ORPHAN=2026-10-02T07:00:00Z # 5 hours old: past the 4-hour claim_ttl of these tests
T_FRESH=2026-10-02T11:00:00Z  # 1 hour old
TICKET_TTL=43200
NEXT_CHAIN=f0e1d2c3
WORKER=0a0b0c0d

# A released claim of a delegator session, made at <at> and rewritten a
# minute later. Posted beside a marker made at <at>, it shows the chain
# worked the issue after setting its ticket, so the marker keeps ticket_ttl.
# released_claim <id> <made> [rewritten] [session]
released_claim() {
  jq -nc --argjson id "$1" --arg at "$2" --arg up "${3:-}" --arg s "${4:-$WORKER}" \
    '{id: $id, body: "Released by delegator session `\($s)`: waiting on the human.\n<!-- delegator claim-released: \($s) -->",
      created_at: $at, updated_at: (if $up == "" then ($at | fromdateiso8601 + 60 | todate) else $up end), user: {login: "rich"}}'
}
worked() { # n [at]
  on_issue "$1" "$(released_claim "$(($1 * 100 + 55))" "${2:-$T_LIVE}")"
}

use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LIVE")"
worked 31
out="$(run status)"
check "another chain's PR-less ticket marker makes the issue ticketed, with the chain" "$out" \
  "$(issue 31) | .state == \"ticketed\" and .holder == \"$OTHER\""
check "Pick skips an issue another chain holds as its ticket" "$out" '.pick.number != 31'
check "counts tallies ticketed issues" "$out" '.counts.ticketed == 1'
out="$(run status --chain "$OTHER")"
check "--chain names the chain whose markers are its own" "$out" \
  "$(issue 31) | .state == \"free\" and .ticket_id == 3190"
check "status names this chain's PR-less ticket" "$out" '.ticket == {"issue": 31, "pr": null, "id": 3190}'
out="$(run issue 31)"
check "issue reads a ticket marker as status does" "$out" ".state == \"ticketed\" and .holder == \"$OTHER\""
# Work step 1 passes --chain, so a hand-off session resumes its own PR-less
# ticket instead of reading it as another chain's (PR #53 review, B3).
out="$(run issue 31 --chain "$OTHER")"
check "issue --chain reads the chain's own ticket as free, with its ticket_id" "$out" \
  ".state == \"free\" and .ticket_id == 3190"

use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LIVE" mallory)"
check "a ticket marker posted by another login is ignored" "$(run status)" "$(issue 31) | .state == \"free\""
# A host with no user token (a GitHub Actions gate) names the delegator's
# login instead of asking GitHub whose token it holds.
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LIVE" mallory)" "$(released_claim 3155 "$T_LIVE" | jq -c '.user.login = "mallory"')"
check "DELEGATE_STATUS_LOGIN names the login whose markers count" \
  "$(DELEGATE_STATUS_LOGIN=mallory run status)" "$(issue 31) | .state == \"ticketed\" and .holder == \"$OTHER\""
check_not_called "api user" "DELEGATE_STATUS_LOGIN never asks GitHub for the token's user"

use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LAPSED")"
worked 31 "$T_LAPSED"
check "a PR-less ticket marker lapses ticket_ttl after its last renewal" "$(run status)" "$(issue 31) | .state == \"free\""
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LIVE")"
worked 31
check "a PR-less ticket marker exactly ticket_ttl old has lapsed" \
  "$(RUN_NOW=$(($(jq -n --arg t "$T_LIVE" '$t | fromdateiso8601') + TICKET_TTL)) run status)" "$(issue 31) | .state == \"free\""
check "a PR-less ticket marker one second short of ticket_ttl is live" \
  "$(RUN_NOW=$(($(jq -n --arg t "$T_LIVE" '$t | fromdateiso8601') + TICKET_TTL - 1)) run status)" "$(issue 31) | .state == \"ticketed\""
check "--ticket-ttl sets the lapse" "$(run status --ticket-ttl 3600)" "$(issue 31) | .state == \"free\""

use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" 25 "$T_LAPSED")"
check "a ticket marker whose PR is open is honoured past ticket_ttl" "$(run status)" "$(issue 31) | .state == \"ticketed\""
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" 55 "$T_LIVE")"
check "a ticket marker whose PR merged or closed is not honoured" "$(run status)" "$(issue 31) | .state == \"free\""

use status
on_issue 36 "$(ticket_comment 3690 "$NEXT_CHAIN" none "$T_LIVE")"
worked 36
check "a live claim still wins over a ticket marker" "$(run status)" "$(issue 36) | .state == \"claimed\" and .holder == \"$OTHER\""

# Derived labels come from comments and dependencies alone, so a ticketed
# issue gets them by the same rules as any other: the human sees every issue
# waiting on them, whichever chain holds it. Only a live claim is left to the
# session that holds it. 32 has derived criteria without the human's 👍, 35
# an unanswered question, 31 criteria in its body but a human-added
# needs-answer, 71 an open blocker.
use status
blockers
question_case 71 'Fix it.\n\nBlocked by #80' '[]'
jq --slurpfile a "$FAKE_STATE/issue-71.json" '. + $a' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
for n in 31 32 35 71; do
  on_issue "$n" "$(ticket_comment "$((n * 100 + 90))" "$OTHER" none "$T_LIVE")"
  worked "$n"
done
jq 'map(if .number == 31 then .labels += [{name: "needs-answer"}] else . end)' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
out="$(run status --sync-labels)"
check "a ticketed issue keeps the reason it waits on the human" "$out" \
  "$(issue 32) | .state == \"ticketed\" and .holder == \"$OTHER\" and .reason == \"criteria-unconfirmed\""
check "a ticketed issue keeps its open blockers" "$out" "$(issue 71) | .state == \"ticketed\" and .blocked_by == [80]"
check "--sync-labels puts needs-answer on ticketed issues waiting on the human" "$out" \
  '.labels_synced["needs-answer"].added == [32, 35]'
check_called "-X POST repos/acme/widgets/issues/32/labels -f labels[]=needs-answer" "a ticketed issue with unconfirmed criteria gets needs-answer"
check_called "-X POST repos/acme/widgets/issues/35/labels -f labels[]=needs-answer" "a ticketed issue with an unanswered question gets needs-answer"
check "--sync-labels removes needs-answer from a ticketed issue that waits on nothing" "$out" \
  '.labels_synced["needs-answer"].removed == [31]'
check "--sync-labels puts blocked on a ticketed blocked issue" "$out" '.labels_synced.blocked.added == [71]'
check "a ticketed issue is never picked, whatever its criteria" "$out" '.pick.number != 31 and .pick.number != 32'
check "Pick's cache never records a ticketed issue" "$(
  run status --cache "$FAKE_STATE/pick-cache.json" > /dev/null
  cat "$FAKE_STATE/pick-cache.json"
)" \
  'all(.[]; .number != 35)'

use status
on_issue 35 "$(ticket_comment 3590 "$OURS" none "$T_LIVE")"
worked 35
run status --cache "$FAKE_STATE/pick-cache.json" > /dev/null
: > "$FAKE_STATE/calls.log"
out="$(run status --cache "$FAKE_STATE/pick-cache.json")"
check_called "issues/35/comments" "an issue carrying this chain's ticket is re-read every pass, never cached"
check "this chain's ticket is named on every pass, cache or not" "$out" '.ticket == {"issue": 35, "pr": null, "id": 3590}'

# A ticket whose PR is open is recovered from the issue too: a chain that lost
# its run-state.json (a reclaimed web container) or its ticket.json (the
# runner) finds it again and never picks while the PR waits. Issue 14 is
# delegated, with PR #20 open.
use status
on_issue 14 "$(ticket_comment 1490 "$OURS" 20 "$T_LAPSED")"
out="$(run status)"
check "status names this chain's ticket whose PR is open, with the PR" "$out" '.ticket == {"issue": 14, "pr": 20, "id": 1490}'
check "an issue with this chain's ticket and an open PR is still delegated" "$out" "$(issue 14) | .state == \"delegated\" and .pr == 20 and .ticket_id == 1490"
out="$(run next-action)"
check "a chain that lost its ticket recovers it from the PR's issue and never picks" "$out" \
  '.action != "pick" and .ticket == {"issue": 14, "pr": 20, "id": 1490}'
use status
on_issue 14 "$(ticket_comment 1490 "$OURS" none "$T_LIVE")"
worked 14
check "this chain's PR-less marker on a delegated issue names the open PR" "$(run status)" '.ticket == {"issue": 14, "pr": 20, "id": 1490}'
use status
on_issue 14 "$(ticket_comment 1490 "$OTHER" 20 "$T_LIVE")"
out="$(run status)"
check "another chain's ticket on a delegated issue is not this chain's" "$out" '.ticket == null'
check "another chain's ticket leaves a delegated issue delegated" "$out" "$(issue 14) | .state == \"delegated\" and (has(\"ticket_id\") | not)"
use status
on_issue 14 "$(ticket_comment 1490 "$OURS" 20 "$T_LIVE" mallory)"
check "a forged marker on a delegated issue is no ticket" "$(run status)" '.ticket == null'

# ticket set
use status
out="$(run ticket set 31)"
check "ticket set records this chain's ticket on the issue" "$out" '.item == 31 and .result == "set" and .id == 900 and .chain == "'"$OURS"'" and .pr == null'
check "the ticket marker names the chain and no PR" "$(cat "$FAKE_STATE/comments-31.json")" \
  '.[0].body | endswith("<!-- delegator ticket: '"$OURS"' pr=none -->")'
check "this chain's own ticket leaves the issue free to it" "$(run status)" "$(issue 31) | .state == \"free\" and .ticket_id == 900"
: > "$FAKE_STATE/calls.log"
out="$(run ticket set 31 --pr 25)"
check "ticket set --pr records the PR on the same marker" "$out" '.result == "set" and .id == 900 and .pr == 25'
check_not_called "-X POST repos/acme/widgets/issues/31/comments" "ticket set reuses this chain's marker"
check "the marker now names the PR" "$(cat "$FAKE_STATE/comments-31.json")" \
  '(map(select(.body | contains("delegator ticket"))) | length) == 1 and (.[0].body | endswith("pr=25 -->"))'

use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LIVE")"
worked 31
status=0
out="$(run ticket set 31 2> /dev/null)" || status=$?
check "ticket set refuses an issue another chain holds as its ticket" "$out" '.result == "lost" and .holder == "'"$OTHER"'"'
if [ "$status" -eq 4 ]; then pass "a refused ticket set exits 4"; else fail "a refused ticket set exits 4 (got $status)"; fi
check_not_called "-X POST" "a refused ticket set posts nothing"

use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LAPSED")"
worked 31 "$T_LAPSED"
check "ticket set takes an issue whose other marker lapsed" "$(run ticket set 31)" '.result == "set" and .id == 900'
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LIVE" mallory)"
check "ticket set ignores a forged marker" "$(run ticket set 31)" '.result == "set"'

# Two chains set a ticket at once: the lower id keeps it, the other withdraws.
use status
{
  ticket_comment 890 "$OTHER" none "$T_LIVE"
  released_claim 891 "$T_LIVE"
} | jq -s '.' > "$FAKE_STATE/comments-31.json.next"
status=0
out="$(run ticket set 31 2> /dev/null)" || status=$?
check "a chain that loses the race for a ticket reports lost" "$out" '.result == "lost" and .holder == "'"$OTHER"'"'
if [ "$status" -eq 4 ]; then pass "losing the ticket race exits 4"; else fail "losing the ticket race exits 4 (got $status)"; fi
check_called "-X DELETE repos/acme/widgets/issues/comments/900" "the losing chain deletes its own marker"

# ticket renew and heartbeat
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LIVE")"
worked 31
out="$(run ticket renew 31 3190)"
check "ticket renew renews this chain's live marker" "$out" '.item == 31 and .result == "renewed" and .id == 3190'
check "the renewed marker carries the renewal time and keeps its marker line" "$(cat "$FAKE_STATE/comments-31.json")" \
  '.[0] | (.body | split("\n") | (.[0] | endswith("renewed 2026-10-02T12:00:00Z")) and .[1] == "<!-- delegator ticket: '"$OURS"' pr=none -->") and .updated_at == "2026-10-02T12:00:00Z"'

# A lapsed marker is gone, as a lapsed claim is: renewing it would revive an
# older id that outranks the chain that rightly took the issue since.
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LAPSED")"
worked 31 "$T_LAPSED"
status=0
out="$(run ticket renew 31 3190 2> /dev/null)" || status=$?
check "ticket renew refuses a marker past ticket_ttl" "$out" '.result == "lost" and .id == 3190'
if [ "$status" -eq 4 ]; then pass "renewing a lapsed ticket exits 4"; else fail "renewing a lapsed ticket exits 4 (got $status)"; fi
check_not_called "-X PATCH" "renewing a lapsed ticket writes nothing"

use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LIVE")" "$(ticket_comment 3191 "$OTHER" none "$T_LIVE")"
worked 31
status=0
out="$(run ticket renew 31 3190 2> /dev/null)" || status=$?
check "ticket renew refuses when another chain holds a newer ticket on the issue" "$out" '.result == "lost" and .holder == "'"$OTHER"'"'
if [ "$status" -eq 4 ]; then pass "renewing over another chain's ticket exits 4"; else fail "renewing over another chain's ticket exits 4 (got $status)"; fi
check_not_called "-X PATCH" "renewing over another chain's ticket writes nothing"

use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LAPSED")"
worked 31 "$T_LAPSED"
status=0
DELEGATE_STATUS_BEATS=2 DELEGATE_STATUS_POLL=0 run ticket heartbeat 31 3190 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 4 ]; then pass "ticket heartbeat exits 4 on a lapsed marker"; else fail "ticket heartbeat exits 4 on a lapsed marker (got $status)"; fi
check_not_called "-X PATCH" "a heartbeat on a lapsed ticket writes nothing"
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LIVE")" "$(ticket_comment 3191 "$OTHER" none "$T_LIVE")"
worked 31
status=0
DELEGATE_STATUS_BEATS=2 DELEGATE_STATUS_POLL=0 run ticket heartbeat 31 3190 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 4 ]; then pass "ticket heartbeat exits 4 when another chain holds a newer ticket"; else fail "ticket heartbeat exits 4 when another chain holds a newer ticket (got $status)"; fi
check_not_called "-X PATCH" "a heartbeat over another chain's ticket writes nothing"

use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LIVE")"
worked 31
out="$(DELEGATE_STATUS_BEATS=2 DELEGATE_STATUS_POLL=0 run ticket heartbeat 31 3190 --every 600 || true)"
check "ticket heartbeat renews a live marker on each beat" "$out" '.result == "renewed"'
if [ "$(grep -c -- "-X PATCH repos/acme/widgets/issues/comments/3190" "$FAKE_STATE/calls.log")" -eq 2 ]; then
  pass "ticket heartbeat renews once per beat"
else
  fail "ticket heartbeat renews once per beat"
fi
if run ticket heartbeat 31 3190 --every 50000 > /dev/null 2>&1; then
  fail "a ticket heartbeat slower than ticket_ttl is a usage error"
else
  pass "a ticket heartbeat slower than ticket_ttl is a usage error"
fi
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" 25 "$T_LAPSED")"
check "a ticket with an open PR renews past ticket_ttl" "$(run ticket renew 31 3190)" '.result == "renewed"'

# ticket release
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LIVE")"
worked 31
out="$(run ticket release 31 3190)"
check "ticket release deletes this chain's marker" "$out" '.item == 31 and .result == "released" and .id == 3190'
check "the released marker is gone" "$(cat "$FAKE_STATE/comments-31.json")" 'all(.[]; .id != 3190)'
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_LIVE")"
worked 31
status=0
run ticket release 31 3190 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "ticket release refuses another chain's marker"; else fail "ticket release refuses another chain's marker (got $status)"; fi
check_not_called "-X DELETE" "another chain's marker is never deleted"
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_LIVE")"
worked 31
status=0
run ticket release 32 3190 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "ticket release refuses a marker on another issue"; else fail "ticket release refuses a marker on another issue (got $status)"; fi

# An orphaned ticket: a marker its chain never worked under (delegate-fire
# reserved it for a session that never started) lapses after claim_ttl, not
# ticket_ttl. The 12-hour life starts only once a claim on the issue shows
# the chain worked it.
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_ORPHAN")"
out="$(run status)"
check "a marker with no claim after it lapses after claim_ttl" "$out" "$(issue 31) | .state == \"free\""
check "Pick takes an issue whose orphaned ticket lapsed" "$out" '.pick.number == 31'
check "status names the orphaned ticket that lapsed" "$out" \
  "$(issue 31) | .lapsed_ticket == {\"chain\": \"$OTHER\", \"why\": \"unworked\"}"
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_FRESH")"
out="$(run status)"
check "an unworked marker within claim_ttl still holds the issue" "$out" "$(issue 31) | .state == \"ticketed\" and .holder == \"$OTHER\""
check "a live ticket names no lapsed one" "$out" "$(issue 31) | has(\"lapsed_ticket\") | not"
# A claim released before the marker was posted is an earlier chain's work.
use status
on_issue 31 "$(released_claim 3150 2026-10-02T04:00:00Z)" "$(ticket_comment 3190 "$OTHER" none "$T_ORPHAN")"
check "a claim touched only before the marker does not make it worked" "$(run status)" "$(issue 31) | .state == \"free\""
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_ORPHAN")" "$(released_claim 3191 "$T_ORPHAN" | jq -c '.user.login = "mallory"')"
check "a claim another login posted does not make a marker worked" "$(run status)" "$(issue 31) | .state == \"free\""
# Work claims, then sets its ticket: the claim's release after the marker counts.
use status
on_issue 31 "$(released_claim 3150 2026-10-02T06:59:00Z 2026-10-02T07:20:00Z)" "$(ticket_comment 3190 "$OTHER" none "$T_ORPHAN")"
check "a claim made before the marker and released after it makes it worked" "$(run status)" "$(issue 31) | .state == \"ticketed\""
# A lapsed orphan stays lapsed when a later chain works the issue.
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_ORPHAN")" "$(released_claim 3191 "$T_FRESH")"
check "a claim made after an orphan lapsed does not revive it" "$(run status)" "$(issue 31) | .state == \"free\""
use status
on_issue 31 "$(ticket_comment 3190 "$OTHER" none "$T_ORPHAN")"
check "ticket set takes an issue whose orphaned ticket lapsed" "$(run ticket set 31)" '.result == "set" and .id == 900'
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_ORPHAN")"
status=0
out="$(run ticket renew 31 3190 2> /dev/null)" || status=$?
check "ticket renew refuses this chain's orphaned marker past claim_ttl" "$out" '.result == "lost" and .id == 3190'
if [ "$status" -eq 4 ]; then pass "renewing an orphaned ticket exits 4"; else fail "renewing an orphaned ticket exits 4 (got $status)"; fi
use status
on_issue 31 "$(ticket_comment 3190 "$OURS" none "$T_ORPHAN")"
check "ticket set takes this chain's own orphaned marker back" "$(run ticket set 31)" '.result == "set" and .id == 3190'
check "the marker taken back is live again" "$(run status)" "$(issue 31) | .state == \"free\" and .ticket_id == 3190"

# The human unblocks a ticketed issue: a 👍 on its derived criteria, or a
# reply to its question, after the chain's last renewal of its marker. A
# reaction moves neither updatedAt nor an issue event, and a waiting web
# session sleeps for hours, so the marker lapses there and then, and the
# issue reads free for any chain to pick. Here the marker was posted and
# last renewed at 06:00, and the chain worked the issue (a released claim).
T_VOTE=2026-10-02T09:00:00Z
vote() { # n at -> the human's 👍 on the derived criteria (id n*100+2) at <at>
  jq -nc --arg at "$2" '[{content: "+1", user: {login: "rich"}, created_at: $at}]' > "$FAKE_STATE/reactions-$(($1 * 100 + 2)).json"
}
late_reply() { # a human reply at <at>
  reply_by rich User 'B, please.' | jq -c --arg at "$1" '.created_at = $at | .updated_at = $at'
}
wake_case() { # n comments [chain]
  question_case "$1" 'Fix it.' "$2"
  on_issue "$1" "$(ticket_comment "$(($1 * 100 + 90))" "${3:-$OTHER}" none "$T_LIVE")"
  worked "$1"
  jq --slurpfile a "$FAKE_STATE/issue-$1.json" '. + $a' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
}

use status
wake_case 91 "[$DERIVED]"
vote 91 "$T_VOTE"
out="$(run issue 91)"
check "a 👍 on a ticketed issue's criteria after the marker's last renewal frees the issue" "$out" \
  '.state == "free" and .criteria == "confirmed"'
check "the issue names the ticket the human's answer released" "$out" \
  ".lapsed_ticket == {\"chain\": \"$OTHER\", \"why\": \"answered\"}"
out="$(run next-action --max-worktrees 5 --max-open-prs 20 --picks 10)"
check "the gate lists an issue whose ticket the human's 👍 released" "$out" 'any(.picks[]; .number == 91)'

use status
wake_case 91 "[$DERIVED]"
vote 91 2026-10-02T05:00:00Z
check "a 👍 the chain already saw keeps its ticket" "$(run issue 91)" ".state == \"ticketed\" and .holder == \"$OTHER\""
use status
wake_case 91 "[$DERIVED]"
check "derived criteria without a 👍 keep the ticket" "$(run issue 91)" \
  ".state == \"ticketed\" and .reason == \"criteria-unconfirmed\" and (has(\"lapsed_ticket\") | not)"
use status
wake_case 91 "[$DERIVED]"
echo '[{"content": "+1", "user": {"login": "someone-else"}, "created_at": "2026-10-02T09:00:00Z"}]' > "$FAKE_STATE/reactions-9102.json"
check "a 👍 from another login keeps the ticket" "$(run issue 91)" ".state == \"ticketed\""

use status
wake_case 92 "[$QUESTION, $(late_reply 2026-10-02T09:00:00Z)]"
out="$(run issue 92)"
check "a human reply to a ticketed issue's question after the last renewal frees it" "$out" \
  ".state == \"free\" and .criteria == \"none\" and .lapsed_ticket.why == \"answered\""
use status
wake_case 92 "[$QUESTION, $(reply_by rich User 'Not this.' | jq -c '.user.login = "copilot[bot]" | .user.type = "Bot" | .created_at = "2026-10-02T09:00:00Z"')]"
check "a bot's reply keeps the ticket" "$(run issue 92)" ".state == \"ticketed\" and .reason == \"question-unanswered\""
use status
wake_case 92 "[$DERIVED, $QUESTION, $(late_reply 2026-10-02T09:00:00Z)]"
check "a reply does not free an issue whose derived criteria still wait on a 👍" "$(run issue 92)" \
  ".state == \"ticketed\" and .reason == \"criteria-unconfirmed\""

# A reservation is not a wait: a fresh marker on an issue the human already
# confirmed is the new chain's, and holds until its session claims.
use status
question_case 93 'Fix it.' "[$DERIVED]"
vote 93 "$T_VOTE"
on_issue 93 "$(ticket_comment 9390 "$OTHER" none "$T_FRESH")"
check "a reserved, unworked marker on a confirmed issue holds it" "$(run issue 93)" ".state == \"ticketed\""

# Sticky: the owner's renewal is refused, and a later chain's claim on the
# issue never revives the old marker.
use status
wake_case 91 "[$DERIVED]" "$OURS"
vote 91 "$T_VOTE"
status=0
out="$(run ticket renew 91 9190 2> /dev/null)" || status=$?
check "the owner's renewal of a ticket the human answered is refused" "$out" '.result == "lost" and .id == 9190'
if [ "$status" -eq 4 ]; then pass "renewing an answered ticket exits 4, so a waiting heartbeat wakes"; else fail "renewing an answered ticket exits 4 (got $status)"; fi
check_not_called "-X PATCH" "an answered ticket is not renewed"
use status
wake_case 91 "[$DERIVED]"
vote 91 "$T_VOTE"
check "another chain sets a ticket over one the human answered" "$(run ticket set 91 --chain "$NEXT_CHAIN")" '.result == "set" and .id == 900'
on_issue 91 "$(released_claim 9156 2026-10-02T11:30:00Z)"
out="$(run issue 91 --chain "$NEXT_CHAIN")"
check "the new chain holds the issue" "$out" '.state == "free" and .ticket_id == 900'
check "the answered marker stays lapsed once a later chain works the issue" "$(run issue 91 --chain "$OTHER")" \
  ".state == \"ticketed\" and .holder == \"$NEXT_CHAIN\""
# The owner that wakes first takes its ticket back: Work claims, then sets it.
use status
wake_case 91 "[$DERIVED]" "$OURS"
vote 91 "$T_VOTE"
check "the owner takes back a ticket the human answered" "$(run ticket set 91)" '.result == "set" and .id == 9190'
check "the ticket taken back is live" "$(run issue 91)" '.state == "free" and .ticket_id == 9190'

# The Watch digest sees a 👍 without a full pass. Only issues carrying the
# answer label are read, one comment list each: the rollup GitHub puts on
# every listed comment holds the 👍 count, so no reactions call is made.
use status
jq 'map(if .number == 32 then .labels += [{name: "needs-answer"}] else . end)' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
jq 'map(.reactions = {"+1": 0})' "$FAKE_STATE/comments-32.json" > "$FAKE_STATE/c.tmp" && mv "$FAKE_STATE/c.tmp" "$FAKE_STATE/comments-32.json"
DIGEST="$FAKE_STATE/digest.json"
run watch-digest --state "$DIGEST" --record > /dev/null
check "the baseline holds the 👍 count of a waiting issue's criteria" "$(cat "$DIGEST")" '.digest.issues["32"].votes == 0'
check "the baseline reads no comments of an issue not waiting on the human" "$(cat "$DIGEST")" '.digest.issues["31"] | has("votes") | not'
check_not_called "issues/31/comments" "the digest reads no comments of an issue without the answer label"
check_not_called "reactions" "the digest makes no reactions call"
check "an unchanged waiting issue is not news" "$(run watch-digest --state "$DIGEST" || true)" '.changed == false'
jq 'map(.reactions = {"+1": 1})' "$FAKE_STATE/comments-32.json" > "$FAKE_STATE/c.tmp" && mv "$FAKE_STATE/c.tmp" "$FAKE_STATE/comments-32.json"
out="$(run watch-digest --state "$DIGEST" || true)"
check "a 👍 on a waiting issue's criteria is news, naming the issue" "$out" \
  '.changed and .reasons == ["issue #32: new 👍 on its derived criteria"]'
run watch-digest --state "$DIGEST" --record > /dev/null
jq 'map(.reactions = {"+1": 0})' "$FAKE_STATE/comments-32.json" > "$FAKE_STATE/c.tmp" && mv "$FAKE_STATE/c.tmp" "$FAKE_STATE/comments-32.json"
check "a 👍 taken back is not news" "$(run watch-digest --state "$DIGEST" || true)" '.changed == false'
# A label the full pass adds after recording is not news on its own.
use status
DIGEST="$FAKE_STATE/digest.json"
run watch-digest --state "$DIGEST" --record > /dev/null
jq 'map(if .number == 32 then .labels += [{name: "needs-answer"}] else . end)' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
jq 'map(.reactions = {"+1": 0})' "$FAKE_STATE/comments-32.json" > "$FAKE_STATE/c.tmp" && mv "$FAKE_STATE/c.tmp" "$FAKE_STATE/comments-32.json"
check "an issue newly waiting on the human is not news" "$(run watch-digest --state "$DIGEST" || true)" '.changed == false'
# A human reply moves the comment count, which the digest already compares.
jq 'map(if .number == 32 then .comments = 2 else . end)' "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
check "a reply on a waiting issue is news, naming the issue" "$(run watch-digest --state "$DIGEST" || true)" \
  '.changed and .reasons == ["issue #32 changed"]'

# usage
use status
for args in "ticket" "ticket bogus 31" "ticket set" "ticket set x" "ticket renew 31" "ticket release 31" "ticket set 31 --pr x" "ticket set 31 --chain x-->" "status --ticket-ttl x"; do
  status=0
  # shellcheck disable=SC2086
  run $args > /dev/null 2>&1 || status=$?
  if [ "$status" -eq 2 ]; then pass "'$args' is a usage error"; else fail "'$args' is a usage error (got $status)"; fi
done

# ---------------------------------------------------------------- lease
#
# The chain lease: max_chains slots, each one claim comment on the tracking
# issue (the lowest-numbered open issue labelled delegator-lease). The first
# max_chains live claims by comment id hold the slots, so the claim TTL,
# renewal and heartbeat work as they do on an item.
NEXT=c9d0e1f2
run_as() { # session, args -> run as that session
  local who="$1"; shift
  PATH="$FIXTURES/bin:$PATH" DELEGATE_STATUS_NOW="${RUN_NOW:-$NOW}" "$STATUS" "$@" \
    --repo acme/widgets --claim-ttl 14400 --session "$who"
}
# slot_comment <id> <session> <updated_at> -> one claim comment
slot_comment() {
  jq -nc --argjson id "$1" --arg s "$2" --arg at "$3" \
    '{id: $id, body: "Claimed by delegator session `\($s)` until released, or 4 hours without a heartbeat.\n<!-- delegator claim: \($s) -->",
      created_at: $at, updated_at: $at, user: {login: "rich"}}'
}
slots() { # comment json objects -> comments-90.json
  jq -s '.' <<< "$*" > "$FAKE_STATE/comments-90.json"
}
LIVE_AT=2026-10-02T11:00:00Z
LAPSED_AT=2026-10-02T06:00:00Z

use lease
out="$(run lease take || true)"
check "lease take: a free slot is won" "$out" '.lease == 90 and .result == "won" and .id == 900 and .slot == 1 and .slots == 1'
check_called "-X POST repos/acme/widgets/issues/90/comments" "lease take posts a claim on the tracking issue"
check_called "repos/acme/widgets/issues?state=open&per_page=100&labels=delegator-lease" "lease finds the tracking issue by its label"
check_not_called "issues/90/labels" "lease take adds no progress label"
check "lease take: the slot is an ordinary claim comment" "$(cat "$FAKE_STATE/comments-90.json")" \
  '.[0].body | endswith("<!-- delegator claim: '"$OURS"' -->")'

use lease
slots "$(slot_comment 300 "$OURS" "$LIVE_AT")"
out="$(run lease take || true)"
check "lease take: a slot this session holds is reused" "$out" '.result == "won" and .id == 300'
check_not_called "-X POST" "reusing a held slot posts nothing"

# full: every slot held by a live chain
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")"
status=0
out="$(run lease take 2> "$FAKE_STATE/stderr")" || status=$?
check "lease take: all slots held is full, with the holders" "$out" '.result == "full" and .holders == ["'"$OTHER"'"] and .slots == 1'
if [ "$status" -eq 5 ]; then pass "lease take: all slots held exits 5"; else fail "lease take: all slots held exits 5 (got $status)"; fi
check_not_called "-X POST" "a full lease posts nothing"

use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")"
out="$(run lease take --max-chains 2 || true)"
check "lease take: max_chains 2 leaves a second slot" "$out" '.result == "won" and .slot == 2 and .slots == 2'

use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")" "$(slot_comment 101 "$NEXT" "$LIVE_AT")"
status=0
out="$(run lease take --max-chains 2 2> /dev/null)" || status=$?
check "lease take: two live chains fill two slots" "$out" '.result == "full" and .holders == ["'"$OTHER"'", "'"$NEXT"'"]'
if [ "$status" -eq 5 ]; then pass "lease take: a full lease of two exits 5"; else fail "lease take: a full lease of two exits 5 (got $status)"; fi

# lapsed: a slot whose heartbeat lapsed past claim_ttl is free
use lease
slots "$(slot_comment 100 "$OTHER" "$LAPSED_AT")"
out="$(run lease take || true)"
check "lease take: a slot lapsed past claim_ttl can be taken" "$out" '.result == "won" and .id == 900 and .slot == 1'
check_not_called "comments/100" "the lapsed slot's comment is not touched"
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")"
out="$(RUN_NOW=$((NOW + 10800)) run lease take || true)"
check "lease take: a slot exactly claim_ttl old is lapsed" "$out" '.result == "won"'

# swept: lease take deletes a claim that lapsed a whole claim_ttl ago (two
# claim_ttl without a heartbeat). Renewal never revives a lapsed claim, so it
# can never hold a slot again; the extra claim_ttl covers a renew whose read
# came just before the lapse. Nothing else on the tracking issue is touched.
SWEPT_AT=2026-10-02T03:00:00Z
use lease
slots "$(slot_comment 100 "$OTHER" "$SWEPT_AT")" "$(slot_comment 101 "$OURS" "$SWEPT_AT")" \
  "$(slot_comment 102 "$NEXT" "$LAPSED_AT")" \
  '{"id": 103, "body": "A note from Rich.", "created_at": "2026-09-01T00:00:00Z", "updated_at": "2026-09-01T00:00:00Z", "user": {"login": "rich"}}'
out="$(run lease take || true)"
check "lease take: a free slot is won while sweeping" "$out" '.result == "won" and .id == 900'
check_called "-X DELETE repos/acme/widgets/issues/comments/100" "lease take sweeps another chain's long-lapsed claim"
check_called "-X DELETE repos/acme/widgets/issues/comments/101" "lease take sweeps this session's own long-lapsed claim"
check_not_called "comments/102" "a claim lapsed less than claim_ttl ago is kept"
check "the sweep keeps the recent claim, the note and the new slot" "$(cat "$FAKE_STATE/comments-90.json")" 'map(.id) == [102, 103, 900]'
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")"
out="$(RUN_NOW=$((NOW + 25200)) run lease take || true)"
check "lease take: a claim exactly two claim_ttl old is swept" "$out" '.result == "won"'
check_called "-X DELETE repos/acme/widgets/issues/comments/100" "a claim exactly two claim_ttl old is deleted"
# A claim another chain swept first answers 404; the sweep carries on.
use lease
slots "$(slot_comment 100 "$OTHER" "$SWEPT_AT")"
echo '[]' > "$FAKE_STATE/comments-90.json.next"
out="$(run lease take || true)"
check "lease take: a claim already swept by another chain is no failure" "$out" '.result == "won"'

# paged: a list longer than one page is read page by page, without
# --paginate, so a slot on the second page of the tracking issue is found.
use lease
jq -n '[range(1; 101) | {id: ., body: "Comment \(.)", created_at: "2026-10-01T00:00:00Z", updated_at: "2026-10-01T00:00:00Z", user: {login: "rich"}}]' \
  > "$FAKE_STATE/comments-90.json"
slot_comment 300 "$OURS" "$LIVE_AT" | jq -s '.' > "$FAKE_STATE/comments-90.json.page2"
out="$(run lease take || true)"
check "lease take: a slot on the second page is reused" "$out" '.result == "won" and .id == 300'
check_called "api repos/acme/widgets/issues/90/comments?per_page=100&page=2" "a full first page is followed by the second"
check_not_called "page=3" "a short page is the last"
check_not_called "--paginate" "lists are paged by hand, not with --paginate"
check_not_called "-X POST" "a slot found on the second page posts nothing"

# race: two chains take the last slot at once; the lower id keeps it
use lease
slot_comment 100 "$OTHER" "$LIVE_AT" | jq -s '.' > "$FAKE_STATE/comments-90.json.next"
status=0
out="$(run lease take 2> /dev/null)" || status=$?
check "lease take: a chain that loses the race for the last slot is full" "$out" '.result == "full" and .holders == ["'"$OTHER"'"]'
if [ "$status" -eq 5 ]; then pass "lease take: losing the race exits 5"; else fail "lease take: losing the race exits 5 (got $status)"; fi
check_called "-X DELETE repos/acme/widgets/issues/comments/900" "the losing chain deletes its own claim"

# renew and heartbeat
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")" "$(slot_comment 300 "$OURS" "$LIVE_AT")"
out="$(run lease renew 300 --max-chains 2 || true)"
check "lease renew: the second of two slots renews" "$out" '.lease == 90 and .result == "renewed" and .id == 300'
check "lease renew: the slot's first line carries the renewal time" "$(cat "$FAKE_STATE/comments-90.json")" \
  '.[] | select(.id == 300) | .body | split("\n")[0] | endswith("renewed 2026-10-02T12:00:00Z")'
out="$(run lease renew 300 || true)"
check "lease renew: a claim beyond max_chains holds no slot" "$out" '.result == "lost"'
use lease
slots "$(slot_comment 100 "$OURS" "$LAPSED_AT")" "$(slot_comment 200 "$OTHER" "$LIVE_AT")"
out="$(run lease renew 100 || true)"
check "lease renew: a lapsed slot another chain has since taken is lost" "$out" '.result == "lost"'
check_not_called "-X PATCH" "renewing a lost slot writes nothing"
use lease
slots "$(slot_comment 300 "$OURS" "$LIVE_AT")"
out="$(DELEGATE_STATUS_BEATS=2 DELEGATE_STATUS_POLL=0 run lease heartbeat 300 --every 600 || true)"
check "lease heartbeat renews the slot" "$out" '.result == "renewed" and .lease == 90'
if [ "$(grep -c -- "-X PATCH repos/acme/widgets/issues/comments/300" "$FAKE_STATE/calls.log")" -eq 2 ]; then
  pass "lease heartbeat renews once per beat"
else
  fail "lease heartbeat renews once per beat"
fi
use lease
slots "$(slot_comment 100 "$OURS" "$LAPSED_AT")" "$(slot_comment 200 "$OTHER" "$LIVE_AT")"
status=0
DELEGATE_STATUS_BEATS=2 DELEGATE_STATUS_POLL=0 run lease heartbeat 100 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 4 ]; then pass "lease heartbeat exits 4 when the slot is lost"; else fail "lease heartbeat exits 4 when the slot is lost (got $status)"; fi

# release
use lease
slots "$(slot_comment 300 "$OURS" "$LIVE_AT")"
out="$(run lease release 300 || true)"
check "lease release frees the slot" "$out" '.lease == 90 and .result == "released" and .id == 300'
check "lease release deletes the slot's claim" "$(cat "$FAKE_STATE/comments-90.json")" '. == []'
check_not_called "issues/90/labels" "lease release touches no label"
check "a released slot can be taken" "$(run_as "$OTHER" lease take || true)" '.result == "won"'
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")"
status=0
run lease release 100 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "lease release refuses another chain's slot"; else fail "lease release refuses another chain's slot (got $status)"; fi
check_not_called "-X DELETE" "another chain's slot is never deleted"
# This session's own claim on an item is not a slot: release names the
# tracking issue, so a claim id from claims.json on another issue is refused.
use lease
slots "$(slot_comment 300 "$OURS" "$LIVE_AT")"
slot_comment 310 "$OURS" "$LIVE_AT" | jq -s '.' > "$FAKE_STATE/comments-9.json"
status=0
run lease release 310 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "lease release refuses this session's claim on another issue"; else fail "lease release refuses this session's claim on another issue (got $status)"; fi
check "this session's claim on another issue is kept" "$(cat "$FAKE_STATE/comments-9.json")" 'map(.id) == [310]'
check_not_called "-X DELETE" "a claim on another issue is never deleted"

# hand-over: the slot passes to a named successor, keeping its comment id
use lease
slots "$(slot_comment 300 "$OURS" "$LIVE_AT")"
out="$(run lease hand 300 --to "$NEXT" || true)"
check "lease hand passes the slot to the successor" "$out" '.lease == 90 and .result == "handed" and .id == 300 and .to == "'"$NEXT"'"'
check "the handed slot names the successor and is renewed now" "$(cat "$FAKE_STATE/comments-90.json")" \
  '.[0] | (.body | endswith("<!-- delegator claim: '"$NEXT"' -->")) and .updated_at == "2026-10-02T12:00:00Z"'
status=0
out="$(RUN_NOW=$((NOW + 14399)) run_as "$OTHER" lease take 2> /dev/null)" || status=$?
check "a handed slot cannot be taken by a third chain before the successor renews" "$out" '.result == "full" and .holders == ["'"$NEXT"'"]'
if [ "$status" -eq 5 ]; then pass "a third chain finds the handed lease full"; else fail "a third chain finds the handed lease full (got $status)"; fi
status=0
run lease release 300 > /dev/null 2>&1 || status=$?
if [ "$status" -eq 3 ]; then pass "the old chain's release cannot free a handed slot"; else fail "the old chain's release cannot free a handed slot (got $status)"; fi
: > "$FAKE_STATE/calls.log"
out="$(RUN_NOW=$((NOW + 600)) run_as "$NEXT" lease take || true)"
check "the successor holds the handed slot without racing" "$out" '.result == "won" and .id == 300 and .slot == 1'
check_not_called "-X POST" "the successor posts no new claim"
use lease
slots "$(slot_comment 100 "$OURS" "$LAPSED_AT")" "$(slot_comment 200 "$OTHER" "$LIVE_AT")"
status=0
run lease hand 100 --to "$NEXT" > /dev/null 2>&1 || status=$?
if [ "$status" -eq 4 ]; then pass "lease hand refuses a slot this chain no longer holds"; else fail "lease hand refuses a slot this chain no longer holds (got $status)"; fi
check_not_called "-X PATCH" "a refused hand-over writes nothing"

# the tracking issue
use lease
echo '[]' > "$FAKE_STATE/issues.json"
echo '[]' > "$FAKE_STATE/labels.json"
touch "$FAKE_STATE/issues-grow"
out="$(run lease take || true)"
check "with no tracking issue, lease take opens one and takes its slot" "$out" '.lease == 77 and .result == "won"'
check_called "-X POST repos/acme/widgets/labels -f name=delegator-lease" "the lease label is created when missing"
check_called "-f labels[]=delegator-lease" "the tracking issue carries the lease label"
: > "$FAKE_STATE/calls.log"
run lease take > /dev/null || true
check_not_called "-X POST repos/acme/widgets/issues " "an existing tracking issue is reused"
# Two sessions that find no tracking issue both open one; each re-lists and
# settles on the lower number, so both take slots on the same issue.
use lease
echo '[]' > "$FAKE_STATE/issues.json"
jq '.[0].number = 76' "$FIXTURES/lease/issues.json" > "$FAKE_STATE/issues.json.next"
touch "$FAKE_STATE/issues-grow"
out="$(run lease take || true)"
check "racing to open the tracking issue settles on the lower-numbered one" "$out" '.lease == 76 and .result == "won"'
check_called "-X POST repos/acme/widgets/issues/76/comments" "the slot is claimed on the lower-numbered tracking issue"
check_not_called "issues/77/comments" "the higher-numbered tracking issue gets no slot"
use lease
jq '. + [{number: 95, title: "Delegator chain lease", state: "open", labels: [{name: "delegator-lease"}], created_at: "2026-09-02T09:00:00Z", updated_at: "2026-09-02T09:00:00Z", body: ""}]' \
  "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp" && mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
check "the lowest-numbered open lease issue is the tracking issue" "$(run lease take || true)" '.lease == 90'
use lease
echo '[]' > "$FAKE_STATE/comments-41.json"
out="$(run lease take --lease-issue 41 || true)"
check "--lease-issue names the tracking issue" "$out" '.lease == 41 and .result == "won"'
check_not_called "labels=delegator-lease" "--lease-issue skips the lookup"

# status: a read-only count of live slots, for a spawner that must not write
# when no slot is free. It needs no --session and never opens an issue.
run_bare() {
  PATH="$FIXTURES/bin:$PATH" DELEGATE_STATUS_NOW="${RUN_NOW:-$NOW}" "$STATUS" "$@" \
    --repo acme/widgets --claim-ttl 14400
}
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")" "$(slot_comment 101 "$NEXT" "$LAPSED_AT")"
out="$(run_bare lease status --max-chains 3 || true)"
check "lease status counts live slots and the free ones" "$out" \
  '.lease == 90 and .result == "status" and .live == 1 and .slots == 3 and .free == 2 and .holders == ["'"$OTHER"'"]'
check_not_called "-X " "lease status writes nothing"
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")" "$(slot_comment 101 "$NEXT" "$LIVE_AT")"
status=0
out="$(run_bare lease status 2> /dev/null)" || status=$?
check "lease status of a full lease reports no free slot" "$out" '.live == 2 and .slots == 1 and .free == 0 and (.holders | length) == 1'
if [ "$status" -eq 0 ]; then pass "lease status of a full lease exits 0"; else fail "lease status of a full lease exits 0 (got $status)"; fi
use lease
echo '[]' > "$FAKE_STATE/issues.json"
out="$(run_bare lease status --max-chains 2 || true)"
check "lease status with no tracking issue reports every slot free" "$out" '.lease == null and .live == 0 and .free == 2 and .holders == []'
check_not_called "-X POST" "lease status opens no tracking issue"

# only take opens the tracking issue: the other actions need one to exist
for action in "renew 300" "heartbeat 300" "release 300" "hand 300 --to $NEXT"; do
  use lease
  echo '[]' > "$FAKE_STATE/issues.json"
  status=0
  # shellcheck disable=SC2086
  DELEGATE_STATUS_BEATS=1 DELEGATE_STATUS_POLL=0 run lease $action > /dev/null 2> "$FAKE_STATE/stderr" || status=$?
  if [ "$status" -ne 0 ] && [ -s "$FAKE_STATE/stderr" ]; then
    pass "lease ${action%% *} with no tracking issue fails"
  else
    fail "lease ${action%% *} with no tracking issue fails (got $status)"
  fi
  check_not_called "-X POST" "lease ${action%% *} opens no tracking issue"
done

# --to names a session, as --session does
for to in "bad name" "x-->" ""; do
  use lease
  slots "$(slot_comment 300 "$OURS" "$LIVE_AT")"
  status=0
  run lease hand 300 --to "$to" > /dev/null 2>&1 || status=$?
  if [ "$status" -eq 2 ]; then pass "lease hand --to '$to' is a usage error"; else fail "lease hand --to '$to' is a usage error (got $status)"; fi
  check_not_called "-X PATCH" "a refused --to '$to' writes nothing"
done

# usage
use lease
for args in "lease" "lease bogus" "lease renew" "lease hand 300" "lease take --max-chains 0" "lease take --max-chains x"; do
  status=0
  # shellcheck disable=SC2086
  run $args > /dev/null 2>&1 || status=$?
  if [ "$status" -eq 2 ]; then pass "'$args' is a usage error"; else fail "'$args' is a usage error (got $status)"; fi
done

# ---------------------------------------------------------------- assignee routing
#
# A team runs one delegator per GitHub login. With --assignee-routing on, an
# issue is eligible for login L only while its human assignees are empty or
# exactly [L]; a claim assigns L, and a --delete release unassigns L only
# when that claim made the assignment. strict also skips unassigned issues
# (delegate-fire routes those to their labeller first). Off, assignees are
# never read. The token's user in these fixtures is "rich".

assignees_fixture() { # issue logins... (a login ending [bot] is a Bot)
  local n="$1"
  shift
  jq --argjson n "$n" --args '(.[] | select(.number == $n) | .assignees) =
      [$ARGS.positional[] | {login: ., type: (if endswith("[bot]") then "Bot" else "User" end)}]' "$@" \
    < "$FAKE_STATE/issues.json" > "$FAKE_STATE/issues.tmp"
  mv "$FAKE_STATE/issues.tmp" "$FAKE_STATE/issues.json"
}
pr_author() { # pr login
  jq --argjson n "$1" --arg l "$2" '(.[] | select(.number == $n) | .user) = {login: $l, type: "User"}' \
    "$FAKE_STATE/prs.json" > "$FAKE_STATE/prs.tmp"
  mv "$FAKE_STATE/prs.tmp" "$FAKE_STATE/prs.json"
  if [ -f "$FAKE_STATE/pull-$1.json" ]; then
    jq --arg l "$2" '.user = {login: $l, type: "User"}' "$FAKE_STATE/pull-$1.json" > "$FAKE_STATE/pull.tmp"
    mv "$FAKE_STATE/pull.tmp" "$FAKE_STATE/pull-$1.json"
  fi
}
routed_fixture() {
  use status
  assignees_fixture 31 bob
  assignees_fixture 33 rich
  assignees_fixture 34 rich bob
  assignees_fixture 35 'renovate[bot]'
  pr_author 20 rich
  pr_author 21 bob
  pr_author 22 rich
  pr_author 23 rich
  pr_author 24 rich
}

routed_fixture
off="$(run status --max-worktrees 5 --land on)"
check "routing off: an issue assigned to another login is still eligible" "$off" \
  "$(issue 31) | .state == \"free\""
check "routing off: the pick is unchanged" "$off" '.pick.number == 31'
check "routing off: every delegated PR is classified" "$off" '[.prs[].number] == [20, 21, 22, 23, 24]'
check_not_called "assignees" "routing off writes no assignee"

routed_fixture
out="$(run status --max-worktrees 5 --land on --assignee-routing on)"
check "routing on: an issue assigned to another human is assigned, with its logins" "$out" \
  "$(issue 31) | .state == \"assigned\" and .assignees == [\"bob\"]"
check "routing on: an issue assigned to this login alone stays eligible" "$out" "$(issue 33) | .state == \"free\""
check "routing on: an issue assigned to this login and another is assigned" "$out" \
  "$(issue 34) | .state == \"assigned\" and .assignees == [\"rich\", \"bob\"]"
check "routing on: a bot assignee does not count" "$out" "$(issue 35) | .state != \"assigned\""
check "routing on: an unassigned issue stays eligible" "$out" "$(issue 36) | .state != \"assigned\""
check "routing on: an assigned issue is never picked" "$out" '.pick.number == 38'
check "routing on: only this login's delegated PRs are classified" "$out" '[.prs[].number] == [20, 22, 23, 24]'
check "routing on: the budget still counts every open PR" "$out" '.budget.open_prs == 4'
check "routing on: assigned issues are counted" "$out" '.counts.assigned == 2'

routed_fixture
out="$(run next-action --max-worktrees 5 --land on --assignee-routing on --picks 10)"
check "next-action names each skipped issue with the reason assigned and the logins" "$out" \
  '.skipped == [{"number": 31, "reason": "assigned", "assignees": ["bob"]}, {"number": 34, "reason": "assigned", "assignees": ["rich", "bob"]}]'
check "next-action --picks never lists an assigned issue" "$out" '[.picks[].number] | (index(31) == null and index(34) == null)'
check "next-action finishes only this login's PRs" "$out" '.finish == [20]'
check "next-action routing on writes nothing" "$(grep -c -- ' -X ' "$FAKE_STATE/calls.log" || true)" '. == 0'

routed_fixture
out="$(run next-action --max-worktrees 5 --land on --picks 10)"
check "next-action routing off carries no skipped key" "$out" 'has("skipped") | not'

routed_fixture
out="$(run status --max-worktrees 5 --land on --assignee-routing strict)"
check "strict: an unassigned issue is skipped as unassigned" "$out" "$(issue 36) | .state == \"unassigned\""
check "strict: an issue assigned to this login alone is eligible" "$out" "$(issue 33) | .state == \"free\""
check "strict: the pick is the first issue assigned to this login" "$out" '.pick.number == 33'
out="$(run status --max-worktrees 5 --land on --assignee-routing strict --as-assigned 36,38)"
check "strict --as-assigned: an unassigned issue named there counts as this login's" "$out" \
  "$(issue 36) | .state != \"unassigned\""
check "strict --as-assigned: it can be picked" "$out" '.pick.number == 38'
out="$(run next-action --max-worktrees 5 --land on --assignee-routing strict --picks 10)"
check "strict: next-action names an unassigned skip" "$out" \
  'any(.skipped[]; .number == 36 and .reason == "unassigned" and .assignees == [])'

# Derived labels on another login's issues belong to that login's delegator.
routed_fixture
assignees_fixture 32 bob
run status --max-worktrees 5 --land on --assignee-routing on --sync-labels > /dev/null
check_not_called "issues/32/labels" "routing on: --sync-labels leaves another login's issue alone"

if run status --assignee-routing maybe > /dev/null 2>&1; then
  fail "--assignee-routing takes off, on or strict"
else
  pass "--assignee-routing takes off, on or strict"
fi

# issue: Work's eligibility check
routed_fixture
cp "$FAKE_STATE/issue-31.json" "$FAKE_STATE/issue-31.orig"
jq '.assignees = [{login: "bob", type: "User"}]' "$FAKE_STATE/issue-31.orig" > "$FAKE_STATE/issue-31.json"
check "issue: routing on reads another login's issue as assigned" \
  "$(run issue 31 --assignee-routing on)" '.state == "assigned" and .assignees == ["bob"] and .eligible == false'
check "issue: routing off ignores the assignees" "$(run issue 31)" '.state != "assigned"'

# claim: assign this login once the claim wins
claim_issue() { # n logins...
  local n="$1"
  shift
  jq -n --argjson n "$n" --args '{number: $n, state: "open", assignees: [$ARGS.positional[] | {login: ., type: "User"}]}' "$@" \
    > "$FAKE_STATE/issue-$n.json"
}

use claims
claim_issue 8
out="$(run claim 8 --assignee-routing on)"
check "a won claim on an unassigned issue assigns this login" "$out" '.result == "won" and .assigned == true'
check_called "-X POST repos/acme/widgets/issues/8/assignees -f assignees[]=rich" "the claim adds this login as assignee"
check "the claim records that it made the assignment" \
  "$(jq -c '[.[] | select(.id == 900) | .body]' "$FAKE_STATE/comments-8.json")" '.[0] | contains("<!-- delegator assigned: rich -->")'
out="$(run release 8 900 --delete --assignee-routing on)"
check "a --delete release reports the unassignment" "$out" '.result == "released" and .unassigned == true'
check_called "-X DELETE repos/acme/widgets/issues/8/assignees -f assignees[]=rich" "a --delete release unassigns an assignment its claim made"

use claims
claim_issue 8 rich
out="$(run claim 8 --assignee-routing on)"
check "a won claim on an issue already assigned to this login assigns nothing" "$out" '.result == "won" and .assigned == false'
check_not_called "-X POST repos/acme/widgets/issues/8/assignees" "no assignee is added twice"
run release 8 900 --delete --assignee-routing on > /dev/null
check_not_called "-X DELETE repos/acme/widgets/issues/8/assignees" "a --delete release keeps an assignment the claim did not make"

use claims
claim_issue 8
run claim 8 --assignee-routing on > /dev/null
run release 8 900 --reason "waiting on an answer" --assignee-routing on > /dev/null
check_not_called "-X DELETE repos/acme/widgets/issues/8/assignees" "a release with a reason keeps this login assigned"

use claims
claim_issue 8 bob
status=0
out="$(run claim 8 --assignee-routing on 2> "$FAKE_STATE/stderr")" || status=$?
check "a claim that finds another human assigned reports assigned" "$out" '.result == "assigned" and .assignees == ["bob"]'
if [ "$status" -eq 4 ]; then pass "a claim that finds another human assigned exits 4"; else fail "a claim that finds another human assigned exits 4 (got $status)"; fi
check_called "-X DELETE repos/acme/widgets/issues/comments/900" "it deletes its own claim"
check_not_called "issues/8/labels" "it adds no progress label"
check_not_called "-X POST repos/acme/widgets/issues/8/assignees" "it assigns nobody"

use claims
claim_issue 12
jq '.pull_request = {url: "x"}' "$FAKE_STATE/issue-12.json" > "$FAKE_STATE/issue-12.tmp"
mv "$FAKE_STATE/issue-12.tmp" "$FAKE_STATE/issue-12.json"
out="$(run claim 12 --assignee-routing on)"
check "a claim on a PR assigns nobody" "$out" '.result == "won" and (has("assigned") | not)'
check_not_called "assignees" "a PR claim writes no assignee"

use claims
out="$(run claim 8)"
check "routing off: a won claim carries no assigned key" "$out" 'has("assigned") | not'
check_not_called "assignees" "routing off: a claim writes no assignee"
if grep -qx 'api repos/acme/widgets/issues/8' "$FAKE_STATE/calls.log"; then
  fail "routing off: a claim does not read the issue"
else
  pass "routing off: a claim does not read the issue"
fi

# assignees, assign and unassigned: the reads and the lock delegate-fire uses
use claims
claim_issue 8 'bob' 'dependabot[bot]'
check "assignees names an issue's human assignees" "$(run_bare assignees 8)" \
  '.item == 8 and .assignees == ["bob"] and .pr == false'
out="$(run_bare assign 8 --to alice)"
check "assign adds the login and prints the human assignees after it" "$out" \
  '.item == 8 and .result == "assigned" and .assignees == ["alice", "bob"]'
check_called "-X POST repos/acme/widgets/issues/8/assignees -f assignees[]=alice" "assign posts the assignee"
if run_bare assign 8 > /dev/null 2>&1; then fail "assign without --to is a usage error"; else pass "assign without --to is a usage error"; fi

use status
assignees_fixture 31 bob
printf '%s' '[{"event": "labeled", "label": {"name": "agent-ready"}, "actor": {"login": "carol"}},
  {"event": "unlabeled", "label": {"name": "agent-ready"}, "actor": {"login": "carol"}},
  {"event": "labeled", "label": {"name": "agent-ready"}, "actor": {"login": "bob"}},
  {"event": "labeled", "label": {"name": "p2"}, "actor": {"login": "dave"}}]' > "$FAKE_STATE/timeline-36.json"
out="$(run_bare unassigned)"
check "unassigned lists labelled issues with no human assignee and no delegated PR" "$out" \
  '[.issues[].number] == [32, 38, 33, 36, 37, 34, 35]'
check "unassigned names the actor of the latest labeled event for the label" "$out" \
  '.issues[] | select(.number == 36) | .labeller == "bob"'
check "unassigned names no labeller without a labeled event" "$out" \
  '.issues[] | select(.number == 32) | .labeller == null'
check_called "repos/acme/widgets/issues/36/timeline" "unassigned reads the issue timeline"
check_not_called "-X " "unassigned writes nothing"

# lease status counts slots by the claim author's login
use lease
slots "$(slot_comment 100 "$OTHER" "$LIVE_AT")" "$(slot_comment 101 "$NEXT" "$LIVE_AT" | jq -c '.user.login = "bob"')" \
  "$(slot_comment 102 x1 "$LAPSED_AT" | jq -c '.user.login = "bob"')"
check "lease status with routing counts live slots by login" \
  "$(run_bare lease status --max-chains 3 --assignee-routing on)" '.by_login == {"rich": 1, "bob": 1}'
check "lease status without routing carries no by_login" \
  "$(run_bare lease status --max-chains 3)" 'has("by_login") | not'

# ---------------------------------------------------------------- review-requests findings

# PR 42: bob's submitted review-requests review (marker, Claude Code footer)
# opened a should-fix, a consider and a blocking thread (the delegator has
# answered the blocking one), and put a blocking finding in the body's
# `## Not placed on a line`. carol's unmarked agent review and dave's pending
# marked draft carry the footer too; erin's marked review has only a
# consider finding off the line.
use review-requests
out="$(run pr 42)"
check "a marked review's unanswered should-fix thread needs an answer despite the footer" "$out" \
  '.needs_answer.threads == [{"id": 900, "comment": 900}]'
check "its items mark it as a review-requests finding" "$out" \
  '[.items[] | select(.kind == "thread")] == [{kind: "thread", id: 900, thread: 900, path: "a.ts", line: 1, login: "bob", body: .items[0].body, review_requests: true}]'
check "a consider finding needs no answer by default" "$out" '[.items[].id] | index(901) | not'
check "a finding the delegator answered is no longer an item" "$out" '[.items[].id] | index(902) | not'
check "an unmarked agent comment with the footer is never an item" "$out" '[.items[].id] | (index(904) or index(812)) | not'
check "a pending marked draft's findings are never items" "$out" '[.items[].id] | (index(905) or index(813)) | not'
check "a resolved finding is never an item" "$out" '[.items[].id] | index(906) | not'
check "a marked body with a blocking finding off the line needs an answer" "$out" '.needs_answer.reviews == [811]'
check "a marked body whose only finding off the line is consider needs none by default" "$out" '[.items[].id] | index(814) | not'
check "a PR whose only items are review-requests findings needs review" "$out" '.class == "needs-review"'

use review-requests
out="$(run pr 42 --answer-review-requests all)"
check "--answer-review-requests all counts consider threads" "$out" \
  '.needs_answer.threads == [{"id": 900, "comment": 900}, {"id": 901, "comment": 901}]'
check "--answer-review-requests all counts a consider finding off the line" "$out" '.needs_answer.reviews == [811, 814]'

use review-requests
jq '. + [{"id": 950, "body": "> Draft review prepared by an agent for @bob\nAdded the criterion.\n<!-- delegator reply-to: 811 -->", "created_at": "2026-10-02T11:00:00Z", "updated_at": "2026-10-02T11:00:00Z", "user": {"login": "rich"}}]' \
  "$FAKE_STATE/comments-42.json" > "$FAKE_STATE/c" && mv "$FAKE_STATE/c" "$FAKE_STATE/comments-42.json"
out="$(run pr 42)"
check "a reply-to comment answers the marked body" "$out" '.needs_answer.reviews == []'

if PATH="$FIXTURES/bin:$PATH" "$STATUS" pr 42 --repo acme/widgets --answer-review-requests some > /dev/null 2>&1; then
  fail "--answer-review-requests takes blocking or all"
else
  pass "--answer-review-requests takes blocking or all"
fi

# Watch sees them: the digest counts the finding as news, and next-action
# sends a pass to watch the PR.
use review-requests
out="$(run watch-digest --state "$FAKE_STATE/digest.json" --prs-only --record || true)"
check "the digest counts the newest review-requests thread and body (resolved or not, not a consider-only body) as news" "$(cat "$FAKE_STATE/digest.json")" \
  '.digest.prs["42"].review_comment == 906 and .digest.prs["42"].review == 811'
out="$(run next-action)"
check "next-action watches a PR whose only items are review-requests findings" "$out" '.action == "watch"'

# ---------------------------------------------------------------- rereview

# PR 40: bob's submitted review-requests review at h40a opened four threads;
# the PR is now at h40b. Open are the unresolved blocking and should-fix
# threads bob's marked review opened: not the consider thread, not the
# resolved one, not carol's, and carol's pending marked review never counts.
use rereview
out="$(run rereview 40)"
check "rereview names the latest submitted marked review's reviewer" "$out" \
  '.reviewer == "bob" and .review_id == 801 and .author == "alice"'
check "rereview reads the reviewed head from the marker and the PR's head" "$out" \
  '.reviewed_head == "h40a" and .head == "h40b"'
check "rereview lists only unresolved blocking and should-fix threads bob's review opened" "$out" \
  '.open == [900, 902]'
check "rereview without --request requests nothing" "$out" 'has("requested") | not'
check_not_called "requested_reviewers" "rereview without --request writes nothing"
check_called "api --paginate repos/acme/widgets/pulls/40/ccr/review_threads" "rereview reads threads from the /ccr/ route"

use rereview
out="$(run rereview 40 --request)"
check "rereview --request with open threads re-requests the reviewer" "$out" '.requested == true'
check_called "-X POST repos/acme/widgets/pulls/40/requested_reviewers -f reviewers[]=bob" "the request names bob"

use rereview
jq 'map(.resolved = true)' "$FAKE_STATE/threads-40.json" > "$FAKE_STATE/t" && mv "$FAKE_STATE/t" "$FAKE_STATE/threads-40.json"
out="$(run rereview 40 --request)"
check "rereview --request with nothing open requests nothing" "$out" '.open == [] and .requested == false'
check_not_called "requested_reviewers" "nothing open, no request is written"

use rereview
jq '.user.login = "bob"' "$FAKE_STATE/pull-40.json" > "$FAKE_STATE/p" && mv "$FAKE_STATE/p" "$FAKE_STATE/pull-40.json"
out="$(run rereview 40 --request)"
check "rereview --request never asks the PR's own author" "$out" '.requested == false and (.open | length) == 2'
check_not_called "requested_reviewers" "no request of the author is written"

use rereview
out="$(run rereview 41 --request)"
check "a PR with no marked review has no reviewer" "$out" '.reviewer == null and .reviewed_head == null and .open == [] and .requested == false'
check_not_called "requested_reviewers" "no marked review, no request is written"

# ---------------------------------------------------------------- payloads past one argument

# Linux caps one process argument at 128 KB, so jq must never receive GitHub
# data as an argument. A REST check run repeats a 2 KB `app` object: a commit
# with a few dozen runs passed the cap, `checks_json` died with "Argument list
# too long", and with it status, pr, checks, rerun and watch-digest.
check_runs() { # count, [pad] -> a check-runs page: run 2 pending, every 20th failing
  jq -nc --argjson k "$1" --argjson pad "${2:-0}" '
    {total_count: $k, check_runs: [range(0; $k) | {
      id: (1000 + .), name: "job-\(.)", head_sha: "h20",
      status: (if . == 2 then "in_progress" else "completed" end),
      conclusion: (if . == 2 then null elif . % 20 == 0 then "failure" else "success" end),
      details_url: "https://github.com/acme/widgets/actions/runs/9200/job/\(.)",
      html_url: "https://github.com/acme/widgets/runs/\(1000 + .)",
      output: {title: (if . % 20 == 0 then "boom" else null end), summary: null, text: null, annotations_count: 0}}
      + if $pad == 0 then {} else {app: {id: 15368, slug: "github-actions", description: ("x" * $pad),
          permissions: {actions: "write", checks: "write"}, events: ["check_run", "check_suite"]}} end]}'
}
# succeeds <label> <command...>: the command exits 0; its stdout is left in $out.
succeeds() {
  local label="$1"
  shift
  if out="$("$@" 2> "$TMP/stderr")"; then
    pass "$label"
  else
    fail "$label"
    printf '      stderr: %s\n' "$(head -c 300 "$TMP/stderr")"
  fi
}

use status
check_runs 60 > "$FAKE_STATE/check-runs-h20.json"
small_checks="$(run checks 20 --head h20 || true)"
small_status="$(run status --land on || true)"
small_pr="$(run pr 20 || true)"
check_runs 60 3000 > "$FAKE_STATE/check-runs-h20.json"
if [ "$(wc -c < "$FAKE_STATE/check-runs-h20.json")" -gt 131072 ]; then
  pass "the check-runs fixture exceeds one process argument"
else
  fail "the check-runs fixture exceeds one process argument"
fi
succeeds "checks exits 0 on a head with 60 check runs" run checks 20 --head h20
check "checks counts 60 check runs" "$out" '.state == "fail" and .total >= 60 and (.failing | length) == 3 and .pending == ["job-2"]'
if [ "$out" = "$small_checks" ]; then
  pass "checks reports many large check runs as it does the same runs without their app objects"
else
  fail "checks reports many large check runs as it does the same runs without their app objects"
fi
succeeds "status exits 0 with a delegated PR whose head has 60 check runs" run status --land on
check "status reports that PR's checks" "$out" "$(pr 20) | .checks.state == \"fail\" and (.checks.failing | length) == 3"
if [ "$out" = "$small_status" ]; then
  pass "status reads many large check runs as it does the same runs without their app objects"
else
  fail "status reads many large check runs as it does the same runs without their app objects"
fi
succeeds "pr exits 0 on a PR whose head has 60 check runs" run pr 20
if [ "$out" = "$small_pr" ]; then pass "pr reads many large check runs the same"; else fail "pr reads many large check runs the same"; fi
succeeds "rerun exits 0 on a head with 60 check runs" run rerun 20 --head h20
check "rerun re-runs the failing run of 60 check runs" "$out" '.result == "rerun" and .runs == [9200]'
succeeds "watch-digest exits 0 with a delegated PR whose head has 60 check runs" run watch-digest --state "$TMP/big-digest.json" --record
check "watch-digest records that PR's check state" "$(cat "$TMP/big-digest.json")" '.digest.prs["20"].checks == "fail"'
succeeds "next-action exits 0 with a delegated PR whose head has 60 check runs" run next-action --land on
check "next-action still answers" "$out" '.action == "watch"'

# An issue body may run to 65,536 characters, and quotes, backslashes and
# control characters grow when escaped: one issue's JSON then passes the cap.
use status
status_view='{pick, counts, issues: [.issues[] | del(.cached)]}'
small_status="$(run status --land on | jq -c "$status_view")"
small_issue="$(run issue 31 || true)"
big_bodies() {
  jq '("\"\\\u0001<&é\t" * 9200) as $pad | '"$1"' |= ((. // "") + "\n\n" + $pad)' "$FAKE_STATE/$2" > "$FAKE_STATE/$2.tmp" \
    && mv "$FAKE_STATE/$2.tmp" "$FAKE_STATE/$2"
}
big_bodies '.[].body' issues.json
big_bodies '.body' issue-31.json
if [ "$(jq -c '.[0]' "$FAKE_STATE/issues.json" | wc -c)" -gt 131072 ] \
  && [ "$(jq '.[0].body | length' "$FAKE_STATE/issues.json")" -le 65536 ]; then
  pass "the issue fixture has a body within GitHub's limit whose JSON exceeds one process argument"
else
  fail "the issue fixture has a body within GitHub's limit whose JSON exceeds one process argument"
fi
succeeds "status exits 0 when issue bodies are near GitHub's limit" run status --land on --cache "$TMP/big-cache.json"
check "Pick still names the first free issue" "$out" '.pick.number == 31'
if [ "$(printf '%s' "$out" | jq -c "$status_view")" = "$small_status" ]; then
  pass "status classifies issues with very large bodies as it does short ones"
else
  fail "status classifies issues with very large bodies as it does short ones"
fi
succeeds "status exits 0 again, reading the Pick skip cache" run status --land on --cache "$TMP/big-cache.json"
check "the second pass used the cache" "$out" 'any(.issues[]; .cached == true)'
if [ "$(printf '%s' "$out" | jq -c "$status_view")" = "$small_status" ]; then
  pass "a cached pass classifies issues with very large bodies the same"
else
  fail "a cached pass classifies issues with very large bodies the same"
fi
succeeds "issue exits 0 on a body near GitHub's limit" run issue 31
if [ "$out" = "$small_issue" ]; then pass "issue classifies a very large body the same"; else fail "issue classifies a very large body the same"; fi
succeeds "next-action exits 0 when issue bodies are near GitHub's limit" run next-action --land on --picks 3 --max-worktrees 5 --max-open-prs 6
check "next-action still picks" "$out" '.picks[0].number == 31'
succeeds "watch-digest exits 0 when issue bodies are near GitHub's limit" run watch-digest --state "$TMP/big-digest-2.json" --record

# The lists that grow with the repository: every open PR is read for the
# budget, and 900 of them pass the cap once normalised.
use status
small_status="$(run status --land on --sync-labels | jq -c '{issues, prs, pick, labels_synced, worktrees}')"
small_budget="$(run budget | jq -c '.budget | del(.open_prs)')"
jq '. + [range(1000; 1900) | {number: ., title: "Somebody else'"'"'s PR \(.)", state: "open", draft: false, merged_at: null,
      head: {ref: "feature/a-long-branch-name-for-pull-request-\(.)", sha: "s\(.)"}, user: {login: "someone-else"},
      created_at: "2026-09-25T09:00:00Z", updated_at: "2026-09-25T09:00:00Z", labels: [],
      html_url: "https://github.com/acme/widgets/pull/\(.)"}]' "$FAKE_STATE/prs.json" > "$FAKE_STATE/prs.tmp"
mv "$FAKE_STATE/prs.tmp" "$FAKE_STATE/prs.json"
succeeds "status exits 0 with 900 more open PRs" run status --land on --sync-labels
if [ "$(printf '%s' "$out" | jq -c '{issues, prs, pick, labels_synced, worktrees}')" = "$small_status" ]; then
  pass "status with 900 more open PRs classifies the same issues and PRs"
else
  fail "status with 900 more open PRs classifies the same issues and PRs"
fi
succeeds "budget exits 0 with 900 more open PRs" run budget
if [ "$(printf '%s' "$out" | jq -c '.budget | del(.open_prs)')" = "$small_budget" ]; then
  pass "budget with 900 more open PRs differs only in its open PR count"
else
  fail "budget with 900 more open PRs differs only in its open PR count"
fi
succeeds "unassigned exits 0 with 900 more open PRs" run unassigned
succeeds "ticket set exits 0 with 900 more open PRs" run ticket set 31 --chain c1
check "the ticket is set" "$out" '.result == "set"'

# The guard: jq takes only named scalars as --argjson; everything else is
# read from a file (--slurpfile) or stdin.
SCRIPTS="$REPO_ROOT/skills/delivery/delegating-github-issues/scripts"
if python3 "$REPO_ROOT/scripts/check-argjson.py" "$SCRIPTS/delegate-status" "$SCRIPTS/delegate-fire" "$SCRIPTS/delegate-loop" > "$TMP/guard.out" 2>&1; then
  pass "no --argjson in the delegate scripts carries unbounded data"
else
  fail "no --argjson in the delegate scripts carries unbounded data"
  head -n 20 "$TMP/guard.out" | sed 's/^/      /'
fi
cat > "$TMP/argjson-bad" << 'SH'
runs="$(gh api repos/o/r/commits/abc/check-runs)"
jq -nc --argjson n "$n" --argjson runs "$runs" '$runs'
jq -nc --argjson pr "$(gh api repos/o/r/pulls/1)" '$pr'
SH
if python3 "$REPO_ROOT/scripts/check-argjson.py" "$TMP/argjson-bad" > "$TMP/guard.out" 2>&1; then
  fail "the guard refuses an --argjson that carries API data"
elif grep -q 'argjson-bad:2: .*\$runs' "$TMP/guard.out" && grep -q 'argjson-bad:3: ' "$TMP/guard.out" && [ "$(wc -l < "$TMP/guard.out")" -le 4 ]; then
  pass "the guard refuses an --argjson that carries API data"
else
  fail "the guard refuses an --argjson that carries API data"
  sed 's/^/      /' "$TMP/guard.out"
fi

echo ""

if [ "$FAILURES" -gt 0 ]; then
  echo -e "${RED}$FAILURES test(s) failed${NC}"
  exit 1
fi

echo -e "${GREEN}All tests passed${NC}"
