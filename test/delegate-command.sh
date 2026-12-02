#!/usr/bin/env bash
#
# Guard the global /delegate command: it is installed into every project, so
# it must carry no project's settings, must read them from the project's own
# .claude/delegation.md, and must not fail before the skill loads when gh is
# missing.
#

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
COMMAND="$REPO_ROOT/skills/delivery/delegate/SKILL.md"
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

  if grep -Fq -- "$pattern" "$file"; then
    pass "$label"
  else
    fail "$label"
  fi
}

reject_regex() {
  local file="$1" pattern="$2" label="$3"

  if grep -Eiq -- "$pattern" "$file"; then
    fail "$label"
  else
    pass "$label"
  fi
}

if [ -f "$COMMAND" ] && grep -q '"./skills/delivery/delegate"' "$REPO_ROOT/.claude-plugin/plugin.json"; then pass "the plugin ships /delegate as a skill"; else fail "the plugin ships /delegate as a skill"; fi
reject_regex "$COMMAND" '^disable-model-invocation: *true' "/delegate stays reachable from /loop and other skills"
require_text "$COMMAND" 'arrive unfilled: run the commands yourself' "another harness gets the context the injections give Claude Code"
reject_regex "$COMMAND" 'fast-flow-board|conjurer-rich|flow-canvas|apps/web|ux-evidence|agent-ready' "the command names no project or its settings"
render_settings_line() {
  local dir="$1" line

  line="$(grep -A1 -F 'Project delegation settings' "$COMMAND" | sed -n '2s/^!`\(.*\)`$/\1/p')"
  (cd "$dir" && GIT_CEILING_DIRECTORIES="$SANDBOX" bash -c "$line")
}

SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT
git init -q "$SANDBOX/project"
mkdir -p "$SANDBOX/project/.claude" "$SANDBOX/project/apps/web/src" "$SANDBOX/elsewhere"
echo "project settings" > "$SANDBOX/project/.claude/delegation.md"

if [ "$(render_settings_line "$SANDBOX/project/apps/web/src")" = "project settings" ]; then
  pass "the command reads the project's settings file from a subdirectory"
else
  fail "the command reads the project's settings file from a subdirectory"
fi

if [ "$(render_settings_line "$SANDBOX/elsewhere")" = "none" ]; then
  pass "outside a repository the settings read none"
else
  fail "outside a repository the settings read none"
fi

require_text "$COMMAND" 'is not set up here' "a project without settings stops instead of guessing"
require_text "$COMMAND" 'gh repo view --json nameWithOwner' "owner and repo come from the repository"

require_text "$COMMAND" 'No arguments, or `run` → one **Run** pass' "a bare /delegate runs one Run pass"
require_text "$COMMAND" 'Run it as `/loop /delegate` to keep delegating' "the Run pass is built for /loop"
require_text "$COMMAND" '`loop`, `loop run` or `loop watch` → the same **Run** or **Watch** pass, run as if under a self-paced `/loop`' "/delegate loop runs a looping pass without /loop"
require_text "$COMMAND" 'Claude Code refuses `/loop` there' "the command says why its own messages never carry /loop"
require_text "$COMMAND" 'the session'"'"'s **Loop command** as `message`' "the idle pass schedules the loop command, not /loop"
require_text "$COMMAND" '**Run**, **Watch**, the **Work**' "a Run pass commits without asking"
require_text "$COMMAND" 'Several sessions can run `/loop /delegate` at once' "the command says parallel sessions are supported"
require_text "$COMMAND" '- **Session title** (skill):' "the command says the chat is named after the item held"
require_text "$COMMAND" 'Bash(jq:*)' "the CLI rename's jq call needs no permission prompt"
require_text "$COMMAND" 'mcp__claude-code-remote__set_session_title' "the cloud rename tool needs no permission prompt"
require_text "$COMMAND" 'mcp__claude-code-remote__subscribe_pr_activity' "subscribing to delegated PRs needs no permission prompt"
require_text "$COMMAND" 'mcp__claude-code-remote__create_session' "handing the loop to a fresh session needs no permission prompt"
require_text "$COMMAND" 'mcp__claude-code-remote__send_later' "scheduling the next pass needs no permission prompt"
require_text "$COMMAND" 'mcp__claude-code-remote__delete_trigger' "cancelling a pending pass needs no permission prompt"
require_text "$COMMAND" 'because Claude Code on the web blocks GitHub GraphQL' "the command says why writes go through the script"
# The orchestrator mostly routes once the bookkeeping is a script, so the
# loop session can run on a cheaper model; the implementer and Land's
# reviewer stay on the strongest. Recommend it, never pin it.
require_text "$COMMAND" '## Model' "the command has model guidance"
require_text "$COMMAND" '`sync #<n>` or `sync <n>` → **Sync** PR `n`' "the command can sync a conflicted PR by hand"
require_text "$COMMAND" 'can run on a cheaper model' "the loop session may run on a cheaper model"
require_text "$COMMAND" 'run on `review_model` (default `opus`)' "Land's reviewer and Sync's check stay on the strongest model by default"
require_text "$COMMAND" '`implementer_model_small` `sonnet`, `implementer_model_large` `opus`' "the command lists the implementer model defaults"
if sed -n '1,/^---$/{/^---$/!p}' "$COMMAND" | tail -n +2 | grep -q '^model:'; then
  fail "the command does not pin a model for the loop session"
else
  pass "the command does not pin a model for the loop session"
fi
SKILL_DIR="$REPO_ROOT/skills/delivery/delegating-github-issues"
require_text "$SKILL_DIR/references/work-implement.md" '`model: <implementer_model_small>` when step 4 expected S and `model: <implementer_model_large>` otherwise' "the implementer's model follows the expected tier"
require_text "$SKILL_DIR/references/work-intake.md" 'any doubt predicts **not S**' "doubt predicts the large tier"
require_text "$SKILL_DIR/references/work-implement.md" 'Escalate at most once per run, never from `<implementer_model_large>` to `<implementer_model_small>`' "escalation is once and only upward"
require_text "$SKILL_DIR/SKILL.md" '| `implementer_model_small` | `sonnet` |' "the small implementer model defaults to sonnet"
require_text "$SKILL_DIR/SKILL.md" '| `implementer_model_large` | `opus` |' "the large implementer model defaults to opus"
require_text "$SKILL_DIR/references/sync.md" '`model: <review_model>`, `run_in_background: true`' "Sync's resolution check is dispatched on the review model"
require_text "$SKILL_DIR/references/land.md" '`model: <review_model>`, `run_in_background: true`' "Land's reviewer is dispatched on the review model"
require_text "$COMMAND" 'Bash(*/delegating-github-issues/scripts/delegate-status:*)' "the bookkeeping script needs no permission prompt"
require_text "$COMMAND" 'Bash(*/delegating-github-issues/scripts/review-pack:*)' "the review-pack script needs no permission prompt"
require_text "$COMMAND" '`acceptance_model` `sonnet`' "the command lists the acceptance model default"
require_text "$COMMAND" '`tier_small_max_lines` 150, `tier_small_max_packages` 1, no `risk_paths`' "the command lists the size-tier defaults"

# Idle passes cost almost as much as working ones: the digest runs before the
# skill loads, and an unchanged pass ends there.
require_text "$COMMAND" '## Idle pass' "the command has an idle-pass check"
require_text "$COMMAND" 'watch-digest --repo <owner>/<repo> --state <scratchpad>/delegator/watch-digest.json' "the idle check runs the digest"
require_text "$COMMAND" 'end the pass without loading the skill' "an unchanged pass never loads the skill"
require_text "$COMMAND" 'When it holds a `ticket` with a PR, schedule nothing' "an idle pass whose ticket has a PR sets no wakeup"
require_text "$COMMAND" 'ticket renew <issue> <ticket_id>' "an idle pass renews a PR-less ticket's marker"
require_text "$COMMAND" 'on the web schedule the next pass 240 minutes out' "an idle web pass with a PR-less ticket sets the 4-hourly safety net"
require_text "$COMMAND" 'Skip this section when the **Bookkeeping script** line reads `none`' "without the script the pass runs in full"
require_text "$COMMAND" 'Bash(tail:*)' "reading a ship log's tail needs no permission prompt"
require_text "$COMMAND" 'A `preflight:` line in the settings file sets `preflight`' "the command reads preflight from the settings"
require_text "$COMMAND" '`claim_ttl` 45 minutes' "the command lists the heartbeat claim TTL"
require_text "$REPO_ROOT/README.md" '"Bash(git worktree prune:*)"' "the README documents the git worktree allow rules"
script_line="$(grep -A1 -F 'Bookkeeping script:' "$COMMAND" | sed -n '2s/^!`\(.*\)`$/\1/p')"
mkdir -p "$SANDBOX/home/.claude/plugins/cache/m/craft/1/skills/delegating-github-issues/scripts"
touch "$SANDBOX/home/.claude/plugins/cache/m/craft/1/skills/delegating-github-issues/scripts/delegate-status"
if [ "$(HOME="$SANDBOX/home" bash -c "$script_line")" = "$SANDBOX/home/.claude/plugins/cache/m/craft/1/skills/delegating-github-issues/scripts/delegate-status" ]; then
  pass "the command finds the bookkeeping script in a plugin install"
else
  fail "the command finds the bookkeeping script in a plugin install"
fi
if [ "$(HOME="$SANDBOX/nowhere" bash -c "$script_line")" = "none" ]; then
  pass "without the script the line reads none"
else
  fail "without the script the line reads none"
fi

if grep -E '^!`[^`]*\bgh ' "$COMMAND" | grep -vq '||'; then
  fail "every gh line before the skill loads tolerates a missing gh"
else
  pass "every gh line before the skill loads tolerates a missing gh"
fi

echo ""

if [ "$FAILURES" -gt 0 ]; then
  echo -e "${RED}$FAILURES test(s) failed${NC}"
  exit 1
fi

echo -e "${GREEN}All tests passed${NC}"
