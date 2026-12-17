#!/usr/bin/env bash
#
# Guard the PreToolUse token-budget hook. An agent's `git commit` must be
# blocked (exit 2) when a staged file is over 5,000 tokens (bytes / 4), and
# must pass for everything else: commands that are not commits, small files,
# binaries, files opted out with `-token-budget` in .gitattributes, and files
# a merge in progress inherits already over budget.
#

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
HOOK="$REPO_ROOT/hooks/token-budget-check.sh"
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

new_repo() {
  local repo="$TMP/$1"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" config user.email test@example.com
  git -C "$repo" config user.name test
  echo seed > "$repo/seed"
  git -C "$repo" add seed
  git -C "$repo" commit -q -m init
  echo "$repo"
}

# A text file of $2 bytes.
text_file() {
  head -c "$2" /dev/zero | tr '\0' 'a' > "$1"
}

# $1: cwd, $2: command. Prints the exit code; stderr goes to $TMP/stderr.
run_hook() {
  local code=0
  jq -n --arg cwd "$1" --arg cmd "$2" \
    '{cwd: $cwd, tool_name: "Bash", tool_input: {command: $cmd}}' \
    | bash "$HOOK" 2> "$TMP/stderr" || code=$?
  echo "$code"
}

expect() {
  # $1: expected exit code, $2: actual, $3: description
  if [ "$1" = "$2" ]; then pass "$3"; else fail "$3 (exit $2, expected $1)"; fi
}

REPO="$(new_repo plain)"
text_file "$REPO/big.ts" 20001
git -C "$REPO" add big.ts

expect 2 "$(run_hook "$REPO" 'git commit -m "add big"')" "blocks a commit with a staged file over budget"
if grep -q "5001 tokens  big.ts" "$TMP/stderr"; then
  pass "names the file and its token estimate"
else
  fail "names the file and its token estimate: $(cat "$TMP/stderr")"
fi
expect 2 "$(run_hook "$REPO" 'npm test && git add . && git commit -m x')" "blocks a commit at the end of a chain"
expect 2 "$(run_hook "$TMP" "git -C $REPO commit -m x")" "checks the repository named by git -C"
expect 0 "$(run_hook "$REPO" 'git status')" "ignores commands that are not commits"
expect 0 "$(run_hook "$REPO" 'echo "git commit later"')" "ignores git commit inside a quoted string"

git -C "$REPO" reset -q
text_file "$REPO/small.ts" 20000
git -C "$REPO" add small.ts
expect 0 "$(run_hook "$REPO" 'git commit -m x')" "allows a file at exactly the budget"

git -C "$REPO" reset -q
head -c 30000 /dev/urandom > "$REPO/image.bin"
printf '\0' >> "$REPO/image.bin"
git -C "$REPO" add image.bin
expect 0 "$(run_hook "$REPO" 'git commit -m x')" "skips binary files"

git -C "$REPO" reset -q
echo "big.ts -token-budget" > "$REPO/.gitattributes"
git -C "$REPO" add .gitattributes big.ts
expect 0 "$(run_hook "$REPO" 'git commit -m x')" "honours a -token-budget opt-out"

# A merge in progress may grow a file already over budget in HEAD.
REPO="$(new_repo merge)"
echo "big.ts -token-budget" > "$REPO/.gitattributes"
text_file "$REPO/big.ts" 30000
git -C "$REPO" add .gitattributes big.ts
git -C "$REPO" commit -q -m big
git -C "$REPO" rm -q --cached .gitattributes
rm "$REPO/.gitattributes"
git -C "$REPO" commit -q -m "drop opt-out"
text_file "$REPO/big.ts" 31000
git -C "$REPO" add big.ts
expect 2 "$(run_hook "$REPO" 'git commit -m x')" "an ordinary commit may not grow a file already over budget"
git -C "$REPO" rev-parse HEAD~1 > "$(git -C "$REPO" rev-parse --absolute-git-dir)/MERGE_HEAD"
expect 0 "$(run_hook "$REPO" 'git commit --no-edit')" "a merge may grow a file already over budget in a parent"

if [ "$FAILURES" -gt 0 ]; then
  echo -e "${RED}$FAILURES token-budget hook check(s) failed${NC}"
  exit 1
fi
echo -e "${GREEN}token-budget hook checks passed${NC}"
