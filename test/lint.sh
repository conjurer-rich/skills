#!/usr/bin/env bash
#
# Lint and format checks for the repository's shell and Python scripts:
# for shell, `shellcheck` and `shfmt -d`; for Python, `ruff check` and
# `ruff format --check`. Files are picked by extension or shebang, so extensionless
# scripts (scripts/upstream-changes, skills/*/scripts/*) are covered too.
# evals/skills/fixtures/ is skipped: those files are eval inputs.
#
# The tools are pinned in requirements-lint.txt. To fix what this reports:
#   shfmt -i 2 -ci -sr -bn -w <file>
#   ruff format <file>; ruff check --fix <file>
#
# Usage:
#   ./test/lint.sh
#

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SHFMT_FLAGS=(-i 2 -ci -sr -bn)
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

cd "$REPO_ROOT"

echo "Linting and format-checking the shell and Python scripts..."
echo ""

missing=()
for tool in shellcheck shfmt ruff; do
  command -v "$tool" > /dev/null 2>&1 || missing+=("$tool")
done
if [ ${#missing[@]} -gt 0 ]; then
  fail "lint tools installed (missing: ${missing[*]}; run: python3 -m pip install -r requirements-lint.txt)"
  exit 1
fi

shell_files=()
python_files=()
while IFS= read -r -d '' f; do
  [ -f "$f" ] || continue
  case "$f" in
    evals/skills/fixtures/*) continue ;;
    *.sh)
      shell_files+=("$f")
      continue
      ;;
    *.py)
      python_files+=("$f")
      continue
      ;;
    *.*) continue ;;
  esac
  first="$(head -n 1 "$f" 2> /dev/null || true)"
  case "$first" in
    '#!'*bash* | '#!/bin/sh'*) shell_files+=("$f") ;;
    '#!'*python*) python_files+=("$f") ;;
  esac
done < <(git ls-files -z)

if [ ${#shell_files[@]} -eq 0 ] || [ ${#python_files[@]} -eq 0 ]; then
  fail "found shell and Python scripts to check (shell: ${#shell_files[@]}, Python: ${#python_files[@]})"
  exit 1
fi

if out="$(shellcheck -S warning "${shell_files[@]}" 2>&1)"; then
  pass "shellcheck finds no warnings in ${#shell_files[@]} shell scripts"
else
  echo "$out"
  fail "shellcheck finds no warnings in ${#shell_files[@]} shell scripts"
fi

if out="$(shfmt "${SHFMT_FLAGS[@]}" -l "${shell_files[@]}" 2>&1)" && [ -z "$out" ]; then
  pass "shell scripts are formatted (shfmt ${SHFMT_FLAGS[*]})"
else
  echo "$out"
  fail "shell scripts are formatted (shfmt ${SHFMT_FLAGS[*]} -w <file> fixes them)"
fi

if out="$(ruff check --no-cache --force-exclude "${python_files[@]}" 2>&1)"; then
  pass "ruff check passes on ${#python_files[@]} Python scripts"
else
  echo "$out"
  fail "ruff check passes on ${#python_files[@]} Python scripts"
fi

if out="$(ruff format --no-cache --force-exclude --check "${python_files[@]}" 2>&1)"; then
  pass "Python scripts are formatted (ruff format)"
else
  echo "$out"
  fail "Python scripts are formatted (ruff format <file> fixes them)"
fi

echo ""
if [ "$FAILURES" -gt 0 ]; then
  echo -e "${RED}${FAILURES} test(s) failed${NC}"
  exit 1
fi
echo -e "${GREEN}All lint checks passed${NC}"
