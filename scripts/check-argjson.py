#!/usr/bin/env python3
"""Fail on a jq --argjson whose value may be larger than one process argument.

Linux caps a single argument at 128 KB, and jq receives an --argjson value as
one. A GitHub payload, or a list that grows with the repository, passes that
cap, and the script then dies with "Argument list too long". Such a value
goes to jq as a file (--slurpfile) or on stdin.

So --argjson may carry only a plain expansion of a variable named below: a
number, a boolean, an id or null. Anything else is refused, a command
substitution included: assign it to a named variable first, so the name says
what it holds.

Usage: check-argjson.py <shell script>...
"""

import re
import sys

# Shell variables that only ever hold one number, boolean or null.
SCALARS = {
    # the clock and the limits a flag sets
    "NOW",
    "CLAIM_TTL",
    "TICKET_TTL",
    "SLOTS",
    "MAX_WORKTREES",
    "MAX_OPEN_PRS",
    "MAX_OPEN_PRS_PER_LOGIN",
    "MAX_CI_FIXES",
    "INTERVAL",
    "MAX_INTERVAL",
    "LIMIT",
    "PICKS",
    "RR_ALL",
    "ADDRESSED",
    "TOOL_CALLS",
    "HANDOFF",
    "FAIL_FAST",
    "DELETE",
    "TICKET",
    "POSITIONAL",
    # one issue, PR or comment number, or null
    "n",
    "id",
    "mine",
    "derived",
    "open_pr",
    "pr_number",
    # counters, and flags the script computes itself
    "rank",
    "round",
    "unblocked",
    "idle",
    "interval",
    "free",
    "code",
    "seconds",
    "now",
    "verification_scope",
    "votes",
}

ARGJSON = re.compile(r"--argjson\s+(\S+)\s+(\S+)")
# "$name", "${name}", "${name:-default}" or "${name[1]}", and nothing more.
PLAIN = re.compile(r'^"\$(?:(\w+)|\{(\w+)(?:\[\d+\])?(?::-[A-Za-z0-9]+)?\})"$')


def problems(path):
    found = []
    with open(path, encoding="utf-8") as handle:
        for number, line in enumerate(handle, 1):
            if line.lstrip().startswith("#"):
                continue
            for name, value in ARGJSON.findall(line):
                # A filter or a closing parenthesis may follow the value.
                value = re.sub(r'(?<=")[)\']+$', "", value)
                match = PLAIN.match(value)
                variable = match and (match.group(1) or match.group(2))
                if variable in SCALARS:
                    continue
                found.append(
                    f"{path}:{number}: --argjson {name} {value} is not a "
                    "known scalar; pass it with --slurpfile or on stdin"
                )
    return found


def main(paths):
    if not paths:
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2
    found = [problem for path in paths for problem in problems(path)]
    for problem in found:
        print(problem)
    if found:
        print("jq takes an --argjson value as one process argument, capped at 128 KB. See scripts/check-argjson.py.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
