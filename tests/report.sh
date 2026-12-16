#!/usr/bin/env bash
# Unit tests for the error report: what is removed before anything is sent.
# Runs anywhere with bash and perl, no root needed.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

# Load only the report helpers from the script.
eval "$(sed -n '/^report_sanitize() {/,/^url_host()/p' pterokit.sh)"

fails=0
check() { # input expected [hide-list]
    local got
    got="$(printf '%s\n' "$1" | REPORT_HIDE="${3:-}" report_sanitize)"
    if [[ $got == "$2" ]]; then
        printf 'ok    %s\n' "$2"
    else
        printf 'FAIL  %s\n      expected: %s\n      got:      %s\n' "$1" "$2" "$got"
        fails=$((fails + 1))
    fi
}

# Known values (domain, passwords) are replaced wherever they appear
check "Requesting a certificate for panel.example.org" "Requesting a certificate for <hidden>" "panel.example.org"
check "mysql: access denied, password Sup3rS3cret!" "mysql: access denied, password <hidden>" "Sup3rS3cret!"
# E-mail and IP addresses
check "Let's Encrypt account admin@example.org" "Let's Encrypt account <email>"
check "connect to 203.0.113.17:3306 failed" "connect to <ip>:3306 failed"
check "listening on 127.0.0.1:8080 and 0.0.0.0:80" "listening on 127.0.0.1:8080 and 0.0.0.0:80"
check "AAAA record 2001:db8::1 found" "AAAA record <ip> found"
check "fe80:0:0:0:200:f8ff:fe21:67cf" "<ip>"
# Not addresses: times, PHP class names, versions
check "2026-12-16 01:30:45 started" "2026-12-16 01:30:45 started"
check "Pterodactyl\\Models\\Node::create failed" "Pterodactyl\\Models\\Node::create failed"
check "PHP 8.3.6 and Panel v2.0.0-beta.2" "PHP 8.3.6 and Panel v2.0.0-beta.2"
# Host names in URLs; well known download hosts stay
check "curl: (6) Could not resolve host https://node1.myhost.net:8080/api" "curl: (6) Could not resolve host https://<host>:8080/api"
check "GET https://github.com/pterodactyl/panel/releases" "GET https://github.com/pterodactyl/panel/releases"
# Passwords and tokens in key=value form, long random strings
check "DB_PASSWORD=hunter2hunter2" "DB_PASSWORD=<hidden>"
check "--token abc" "--token abc"
check "token: abc123" "token: <hidden>"
# Fake key, built at run time so secret scanners do not flag the test
fake_key="base64:$(printf 'Ab1%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14)="
check "APP_KEY=${fake_key}" "APP_KEY=<hidden>"
check "key ${fake_key#base64:} in the log" "key <hidden> in the log"
check "key ptla_8Hk2mQ9xT4vL7nB3cR6yW1zP5sJ0dF8gA2 used" "key <hidden> used"
check "/var/backups/pterokit/upgrade-20261216-013000-1234567890" "/var/backups/pterokit/upgrade-20261216-013000-1234567890"
check "cd /home/connor/pterokit" "cd /home/<user>/pterokit"
# Terminal colors
check $'\e[31m[FAIL]\e[0m  broken' "[FAIL]  broken"

# JSON encoding
got="$(json_str $'a "quoted" \\ line\nnext\ttab')"
want='"a \"quoted\" \\ line\nnext\ttab"'
if [[ $got == "$want" ]]; then echo "ok    json_str"; else echo "FAIL  json_str: $got"; fails=$((fails + 1)); fi
if [[ $(json_str "") == null ]]; then echo "ok    json_str empty"; else echo "FAIL  json_str empty"; fails=$((fails + 1)); fi

[[ $fails -eq 0 ]] || { echo "$fails check(s) failed"; exit 1; }
echo "all report checks passed"
