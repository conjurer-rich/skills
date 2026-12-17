#!/usr/bin/env bash
#
# PreToolUse hook: block an agent's `git commit` when a staged file is over
# MAX_TOKENS tokens, so no file grows past what an agent can read cheaply.
#
# A token is estimated as bytes / 4. Only staged content is measured (the blob
# in the index, not the working tree), and only files the commit adds, copies
# or modifies; a rename counts as an add. Binary files are skipped. Files no
# agent writes by hand (lockfiles, codegen, vendored copies) opt out in
# `.gitattributes` with `-token-budget`. During a merge, a file already over
# budget in any parent (HEAD or a merge head) is skipped, so merges and
# conflict resolutions never block; ordinary commits still do.
#
# Reads the hook payload on stdin (`cwd`, `tool_input.command`). Acts only on
# a `git commit` (or `git -C <dir> commit`) segment of the command, outside
# quotes. Exit 2 blocks the call and shows stderr to the agent; anything else
# exits 0. Without jq or outside a repository it does nothing.
#
# ponytail: `git commit -a` stages at commit time, so its unstaged changes are
# not measured; measure `git diff HEAD` too if agents start relying on -a.
#
# Register in hooks.json under hooks.PreToolUse with matcher "Bash".

set -u

MAX_TOKENS=5000
BYTES_PER_TOKEN=4
max_bytes=$((MAX_TOKENS * BYTES_PER_TOKEN))

command -v jq > /dev/null 2>&1 || exit 0
payload="$(cat 2> /dev/null || true)"
cwd="$(printf '%s' "$payload" | jq -r '.cwd // empty' 2> /dev/null | tr -d '\r')"
cmd="$(printf '%s' "$payload" | jq -r '.tool_input.command // empty' 2> /dev/null | tr -d '\r')"
[ -n "$cmd" ] || exit 0
[ -n "$cwd" ] || cwd="$PWD"

# The repositories this command commits in: one per `git [-C dir] commit`
# segment. Quoted text is dropped first so a commit message or an echoed
# string never counts.
commit_dirs() {
  local unquoted segment dir
  unquoted="$(printf '%s' "$cmd" | sed -E "s/'[^']*'//g; s/\"[^\"]*\"//g")"
  while IFS= read -r segment; do
    [[ "$segment" =~ ^[[:space:]]*git(([[:space:]]+-[Cc][[:space:]]+[^[:space:]]+)*)[[:space:]]+commit([[:space:]]|$) ]] || continue
    dir="$cwd"
    if [[ "${BASH_REMATCH[1]}" =~ -C[[:space:]]+([^[:space:]]+) ]]; then
      dir="${BASH_REMATCH[1]}"
      [[ "$dir" = /* || "$dir" =~ ^[A-Za-z]: ]] || dir="$cwd/$dir"
    fi
    printf '%s\n' "$dir"
  done < <(printf '%s\n' "$unquoted" | tr ';&|' '\n')
}

# A file over budget in HEAD or a merge head was not made oversized by this
# merge. A path missing in a parent counts as not over budget.
already_over_budget_in_a_parent() {
  local path=$1 rev parent_bytes
  for rev in HEAD "${merge_heads[@]}"; do
    parent_bytes=$(git cat-file -s "$rev:$path" 2> /dev/null) || continue
    ((parent_bytes > max_bytes)) && return 0
  done
  return 1
}

# Prints "<tokens>\t<path>" for each staged file over budget in the current
# directory's repository.
oversized_files() {
  git rev-parse --git-dir > /dev/null 2>&1 || return 0
  merge_heads=()
  if git rev-parse -q --verify MERGE_HEAD > /dev/null; then
    while IFS= read -r head; do
      [[ -n "$head" ]] && merge_heads+=("$head")
    done < "$(git rev-parse --git-path MERGE_HEAD)"
  fi
  local added _deleted path bytes budget
  while IFS=$'\t' read -r -d '' added _deleted path; do
    [[ "$added" == "-" ]] && continue
    bytes=$(git cat-file -s ":$path")
    ((bytes <= max_bytes)) && continue
    ((${#merge_heads[@]} > 0)) && already_over_budget_in_a_parent "$path" && continue
    budget=$(git check-attr --cached token-budget -- "$path")
    [[ "$budget" == *": token-budget: unset" ]] && continue
    printf '%s\t%s\n' "$(((bytes + BYTES_PER_TOKEN - 1) / BYTES_PER_TOKEN))" "$path"
  done < <(git diff --cached --numstat -z --no-renames --diff-filter=ACM)
}

oversized=()
while IFS= read -r dir; do
  while IFS= read -r entry; do
    oversized+=("$entry")
  done < <(cd "$dir" 2> /dev/null && oversized_files)
done < <(commit_dirs)

((${#oversized[@]} == 0)) && exit 0

{
  echo "token budget: ${#oversized[@]} staged file(s) over ${MAX_TOKENS} tokens (tokens = bytes / 4, so ${max_bytes} bytes):"
  echo
  for entry in "${oversized[@]}"; do
    echo "  ${entry%%	*} tokens  ${entry#*	}"
  done
  cat << 'EOF'

Split each file into cohesive files under the budget before committing. Do not
trim comments or minify to squeeze under; split along the file's own seams.

  Source: move each group of functions, types or components that call each
    other more than the rest of the file into a sibling module named for what
    it does. Keep the public import path stable (re-export from the original
    file or the module's index), then run the repository's lint, typecheck
    and build.
  Tests: split by top-level describe block into siblings named for the
    behaviour under test, move shared fixtures into a non-test helper module,
    and confirm the test count is unchanged.
  Markdown: split at `##` headings into a directory named for the original,
    and leave the original path as a short index linking to each part.
  JSON / YAML data: split by top-level key into one file per key, and load
    them from the code that read the original.

If the file is not written by hand (a lockfile, generator output, a vendored
copy), add its path to `.gitattributes` with `-token-budget` instead, and name
the command that regenerates it in the commit message.
EOF
} >&2
exit 2
