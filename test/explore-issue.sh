#!/usr/bin/env bash
#
# Guard /explore-issue: it reads and comments, and never changes code,
# pushes, opens a pull request or labels an issue. Its comment opens in the
# shapes the delegator's Work step 3 reads, so pin those against the strings
# delegate-status matches.
#

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SKILL_DIR="$REPO_ROOT/skills/delivery/explore-issue"
SKILL="$SKILL_DIR/SKILL.md"
DELEGATOR="$REPO_ROOT/skills/delivery/delegating-github-issues"
STATUS="$DELEGATOR/scripts/delegate-status"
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

require_text() {
  local file="$1" pattern="$2" label="$3"

  if grep -Fq -- "$pattern" "$file"; then pass "$label"; else fail "$label"; fi
}

reject_regex() {
  local file="$1" pattern="$2" label="$3"

  if grep -Eq -- "$pattern" "$file"; then fail "$label"; else pass "$label"; fi
}

require_text "$SKILL" "disable-model-invocation: true" "/explore-issue is user-invoked"
require_text "$SKILL_DIR/agents/openai.yaml" "allow_implicit_invocation: false" "Codex does not invoke it implicitly"

# It never writes anything but its one comment.
require_text "$SKILL" "Change a tracked file, commit, create a branch, push, or open a pull" "it never commits, pushes or opens a PR"
require_text "$SKILL" "Add or remove a label, assign anyone, close the issue, or edit its body." "it never labels or edits the issue"
require_text "$SKILL" "Post more than one comment" "it posts one comment"
require_text "$SKILL" 'must match the record' "it checks the working tree is unchanged before posting"
reject_regex "$SKILL" 'git (push|commit|checkout|switch|add)|-X (PATCH|PUT|DELETE)|/labels|/pulls|/assignees' "it names no write command beyond its comment"
reject_regex "$SKILL" 'gh (issue|pr|label) ' "it uses REST, not GraphQL-backed gh commands"

# An issue it cannot reproduce, or whose claims are wrong, needs the human.
if tr '\n' ' ' < "$SKILL" | tr -s ' ' | grep -Fq "An issue you could not reproduce or whose claims are wrong is never ready."; then
  pass "an issue that did not reproduce or has wrong claims is never ready"
else
  fail "an issue that did not reproduce or has wrong claims is never ready"
fi

# The comment opens in the shapes delegate-status reads.
for lead in '**Question before delegation**' '**Acceptance criteria (derived by the delegator'; do
  if grep -Fq -- "startswith(\"$lead" "$STATUS" && grep -Fq -- "\`$lead" "$SKILL"; then
    pass "the comment can open with $lead, as delegate-status reads it"
  else
    fail "the comment can open with $lead, as delegate-status reads it"
  fi
done
require_text "$SKILL" '<!-- delegator explore -->' "the comment carries the explore marker"
require_text "$DELEGATOR/references/work-intake.md" '<!-- delegator explore -->' "Work step 3 reads the explore comment"
require_text "$DELEGATOR/references/work-implement.md" '<!-- delegator explore -->' "Work step 6 hands the findings to the implementer"

if [ "$FAILURES" -gt 0 ]; then
  echo -e "${RED}$FAILURES explore-issue check(s) failed${NC}"
  exit 1
fi
echo -e "${GREEN}All explore-issue checks passed${NC}"
