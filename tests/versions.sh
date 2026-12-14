#!/usr/bin/env bash
# Unit tests for the version comparison in pterokit.sh. Runs anywhere, no root needed.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

# Load only the version helpers from the script.
# shellcheck source=/dev/null
source <(sed -n '/^ver_ge() {/,/^ver_gt()/p' pterokit.sh)

fails=0
check() { # fn A B expected(0|1)
    local got=0
    "$1" "$2" "$3" && got=1
    if [[ $got == "$4" ]]; then
        printf 'ok    %s %s %s\n' "$1" "$2" "$3"
    else
        printf 'FAIL  %s %s %s: expected %s, got %s\n' "$1" "$2" "$3" "$4" "$got"
        fails=$((fails + 1))
    fi
}

# Pre-releases come before their release (SemVer)
check ver_ge 2.0.0-beta.2 v2.0.0        0
check ver_ge v2.0.0       2.0.0-beta.2  1
check ver_gt v2.0.0       2.0.0-beta.2  1
check ver_ge 2.0.0-beta.2 2.0.0-beta.10 0
check ver_ge 2.0.0-rc.1   2.0.0-beta.4  1
check ver_ge 2.0.1-beta.1 2.0.0         1
# Plain versions
check ver_ge 2.0.0  2.0.0   1
check ver_gt 2.0.0  v2.0.0  0
check ver_ge 1.15.3 1.15.2  1
check ver_ge 1.9.0  1.15.0  0
check ver_ge 8.3    8.3     1
check ver_ge 8.2    8.3     0
check ver_ge 10.11.6 10.11  1
check ver_gt 1.13.6 1.13.3  1
check ver_gt 1.13.3 1.13.6  0

[[ $fails -eq 0 ]] || { echo "$fails check(s) failed"; exit 1; }
echo "all version checks passed"
