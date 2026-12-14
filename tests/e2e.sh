#!/usr/bin/env bash
# End-to-end test for PteroKit. Runs as root on a throwaway machine or container.
#
#   tests/e2e.sh fresh   <nginx|apache|caddy>   install 2.x, update, backup, rollback
#   tests/e2e.sh upgrade <nginx|apache|caddy>   install 1.x, upgrade to 2.x, roll back
#   tests/e2e.sh beta    <nginx|apache|caddy>   install a 2.0.0 beta, update to the newest 2.x
#   tests/e2e.sh all                            install panel + wings (needs systemd + Docker)
set -Eeuo pipefail

cd "$(dirname "$0")/.."
KIT=./pterokit.sh
SCENARIO="${1:?scenario}"
WEB="${2:-nginx}"
PANEL=/var/www/pterodactyl
COMMON=(--yes --domain localhost --no-ssl --email ci@example.com --timezone UTC --no-telemetry)

step()  { printf '\n\e[1;36m######## %s\e[0m\n' "$*"; }
fail()  { printf '\e[1;31mFAIL: %s\e[0m\n' "$*" >&2; exit 1; }
pass()  { printf '\e[1;32mPASS: %s\e[0m\n' "$*"; }

version() { sed -nE "s/^[[:space:]]*'version'[[:space:]]*=>[[:space:]]*'([^']+)'.*/\1/p" "$PANEL/config/app.php"; }

assert_version() { # major
    local v; v="$(version)"
    [[ $v == "$1".* ]] || fail "panel version is '$v', expected $1.x"
    pass "panel version $v"
}

assert_http() {
    local code
    for _ in 1 2 3 4 5; do
        code="$(curl -s -o /tmp/e2e-body -w '%{http_code}' http://localhost/ || true)"
        [[ $code == 200 ]] && break
        sleep 2
    done
    [[ $code == 200 ]] || { tail -n 30 "$PANEL"/storage/logs/*.log 2>/dev/null || true; fail "panel answered HTTP $code"; }
    grep -c '<title>' /tmp/e2e-body >/dev/null || fail "panel page has no <title>"
    pass "panel answers HTTP 200"
}

assert_assets_protected() {
    mkdir -p "$PANEL/public/assets"
    echo secret >"$PANEL/public/assets/.hidden"
    local code; code="$(curl -s -o /dev/null -w '%{http_code}' http://localhost/assets/.hidden || true)"
    rm -f "$PANEL/public/assets/.hidden"
    [[ $code == 403 || $code == 404 ]] || fail "hidden file under /assets/ answered HTTP $code"
    pass "hidden files under /assets/ are refused ($code)"
}

newest_backup() { find /var/backups/pterokit -mindepth 1 -maxdepth 1 -type d -name "$1-*" | sort | tail -n1; }

case "$SCENARIO" in
    fresh)
        step "install panel 2.x ($WEB)"
        $KIT install panel "${COMMON[@]}" --webserver "$WEB"
        assert_version 2; assert_http; assert_assets_protected
        grep -c '^ADMIN_PASSWORD=' /root/pterokit-credentials.txt >/dev/null || fail "credentials file missing"

        step "status"
        $KIT status

        step "update panel --force"
        $KIT update panel --yes --force
        assert_version 2; assert_http

        step "update --check (nothing to do)"
        $KIT update panel --check

        step "backup"
        $KIT backup --yes
        [[ -s $(newest_backup manual)/panel.sql ]] || fail "backup has no panel.sql"

        step "rollback the update"
        $KIT rollback "$(newest_backup update)" --yes
        assert_version 2; assert_http
        ;;

    upgrade)
        step "install panel 1.x ($WEB)"
        $KIT install panel "${COMMON[@]}" --webserver "$WEB" --panel-version 1
        assert_version 1; assert_http

        step "upgrade --check"
        $KIT upgrade --check

        step "upgrade to 2.x"
        $KIT upgrade --yes --without-wings
        assert_version 2; assert_http; assert_assets_protected
        [[ -d ${PANEL}-1.x ]] || fail "1.x directory was not kept"

        step "rollback to 1.x"
        $KIT rollback "$(newest_backup upgrade)" --yes
        assert_version 1; assert_http
        ;;

    beta)
        step "install panel v2.0.0-beta.2 ($WEB)"
        $KIT install panel "${COMMON[@]}" --webserver "$WEB" --release v2.0.0-beta.2
        [[ "$(version)" == 2.0.0-beta.2 ]] || fail "panel version is '$(version)', expected 2.0.0-beta.2"
        assert_http

        step "update beta -> stable (no --force)"
        $KIT update panel --yes
        v="$(version)"
        [[ $v == 2.* && $v != *-* ]] || fail "panel version is '$v' after the update, expected a stable 2.x"
        pass "panel updated from 2.0.0-beta.2 to $v"
        assert_http; assert_assets_protected
        ;;

    all)
        step "install all (panel + wings)"
        $KIT install all "${COMMON[@]}" --webserver "$WEB" --allocations 25565-25570
        assert_version 2; assert_http
        [[ -s /etc/pterodactyl/config.yml ]] || fail "wings config.yml missing"
        sleep 5
        systemctl is-active --quiet wings || { journalctl -u wings -n 50 --no-pager || true; fail "wings is not running"; }
        pass "wings is running ($(wings version | head -n1))"
        n="$(mysql -N -B -e 'SELECT COUNT(*) FROM panel.allocations')"
        [[ $n -eq 6 ]] || fail "expected 6 allocations, found $n"
        pass "node with 6 allocations created"

        step "update wings --force"
        $KIT update wings --yes --force
        systemctl is-active --quiet wings || fail "wings is not running after the update"
        pass "wings updated and running"
        ;;

    *) fail "unknown scenario $SCENARIO" ;;
esac

step "done"
pass "$SCENARIO ($WEB) on $(sed -n 's/^PRETTY_NAME=//p' /etc/os-release | tr -d '"')"
