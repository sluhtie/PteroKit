#!/usr/bin/env bash
#
#   ____  _            _  __ _ _
#  |  _ \| |_ ___ _ __| |/ /(_) |_
#  | |_) | __/ _ \ '__| ' / | | __|
#  |  __/| ||  __/ |  | . \ | | |_
#  |_|    \__\___|_|  |_|\_\|_|\__|
#
# PteroKit - install, update and upgrade Pterodactyl Panel and Wings.
#
#   pterokit.sh                      interactive menu
#   pterokit.sh install panel|wings|all
#   pterokit.sh update  panel|wings|all
#   pterokit.sh upgrade              Panel 1.x -> 2.x
#   pterokit.sh rollback <backup>    undo an update or upgrade
#   pterokit.sh backup | status | help
#
# Follows the official documentation at https://docs.pterodactyl.io
# Community project, not affiliated with or endorsed by the Pterodactyl project.
#
# SPDX-License-Identifier: MIT

set -Eeuo pipefail

PTEROKIT_VERSION="2.0.0"
PTEROKIT_REPO="sluhtie/PteroKit"
PANEL_REPO="pterodactyl/panel"
WINGS_REPO="pterodactyl/wings"

# Used when GitHub cannot be asked for the newest releases
FALLBACK_PANEL_V2="v2.0.0"
FALLBACK_PANEL_V1="v1.15.3"
FALLBACK_WINGS="v1.13.6"

DOCS_V2="https://docs.pterodactyl.io/v2"
DOCS_UPGRADE="${DOCS_V2}/upgrading/upgrading-from-v1"
REPORT_DOCS="https://github.com/${PTEROKIT_REPO}/blob/main/docs/error-reports.md"

# How to run PteroKit again, for the hints it prints. Started with the one-liner
# (bash -c "$(curl ...)"), there is no file to point at.
if [[ -f $0 && $0 == *.sh ]]; then
    SELF="sudo $0"
else
    SELF="sudo bash -c \"\$(curl -fsSL https://pterokit.cc)\" pterokit"
fi

# ----------------------------------------------------------------------------
# Defaults (override with flags, see --help)
# ----------------------------------------------------------------------------
COMMAND=""
TARGET=""
PANEL_DIR="/var/www/pterodactyl"
PANEL_MAJOR=""
RELEASE=""
WINGS_RELEASE=""
BACKUP_ROOT="/var/backups/pterokit"
WEBSERVER="auto"
WEB_USER=""
QUEUE_SERVICE="pteroq"
TARGET_PHP="8.3"
ASSUME_YES=0
SEED_EGGS="ask"
CHECK_ONLY=0
FORCE=0
NO_BACKUP=0
UPDATE_1X_FIRST="ask"
WITH_WINGS="ask"
ROLLBACK_DIR=""
LOG_FILE=""
# Error report after a failure: ask | yes | no (see docs/error-reports.md)
REPORT="ask"
if [[ ${PTEROKIT_NO_REPORT:-0} != 0 || ${DO_NOT_TRACK:-0} != 0 ]]; then REPORT="no"; fi
REPORT_URL="${PTEROKIT_REPORT_URL:-https://pterokit.cc/report}"

# install options
DOMAIN=""
SSL_MODE=""            # letsencrypt | none
LE_EMAIL=""
TIMEZONE=""
ADMIN_EMAIL=""
ADMIN_USER=""
ADMIN_PASSWORD=""
DB_NAME_NEW="panel"
DB_USER_NEW="pterodactyl"
DB_PASS_NEW=""
TELEMETRY=""
# wings options
PANEL_URL=""
WINGS_TOKEN=""
WINGS_NODE=""
NODE_NAME=""
NODE_FQDN=""
ALLOCATIONS=""         # e.g. 25565-25575 or 0.0.0.0:25565-25575
LOCATION_SHORT="main"

# ----------------------------------------------------------------------------
# Runtime state
# ----------------------------------------------------------------------------
STAGE="init"
NEW_DIR=""
OLD_DIR=""
BACKUP_DIR=""
WORK_DIR=""
PHP_VER=""
FPM_SERVICE=""
WEB_GROUP=""
WEB_CONF=""
CURRENT_VERSION=""
TARGET_RELEASE=""
DB_NAME=""
MYSQL_OPTS=()
CREATED_NEW_DIR=0
RECOVERED=0
OS_ID=""
OS_VER=""
DOWNLOAD_URL=""
NGINX_PHP_SOCK_VER=""
MISSING_EXT=()
WARNINGS=()
CREDENTIALS_FILE=""
PANEL_SSL=0
LAST_ERROR=""
ERR_LINE=""
IN_EXIT=0

# ----------------------------------------------------------------------------
# Output helpers
# ----------------------------------------------------------------------------
if [[ -t 1 ]]; then
    C_RED=$'\e[31m'; C_GREEN=$'\e[32m'; C_YELLOW=$'\e[33m'; C_BLUE=$'\e[34m'
    C_CYAN=$'\e[36m'; C_DIM=$'\e[2m'; C_BOLD=$'\e[1m'; C_RESET=$'\e[0m'
else
    C_RED=""; C_GREEN=""; C_YELLOW=""; C_BLUE=""; C_CYAN=""; C_DIM=""; C_BOLD=""; C_RESET=""
fi

info()    { printf '%s[INFO]%s  %s\n' "$C_BLUE" "$C_RESET" "$*"; }
ok()      { printf '%s[ OK ]%s  %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn()    { printf '%s[WARN]%s  %s\n' "$C_YELLOW" "$C_RESET" "$*"; WARNINGS+=("$*"); }
error()   { printf '%s[FAIL]%s  %s\n' "$C_RED" "$C_RESET" "$*" >&2; [[ $IN_EXIT -eq 1 ]] || LAST_ERROR="$*"; }
die()     { error "$*"; exit 1; }
section() { printf '\n%s==> %s%s\n' "$C_BOLD" "$*" "$C_RESET"; }

banner() {
    printf '%s' "$C_CYAN"
    cat <<'EOF'
   ____  _            _  __ _ _
  |  _ \| |_ ___ _ __| |/ /(_) |_
  | |_) | __/ _ \ '__| ' / | | __|
  |  __/| ||  __/ |  | . \ | | |_
  |_|    \__\___|_|  |_|\_\|_|\__|
EOF
    printf '%s  PteroKit v%s%s  %sinstall · update · upgrade Pterodactyl%s\n\n' \
        "$C_BOLD" "$PTEROKIT_VERSION" "$C_RESET" "$C_DIM" "$C_RESET"
}

# Prompts read from the terminal so the script also works when piped into bash.
tty_available() { [[ -r /dev/tty && -w /dev/tty ]] && { : </dev/tty; } 2>/dev/null; }

# confirm "Question" [default y|n]
confirm() {
    local question="$1" default="${2:-n}" answer hint
    if [[ $ASSUME_YES -eq 1 ]]; then
        info "$question -> yes (--yes)"
        return 0
    fi
    tty_available || die "No terminal available to ask: '$question'. Re-run with --yes to accept all prompts."
    [[ $default == y ]] && hint="[Y/n]" || hint="[y/N]"
    while true; do
        printf '%s?%s %s %s ' "$C_YELLOW" "$C_RESET" "$question" "$hint" >/dev/tty
        read -r answer </dev/tty || answer=""
        answer="${answer:-$default}"
        case "${answer,,}" in
            y|yes|j|ja) return 0 ;;
            n|no|nein)  return 1 ;;
        esac
    done
}

# confirm_word "Explanation" WORD - the user has to type WORD exactly.
confirm_word() {
    local text="$1" word="$2" answer
    if [[ $ASSUME_YES -eq 1 ]]; then
        info "$text -> confirmed (--yes)"
        return 0
    fi
    tty_available || die "No terminal available. Re-run with --yes to accept all prompts."
    printf '%s?%s %s\n  Type %s%s%s to continue: ' "$C_YELLOW" "$C_RESET" "$text" "$C_BOLD" "$word" "$C_RESET" >/dev/tty
    read -r answer </dev/tty || answer=""
    [[ $answer == "$word" ]]
}

# ask VAR "Question" [default] - stores the answer in VAR. Keeps VAR if already set.
ask() {
    local __var="$1" question="$2" default="${3:-}" answer
    [[ -n ${!__var:-} ]] && return 0
    if [[ $ASSUME_YES -eq 1 ]] || ! tty_available; then
        [[ -n $default ]] || die "No value for '${question}'. Pass it as an option (see --help)."
        printf -v "$__var" '%s' "$default"
        return 0
    fi
    while true; do
        printf '%s?%s %s%s: ' "$C_YELLOW" "$C_RESET" "$question" "${default:+ [${default}]}" >/dev/tty
        read -r answer </dev/tty || answer=""
        answer="${answer:-$default}"
        [[ -n $answer ]] && break
    done
    printf -v "$__var" '%s' "$answer"
}

# ask_secret VAR "Question" - empty answer keeps VAR empty (caller generates one).
ask_secret() {
    local __var="$1" question="$2" answer
    [[ -n ${!__var:-} ]] && return 0
    [[ $ASSUME_YES -eq 1 ]] && return 0
    tty_available || return 0
    printf '%s?%s %s: ' "$C_YELLOW" "$C_RESET" "$question" >/dev/tty
    read -rs answer </dev/tty || answer=""
    printf '\n' >/dev/tty
    printf -v "$__var" '%s' "$answer"
}

# choose VAR "Question" default option... - numbered list
choose() {
    local __var="$1" question="$2" default="$3" answer i
    shift 3
    local options=("$@")
    [[ -n ${!__var:-} && ${!__var} != auto ]] && return 0
    if [[ $ASSUME_YES -eq 1 ]] || ! tty_available; then
        printf -v "$__var" '%s' "$default"
        return 0
    fi
    printf '%s?%s %s\n' "$C_YELLOW" "$C_RESET" "$question" >/dev/tty
    for i in "${!options[@]}"; do
        printf '   %s%d)%s %s%s\n' "$C_BOLD" "$((i + 1))" "$C_RESET" "${options[$i]}" \
            "$([[ ${options[$i]} == "$default" ]] && printf ' %s(default)%s' "$C_DIM" "$C_RESET")" >/dev/tty
    done
    while true; do
        printf '  Choice [%s]: ' "$default" >/dev/tty
        read -r answer </dev/tty || answer=""
        [[ -z $answer ]] && { printf -v "$__var" '%s' "$default"; return 0; }
        if [[ $answer =~ ^[0-9]+$ ]] && (( answer >= 1 && answer <= ${#options[@]} )); then
            printf -v "$__var" '%s' "${options[$((answer - 1))]}"; return 0
        fi
        for i in "${options[@]}"; do
            [[ $answer == "$i" ]] && { printf -v "$__var" '%s' "$i"; return 0; }
        done
    done
}

usage() {
    cat <<EOF
PteroKit v${PTEROKIT_VERSION} - install, update and upgrade Pterodactyl

Usage:
  sudo ./pterokit.sh                          interactive menu
  sudo ./pterokit.sh install <panel|wings|all> [options]
  sudo ./pterokit.sh install webserver        (re)configure NGINX/Apache/Caddy + HTTPS for a panel
  sudo ./pterokit.sh update  <panel|wings|all> [options]
  sudo ./pterokit.sh upgrade [options]        Panel 1.x -> 2.x
  sudo ./pterokit.sh rollback <backup-dir>    undo an update or upgrade
  sudo ./pterokit.sh backup                   back up the panel (database, .env, files)
  sudo ./pterokit.sh status                   show what is installed and what is new

General options:
  -d, --dir <path>          Panel directory (default: ${PANEL_DIR})
  -r, --release <tag>       Panel release to install, e.g. ${FALLBACK_PANEL_V2} (default: newest)
      --wings-release <tag> Wings release to install, e.g. ${FALLBACK_WINGS} (default: newest)
  -b, --backup-dir <path>   Where backups are created (default: ${BACKUP_ROOT})
  -w, --webserver <name>    nginx | apache | caddy | none (default: auto / nginx)
  -u, --web-user <user>     Web server user (default: owner of the panel dir, else www-data)
  -q, --queue-service <n>   Queue worker systemd unit (default: ${QUEUE_SERVICE})
  -p, --php <version>       PHP version to install: 8.3 or 8.4 (default: ${TARGET_PHP})
  -y, --yes                 Non-interactive: accept every prompt and use defaults
      --report / --no-report
                            After a failure: send / never send an anonymous error report
                            (default: ask; --yes never sends one without --report)
  -c, --check               Only run the checks of update/upgrade, change nothing
  -f, --force               update: reinstall even if already on the target release
      --no-backup           update: skip the backup (not recommended)
      --seed-eggs           Update the default eggs (db:seed)
      --no-seed-eggs        Do not update the default eggs
  -h, --help                Show this help
  -V, --version             Show the PteroKit version

Install options (panel):
      --panel-version <1|2> Major version to install (default: 2)
      --domain <fqdn|ip>    Panel domain or IP address
      --ssl                 Use HTTPS (Let's Encrypt; Caddy gets its own certificate)
      --no-ssl              Plain HTTP
      --email <address>     Admin and Let's Encrypt email
      --admin-user <name>   Admin username (default: admin)
      --admin-password <pw> Admin password (default: generated)
      --timezone <tz>       Panel timezone (default: system timezone)
      --db-name <name>      Database name (default: ${DB_NAME_NEW})
      --db-user <name>      Database user (default: ${DB_USER_NEW})
      --db-password <pw>    Database password (default: generated)
      --telemetry / --no-telemetry

Install options (wings):
      --panel-url <url>     Panel URL for 'wings configure' (auto-deploy)
      --token <token>       Auto-deploy token from Admin -> Nodes -> Configuration
      --node <id>           Node ID for auto-deploy
      --node-name <name>    'install all': name of the node to create (default: hostname)
      --node-fqdn <fqdn>    'install all': node address (default: panel domain)
      --allocations <spec>  Add allocations, e.g. 25565-25575 or 203.0.113.5:25565-25575

Upgrade options (1.x -> 2.x):
      --update-1x-first     Update 1.x to the newest 1.x release before upgrading, if needed
      --with-wings          Also update Wings on this machine afterwards
      --without-wings       Do not touch Wings

Docs: https://github.com/${PTEROKIT_REPO}
EOF
}

# ----------------------------------------------------------------------------
# Generic helpers
# ----------------------------------------------------------------------------

# ver_ge A B -> true if version A >= B. Follows SemVer for pre-releases:
# 2.0.0-beta.2 < 2.0.0-rc.1 < 2.0.0 (plain `sort -V` puts 2.0.0 first).
ver_ge() {
    local a=${1#v} b=${2#v} a_base a_pre="" b_base b_pre=""
    a_base=${a%%-*}; [[ $a == *-* ]] && a_pre=${a#*-}
    b_base=${b%%-*}; [[ $b == *-* ]] && b_pre=${b#*-}
    if [[ $a_base != "$b_base" ]]; then
        [[ "$(printf '%s\n%s\n' "$b_base" "$a_base" | sort -V | head -n1)" == "$b_base" ]]
        return
    fi
    [[ -z $a_pre ]] && return 0        # A is the release, B the same or a pre-release
    [[ -z $b_pre ]] && return 1        # A is a pre-release of release B
    [[ "$(printf '%s\n%s\n' "$b_pre" "$a_pre" | sort -V | head -n1)" == "$b_pre" ]]
}
# ver_gt A B -> true if version A > B
ver_gt() { ver_ge "$1" "$2" && ! ver_ge "$2" "$1"; }

have() { command -v "$1" >/dev/null 2>&1; }

unit_exists() { systemctl list-unit-files "$1.service" --no-legend 2>/dev/null | grep -c "^$1.service" >/dev/null; }

unit_active() { systemctl is-active --quiet "$1" 2>/dev/null; }

# env_get FILE KEY -> value of KEY in a dotenv file, without surrounding quotes
env_get() {
    local file="$1" key="$2" line value
    line="$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "$file" 2>/dev/null | tail -n1 || true)"
    value="${line#*=}"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    if [[ $value =~ ^\"(.*)\"$ ]]; then
        value="$(printf '%s' "${BASH_REMATCH[1]}" | sed -e 's/\\\(["\\]\)/\1/g')"
    elif [[ $value =~ ^\'(.*)\'$ ]]; then
        value="${BASH_REMATCH[1]}"
    fi
    printf '%s' "$value"
}

artisan() { (cd "$1" && shift && php artisan "$@"); }

run_composer() { (cd "$1" && shift && COMPOSER_ALLOW_SUPERUSER=1 composer --no-interaction "$@"); }

mysql_run() { mysql "${MYSQL_OPTS[@]}" "$@"; }

# random_password [length] - letters and digits, always with upper, lower and digit
random_password() {
    local len="${1:-24}" pw=""
    while ! [[ $pw =~ [A-Z] && $pw =~ [a-z] && $pw =~ [0-9] ]]; do
        pw="$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$len" || true)"
    done
    printf '%s' "$pw"
}

# panel_version DIR -> version from config/app.php (e.g. 1.15.3 or 2.0.0)
panel_version() {
    sed -nE "s/^[[:space:]]*'version'[[:space:]]*=>[[:space:]]*'([^']+)'.*/\1/p" "$1/config/app.php" 2>/dev/null | head -n1
}

panel_installed() { [[ -f $PANEL_DIR/artisan && -f $PANEL_DIR/.env ]]; }

wings_bin() { command -v wings 2>/dev/null || { [[ -x /usr/local/bin/wings ]] && echo /usr/local/bin/wings; } || true; }

wings_version() {
    local bin; bin="$(wings_bin)"
    [[ -n $bin ]] || return 0
    "$bin" version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)?' | head -n1 || true
}

wings_arch() {
    case "$(uname -m)" in
        x86_64|amd64)   echo amd64 ;;
        aarch64|arm64)  echo arm64 ;;
        *) die "Unsupported CPU architecture $(uname -m). Wings is built for amd64 and arm64." ;;
    esac
}

# list_tags OWNER/REPO -> all release tags (GitHub API, falls back to git)
list_tags() {
    local repo="$1" out
    out="$(curl -fsSL --max-time 20 -H 'Accept: application/vnd.github+json' \
        "https://api.github.com/repos/${repo}/releases?per_page=100" 2>/dev/null \
        | grep -oE '"tag_name"[[:space:]]*:[[:space:]]*"[^"]+"' | sed -E 's/.*"([^"]+)"$/\1/' || true)"
    if [[ -z $out ]] && have git; then
        out="$(git ls-remote --tags --refs "https://github.com/${repo}.git" 2>/dev/null | awk -F/ '{print $3}' || true)"
    fi
    printf '%s\n' "$out"
}

# latest_tag OWNER/REPO MAJOR -> newest stable vMAJOR.x.y tag, empty if unknown
latest_tag() {
    list_tags "$1" | grep -E "^v$2\.[0-9]+\.[0-9]+$" | sort -V | tail -n1 || true
}

# url_exists URL - HEAD-like check via a 1-byte range request
url_exists() { curl -fsL --max-time 30 -r 0-0 -o /dev/null "$1"; }

cleanup() {
    [[ -n $WORK_DIR && -d $WORK_DIR ]] && rm -rf "$WORK_DIR"
    return 0
}

make_work_dir() {
    [[ -n $WORK_DIR && -d $WORK_DIR ]] && return 0
    WORK_DIR="$(mktemp -d /tmp/pterokit.XXXXXX)"
    chmod 700 "$WORK_DIR"
}

# ----------------------------------------------------------------------------
# Error handling
# ----------------------------------------------------------------------------
on_err() {
    # Only report in the main shell; subshells inherit this trap (set -E)
    [[ $BASHPID == "$$" ]] && ERR_LINE="$1" && error "Command failed (exit $2) at line $1 during stage '${STAGE}'."
    return 0
}

on_exit() {
    local code=$?
    trap - ERR
    IN_EXIT=1
    if [[ $code -ne 0 && $RECOVERED -eq 0 ]]; then
        RECOVERED=1
        case "$STAGE" in
            prepare)
                remove_new_dir
                info "Your 1.x panel was not changed."
                ;;
            maintenance|backup)
                remove_new_dir
                info "Bringing the panel back online ..."
                artisan "$PANEL_DIR" up || true
                systemctl start "$QUEUE_SERVICE" 2>/dev/null || true
                info "Your panel is back online and the database was not changed."
                ;;
            migrate)
                handle_migration_failure
                ;;
            switch|finish)
                error "The upgrade stopped after the directories were swapped."
                error "Check the output above, then either fix the problem or roll back with:"
                error "  $SELF rollback ${BACKUP_DIR}"
                ;;
            update-files)
                error "The update stopped while the panel files were being replaced. The panel is in maintenance mode."
                if [[ -n $BACKUP_DIR ]]; then
                    error "Fix the problem and run the update again, or restore the backup with:"
                    error "  $SELF rollback ${BACKUP_DIR}"
                fi
                ;;
            install-webserver)
                error "The panel is installed, but the web server configuration failed. Fix the problem above, then run:"
                error "  $SELF install webserver"
                ;;
            install-*)
                error "The installation stopped during '${STAGE#install-}'. Fix the problem above and run the install again."
                [[ -n $CREDENTIALS_FILE && -f $CREDENTIALS_FILE ]] && error "Passwords created so far are in ${CREDENTIALS_FILE}."
                ;;
            wings-update)
                restore_wings_binary
                ;;
        esac
        [[ -n $LOG_FILE ]] && error "Full log: ${LOG_FILE}"
        offer_report "$code" || true
    fi
    cleanup
    exit "$code"
}

remove_new_dir() {
    if [[ $CREATED_NEW_DIR -eq 1 && -n $NEW_DIR && -d $NEW_DIR ]]; then
        info "Removing unfinished ${NEW_DIR} ..."
        rm -rf "$NEW_DIR"
        CREATED_NEW_DIR=0
    fi
}

handle_migration_failure() {
    error "The database migration failed."
    error "If the message above says the database is 'missing ... 1.x migration(s)', nothing"
    error "was changed: update 1.x first ('$SELF update panel'), then start the upgrade again."
    if confirm "Restore the database from the backup taken a moment ago (recommended)?" y; then
        restore_database "${BACKUP_DIR}/panel.sql" || error "Database restore failed. Restore it by hand from ${BACKUP_DIR}/panel.sql"
    else
        warn "Database NOT restored. The 1.x panel may not work until you restore it."
    fi
    remove_new_dir
    info "Bringing the 1.x panel back online ..."
    systemctl start "$QUEUE_SERVICE" 2>/dev/null || true
    artisan "$PANEL_DIR" up \
        || error "'php artisan up' failed in ${PANEL_DIR}. Fix the error above, then run it again to leave maintenance mode."
}

# ----------------------------------------------------------------------------
# Error report: after a failure, and only with consent, send a short anonymous
# report so the cause can be found. What is sent: docs/error-reports.md
# ----------------------------------------------------------------------------

# report_sanitize - stdin -> stdout. Removes colors, e-mail and IP addresses, host
# names in URLs, passwords and tokens. Each line of $REPORT_HIDE (known domains,
# passwords, ...) is replaced as well.
report_sanitize() {
    perl -pe '
        BEGIN {
            @hide = sort { length($b) <=> length($a) }
                    grep { length($_) >= 4 && $_ ne "localhost" } split /\n/, ($ENV{REPORT_HIDE} // "");
            $keep = qr/(?:^|\.)(?:github\.com|githubusercontent\.com|pterodactyl\.io|pterokit\.cc|sury\.org|getcomposer\.org|packagist\.org|debian\.org|ubuntu\.com|docker\.com|mariadb\.(?:org|com)|redis\.io|cloudsmith\.io|letsencrypt\.org|php\.net)$/i;
        }
        s/\e\[[0-9;?]*[A-Za-z]//g;
        s/\r//g;
        s/[\w.%+-]+@[\w-]+(?:\.[\w-]+)+/<email>/g;
        for my $h (@hide) { s/\Q$h\E/<hidden>/g }
        s{(https?://)([^/\s:\x27"<>]+)}{ my ($p, $h) = ($1, $2); $h =~ $keep ? "$p$h" : "$p<host>" }ge;
        s/(?<![\w.])(?!127\.0\.0\.1(?![\w.])|0\.0\.0\.0(?![\w.]))(?:\d{1,3}\.){3}\d{1,3}(?![\w.])/<ip>/g;
        s{(?<![\w:.])([0-9A-Fa-f:]{3,39})(?![\w:.])}{ my $s = $1; my $c = ($s =~ tr/://);
            ($c >= 2 && ($s =~ /::/ || $c >= 4) && $s =~ /[0-9A-Fa-f]/) ? "<ip>" : $s }ge;
        s/((?:password|passwd|pwd|token|secret|api[_-]?key|app_key)["\x27]?\s*[=:]\s*)\S+/$1<hidden>/gi;
        s{(?<![\w/])(base64:)?([A-Za-z0-9+/=_-]{32,})}{ my ($b, $t) = ($1 // "", $2);
            (($t =~ tr{/}{}) <= 2 && $t =~ /\d/ && $t =~ /[A-Za-z]/) ? "<hidden>" : "$b$t" }ge;
        s{/home/[^/\s]+}{/home/<user>}g;
        $_ = substr($_, 0, 300) . "\n" if length($_) > 301;
    '
}

# json_str VALUE -> VALUE as a JSON string, or null when empty
json_str() {
    [[ -n $1 ]] || { printf 'null'; return 0; }
    printf '%s' "$1" | perl -0777 -pe 's/(["\\])/\\$1/g; s/\n/\\n/g; s/\t/\\t/g; s/([\x00-\x1f])/sprintf("\\u%04x", ord $1)/ge; $_ = "\"$_\""'
}

url_host() { local h="${1#*://}"; printf '%s' "${h%%[/:]*}"; }

# offer_report EXIT_CODE - called by on_exit after a failed run
offer_report() {
    local code="$1" hide os arch php wings msg log json resp id fqdn
    [[ $REPORT == no || $code -eq 130 ]] && return 0
    # Nothing went wrong in PteroKit when the user said no
    [[ -z $LAST_ERROR || $LAST_ERROR == Aborted* ]] && return 0
    if [[ $REPORT == ask ]] && { [[ $ASSUME_YES -eq 1 ]] || ! tty_available; }; then
        info "No error report was sent. Add --report to send one next time: ${REPORT_DOCS}"
        return 0
    fi
    have perl && have curl || return 0

    fqdn="$(hostname -f 2>/dev/null || true)"
    [[ $fqdn == *.* ]] || fqdn=""
    hide="$(printf '%s\n' "$DOMAIN" "$NODE_FQDN" "$ADMIN_EMAIL" "$LE_EMAIL" "$ADMIN_PASSWORD" "$DB_PASS_NEW" \
        "$WINGS_TOKEN" "$(url_host "$PANEL_URL")" "$fqdn")"
    local envf
    for envf in "$PANEL_DIR/.env" "${NEW_DIR:+$NEW_DIR/.env}"; do
        [[ -n $envf && -f $envf ]] || continue
        hide+=$'\n'"$(env_get "$envf" DB_PASSWORD)"$'\n'"$(env_get "$envf" APP_KEY)"
        hide+=$'\n'"$(url_host "$(env_get "$envf" APP_URL)")"$'\n'"$(env_get "$envf" MAIL_FROM_ADDRESS)"
    done

    os="$(env_get /etc/os-release PRETTY_NAME 2>/dev/null || true)"
    arch="$(uname -m 2>/dev/null || true)"
    php="${PHP_VER:-}"
    [[ -n $php ]] || ! have php || php="$(php -r 'echo PHP_VERSION;' 2>/dev/null || true)"
    wings="$(wings_version 2>/dev/null || true)"
    msg="$(printf '%s\n' "$LAST_ERROR" | REPORT_HIDE="$hide" report_sanitize)"
    log=""
    if [[ -n $LOG_FILE && -f $LOG_FILE ]]; then
        log="$(tail -n 40 "$LOG_FILE" | REPORT_HIDE="$hide" report_sanitize)"
    fi

    section "Error report"
    echo "  You can send this report to the PteroKit developer to help find the cause."
    echo "  Passwords, domains, e-mail and IP addresses are replaced. No IP address is stored,"
    echo "  reports are deleted after 90 days. Details: ${REPORT_DOCS}"
    echo
    local -a rows=(
        "PteroKit" "$PTEROKIT_VERSION"
        "Command" "${COMMAND}${TARGET:+ ${TARGET}}"
        "Stopped at" "${STAGE}${ERR_LINE:+, line ${ERR_LINE}}, exit ${code}"
        "System" "${os:-unknown} (${arch:-?})"
        "Panel" "${CURRENT_VERSION}${TARGET_RELEASE:+ -> ${TARGET_RELEASE}}"
        "Wings" "$wings"
        "PHP" "$php"
        "Web server" "$WEBSERVER"
        "Error" "$msg"
    )
    local i
    for ((i = 0; i < ${#rows[@]}; i += 2)); do
        [[ -n ${rows[i+1]} ]] && printf '  %-12s %s\n' "${rows[i]}" "${rows[i+1]}"
    done
    if [[ -n $log ]]; then
        echo "  Log, last 40 lines:"
        printf '%s\n' "$log" | sed 's/^/    | /'
    fi
    echo

    if [[ $REPORT == ask ]]; then
        confirm "Send this report?" y || { info "Report not sent."; return 0; }
    fi

    json="{\"pterokit\":$(json_str "$PTEROKIT_VERSION"),\"command\":$(json_str "$COMMAND"),\"target\":$(json_str "$TARGET")"
    json+=",\"stage\":$(json_str "$STAGE"),\"exit_code\":${code},\"line\":${ERR_LINE:-null}"
    json+=",\"os\":$(json_str "$os"),\"arch\":$(json_str "$arch"),\"panel\":$(json_str "$CURRENT_VERSION")"
    json+=",\"panel_target\":$(json_str "$TARGET_RELEASE"),\"wings\":$(json_str "$wings"),\"php\":$(json_str "$php")"
    json+=",\"webserver\":$(json_str "$WEBSERVER"),\"message\":$(json_str "$msg"),\"log\":$(json_str "$log")}"

    if ! resp="$(printf '%s' "$json" | curl -fsS --max-time 15 -A "PteroKit/${PTEROKIT_VERSION}" \
            -H 'Content-Type: application/json' --data-binary @- "$REPORT_URL" 2>&1)"; then
        info "The report could not be sent (${resp:-no answer}). Nothing else to do."
        return 0
    fi
    id="$(printf '%s' "$resp" | sed -n 's/.*"id":"\([A-Za-z0-9]*\)".*/\1/p')"
    if [[ -z $id ]]; then
        info "The report could not be sent (unexpected answer). Nothing else to do."
        return 0
    fi
    ok "Report sent, thank you. Report ID: ${id}"
    info "Opening an issue? Mention the report ID: https://github.com/${PTEROKIT_REPO}/issues"
    return 0
}

# ----------------------------------------------------------------------------
# Argument parsing
# ----------------------------------------------------------------------------
parse_args() {
    local positional=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -d|--dir)            PANEL_DIR="${2:?missing value for $1}"; shift 2 ;;
            -r|--release)        RELEASE="${2:?missing value for $1}"; shift 2 ;;
            --wings-release)     WINGS_RELEASE="${2:?missing value for $1}"; shift 2 ;;
            -b|--backup-dir)     BACKUP_ROOT="${2:?missing value for $1}"; shift 2 ;;
            -w|--webserver)      WEBSERVER="${2:?missing value for $1}"; shift 2 ;;
            -u|--web-user)       WEB_USER="${2:?missing value for $1}"; shift 2 ;;
            -q|--queue-service)  QUEUE_SERVICE="${2:?missing value for $1}"; shift 2 ;;
            -p|--php)            TARGET_PHP="${2:?missing value for $1}"; shift 2 ;;
            --panel-version)     PANEL_MAJOR="${2:?missing value for $1}"; shift 2 ;;
            --domain)            DOMAIN="${2:?missing value for $1}"; shift 2 ;;
            --ssl)               SSL_MODE="letsencrypt"; shift ;;
            --no-ssl)            SSL_MODE="none"; shift ;;
            --email)             ADMIN_EMAIL="${2:?missing value for $1}"; shift 2 ;;
            --admin-user)        ADMIN_USER="${2:?missing value for $1}"; shift 2 ;;
            --admin-password)    ADMIN_PASSWORD="${2:?missing value for $1}"; shift 2 ;;
            --timezone)          TIMEZONE="${2:?missing value for $1}"; shift 2 ;;
            --db-name)           DB_NAME_NEW="${2:?missing value for $1}"; shift 2 ;;
            --db-user)           DB_USER_NEW="${2:?missing value for $1}"; shift 2 ;;
            --db-password)       DB_PASS_NEW="${2:?missing value for $1}"; shift 2 ;;
            --telemetry)         TELEMETRY="true"; shift ;;
            --no-telemetry)      TELEMETRY="false"; shift ;;
            --panel-url)         PANEL_URL="${2:?missing value for $1}"; shift 2 ;;
            --token)             WINGS_TOKEN="${2:?missing value for $1}"; shift 2 ;;
            --node)              WINGS_NODE="${2:?missing value for $1}"; shift 2 ;;
            --node-name)         NODE_NAME="${2:?missing value for $1}"; shift 2 ;;
            --node-fqdn)         NODE_FQDN="${2:?missing value for $1}"; shift 2 ;;
            --allocations)       ALLOCATIONS="${2:?missing value for $1}"; shift 2 ;;
            --seed-eggs)         SEED_EGGS="yes"; shift ;;
            --no-seed-eggs)      SEED_EGGS="no"; shift ;;
            --update-1x-first)   UPDATE_1X_FIRST="yes"; shift ;;
            --with-wings)        WITH_WINGS="yes"; shift ;;
            --without-wings)     WITH_WINGS="no"; shift ;;
            -c|--check)          CHECK_ONLY=1; shift ;;
            -f|--force)          FORCE=1; shift ;;
            --no-backup)         NO_BACKUP=1; shift ;;
            -y|--yes)            ASSUME_YES=1; shift ;;
            --report)            REPORT="yes"; shift ;;
            --no-report)         REPORT="no"; shift ;;
            --rollback)          COMMAND="rollback"; ROLLBACK_DIR="${2:?missing value for $1}"; shift 2 ;;
            -h|--help)           usage; exit 0 ;;
            -V|--version)        echo "PteroKit v${PTEROKIT_VERSION}"; exit 0 ;;
            -*)                  usage >&2; die "Unknown option: $1" ;;
            *)                   positional+=("$1"); shift ;;
        esac
    done

    if [[ ${#positional[@]} -gt 0 && -z $COMMAND ]]; then
        COMMAND="${positional[0]}"
        positional=("${positional[@]:1}")
    fi
    case "$COMMAND" in
        ""|menu) COMMAND="menu" ;;
        install|update)
            TARGET="${positional[0]:-}"
            case "$TARGET" in
                panel|wings|all) ;;
                webserver) [[ $COMMAND == install ]] || die "Use: $SELF install webserver" ;;
                "") if [[ $COMMAND == update ]]; then TARGET="auto"; else die "Usage: $SELF install <panel|wings|all>"; fi ;;
                *) die "Unknown target '${TARGET}'. Use panel, wings or all." ;;
            esac
            ;;
        upgrade|status|backup|help) ;;
        rollback) [[ -n $ROLLBACK_DIR ]] || ROLLBACK_DIR="${positional[0]:-}"
                  [[ -n $ROLLBACK_DIR ]] || die "Usage: $SELF rollback <backup-dir>" ;;
        *) usage >&2; die "Unknown command: ${COMMAND}" ;;
    esac
    [[ $COMMAND == help ]] && { usage; exit 0; }

    PANEL_DIR="${PANEL_DIR%/}"
    case "$WEBSERVER" in auto|nginx|apache|caddy|none) ;; *) die "--webserver must be nginx, apache, caddy or none" ;; esac
    case "$TARGET_PHP" in 8.3|8.4) ;; *) die "--php must be 8.3 or 8.4" ;; esac
    case "$PANEL_MAJOR" in ""|1|2) ;; *) die "--panel-version must be 1 or 2" ;; esac
    [[ -n $RELEASE && $RELEASE != v* ]] && RELEASE="v${RELEASE}"
    [[ -n $WINGS_RELEASE && $WINGS_RELEASE != v* ]] && WINGS_RELEASE="v${WINGS_RELEASE}"
    if [[ $COMMAND == upgrade && -n $RELEASE && ! $RELEASE =~ ^v2\. ]]; then
        die "--release must be a 2.x tag for the upgrade, e.g. ${FALLBACK_PANEL_V2}"
    fi
    if [[ $COMMAND == install && -n $RELEASE ]]; then
        [[ $RELEASE =~ ^v([12])\. ]] || die "--release must be a 1.x or 2.x tag"
        PANEL_MAJOR="${BASH_REMATCH[1]}"
    fi
    return 0
}

start_logging() {
    local name="$1"
    mkdir -p /var/log/pterokit && chmod 700 /var/log/pterokit
    LOG_FILE="/var/log/pterokit/${name}-$(date +%Y%m%d-%H%M%S).log"
    touch "$LOG_FILE" && chmod 600 "$LOG_FILE"
    exec > >(tee -a "$LOG_FILE") 2>&1
    info "PteroKit v${PTEROKIT_VERSION} - log: ${LOG_FILE}"
}

# ----------------------------------------------------------------------------
# System checks
# ----------------------------------------------------------------------------
check_root() {
    [[ $EUID -eq 0 ]] || die "Please run PteroKit as root (sudo)."
}

detect_os() {
    OS_ID="unknown"; OS_VER="?"
    if [[ -r /etc/os-release ]]; then
        OS_ID="$(env_get /etc/os-release ID)"
        OS_VER="$(env_get /etc/os-release VERSION_ID)"
    fi
}

check_os() {
    local pretty="unknown"
    detect_os
    [[ -r /etc/os-release ]] && pretty="$(env_get /etc/os-release PRETTY_NAME)"
    case "$OS_ID:$OS_VER" in
        ubuntu:22.04|ubuntu:24.04|ubuntu:26.04|debian:12|debian:13)
            ok "Operating system: ${pretty}" ;;
        ubuntu:*|debian:*)
            warn "Operating system ${pretty} is not on the support list (Ubuntu 22.04/24.04/26.04, Debian 12/13)." ;;
        *)
            warn "Operating system ${pretty} is not Debian/Ubuntu. PteroKit only automates package installs on Debian/Ubuntu." ;;
    esac
}

require_debian_family() {
    [[ $OS_ID == ubuntu || $OS_ID == debian ]] || die "Installing packages is only automated on Ubuntu and Debian. $1"
}

check_tools() {
    local missing=() tool
    for tool in php composer curl tar gzip mysql mysqldump systemctl sort awk sed; do
        have "$tool" || missing+=("$tool")
    done
    [[ ${#missing[@]} -eq 0 ]] || die "Missing required tools: ${missing[*]}"
    if ! COMPOSER_ALLOW_SUPERUSER=1 composer --version --no-interaction 2>/dev/null | grep -cE 'version 2\.' >/dev/null; then
        die "Composer 2 is required. Update it with: composer self-update --2"
    fi
    ok "Required tools found (composer $(COMPOSER_ALLOW_SUPERUSER=1 composer --version --no-interaction 2>/dev/null | awk '{print $3}'))"
}

check_panel_dir() {
    [[ -d $PANEL_DIR ]] || die "No panel found, ${PANEL_DIR} does not exist. Installed somewhere else? Use --dir <path>. No panel yet? Run: $SELF install panel"
    panel_installed || die "${PANEL_DIR} does not look like a Pterodactyl panel (artisan or .env missing)."
    [[ -L $PANEL_DIR ]] && die "${PANEL_DIR} is a symlink. Please pass the real directory with --dir."
    CURRENT_VERSION="$(panel_version "$PANEL_DIR")"

    if [[ -z $WEB_USER ]]; then
        WEB_USER="$(stat -c %U "$PANEL_DIR")"
        [[ $WEB_USER == root || $WEB_USER == UNKNOWN ]] && WEB_USER="www-data"
    fi
    id "$WEB_USER" >/dev/null 2>&1 || die "Web server user '${WEB_USER}' does not exist. Set it with --web-user."
    WEB_GROUP="$(id -gn "$WEB_USER")"
    ok "Web server user: ${WEB_USER}:${WEB_GROUP}"
}

check_modifications() {
    if [[ -e $PANEL_DIR/blueprint.sh || -d $PANEL_DIR/.blueprint ]]; then
        warn "Blueprint was detected. Blueprint extensions and themes do NOT carry over to 2.0."
    fi
    if [[ -d $PANEL_DIR/.git ]] && (cd "$PANEL_DIR" && git status --porcelain 2>/dev/null | grep -c . >/dev/null); then
        warn "The panel directory has local source changes (git). Theme and code changes do NOT carry over."
    fi
}

detect_php() {
    if ! have php; then
        PHP_VER="0"
        warn "PHP is not installed."
        return 0
    fi
    PHP_VER="$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')"
    FPM_SERVICE="php${PHP_VER}-fpm"
}

# check_php MIN - warn if PHP is older than MIN
check_php() {
    detect_php
    if ver_ge "$PHP_VER" "$1"; then
        ok "PHP version: ${PHP_VER}"
    else
        warn "PHP ${PHP_VER} is too old: this needs PHP $1 or newer."
    fi
}

# check_php_extensions [with_intl]
check_php_extensions() {
    local ext missing=() list=(bcmath mbstring pdo_mysql posix xml zip gd curl openssl sodium tokenizer)
    [[ ${1:-1} -eq 1 ]] && list=(intl "${list[@]}")
    for ext in "${list[@]}"; do
        php -m 2>/dev/null | grep -cix "$ext" >/dev/null || missing+=("$ext")
    done
    if [[ ${#missing[@]} -eq 0 ]]; then
        ok "PHP extensions: all present"
    else
        warn "Missing PHP extensions for PHP ${PHP_VER}: ${missing[*]}"
    fi
    MISSING_EXT=("${missing[@]}")
}

detect_webserver() {
    local f
    if [[ $WEBSERVER == auto ]]; then
        WEBSERVER="none"
        for f in /etc/nginx/sites-available/pterodactyl.conf /etc/nginx/conf.d/pterodactyl.conf; do
            [[ -f $f ]] && { WEBSERVER="nginx"; WEB_CONF="$f"; break; }
        done
        if [[ $WEBSERVER == none ]]; then
            for f in /etc/apache2/sites-available/pterodactyl.conf /etc/httpd/conf.d/pterodactyl.conf; do
                [[ -f $f ]] && { WEBSERVER="apache"; WEB_CONF="$f"; break; }
            done
        fi
        if [[ $WEBSERVER == none && -f /etc/caddy/Caddyfile ]] && grep -q "$PANEL_DIR/public" /etc/caddy/Caddyfile; then
            WEBSERVER="caddy"; WEB_CONF="/etc/caddy/Caddyfile"
        fi
        if [[ $WEBSERVER == none ]]; then
            f="$(grep -rlsF "$PANEL_DIR/public" /etc/nginx/sites-available /etc/nginx/conf.d 2>/dev/null | head -n1 || true)"
            [[ -n $f ]] && { WEBSERVER="nginx"; WEB_CONF="$f"; }
        fi
    else
        case "$WEBSERVER" in
            nginx)  for f in /etc/nginx/sites-available/pterodactyl.conf /etc/nginx/conf.d/pterodactyl.conf; do [[ -f $f ]] && { WEB_CONF="$f"; break; }; done ;;
            apache) for f in /etc/apache2/sites-available/pterodactyl.conf /etc/httpd/conf.d/pterodactyl.conf; do [[ -f $f ]] && { WEB_CONF="$f"; break; }; done ;;
            caddy)  [[ -f /etc/caddy/Caddyfile ]] && WEB_CONF="/etc/caddy/Caddyfile" ;;
        esac
    fi

    if [[ $WEBSERVER == none ]]; then
        warn "No web server configuration for the panel was found."
    elif [[ -z $WEB_CONF ]]; then
        warn "${WEBSERVER} selected, but its panel configuration file was not found."
    else
        ok "Web server: ${WEBSERVER} (${WEB_CONF})"
    fi

    if [[ $WEBSERVER == nginx && -n $WEB_CONF ]]; then
        NGINX_PHP_SOCK_VER="$(grep -oE 'php8\.[0-9]+-fpm\.sock' "$WEB_CONF" | head -n1 | sed -E 's/php(8\.[0-9]+)-fpm\.sock/\1/' || true)"
        if [[ -n $NGINX_PHP_SOCK_VER ]]; then
            info "NGINX passes PHP requests to PHP ${NGINX_PHP_SOCK_VER}-FPM."
            FPM_SERVICE="php${NGINX_PHP_SOCK_VER}-fpm"
        fi
    fi
}

check_queue_service() {
    if unit_exists "$QUEUE_SERVICE"; then
        ok "Queue worker: ${QUEUE_SERVICE}.service"
    else
        warn "Queue worker unit '${QUEUE_SERVICE}.service' not found. Use --queue-service if it has another name."
    fi
}

setup_database_access() {
    local env_file="$1" conn host port user pass cnf
    conn="$(env_get "$env_file" DB_CONNECTION)"
    DB_NAME="$(env_get "$env_file" DB_DATABASE)"
    host="$(env_get "$env_file" DB_HOST)"
    port="$(env_get "$env_file" DB_PORT)"
    user="$(env_get "$env_file" DB_USERNAME)"
    pass="$(env_get "$env_file" DB_PASSWORD)"

    case "${conn:-mysql}" in mysql|mariadb) ;; *) die "Unsupported DB_CONNECTION '${conn}'. Only MySQL/MariaDB are supported." ;; esac
    [[ -n $DB_NAME ]] || die "DB_DATABASE is not set in ${env_file}."

    make_work_dir
    cnf="$WORK_DIR/my.cnf"
    pass="${pass//\\/\\\\}"
    pass="${pass//\"/\\\"}"
    (
        umask 077
        printf '[client]\nhost=%s\nport=%s\nuser=%s\npassword="%s"\n' \
            "${host:-127.0.0.1}" "${port:-3306}" "${user:-pterodactyl}" "$pass" >"$cnf"
    )

    MYSQL_OPTS=("--defaults-extra-file=$cnf")
    if mysql_run -e 'SELECT 1' "$DB_NAME" >/dev/null 2>&1; then
        ok "Database connection: ${user}@${host:-127.0.0.1}/${DB_NAME}"
    else
        # Fall back to the local root account (unix socket), like the official guide
        MYSQL_OPTS=()
        if mysql_run -e 'SELECT 1' "$DB_NAME" >/dev/null 2>&1; then
            ok "Database connection: local root account / ${DB_NAME}"
        else
            die "Cannot connect to the database '${DB_NAME}' with the credentials from ${env_file} or as local root."
        fi
    fi
}

pending_migrations() {
    artisan "$PANEL_DIR" migrate:status 2>/dev/null | grep -c 'Pending' || true
}

check_database_version() {
    local version
    version="$(mysql_run -N -B -e 'SELECT VERSION()' 2>/dev/null || true)"
    if [[ -z $version ]]; then
        warn "Could not read the database server version."
    elif [[ ${version,,} == *mariadb* ]]; then
        if ver_ge "${version%%-*}" "10.11"; then ok "Database: MariaDB ${version%%-*}"
        else warn "MariaDB ${version%%-*} is not tested with 2.0 (tested: 10.11 and 11)."; fi
    else
        if ver_ge "${version%%-*}" "8.0"; then ok "Database: MySQL ${version%%-*}"
        else warn "MySQL ${version%%-*} is not tested with 2.0 (tested: 8 and 9)."; fi
    fi
}

# check_disk_space EXTRA_PARENT_MB - space for backups (+ a second panel copy for upgrades)
check_disk_space() {
    local extra="${1:-0}" panel_mb db_mb parent_free backup_free need_parent need_backup
    mkdir -p "$BACKUP_ROOT" && chmod 700 "$BACKUP_ROOT"
    panel_mb="$(du -sm "$PANEL_DIR" 2>/dev/null | awk '{print $1}')"
    db_mb="$(mysql_run -N -B -e "SELECT CEIL(COALESCE(SUM(data_length+index_length),0)/1024/1024) FROM information_schema.tables WHERE table_schema='${DB_NAME}'" 2>/dev/null || echo 0)"
    parent_free="$(df -Pm "$(dirname "$PANEL_DIR")" | awk 'NR==2 {print $4}')"
    backup_free="$(df -Pm "$BACKUP_ROOT" | awk 'NR==2 {print $4}')"
    need_parent=$(( extra > 0 ? panel_mb + extra : 200 ))
    need_backup=$(( NO_BACKUP == 1 ? 0 : panel_mb + db_mb * 2 + 100 ))
    if [[ $(stat -c %d "$(dirname "$PANEL_DIR")") == $(stat -c %d "$BACKUP_ROOT") ]]; then
        need_parent=$(( need_parent + need_backup ))
        need_backup=$need_parent
    fi
    (( parent_free >= need_parent )) || die "Not enough free space in $(dirname "$PANEL_DIR"): ${parent_free} MB free, about ${need_parent} MB needed."
    (( backup_free >= need_backup )) || die "Not enough free space in ${BACKUP_ROOT}: ${backup_free} MB free, about ${need_backup} MB needed."
    ok "Disk space: panel ${panel_mb} MB, database ~${db_mb} MB, enough free space"
}

# resolve_panel_release MAJOR [explicit-tag] -> sets TARGET_RELEASE and DOWNLOAD_URL
resolve_panel_release() {
    local major="$1" tag="${2:-}" fallback
    [[ $major == 2 ]] && fallback="$FALLBACK_PANEL_V2" || fallback="$FALLBACK_PANEL_V1"
    if [[ -z $tag ]]; then
        tag="$(latest_tag "$PANEL_REPO" "$major")"
        if [[ -z $tag ]]; then
            warn "Could not ask GitHub for the newest ${major}.x release, using ${fallback}."
            tag="$fallback"
        fi
    fi
    [[ $tag =~ ^v${major}\. ]] || die "Release ${tag} is not a ${major}.x release."
    TARGET_RELEASE="$tag"
    DOWNLOAD_URL="https://github.com/${PANEL_REPO}/releases/download/${TARGET_RELEASE}/panel.tar.gz"
    url_exists "$DOWNLOAD_URL" || die "Release ${TARGET_RELEASE} has no panel.tar.gz at ${DOWNLOAD_URL}"
    ok "Panel release: ${TARGET_RELEASE}"
    [[ $TARGET_RELEASE == *-* ]] && warn "${TARGET_RELEASE} is a pre-release. Try it on a copy of your panel first."
    return 0
}

resolve_wings_release() {
    local tag="${WINGS_RELEASE:-}"
    if [[ -z $tag ]]; then
        tag="$(latest_tag "$WINGS_REPO" 1)"
        if [[ -z $tag ]]; then
            warn "Could not ask GitHub for the newest Wings release, using ${FALLBACK_WINGS}."
            tag="$FALLBACK_WINGS"
        fi
    fi
    WINGS_RELEASE="$tag"
}

# download FILE URL - tries again when the connection drops. curl's own --retry covers
# busy servers (HTTP 5xx) but not, for example, failed TLS handshakes.
download() {
    local file="$1" url="$2" try rc
    for try in 1 2 3 4 5; do
        rc=0
        curl -fL --retry 3 --connect-timeout 30 --progress-bar -o "$file" "$url" || rc=$?
        [[ $rc -eq 0 ]] && return 0
        [[ $rc -eq 22 || $try -eq 5 ]] && break  # 22: the server refused the file, trying again will not help
        warn "The download was interrupted (curl error ${rc}). Trying again in $((try * 3)) seconds ..."
        sleep $((try * 3))
    done
    die "Download failed (curl error ${rc}): ${url}. Check the internet connection of this server and try again."
}

# download_panel DIR - downloads TARGET_RELEASE into DIR and checks its version
download_panel() {
    local dir="$1" got
    make_work_dir
    info "Downloading Pterodactyl Panel ${TARGET_RELEASE} ..."
    download "$WORK_DIR/panel.tar.gz" "$DOWNLOAD_URL"
    tar -tzf "$WORK_DIR/panel.tar.gz" >/dev/null || die "The downloaded archive is damaged."
    mkdir -p "$WORK_DIR/check"
    tar -xzf "$WORK_DIR/panel.tar.gz" -C "$WORK_DIR/check" ./config/app.php config/app.php 2>/dev/null || true
    got="$(panel_version "$WORK_DIR/check")"
    if [[ -n $got && v${got#v} != "$TARGET_RELEASE" && ${got} != *dev* && ${got} != *canary* ]]; then
        die "The archive contains panel ${got}, not ${TARGET_RELEASE}. Stopping before anything is changed."
    fi
    tar -xzf "$WORK_DIR/panel.tar.gz" -C "$dir"
    [[ -f $dir/artisan ]] || die "The archive does not contain a panel (artisan missing)."
}

# ----------------------------------------------------------------------------
# Package installation (Ubuntu / Debian)
# ----------------------------------------------------------------------------
apt_install() {
    DEBIAN_FRONTEND=noninteractive apt-get -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold install "$@"
}

apt_has() {
    local candidate
    candidate="$(apt-cache policy "$1" 2>/dev/null | sed -n 's/^ *Candidate: *//p' | head -n1)"
    [[ -n $candidate && $candidate != "(none)" ]]
}

# Adds the PHP repository from the official docs if php<v> is not in the APT sources
ensure_php_repo() {
    local v="$1"
    apt_has "php${v}-cli" && return 0
    info "php${v} is not in your APT sources, adding the PHP repository from the official docs ..."
    if [[ $OS_ID == ubuntu && $OS_VER != 26.04 ]]; then
        apt_install software-properties-common
        LC_ALL=C.UTF-8 add-apt-repository -y ppa:ondrej/php
    else
        apt_install curl ca-certificates gnupg2 lsb-release
        echo "deb https://packages.sury.org/php/ $(lsb_release -sc) main" >/etc/apt/sources.list.d/sury-php.list
        curl -fsSL https://packages.sury.org/php/apt.gpg | gpg --dearmor --yes -o /etc/apt/trusted.gpg.d/sury-keyring.gpg
    fi
    apt-get update
    apt_has "php${v}-cli" || die "php${v} is still not available. Check your APT sources."
}

install_php() {
    local v="$1" pkgs
    require_debian_family "Install PHP ${v} by hand."
    section "Installing PHP ${v}"
    apt-get update
    ensure_php_repo "$v"
    pkgs=(php"$v" php"$v"-{common,cli,gd,mysql,mbstring,bcmath,xml,fpm,curl,zip,intl})
    apt_install "${pkgs[@]}"
    update-alternatives --set php "/usr/bin/php${v}"
    PHP_VER="$v"
    FPM_SERVICE="php${v}-fpm"
    systemctl enable --now "$FPM_SERVICE"
    ok "PHP $(php -r 'echo PHP_VERSION;') installed and set as default."
}

install_php_extensions() {
    local ext pkgs=()
    for ext in "$@"; do
        case "$ext" in
            pdo_mysql)                      pkgs+=("php${PHP_VER}-mysql") ;;
            openssl|sodium|tokenizer|posix) pkgs+=("php${PHP_VER}-common") ;;
            *)                              pkgs+=("php${PHP_VER}-${ext}") ;;
        esac
    done
    require_debian_family "Install these PHP extensions by hand: $*"
    mapfile -t pkgs < <(printf '%s\n' "${pkgs[@]}" | sort -u)
    apt_install "${pkgs[@]}"
    if unit_exists "php${PHP_VER}-fpm"; then systemctl restart "php${PHP_VER}-fpm"; fi
    ok "Installed: ${pkgs[*]}"
}

# ensure_php MIN WITH_INTL - installs PHP / extensions when the user agrees
ensure_php() {
    local min="$1" intl="${2:-1}"
    if ! ver_ge "$PHP_VER" "$min"; then
        confirm "Install PHP ${TARGET_PHP} now (packages from the official PHP upgrade guide)?" y \
            || die "PHP ${min} or newer is required. See ${DOCS_V2}/guides/configuration/php-upgrade"
        install_php "$TARGET_PHP"
        check_php_extensions "$intl"
    fi
    if [[ ${#MISSING_EXT[@]} -gt 0 ]]; then
        confirm "Install the missing PHP extensions (${MISSING_EXT[*]})?" y \
            || die "Missing PHP extensions: ${MISSING_EXT[*]}"
        install_php_extensions "${MISSING_EXT[@]}"
    fi

    # NGINX must use an FPM socket of a supported PHP version
    if [[ $WEBSERVER == nginx && -n $WEB_CONF && -n ${NGINX_PHP_SOCK_VER:-} && $NGINX_PHP_SOCK_VER != "$PHP_VER" ]]; then
        if ver_ge "$NGINX_PHP_SOCK_VER" "$min" && unit_exists "php${NGINX_PHP_SOCK_VER}-fpm"; then
            FPM_SERVICE="php${NGINX_PHP_SOCK_VER}-fpm"
            warn "NGINX uses PHP ${NGINX_PHP_SOCK_VER}-FPM but the CLI uses PHP ${PHP_VER}. Make sure both have the same extensions."
        else
            unit_exists "php${PHP_VER}-fpm" || die "php${PHP_VER}-fpm is not installed. Install it: apt install php${PHP_VER}-fpm"
            confirm "NGINX uses PHP ${NGINX_PHP_SOCK_VER}-FPM. Switch it to PHP ${PHP_VER}-FPM?" y \
                || die "The panel must be served by PHP ${min} or newer."
            make_work_dir
            cp -a "$WEB_CONF" "$WORK_DIR/nginx-before-php-switch.conf"
            sed -i -e "s/php8\.[0-9]*-fpm\.sock/php${PHP_VER}-fpm.sock/" "$WEB_CONF"
            systemctl enable --now "php${PHP_VER}-fpm"
            if nginx -t; then
                systemctl reload nginx
                FPM_SERVICE="php${PHP_VER}-fpm"
                NGINX_PHP_SOCK_VER="$PHP_VER"
                ok "NGINX now uses PHP ${PHP_VER}-FPM."
            else
                cp -a "$WORK_DIR/nginx-before-php-switch.conf" "$WEB_CONF"
                die "nginx -t failed after switching the PHP socket. The change was reverted."
            fi
        fi
    fi
    if [[ $WEBSERVER == nginx ]] && ! unit_exists "$FPM_SERVICE"; then
        warn "${FPM_SERVICE}.service not found. Restart your PHP-FPM service by hand afterwards."
    fi
}

install_composer() {
    if have composer && COMPOSER_ALLOW_SUPERUSER=1 composer --version --no-interaction 2>/dev/null | grep -cE 'version 2\.' >/dev/null; then
        ok "Composer 2 is installed"
        return 0
    fi
    info "Installing Composer ..."
    curl -fsSL https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
    ok "Composer installed"
}

# ----------------------------------------------------------------------------
# Backups
# ----------------------------------------------------------------------------

# create_backup KIND - KIND is upgrade, update or manual
create_backup() {
    local kind="$1"
    STAGE="backup"
    section "Backing up the panel"
    BACKUP_DIR="${BACKUP_ROOT%/}/${kind}-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$BACKUP_DIR" && chmod 700 "$BACKUP_DIR"

    info "Dumping database '${DB_NAME}' ..."
    local dump="$BACKUP_DIR/panel.sql"
    make_work_dir
    if ! mysqldump "${MYSQL_OPTS[@]}" --single-transaction --routines --triggers --no-tablespaces "$DB_NAME" >"$dump" 2>"$WORK_DIR/dump.err"; then
        cat "$WORK_DIR/dump.err" >&2
        warn "mysqldump with --routines failed (missing privilege?), retrying without routines ..."
        mysqldump "${MYSQL_OPTS[@]}" --single-transaction --triggers --no-tablespaces "$DB_NAME" >"$dump"
    fi
    tail -n1 "$dump" | grep -c 'Dump completed' >/dev/null || die "The database dump looks incomplete: ${dump}"
    chmod 600 "$dump"

    cp "$PANEL_DIR/.env" "$BACKUP_DIR/panel.env"
    chmod 600 "$BACKUP_DIR/panel.env"

    info "Archiving ${PANEL_DIR} ..."
    tar -czf "$BACKUP_DIR/panel-files.tar.gz" -C "$PANEL_DIR" .
    chmod 600 "$BACKUP_DIR/panel-files.tar.gz"

    if [[ -n $WEB_CONF && -f $WEB_CONF ]]; then
        cp "$WEB_CONF" "$BACKUP_DIR/webserver.conf"
        chmod 600 "$BACKUP_DIR/webserver.conf"
    fi

    write_state "$kind"
    ok "Backup written to ${BACKUP_DIR} ($(du -sh "$BACKUP_DIR" | awk '{print $1}'))"
    info "Keep a copy of panel.env somewhere safe. Without its APP_KEY your data cannot be decrypted."
}

write_state() {
    local f="$BACKUP_DIR/pterokit.state"
    {
        echo "# Written by PteroKit v${PTEROKIT_VERSION} on $(date -Is)"
        printf 'S_KIND=%q\n' "$1"
        printf 'S_PANEL_DIR=%q\n' "$PANEL_DIR"
        printf 'S_OLD_DIR=%q\n' "$OLD_DIR"
        printf 'S_FROM_VERSION=%q\n' "$CURRENT_VERSION"
        printf 'S_TO_RELEASE=%q\n' "$TARGET_RELEASE"
        printf 'S_QUEUE_SERVICE=%q\n' "$QUEUE_SERVICE"
        printf 'S_FPM_SERVICE=%q\n' "$FPM_SERVICE"
        printf 'S_WEBSERVER=%q\n' "$WEBSERVER"
        printf 'S_WEB_CONF=%q\n' "$WEB_CONF"
        printf 'S_WEB_USER=%q\n' "$WEB_USER"
    } >"$f"
    chmod 600 "$f"
}

restore_database() {
    local dump="$1"
    [[ -s $dump ]] || { error "Backup ${dump} is missing or empty."; return 1; }
    info "Restoring database '${DB_NAME}' from ${dump} ..."
    mysql_run -e "DROP DATABASE \`${DB_NAME}\`; CREATE DATABASE \`${DB_NAME}\`;" || return 1
    mysql_run "$DB_NAME" <"$dump" || return 1
    ok "Database restored"
}

cmd_backup() {
    start_logging backup
    section "Backup"
    check_panel_dir
    check_tools
    detect_webserver
    setup_database_access "$PANEL_DIR/.env"
    check_disk_space 0
    TARGET_RELEASE=""
    create_backup manual
    STAGE="done"
    echo
    echo "  Restore it later with: $SELF rollback ${BACKUP_DIR}"
}

# ----------------------------------------------------------------------------
# Rollback (works for backups made by update, upgrade and backup)
# ----------------------------------------------------------------------------
cmd_rollback() {
    local dir="${ROLLBACK_DIR%/}" state failed_dir="" sql envf files
    start_logging rollback
    detect_os

    state="$dir/pterokit.state"
    sql="$dir/panel.sql"; envf="$dir/panel.env"; files="$dir/panel-files.tar.gz"
    if [[ ! -f $state && -f $dir/upgrade.state ]]; then
        # Backups made by ptero-upgrade.sh 1.x
        state="$dir/upgrade.state"; sql="$dir/panel-1.x.sql"; envf="$dir/panel-1.x.env"; files="$dir/panel-1.x-files.tar.gz"
    fi
    [[ -f $state && -f $sql && -f $envf ]] \
        || die "${dir} is not a backup made by PteroKit (pterokit.state, panel.sql or panel.env missing)."

    local S_KIND="upgrade" S_PANEL_DIR="" S_OLD_DIR="" S_FROM_VERSION="" S_TO_RELEASE="" S_QUEUE_SERVICE="" S_FPM_SERVICE="" S_WEBSERVER="" S_WEB_CONF="" S_WEB_USER=""
    [[ $(stat -c %u "$state") -eq 0 ]] || die "${state} is not owned by root. Refusing to read it."
    # shellcheck disable=SC1090
    source "$state"
    PANEL_DIR="$S_PANEL_DIR"; QUEUE_SERVICE="$S_QUEUE_SERVICE"; FPM_SERVICE="$S_FPM_SERVICE"

    section "Restore Pterodactyl ${S_FROM_VERSION:-?} from ${dir}"
    [[ -n $S_TO_RELEASE ]] && info "This backup was taken before the ${S_KIND} to ${S_TO_RELEASE}."
    cat <<EOF
  Backup type     : ${S_KIND}
  Panel directory : ${S_PANEL_DIR}
  Files from      : $([[ -n $S_OLD_DIR && -d $S_OLD_DIR ]] && echo "${S_OLD_DIR}" || echo "${files}")
  Database backup : ${sql}

  This replaces the current panel files and database with the backup.
  Everything changed in the panel since the backup is lost. Servers created
  since then stay on your Wings nodes, changed database passwords must be
  rotated again, and new backups stay in your backup storage.
EOF
    confirm_word "Restore this backup?" "ROLLBACK" || die "Aborted."

    setup_database_access "$envf"

    section "Stopping the panel"
    if [[ -f $PANEL_DIR/artisan ]]; then artisan "$PANEL_DIR" down || true; fi
    if unit_exists "$QUEUE_SERVICE"; then systemctl stop "$QUEUE_SERVICE"; fi

    section "Restoring files"
    if [[ -d $PANEL_DIR ]]; then
        failed_dir="${PANEL_DIR}-replaced-$(date +%Y%m%d-%H%M%S)"
        mv "$PANEL_DIR" "$failed_dir"
        info "Current files moved to ${failed_dir}"
    fi
    if [[ -n $S_OLD_DIR && -d $S_OLD_DIR ]]; then
        mv "$S_OLD_DIR" "$PANEL_DIR"
    else
        [[ -f $files ]] || die "Neither ${S_OLD_DIR:-the old directory} nor ${files} exists. Cannot restore the files."
        mkdir -p "$PANEL_DIR"
        tar -xzf "$files" -C "$PANEL_DIR"
        [[ -n $S_WEB_USER ]] && chown -R "$S_WEB_USER:$(id -gn "$S_WEB_USER")" "$PANEL_DIR"
    fi
    ok "Files are back in ${PANEL_DIR}"

    section "Restoring the database"
    restore_database "$sql" || die "Database restore failed. Restore ${sql} by hand, then run 'php artisan up'."

    if [[ -f $dir/webserver.conf && -n $S_WEB_CONF ]] && ! cmp -s "$dir/webserver.conf" "$S_WEB_CONF"; then
        section "Restoring the web server configuration"
        cp -p "$dir/webserver.conf" "$S_WEB_CONF"
        case "$S_WEBSERVER" in
            nginx)  nginx -t && systemctl reload nginx ;;
            apache) { apachectl configtest || apache2ctl configtest; } && { systemctl reload apache2 2>/dev/null || systemctl reload httpd; } ;;
            caddy)  systemctl reload caddy ;;
        esac || warn "Reloading ${S_WEBSERVER} failed. Check ${S_WEB_CONF}."
    fi

    section "Starting the panel"
    artisan "$PANEL_DIR" cache:clear
    artisan "$PANEL_DIR" config:clear
    artisan "$PANEL_DIR" view:clear
    if unit_exists "$FPM_SERVICE"; then systemctl restart "$FPM_SERVICE"; fi
    if [[ $S_WEBSERVER == apache ]]; then systemctl reload apache2 2>/dev/null || systemctl reload httpd 2>/dev/null || true; fi
    if unit_exists "$QUEUE_SERVICE"; then systemctl start "$QUEUE_SERVICE"; fi
    artisan "$PANEL_DIR" up
    STAGE="done"

    section "Restore finished"
    echo "  The panel runs $(panel_version "$PANEL_DIR") again.${failed_dir:+ The replaced files are in ${failed_dir}.}"
    echo "  Log: ${LOG_FILE}"
}

# ----------------------------------------------------------------------------
# Web server configuration (templates from the official docs)
# ----------------------------------------------------------------------------
nginx_assets_block() {
    cat <<'EOF'
    location ^~ /assets/ {
        location ~ /\. {
            deny all;
        }

        try_files $uri =404;
    }

EOF
}

nginx_php_block() {
    cat <<EOF
    location ~ \.php\$ {
        fastcgi_split_path_info ^(.+\.php)(/.+)\$;
        fastcgi_pass unix:/run/php/php${PHP_VER}-fpm.sock;
        fastcgi_index index.php;
        include fastcgi_params;
        fastcgi_param PHP_VALUE "upload_max_filesize = 100M \n post_max_size=100M";
        fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
        fastcgi_param HTTP_PROXY "";
        fastcgi_intercept_errors off;
        fastcgi_buffer_size 16k;
        fastcgi_buffers 4 16k;
        fastcgi_connect_timeout 300;
        fastcgi_send_timeout 300;
        fastcgi_read_timeout 300;
    }

    location ~ /\.ht {
        deny all;
    }
}
EOF
}

write_nginx_conf() {
    local f="/etc/nginx/sites-available/pterodactyl.conf"
    {
        echo "# Pterodactyl Panel - written by PteroKit on $(date -I)"
        if [[ $PANEL_SSL -eq 1 ]]; then
            cat <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};
    return 301 https://\$server_name\$request_uri;
}

server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name ${DOMAIN};

    root ${PANEL_DIR}/public;
    index index.php;

    access_log /var/log/nginx/pterodactyl.app-access.log;
    error_log  /var/log/nginx/pterodactyl.app-error.log error;

    # Allow larger uploads and longer requests.
    client_max_body_size 100m;
    client_body_timeout 120s;

    sendfile off;

    ssl_certificate /etc/letsencrypt/live/${DOMAIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${DOMAIN}/privkey.pem;
    ssl_session_cache shared:SSL:10m;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers "ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:DHE-RSA-AES128-GCM-SHA256:DHE-RSA-AES256-GCM-SHA384";
    ssl_prefer_server_ciphers on;

    # See https://hstspreload.org/ before you uncomment the next line.
    # add_header Strict-Transport-Security "max-age=15768000; preload;";
    add_header X-Content-Type-Options nosniff;
    add_header X-Robots-Tag none;
    add_header Content-Security-Policy "frame-ancestors 'self'";
    add_header X-Frame-Options DENY;
    add_header Referrer-Policy same-origin;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

EOF
        else
            cat <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    root ${PANEL_DIR}/public;
    index index.html index.htm index.php;
    charset utf-8;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location = /favicon.ico { access_log off; log_not_found off; }
    location = /robots.txt  { access_log off; log_not_found off; }

    access_log off;
    error_log  /var/log/nginx/pterodactyl.app-error.log error;

    # Allow larger uploads and longer requests.
    client_max_body_size 100m;
    client_body_timeout 120s;

    sendfile off;

EOF
        fi
        [[ $PANEL_MAJOR == 2 ]] && nginx_assets_block
        nginx_php_block
    } >"$f"
    if [[ ! -e /proc/net/if_inet6 ]]; then
        # No IPv6 on this machine: NGINX refuses to start with [::] listeners
        sed -i '/listen \[::\]/d' "$f"
        info "IPv6 is not available, leaving out the [::] listeners."
    fi
    rm -f /etc/nginx/sites-enabled/default
    ln -sf "$f" /etc/nginx/sites-enabled/pterodactyl.conf
    WEB_CONF="$f"
    nginx -t || die "nginx -t failed for ${f}."
    systemctl restart nginx
    ok "NGINX configured (${f})"
}

write_apache_conf() {
    local f="/etc/apache2/sites-available/pterodactyl.conf" assets=""
    if [[ $PANEL_MAJOR == 2 ]]; then
        assets="
    <Directory \"${PANEL_DIR}/public/assets\">
        AllowOverride None
        php_admin_flag engine off

        <FilesMatch \"^\\.\">
            Require all denied
        </FilesMatch>
    </Directory>
"
    fi
    {
        echo "# Pterodactyl Panel - written by PteroKit on $(date -I)"
        if [[ $PANEL_SSL -eq 1 ]]; then
            cat <<EOF
<VirtualHost *:80>
    ServerName ${DOMAIN}

    RewriteEngine On
    RewriteCond %{HTTPS} !=on
    RewriteRule ^/?(.*) https://%{SERVER_NAME}/\$1 [R,L]
</VirtualHost>

<VirtualHost *:443>
    ServerName ${DOMAIN}
    DocumentRoot "${PANEL_DIR}/public"

    AllowEncodedSlashes On

    php_value upload_max_filesize 100M
    php_value post_max_size 100M

    <Directory "${PANEL_DIR}/public">
        Require all granted
        AllowOverride all
    </Directory>
${assets}
    SSLEngine on
    SSLCertificateFile /etc/letsencrypt/live/${DOMAIN}/fullchain.pem
    SSLCertificateKeyFile /etc/letsencrypt/live/${DOMAIN}/privkey.pem
</VirtualHost>
EOF
        else
            cat <<EOF
<VirtualHost *:80>
    ServerName ${DOMAIN}
    DocumentRoot "${PANEL_DIR}/public"

    AllowEncodedSlashes On

    php_value upload_max_filesize 100M
    php_value post_max_size 100M

    <Directory "${PANEL_DIR}/public">
        AllowOverride all
        Require all granted
    </Directory>
${assets}</VirtualHost>
EOF
        fi
    } >"$f"
    a2dissite 000-default.conf >/dev/null 2>&1 || true
    a2enmod rewrite >/dev/null
    [[ $PANEL_SSL -eq 1 ]] && a2enmod ssl >/dev/null
    a2ensite pterodactyl.conf >/dev/null
    WEB_CONF="$f"
    apache2ctl configtest || die "apache2ctl configtest failed for ${f}."
    systemctl restart apache2
    ok "Apache configured (${f})"
}

write_caddy_conf() {
    local f="/etc/caddy/Caddyfile" site port global
    [[ -f $f ]] && cp -p "$f" "${f}.pterokit-$(date +%Y%m%d-%H%M%S).bak"
    if [[ $PANEL_SSL -eq 1 ]]; then site="${DOMAIN}"; port=":443"; else site="${DOMAIN}:80"; port=":80"; fi
    global="$(cat <<EOF
{
    servers ${port} {
        timeouts {
            read_body 120s
        }
    }
}
EOF
)"
    {
        echo "# Pterodactyl Panel - written by PteroKit on $(date -I)"
        echo "$global"
        echo
        echo "${site} {"
        echo "    root * ${PANEL_DIR}/public"
        echo
        echo "    file_server"
        echo
        if [[ $PANEL_MAJOR == 2 ]]; then
            cat <<EOF
    @assets-dotfiles path_regexp ^/assets/(.*/)?\.
    respond @assets-dotfiles 403

    @php not path /assets/*
    php_fastcgi @php unix//run/php/php${PHP_VER}-fpm.sock {
EOF
        else
            echo "    php_fastcgi unix//run/php/php${PHP_VER}-fpm.sock {"
        fi
        cat <<EOF
        root ${PANEL_DIR}/public
        index index.php

        env PHP_VALUE "upload_max_filesize = 100M
        post_max_size = 100M"
        env HTTP_PROXY ""
EOF
        [[ $PANEL_SSL -eq 1 ]] && echo '        env HTTPS "on"'
        cat <<'EOF'

        read_timeout 300s
        dial_timeout 300s
        write_timeout 300s
    }

EOF
        [[ $PANEL_SSL -eq 1 ]] && echo '    header Strict-Transport-Security "max-age=16768000; preload;"'
        cat <<EOF
    header X-Content-Type-Options "nosniff"
    header X-Robots-Tag "none"
    header Content-Security-Policy "frame-ancestors 'self'"
    header X-Frame-Options "DENY"
    header Referrer-Policy "same-origin"

    request_body {
        max_size 100m
    }

    respond /.ht* 403

    log {
        output file /var/log/caddy/pterodactyl.log {
            roll_size 100MiB
            roll_keep_for 7d
        }
        level INFO
    }
}
EOF
    } >"$f"
    WEB_CONF="$f"
    caddy validate --config "$f" --adapter caddyfile >/dev/null 2>&1 || warn "caddy validate reported a problem with ${f}."
    systemctl restart caddy
    ok "Caddy configured (${f})"
}

# Insert the /assets/ block before every "location ~ \.php$" in the panel's server blocks.
patch_nginx() {
    local tmp="$WORK_DIR/nginx.conf.new" count
    awk '
        /^[[:space:]]*location[[:space:]]+~[[:space:]]+\\\.php\$/ {
            match($0, /^[[:space:]]*/); ind = substr($0, 1, RLENGTH)
            print ind "location ^~ /assets/ {"
            print ind "    location ~ /\\. {"
            print ind "        deny all;"
            print ind "    }"
            print ""
            print ind "    try_files $uri =404;"
            print ind "}"
            print ""
            n++
        }
        { print }
        END { print n + 0 > "/dev/stderr" }
    ' "$WEB_CONF" >"$tmp" 2>"$WORK_DIR/nginx.count"
    count="$(cat "$WORK_DIR/nginx.count")"
    [[ $count -gt 0 ]] || return 1
    cat "$tmp" >"$WEB_CONF"
    if nginx -t; then
        systemctl reload nginx
        ok "Added the /assets/ block to ${WEB_CONF} (${count}x) and reloaded NGINX"
    else
        cp -p "$BACKUP_DIR/webserver.conf" "$WEB_CONF"
        error "nginx -t failed, the original configuration was restored."
        return 1
    fi
}

# Insert the assets <Directory> after the panel's public <Directory> block.
patch_apache() {
    local tmp="$WORK_DIR/apache.conf.new" count ctl
    if ! (apachectl -M 2>/dev/null || apache2ctl -M 2>/dev/null) | grep -c 'php.*_module' >/dev/null; then
        error "Apache does not use mod_php; the official snippet (php_admin_flag) needs it."
        return 1
    fi
    awk -v pub="$PANEL_DIR/public" '
        {
            print
            line = $0; gsub(/"/, "", line)
            if (line ~ /^[[:space:]]*<Directory[[:space:]]/ && index(line, pub ">") > 0) { inpub = 1; next }
            if (inpub && $0 ~ /^[[:space:]]*<\/Directory>/) {
                inpub = 0
                match($0, /^[[:space:]]*/); ind = substr($0, 1, RLENGTH)
                print ""
                print ind "<Directory \"" pub "/assets\">"
                print ind "    AllowOverride None"
                print ind "    php_admin_flag engine off"
                print ""
                print ind "    <FilesMatch \"^\\.\">"
                print ind "        Require all denied"
                print ind "    </FilesMatch>"
                print ind "</Directory>"
                n++
            }
        }
        END { print n + 0 > "/dev/stderr" }
    ' "$WEB_CONF" >"$tmp" 2>"$WORK_DIR/apache.count"
    count="$(cat "$WORK_DIR/apache.count")"
    [[ $count -gt 0 ]] || return 1
    cat "$tmp" >"$WEB_CONF"
    ctl="apachectl"; have apachectl || ctl="apache2ctl"
    if "$ctl" configtest; then
        if unit_exists apache2; then systemctl reload apache2; else systemctl reload httpd; fi
        ok "Added the assets <Directory> block to ${WEB_CONF} (${count}x) and reloaded Apache"
    else
        cp -p "$BACKUP_DIR/webserver.conf" "$WEB_CONF"
        error "Apache configtest failed, the original configuration was restored."
        return 1
    fi
}

print_manual_webserver_step() {
    warn "Please add the /assets/ block to your web server config by hand (the panel works without it, but themes/extensions need it)."
    case "$WEBSERVER" in
        apache)
            cat <<EOF
  Add inside the panel's <VirtualHost> (the :443 one with SSL), after the existing <Directory> block:

    <Directory "${PANEL_DIR}/public/assets">
        AllowOverride None
        php_admin_flag engine off

        <FilesMatch "^\.">
            Require all denied
        </FilesMatch>
    </Directory>

  Then: apachectl configtest && systemctl reload apache2
EOF
            ;;
        caddy)
            cat <<EOF
  In ${WEB_CONF:-/etc/caddy/Caddyfile}, add to the panel's site block and add @php to php_fastcgi:

    @assets-dotfiles path_regexp ^/assets/(.*/)?\.
    respond @assets-dotfiles 403

    @php not path /assets/*
    php_fastcgi @php unix//run/php/php${PHP_VER}-fpm.sock {

  Then: systemctl reload caddy
EOF
            ;;
        *)
            cat <<'EOF'
  NGINX - add inside the panel's server block (the port 443 one with SSL), next to "location /":

    location ^~ /assets/ {
        location ~ /\. {
            deny all;
        }

        try_files $uri =404;
    }

  Then: nginx -t && systemctl reload nginx
EOF
            ;;
    esac
}

update_webserver_assets() {
    section "Updating the web server configuration"
    if [[ -z $WEB_CONF || ! -f $WEB_CONF ]]; then
        print_manual_webserver_step
        return 0
    fi
    case "$WEBSERVER" in
        nginx)
            if grep -qE 'location[[:space:]]+\^~[[:space:]]+/assets/' "$WEB_CONF"; then
                ok "NGINX already has the /assets/ block"
            elif ! patch_nginx; then
                print_manual_webserver_step
            fi
            ;;
        apache)
            if grep -qF "${PANEL_DIR}/public/assets" "$WEB_CONF"; then
                ok "Apache already has the assets <Directory> block"
            elif ! patch_apache; then
                print_manual_webserver_step
            fi
            ;;
        caddy)
            if grep -qF '@assets-dotfiles' "$WEB_CONF"; then
                ok "Caddyfile already has the assets rules"
            else
                print_manual_webserver_step
            fi
            ;;
        *)
            print_manual_webserver_step
            ;;
    esac
}

http_check() {
    local url code
    url="$(env_get "$PANEL_DIR/.env" APP_URL)"
    [[ -n $url ]] || return 0
    code="$(curl -ks -o /dev/null -w '%{http_code}' --max-time 15 "$url" || true)"
    case "$code" in
        2*|3*) ok "${url} answers with HTTP ${code}" ;;
        *)     warn "${url} answered with HTTP ${code:-no response}. Check the panel in your browser and the log in ${PANEL_DIR}/storage/logs/." ;;
    esac
}

# ----------------------------------------------------------------------------
# install panel
# ----------------------------------------------------------------------------
is_ip() { [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ || $1 == *:*:* ]]; }

default_domain() {
    local d
    d="$(hostname -f 2>/dev/null || true)"
    [[ $d == *.* ]] || d="$(hostname -I 2>/dev/null | awk '{print $1}')"
    printf '%s' "${d:-localhost}"
}

default_timezone() {
    local tz=""
    tz="$(timedatectl show -p Timezone --value 2>/dev/null || true)"
    [[ -z $tz && -r /etc/timezone ]] && tz="$(cat /etc/timezone)"
    printf '%s' "${tz:-UTC}"
}

password_ok() { [[ ${#1} -ge 8 && $1 =~ [A-Z] && $1 =~ [a-z] && $1 =~ [0-9] ]]; }

# Asks again until the password is strong enough. A weak --admin-password stops the run.
ask_admin_password() {
    local rule="The admin password needs at least 8 characters with upper and lower case letters and a number."
    if [[ -n $ADMIN_PASSWORD ]]; then
        password_ok "$ADMIN_PASSWORD" || die "$rule"
        return 0
    fi
    while true; do
        ask_secret ADMIN_PASSWORD "Admin password (leave empty to generate one)"
        [[ -n $ADMIN_PASSWORD ]] || ADMIN_PASSWORD="$(random_password 20)"
        password_ok "$ADMIN_PASSWORD" && return 0
        warn "$rule Please try again."
        ADMIN_PASSWORD=""
    done
}

gather_panel_install() {
    section "Panel settings"
    [[ $WEBSERVER == auto ]] && WEBSERVER=""
    choose PANEL_MAJOR "Which major version do you want to install?" "2" "2" "1"
    ask DOMAIN "Panel domain (or IP address)" "$(default_domain)"
    if is_ip "$DOMAIN"; then
        [[ $SSL_MODE == letsencrypt ]] && warn "Let's Encrypt needs a domain name, ${DOMAIN} is an IP address. Using HTTP."
        SSL_MODE="none"
    fi
    choose WEBSERVER "Which web server?" "nginx" "nginx" "apache" "caddy"
    [[ $WEBSERVER == none ]] && die "The installer needs a web server (nginx, apache or caddy)."
    if [[ -z $SSL_MODE ]]; then
        if confirm "Use HTTPS with a free Let's Encrypt certificate? (the domain must already point at this server)" y; then
            SSL_MODE="letsencrypt"
        else
            SSL_MODE="none"
        fi
    fi
    [[ $SSL_MODE == letsencrypt ]] && PANEL_SSL=1
    ask ADMIN_EMAIL "Admin email address (also used for Let's Encrypt)" "admin@${DOMAIN}"
    ask ADMIN_USER "Admin username" "admin"
    ask_admin_password
    ask TIMEZONE "Timezone" "$(default_timezone)"
    [[ -n $DB_PASS_NEW ]] || DB_PASS_NEW="$(random_password 32)"
    if [[ -z $TELEMETRY ]]; then
        if confirm "Send anonymous telemetry to the Pterodactyl project?" y; then TELEMETRY="true"; else TELEMETRY="false"; fi
    fi
    LE_EMAIL="$ADMIN_EMAIL"
}

print_panel_plan() {
    cat <<EOF
  Panel         : Pterodactyl ${TARGET_RELEASE} in ${PANEL_DIR}
  URL           : $([[ $PANEL_SSL -eq 1 ]] && echo https || echo http)://${DOMAIN}
  Web server    : ${WEBSERVER}$([[ $PANEL_SSL -eq 1 ]] && { [[ $WEBSERVER == caddy ]] && echo ' (automatic HTTPS)' || echo " + Let's Encrypt"; })
  PHP           : ${TARGET_PHP}
  Database      : MariaDB, database '${DB_NAME_NEW}', user '${DB_USER_NEW}'@'127.0.0.1'
  Cache / queue : Redis
  Admin         : ${ADMIN_USER} <${ADMIN_EMAIL}>
  Timezone      : ${TIMEZONE}
EOF
}

install_panel_packages() {
    local pkgs=()
    STAGE="install-packages"
    section "Installing dependencies"
    export DEBIAN_FRONTEND=noninteractive
    apt-get update
    apt_install curl ca-certificates gnupg lsb-release tar unzip cron
    ensure_php_repo "$TARGET_PHP"

    if [[ $OS_ID == debian && $OS_VER == 12 ]]; then
        if ! ls /etc/apt/sources.list.d/mariadb* >/dev/null 2>&1; then
            curl -LsS https://r.mariadb.com/downloads/mariadb_repo_setup | bash
        fi
    fi
    if [[ $WEBSERVER == caddy ]] && ! apt_has caddy; then
        apt_install debian-keyring debian-archive-keyring apt-transport-https
        curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
        curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' >/etc/apt/sources.list.d/caddy-stable.list
    fi
    apt-get update

    local v="$TARGET_PHP"
    pkgs=(php"$v" php"$v"-{common,cli,gd,mysql,mbstring,bcmath,xml,curl,zip,intl} mariadb-server redis-server)
    case "$WEBSERVER" in
        nginx)  pkgs+=(php"$v"-fpm nginx) ;;
        apache) pkgs+=(apache2 libapache2-mod-php"$v") ;;
        caddy)  pkgs+=(php"$v"-fpm caddy) ;;
    esac
    if [[ $PANEL_SSL -eq 1 ]]; then
        case "$WEBSERVER" in
            nginx)  pkgs+=(certbot python3-certbot-nginx) ;;
            apache) pkgs+=(certbot python3-certbot-apache) ;;
        esac
    fi
    apt_install "${pkgs[@]}"
    update-alternatives --set php "/usr/bin/php${v}" >/dev/null 2>&1 || true
    PHP_VER="$v"
    FPM_SERVICE="php${v}-fpm"
    systemctl enable --now mariadb redis-server
    [[ $WEBSERVER != apache ]] && systemctl enable --now "$FPM_SERVICE"
    install_composer
    ok "Dependencies installed"
}

obtain_certificate() {
    STAGE="install-ssl"
    [[ $PANEL_SSL -eq 1 && $WEBSERVER != caddy ]] || return 0
    section "Requesting a Let's Encrypt certificate for ${DOMAIN}"
    if [[ -f /etc/letsencrypt/live/${DOMAIN}/fullchain.pem ]]; then
        ok "A certificate for ${DOMAIN} already exists"
        return 0
    fi
    local plugin="--nginx" hook="systemctl reload nginx"
    [[ $WEBSERVER == apache ]] && { plugin="--apache"; hook="systemctl reload apache2"; }
    if certbot certonly "$plugin" -d "$DOMAIN" --non-interactive --agree-tos -m "$LE_EMAIL" --deploy-hook "$hook"; then
        ok "Certificate created"
    else
        warn "Let's Encrypt could not issue a certificate for ${DOMAIN} (does the domain point at this server, is port 80 open?)."
        confirm "Continue with plain HTTP instead?" y || die "Aborted. Fix DNS/firewall and run the install again."
        PANEL_SSL=0
        SSL_MODE="none"
    fi
}

create_database() {
    STAGE="install-database"
    section "Creating the database"
    local esc_pass="${DB_PASS_NEW//\'/\'\'}" tables
    tables="$(mysql -N -B -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME_NEW}'" 2>/dev/null || echo 0)"
    if [[ ${tables:-0} -gt 0 ]]; then
        die "The database '${DB_NAME_NEW}' already exists and has tables. Use another --db-name or remove it first."
    fi
    mysql <<SQL
CREATE USER IF NOT EXISTS '${DB_USER_NEW}'@'127.0.0.1' IDENTIFIED BY '${esc_pass}';
ALTER USER '${DB_USER_NEW}'@'127.0.0.1' IDENTIFIED BY '${esc_pass}';
CREATE DATABASE IF NOT EXISTS \`${DB_NAME_NEW}\`;
GRANT ALL PRIVILEGES ON \`${DB_NAME_NEW}\`.* TO '${DB_USER_NEW}'@'127.0.0.1' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL
    ok "Database '${DB_NAME_NEW}' and user '${DB_USER_NEW}'@'127.0.0.1' created"
}

save_credentials() {
    CREDENTIALS_FILE="/root/pterokit-credentials.txt"
    (
        umask 077
        {
            [[ -s $CREDENTIALS_FILE ]] && echo
            echo "# PteroKit - Pterodactyl credentials for ${PANEL_DIR} ($(date -Is))"
            echo "# Keep this file safe, then delete it or move it into your password manager."
            echo "PANEL_URL=$(env_get "$PANEL_DIR/.env" APP_URL)"
            echo "ADMIN_USERNAME=${ADMIN_USER}"
            echo "ADMIN_EMAIL=${ADMIN_EMAIL}"
            echo "ADMIN_PASSWORD=${ADMIN_PASSWORD}"
            echo "DB_DATABASE=${DB_NAME_NEW}"
            echo "DB_USERNAME=${DB_USER_NEW}"
            echo "DB_PASSWORD=${DB_PASS_NEW}"
            grep -E '^APP_KEY=' "$PANEL_DIR/.env" || true
        } >>"$CREDENTIALS_FILE"
    )
}

setup_panel_app() {
    local url
    STAGE="install-panel"
    section "Installing Pterodactyl Panel ${TARGET_RELEASE}"
    mkdir -p "$PANEL_DIR"
    download_panel "$PANEL_DIR"
    (cd "$PANEL_DIR" && chmod -R 755 storage/* bootstrap/cache/)

    [[ -f $PANEL_DIR/.env ]] || cp "$PANEL_DIR/.env.example" "$PANEL_DIR/.env"
    run_composer "$PANEL_DIR" install --no-dev --optimize-autoloader
    if [[ -z $(env_get "$PANEL_DIR/.env" APP_KEY) ]]; then
        artisan "$PANEL_DIR" key:generate --force
    fi

    STAGE="install-environment"
    section "Configuring the environment"
    [[ $PANEL_SSL -eq 1 ]] && url="https://${DOMAIN}" || url="http://${DOMAIN}"
    artisan "$PANEL_DIR" p:environment:setup --no-interaction \
        --author="$ADMIN_EMAIL" --url="$url" --timezone="$TIMEZONE" \
        --cache=redis --session=redis --queue=redis \
        --redis-host=127.0.0.1 --redis-pass= --redis-port=6379 \
        --settings-ui=true --telemetry="$TELEMETRY"
    artisan "$PANEL_DIR" p:environment:database --no-interaction \
        --host=127.0.0.1 --port=3306 --database="$DB_NAME_NEW" \
        --username="$DB_USER_NEW" --password="$DB_PASS_NEW"
    save_credentials

    if [[ $ASSUME_YES -eq 0 ]] && tty_available && confirm "Set up email (SMTP) now? You can do this later with 'php artisan p:environment:mail'." n; then
        artisan "$PANEL_DIR" p:environment:mail </dev/tty
    fi

    STAGE="install-migrate"
    section "Creating the database tables and default eggs"
    artisan "$PANEL_DIR" migrate --seed --force

    STAGE="install-user"
    section "Creating the admin user"
    artisan "$PANEL_DIR" p:user:make --no-interaction --email="$ADMIN_EMAIL" --username="$ADMIN_USER" \
        --name-first=Admin --name-last=User --password="$ADMIN_PASSWORD" --admin=1

    WEB_USER="${WEB_USER:-www-data}"
    chown -R "$WEB_USER:$(id -gn "$WEB_USER")" "$PANEL_DIR"/*
    ok "Panel files installed"
}

setup_queue_and_cron() {
    STAGE="install-services"
    section "Queue worker and scheduler"
    local cron_line="* * * * * php ${PANEL_DIR}/artisan schedule:run >> /dev/null 2>&1"
    if ! crontab -l 2>/dev/null | grep -cF "${PANEL_DIR}/artisan schedule:run" >/dev/null; then
        (crontab -l 2>/dev/null || true; echo "$cron_line") | crontab -
        ok "Cron entry added"
    else
        ok "Cron entry already present"
    fi
    if [[ ! -f /etc/systemd/system/${QUEUE_SERVICE}.service ]]; then
        cat >"/etc/systemd/system/${QUEUE_SERVICE}.service" <<EOF
# Pterodactyl Queue Worker - written by PteroKit
[Unit]
Description=Pterodactyl Queue Worker
After=redis-server.service

[Service]
User=${WEB_USER:-www-data}
Group=$(id -gn "${WEB_USER:-www-data}")
Restart=always
ExecStart=/usr/bin/php ${PANEL_DIR}/artisan queue:work --queue=high,standard,low --sleep=3 --tries=3
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
    fi
    systemctl daemon-reload
    systemctl enable --now redis-server
    systemctl enable --now "${QUEUE_SERVICE}.service"
    ok "Queue worker ${QUEUE_SERVICE} running"
}

install_panel() {
    STAGE="install-checks"
    section "Checks"
    check_os
    require_debian_family "Follow ${DOCS_V2}/panel/getting-started by hand."
    if panel_installed; then
        die "A panel is already installed in ${PANEL_DIR} ($(panel_version "$PANEL_DIR")). Use '$SELF update panel' or '$SELF upgrade'."
    fi
    gather_panel_install
    resolve_panel_release "$PANEL_MAJOR" "$RELEASE"

    section "Installation plan"
    print_panel_plan
    echo
    confirm "Install the panel now?" y || die "Aborted. Nothing was changed."

    install_panel_packages
    obtain_certificate
    create_database
    setup_panel_app
    setup_queue_and_cron
    STAGE="install-webserver"
    section "Configuring ${WEBSERVER}"
    case "$WEBSERVER" in
        nginx)  write_nginx_conf ;;
        apache) write_apache_conf ;;
        caddy)  write_caddy_conf ;;
    esac
    STAGE="install-done"
    http_check
}

print_panel_summary() {
    cat <<EOF

  ${C_BOLD}Panel${C_RESET}
    URL        : $(env_get "$PANEL_DIR/.env" APP_URL)
    Admin      : ${ADMIN_USER} <${ADMIN_EMAIL}>
    Passwords  : ${CREDENTIALS_FILE}  (root only, not written to the log)

  ${C_BOLD}Back up your APP_KEY now${C_RESET} - without it encrypted data is lost, even with a database backup:
    grep APP_KEY ${PANEL_DIR}/.env
EOF
}

# ----------------------------------------------------------------------------
# install wings
# ----------------------------------------------------------------------------
check_virtualization() {
    local virt
    virt="$(systemd-detect-virt 2>/dev/null || true)"
    case "$virt" in
        openvz|lxc|lxc-libvirt)
            warn "Virtualization '${virt}' detected. Wings needs Docker and probably will not run here (KVM always works)."
            confirm "Continue anyway?" n || die "Aborted."
            ;;
        *) ok "Virtualization: ${virt:-unknown}" ;;
    esac
    case "$(uname -r)" in
        *-grs-ipv6-64|*-mod-std-ipv6-64)
            warn "Your kernel ($(uname -r)) is a modified host kernel that may lack Docker features. Ask your host for the standard kernel." ;;
    esac
}

install_docker() {
    if have docker; then
        ok "Docker is installed ($(docker --version 2>/dev/null | awk '{print $3}' | tr -d ,))"
    else
        info "Installing Docker with get.docker.com ..."
        curl -fsSL https://get.docker.com/ | CHANNEL=stable bash
    fi
    systemctl enable --now docker
    local kernel; kernel="$(uname -r | cut -d- -f1)"
    if ! ver_ge "$kernel" "6.1" && docker info 2>&1 | grep -c 'No swap limit support' >/dev/null; then
        warn "Docker cannot limit swap on kernel ${kernel}. Optional: add swapaccount=1 to GRUB_CMDLINE_LINUX_DEFAULT, run update-grub and reboot."
    fi
}

download_wings() {
    local arch url tmp
    arch="$(wings_arch)"
    resolve_wings_release
    url="https://github.com/${WINGS_REPO}/releases/download/${WINGS_RELEASE}/wings_linux_${arch}"
    make_work_dir
    tmp="$WORK_DIR/wings"
    info "Downloading Wings ${WINGS_RELEASE} (${arch}) ..."
    download "$tmp" "$url"
    chmod 0755 "$tmp"
    "$tmp" version >/dev/null 2>&1 || die "The downloaded Wings binary does not run."
}

write_wings_service() {
    [[ -f /etc/systemd/system/wings.service ]] && return 0
    cat >/etc/systemd/system/wings.service <<'EOF'
# Pterodactyl Wings - written by PteroKit
[Unit]
Description=Pterodactyl Wings Daemon
After=docker.service
Requires=docker.service
PartOf=docker.service

[Service]
User=root
WorkingDirectory=/etc/pterodactyl
LimitNOFILE=4096
PIDFile=/var/run/wings/daemon.pid
ExecStart=/usr/local/bin/wings
Restart=on-failure
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
}

# Create a location, node and allocations on the local panel and write config.yml
configure_wings_local_panel() {
    local scheme="http" out node_id loc_id mem disk ip ports start end ip_part sql p
    setup_database_access "$PANEL_DIR/.env"
    [[ -n $NODE_NAME ]] || NODE_NAME="$(hostname -s 2>/dev/null || echo node1)"
    [[ -n $NODE_FQDN ]] || NODE_FQDN="${DOMAIN:-$(env_get "$PANEL_DIR/.env" APP_URL | sed -E 's#^https?://##; s#/.*$##')}"
    [[ -f /etc/letsencrypt/live/${NODE_FQDN}/fullchain.pem ]] && scheme="https"
    if [[ $(env_get "$PANEL_DIR/.env" APP_URL) == https://* && $scheme == http ]]; then
        warn "The panel uses HTTPS but there is no certificate for ${NODE_FQDN} in /etc/letsencrypt/live. Browsers will block the console until Wings has one."
    fi

    node_id="$(mysql_run -N -B "$DB_NAME" -e "SELECT id FROM nodes WHERE name='${NODE_NAME//\'/\'\'}' LIMIT 1" 2>/dev/null || true)"
    if [[ -z $node_id ]]; then
        loc_id="$(mysql_run -N -B "$DB_NAME" -e "SELECT id FROM locations ORDER BY id LIMIT 1" 2>/dev/null || true)"
        if [[ -z $loc_id ]]; then
            artisan "$PANEL_DIR" p:location:make --no-interaction --short="$LOCATION_SHORT" --long="Created by PteroKit"
            loc_id="$(mysql_run -N -B "$DB_NAME" -e "SELECT id FROM locations WHERE short='${LOCATION_SHORT}'")"
        fi
        mem="$(awk '/MemTotal/ {printf "%d", $2/1024}' /proc/meminfo)"
        disk="$(df -Pm /var/lib 2>/dev/null | awk 'NR==2 {print $2}')"
        out="$(artisan "$PANEL_DIR" p:node:make --no-interaction --name="$NODE_NAME" --description="Created by PteroKit" \
            --locationId="$loc_id" --fqdn="$NODE_FQDN" --public=1 --scheme="$scheme" --proxy=0 --maintenance=0 \
            --maxMemory="$mem" --overallocateMemory=0 --maxDisk="$disk" --overallocateDisk=0 --uploadSize=100 \
            --daemonListeningPort=8080 --daemonSFTPPort=2022 --daemonBase=/var/lib/pterodactyl/volumes)"
        echo "$out"
        node_id="$(grep -oE 'id of [0-9]+' <<<"$out" | grep -oE '[0-9]+' | tail -n1 || true)"
        [[ -n $node_id ]] || die "Could not create the node in the panel."
        ok "Node '${NODE_NAME}' (ID ${node_id}) created on the panel"
    else
        ok "Node '${NODE_NAME}' already exists (ID ${node_id})"
    fi

    mkdir -p /etc/pterodactyl
    artisan "$PANEL_DIR" p:node:configuration "$node_id" --format=yaml >/etc/pterodactyl/config.yml
    chmod 600 /etc/pterodactyl/config.yml
    ok "Wings configuration written to /etc/pterodactyl/config.yml"

    if [[ -z $ALLOCATIONS && $ASSUME_YES -eq 0 ]] && tty_available; then
        printf '%s?%s Add allocations now? Enter a port range like 25565-25575, or leave empty to skip: ' "$C_YELLOW" "$C_RESET" >/dev/tty
        read -r ALLOCATIONS </dev/tty || ALLOCATIONS=""
    fi
    if [[ -n $ALLOCATIONS ]]; then
        if [[ $ALLOCATIONS == *:* ]]; then ip_part="${ALLOCATIONS%:*}"; ports="${ALLOCATIONS##*:}"
        else ip_part="$(hostname -I | awk '{print $1}')"; ports="$ALLOCATIONS"; fi
        ip="$ip_part"
        [[ $ports =~ ^([0-9]+)(-([0-9]+))?$ ]] || die "--allocations must look like 25565-25575 or IP:25565-25575"
        start="${BASH_REMATCH[1]}"; end="${BASH_REMATCH[3]:-$start}"
        (( start >= 1024 && end <= 65535 && start <= end && end - start < 1000 )) || die "Invalid port range ${ports} (1024-65535, at most 1000 ports)."
        sql="INSERT IGNORE INTO allocations (node_id, ip, port, created_at, updated_at) VALUES "
        for (( p = start; p <= end; p++ )); do
            sql+="(${node_id}, '${ip}', ${p}, NOW(), NOW())"
            (( p < end )) && sql+=", "
        done
        mysql_run "$DB_NAME" -e "${sql};"
        ok "Allocations ${ip}:${start}-${end} added to node ${node_id}"
    fi
}

install_wings() {
    STAGE="install-wings"
    section "Installing Wings"
    check_os
    require_debian_family "Follow ${DOCS_V2}/wings/installing by hand."
    check_virtualization
    [[ -n $(wings_bin) ]] && info "Wings $(wings_version) is already installed; it will be replaced with the newest release."

    if [[ $COMMAND == install && $TARGET == wings && $ASSUME_YES -eq 0 ]]; then
        confirm "Install Docker and Wings on this machine now?" y || die "Aborted. Nothing was changed."
    fi

    install_docker
    mkdir -p /etc/pterodactyl
    download_wings
    install -m 0755 "$WORK_DIR/wings" /usr/local/bin/wings
    ok "Wings ${WINGS_RELEASE} installed to /usr/local/bin/wings"
    write_wings_service

    # Wings on a node with its own domain + HTTPS needs a certificate
    if [[ $TARGET == wings && -n $DOMAIN && $SSL_MODE == letsencrypt && ! -f /etc/letsencrypt/live/${DOMAIN}/fullchain.pem ]]; then
        apt_install certbot
        certbot certonly --standalone -d "$DOMAIN" --non-interactive --agree-tos -m "${ADMIN_EMAIL:-admin@${DOMAIN}}" \
            --deploy-hook "systemctl restart wings" || warn "Could not create a certificate for ${DOMAIN}."
    fi
    if [[ -d /etc/letsencrypt/renewal-hooks/deploy ]]; then
        printf '#!/bin/sh\n# PteroKit: Wings reads its certificate at startup\nsystemctl restart wings 2>/dev/null || true\n' \
            >/etc/letsencrypt/renewal-hooks/deploy/pterokit-wings.sh
        chmod 755 /etc/letsencrypt/renewal-hooks/deploy/pterokit-wings.sh
    fi

    STAGE="install-wings-config"
    if [[ -n $PANEL_URL && -n $WINGS_TOKEN && -n $WINGS_NODE ]]; then
        section "Configuring Wings with the auto-deploy token"
        local override=()
        [[ -f /etc/pterodactyl/config.yml ]] && override=(--override)
        (cd /etc/pterodactyl && wings configure --panel-url "$PANEL_URL" --token "$WINGS_TOKEN" --node "$WINGS_NODE" "${override[@]}")
    elif [[ -f /etc/pterodactyl/config.yml ]]; then
        ok "Keeping the existing /etc/pterodactyl/config.yml"
    elif panel_installed && { [[ $TARGET == all ]] || confirm "A panel is installed on this machine. Create a node for this machine on it?" y; }; then
        section "Creating a node on the local panel"
        configure_wings_local_panel
    fi

    if [[ -f /etc/pterodactyl/config.yml ]]; then
        systemctl enable --now wings
        sleep 3
        if unit_active wings; then ok "Wings is running"; else warn "Wings did not start. Check: journalctl -u wings -n 50"; fi
    else
        systemctl enable wings >/dev/null 2>&1 || true
        warn "Wings is installed but not configured yet."
        cat <<EOF
  Create a node in the panel (Admin -> Nodes -> Create New), open its Configuration tab,
  click "Generate Token" and run the shown command here, for example:

    cd /etc/pterodactyl && sudo wings configure --panel-url https://panel.example.com --token ptla_... --node 1

  or re-run:  $SELF install wings --panel-url <url> --token <token> --node <id>
  Then start it: systemctl enable --now wings
EOF
    fi
}

# (Re)configure the web server for an installed panel, e.g. to add HTTPS later
install_webserver() {
    local url scheme host
    STAGE="install-checks"
    section "Web server for the panel"
    check_os
    require_debian_family "Configure your web server by hand: ${DOCS_V2}/panel/webserver-configuration"
    panel_installed || die "No panel in ${PANEL_DIR}. Install it first: $SELF install panel"
    CURRENT_VERSION="$(panel_version "$PANEL_DIR")"
    [[ $CURRENT_VERSION =~ ^v?1\. ]] && PANEL_MAJOR=1 || PANEL_MAJOR=2
    detect_php
    [[ $WEBSERVER == auto ]] && WEBSERVER=""
    url="$(env_get "$PANEL_DIR/.env" APP_URL)"
    host="${url#*://}"; host="${host%%/*}"
    ask DOMAIN "Panel domain (or IP address)" "${host:-$(default_domain)}"
    is_ip "$DOMAIN" && SSL_MODE="none"
    choose WEBSERVER "Which web server?" "nginx" "nginx" "apache" "caddy"
    if [[ -z $SSL_MODE ]]; then
        if confirm "Use HTTPS with a free Let's Encrypt certificate?" y; then SSL_MODE="letsencrypt"; else SSL_MODE="none"; fi
    fi
    [[ $SSL_MODE == letsencrypt ]] && PANEL_SSL=1
    ask ADMIN_EMAIL "Email for Let's Encrypt" "admin@${DOMAIN}"
    LE_EMAIL="$ADMIN_EMAIL"
    TARGET_PHP="${PHP_VER:-$TARGET_PHP}"

    STAGE="install-packages"
    local pkgs=()
    case "$WEBSERVER" in
        nginx)  have nginx || pkgs+=(nginx); unit_exists "php${PHP_VER}-fpm" || pkgs+=("php${PHP_VER}-fpm") ;;
        apache) have apache2 || pkgs+=(apache2); pkgs+=("libapache2-mod-php${PHP_VER}") ;;
        caddy)  have caddy || die "Caddy is not installed. Install it first (see ${DOCS_V2}/panel/getting-started)." ;;
    esac
    if [[ $PANEL_SSL -eq 1 && $WEBSERVER != caddy ]]; then
        have certbot || pkgs+=(certbot)
        pkgs+=("python3-certbot-${WEBSERVER}")
    fi
    if [[ ${#pkgs[@]} -gt 0 ]]; then apt-get update; apt_install "${pkgs[@]}"; fi
    [[ $WEBSERVER != apache ]] && systemctl enable --now "php${PHP_VER}-fpm"
    systemctl enable --now "$([[ $WEBSERVER == apache ]] && echo apache2 || echo "$WEBSERVER")"

    obtain_certificate
    STAGE="install-webserver"
    section "Configuring ${WEBSERVER}"
    case "$WEBSERVER" in
        nginx)  write_nginx_conf ;;
        apache) write_apache_conf ;;
        caddy)  write_caddy_conf ;;
    esac
    [[ $PANEL_SSL -eq 1 ]] && scheme="https" || scheme="http"
    if [[ $url != "${scheme}://${DOMAIN}" ]]; then
        sed -i -E "s#^APP_URL=.*#APP_URL=${scheme}://${DOMAIN}#" "$PANEL_DIR/.env"
        sed -i '/^SESSION_SECURE_COOKIE=/d' "$PANEL_DIR/.env"
        [[ $scheme == https ]] && echo "SESSION_SECURE_COOKIE=true" >>"$PANEL_DIR/.env"
        artisan "$PANEL_DIR" config:clear
        ok "APP_URL set to ${scheme}://${DOMAIN}"
    fi
    STAGE="install-done"
    http_check
}

cmd_install() {
    start_logging "install-${TARGET}"
    case "$TARGET" in
        webserver) install_webserver; STAGE="done"; print_warnings; return 0 ;;
        panel) install_panel ;;
        wings) install_wings ;;
        all)   install_panel; install_wings ;;
    esac
    STAGE="done"
    section "Done"
    [[ $TARGET != wings ]] && print_panel_summary
    if [[ $TARGET != panel ]]; then
        echo
        echo "  ${C_BOLD}Wings${C_RESET} : $(wings_version) ($(unit_active wings && echo running || echo 'not running'))"
        echo "  Open ports 8080 (Wings API) and 2022 (SFTP) plus your allocation ports in your firewall."
    fi
    print_warnings
}

print_warnings() {
    if [[ ${#WARNINGS[@]} -gt 0 ]]; then
        printf '\n  %sWarnings:%s\n' "$C_YELLOW" "$C_RESET"
        printf '   - %s\n' "${WARNINGS[@]}"
    fi
    [[ -n $LOG_FILE && $STAGE == "done" ]] && printf '\n  Log: %s\n' "$LOG_FILE"
    return 0
}

# ----------------------------------------------------------------------------
# update panel (within the same major version)
# ----------------------------------------------------------------------------

# update_panel [quiet] - returns 0 when updated or up to date
update_panel() {
    local major min_php intl=1 pending seed="$SEED_EGGS"
    section "Panel update checks"
    check_panel_dir
    check_tools
    [[ $CURRENT_VERSION =~ ^v?([12])\. ]] || die "Cannot tell the panel version ('${CURRENT_VERSION}'). Update it by hand."
    major="${BASH_REMATCH[1]}"
    ok "Panel version: ${CURRENT_VERSION}"
    if [[ -n $RELEASE && ! $RELEASE =~ ^v${major}\. ]]; then
        die "${RELEASE} is not a ${major}.x release. To move from 1.x to 2.x use: $SELF upgrade"
    fi
    resolve_panel_release "$major" "$RELEASE"
    if [[ v${CURRENT_VERSION#v} == "$TARGET_RELEASE" && $FORCE -eq 0 ]]; then
        ok "The panel is already on ${TARGET_RELEASE}. Nothing to do (use --force to reinstall)."
        return 0
    fi
    if ver_ge "${CURRENT_VERSION#v}" "${TARGET_RELEASE#v}" && [[ v${CURRENT_VERSION#v} != "$TARGET_RELEASE" && $FORCE -eq 0 ]]; then
        die "The panel (${CURRENT_VERSION}) is newer than ${TARGET_RELEASE}. Downgrades are not supported (use --force to do it anyway)."
    fi
    if [[ $major == 2 ]]; then min_php="8.3"; else min_php="8.2"; intl=0; fi
    check_php "$min_php"
    check_php_extensions "$intl"
    detect_webserver
    check_queue_service
    setup_database_access "$PANEL_DIR/.env"
    [[ $NO_BACKUP -eq 0 ]] && check_disk_space 0

    section "Update plan"
    cat <<EOF
  Panel  : ${PANEL_DIR}  (${CURRENT_VERSION} -> ${TARGET_RELEASE})
  Backup : $([[ $NO_BACKUP -eq 1 ]] && echo 'skipped (--no-backup)' || echo "${BACKUP_ROOT}/update-<timestamp>/")
  Steps  : maintenance mode, download, composer install, migrate --seed, permissions, queue restart
EOF
    print_warnings
    [[ $CHECK_ONLY -eq 1 ]] && { info "Check finished (--check). Nothing was changed."; return 0; }
    confirm "Update the panel to ${TARGET_RELEASE} now?" y || die "Aborted. Nothing was changed."

    ensure_php "$min_php" "$intl"
    STAGE="maintenance"
    section "Entering maintenance mode"
    artisan "$PANEL_DIR" down
    [[ $NO_BACKUP -eq 0 ]] && create_backup update
    STAGE="update-files"
    section "Updating to ${TARGET_RELEASE}"
    download_panel "$PANEL_DIR"
    (cd "$PANEL_DIR" && chmod -R 755 storage/* bootstrap/cache)
    run_composer "$PANEL_DIR" install --no-dev --optimize-autoloader
    artisan "$PANEL_DIR" view:clear
    artisan "$PANEL_DIR" config:clear
    if [[ $seed == ask ]]; then
        # The official update guide always seeds; only skip it when asked to
        seed="yes"
    fi
    if [[ $seed == yes ]]; then
        artisan "$PANEL_DIR" migrate --seed --force
    else
        artisan "$PANEL_DIR" migrate --force
    fi
    chown -R "$WEB_USER:$WEB_GROUP" "$PANEL_DIR"/*
    artisan "$PANEL_DIR" queue:restart
    if unit_exists "$FPM_SERVICE"; then systemctl restart "$FPM_SERVICE"; fi
    artisan "$PANEL_DIR" up
    STAGE="done"
    ok "Panel updated to ${TARGET_RELEASE}"
    pending="$(pending_migrations)"
    [[ ${pending:-0} -eq 0 ]] || warn "${pending} migration(s) are still pending."
    http_check
    [[ -n $BACKUP_DIR ]] && info "Backup: ${BACKUP_DIR}  (restore with: $SELF rollback ${BACKUP_DIR})"
    return 0
}

# ----------------------------------------------------------------------------
# update wings
# ----------------------------------------------------------------------------
WINGS_BAK=""
restore_wings_binary() {
    if [[ -n $WINGS_BAK && -f $WINGS_BAK ]]; then
        error "Restoring the previous Wings binary ..."
        cp -p "$WINGS_BAK" /usr/local/bin/wings
        systemctl start wings 2>/dev/null || true
    fi
}

update_wings() {
    local current tmp bin
    section "Wings update"
    bin="$(wings_bin)"
    [[ -n $bin ]] || die "Wings is not installed on this machine. Use: $SELF install wings"
    current="$(wings_version)"
    resolve_wings_release
    ok "Wings: ${current:-unknown} installed, ${WINGS_RELEASE} available"
    if [[ v${current#v} == "$WINGS_RELEASE" && $FORCE -eq 0 ]]; then
        ok "Wings is already on ${WINGS_RELEASE}. Nothing to do."
        return 0
    fi
    [[ $CHECK_ONLY -eq 1 ]] && { info "Check finished (--check). Nothing was changed."; return 0; }
    confirm "Update Wings to ${WINGS_RELEASE}? Game servers keep running." y || { info "Wings not updated."; return 0; }
    download_wings
    tmp="$WORK_DIR/wings"
    STAGE="wings-update"
    WINGS_BAK="${bin}.bak"
    cp -p "$bin" "$WINGS_BAK"
    systemctl stop wings 2>/dev/null || true
    install -m 0755 "$tmp" "$bin"
    systemctl restart wings
    sleep 3
    if ! unit_active wings; then
        die "Wings ${WINGS_RELEASE} did not start (journalctl -u wings -n 50)."
    fi
    STAGE="done"
    ok "Wings updated to $(wings_version) and running (previous binary: ${WINGS_BAK})"
}

cmd_update() {
    start_logging "update-${TARGET}"
    if [[ $TARGET == auto ]]; then
        if panel_installed && [[ -n $(wings_bin) ]]; then TARGET="all"
        elif panel_installed; then TARGET="panel"
        elif [[ -n $(wings_bin) ]]; then TARGET="wings"
        else die "Neither a panel in ${PANEL_DIR} nor Wings was found. Use --dir, or install with: $SELF install"
        fi
        info "Updating: ${TARGET}"
    fi
    case "$TARGET" in
        panel) update_panel ;;
        wings) update_wings ;;
        all)   update_panel; update_wings ;;
    esac
    STAGE="done"
    print_warnings
}

# ----------------------------------------------------------------------------
# upgrade 1.x -> 2.x
# ----------------------------------------------------------------------------
upgrade_preflight() {
    local pending
    section "Pre-flight checks"
    check_os
    check_panel_dir
    check_tools
    if [[ $CURRENT_VERSION =~ ^v?2\. ]]; then
        die "This panel already runs ${CURRENT_VERSION}. To get the newest 2.x release use: $SELF update panel"
    fi
    if [[ -z $CURRENT_VERSION ]]; then
        warn "Could not read the panel version from config/app.php."
        confirm "Continue anyway?" n || die "Aborted."
    elif [[ $CURRENT_VERSION =~ ^v?1\.[0-9]+ ]]; then
        ok "Panel version: ${CURRENT_VERSION}"
    else
        warn "Panel version is '${CURRENT_VERSION}' (not a release build). The migration itself still refuses outdated databases."
        confirm "Continue anyway?" n || die "Aborted."
    fi
    check_modifications
    NEW_DIR="${PANEL_DIR}-2.0"
    OLD_DIR="${PANEL_DIR}-1.x"
    [[ -e $NEW_DIR ]] && die "${NEW_DIR} already exists (left over from an earlier attempt?). Move or delete it first."
    [[ -e $OLD_DIR ]] && die "${OLD_DIR} already exists. Move or delete it first."

    setup_database_access "$PANEL_DIR/.env"
    pending="$(pending_migrations)"

    # 2.0 needs panel 1.12.0+ with all 1.x migrations applied
    if [[ $CURRENT_VERSION =~ ^v?1\. ]] && { ! ver_ge "${CURRENT_VERSION#v}" "1.12.0" || [[ ${pending:-0} -gt 0 ]]; }; then
        warn "Panel ${CURRENT_VERSION}$([[ ${pending:-0} -gt 0 ]] && echo " with ${pending} pending migration(s)") cannot be upgraded directly. It needs the newest 1.x first."
        if [[ $CHECK_ONLY -eq 0 ]] && { [[ $UPDATE_1X_FIRST == yes ]] || { [[ $UPDATE_1X_FIRST == ask ]] && confirm "Update to the newest 1.x release first (with backup)?" y; }; }; then
            local saved_release="$RELEASE" saved_seed="$SEED_EGGS" saved_force="$FORCE"
            # --force: also re-run when already on the newest 1.x but migrations are pending
            RELEASE=""; SEED_EGGS="yes"; FORCE=1
            update_panel
            RELEASE="$saved_release"; SEED_EGGS="$saved_seed"; FORCE="$saved_force"
            STAGE="init"; BACKUP_DIR=""
            CURRENT_VERSION="$(panel_version "$PANEL_DIR")"
            pending="$(pending_migrations)"
            section "Pre-flight checks (continued)"
            ok "Panel is now on ${CURRENT_VERSION}"
        elif [[ $CHECK_ONLY -eq 0 ]]; then
            die "Update 1.x first: $SELF update panel   (or pass --update-1x-first)"
        fi
    fi
    if [[ ${pending:-0} -gt 0 && $CHECK_ONLY -eq 0 ]]; then
        die "Your 1.x database still has ${pending} pending migration(s). Run: cd ${PANEL_DIR} && php artisan migrate --force"
    fi
    [[ ${pending:-0} -eq 0 ]] && ok "1.x database migrations are up to date"

    check_php "8.3"
    check_php_extensions 1
    detect_webserver
    check_queue_service
    check_database_version
    check_disk_space 500
    local wv; wv="$(wings_version)"
    if [[ -n $wv ]]; then
        if ! ver_ge "$wv" "1.13.2"; then
            warn "Wings ${wv} on this machine is older than 1.13.2, the oldest version tested with the 2.0 panel."
        else
            info "Wings on this machine: ${wv} (works with 2.0)."
        fi
    fi
    resolve_panel_release 2 "$RELEASE"
}

print_upgrade_plan() {
    section "Upgrade plan"
    cat <<EOF
  Panel directory : ${PANEL_DIR}  (${CURRENT_VERSION:-unknown} -> ${TARGET_RELEASE})
  New 2.x files   : ${NEW_DIR}  (swapped into place at the end)
  1.x files kept  : ${OLD_DIR}
  Backups         : ${BACKUP_ROOT}/upgrade-<timestamp>/
  Database        : ${DB_NAME}
  PHP             : ${PHP_VER}$(ver_ge "$PHP_VER" 8.3 || printf ' -> %s (will be installed)' "$TARGET_PHP")
  Web server      : ${WEBSERVER}${WEB_CONF:+ (${WEB_CONF})}
  Queue worker    : ${QUEUE_SERVICE}
  Wings           : $([[ -n $(wings_bin) ]] && { [[ $WITH_WINGS == no ]] && echo 'not touched' || echo 'offered an update afterwards'; } || echo 'not on this machine')

  The panel goes into maintenance mode while the database is backed up and
  migrated. Game servers and Wings keep running.

  Before you continue, make sure that:
   - your billing module (e.g. WHMCS) supports 2.0. The Application API nest
     endpoints (/api/application/nests/...) are removed in 2.0.
   - you know that theme/code changes and addons are NOT carried over.
EOF
    print_warnings
    echo
}

prepare_new_release() {
    STAGE="prepare"
    section "Downloading Pterodactyl ${TARGET_RELEASE}"
    mkdir "$NEW_DIR"
    CREATED_NEW_DIR=1
    download_panel "$NEW_DIR"
    # The .env needs no changes. Never run key:generate - the APP_KEY must stay the same.
    cp -p "$PANEL_DIR/.env" "$NEW_DIR/.env"
    ok "Unpacked to ${NEW_DIR} and copied .env"

    section "Installing PHP dependencies (composer)"
    run_composer "$NEW_DIR" install --no-dev --optimize-autoloader
    run_composer "$NEW_DIR" check-platform-reqs --no-dev \
        || die "PHP is missing something 2.0 needs (see above). Install it and run PteroKit again."
    ok "Dependencies installed"
}

enter_maintenance() {
    STAGE="maintenance"
    section "Entering maintenance mode"
    artisan "$PANEL_DIR" down
    if unit_exists "$QUEUE_SERVICE"; then systemctl stop "$QUEUE_SERVICE"; fi
    ok "Panel is in maintenance mode, queue worker stopped"
}

migrate_database() {
    STAGE="migrate"
    section "Migrating the database"
    artisan "$NEW_DIR" down || true
    artisan "$NEW_DIR" migrate --force
    ok "Database migrated"

    local seed="$SEED_EGGS"
    if [[ $seed == ask ]]; then
        if [[ $ASSUME_YES -eq 1 ]]; then seed="no"
        elif confirm "Update the default eggs (php artisan db:seed)? Optional; changes you made to default eggs may be overwritten." n; then seed="yes"
        else seed="no"; fi
    fi
    if [[ $seed == yes ]]; then
        artisan "$NEW_DIR" db:seed --force
        ok "Default eggs updated"
    fi
}

switch_directories() {
    STAGE="switch"
    section "Switching to 2.x"
    chown -R "$WEB_USER:$WEB_GROUP" "$NEW_DIR"
    mv "$PANEL_DIR" "$OLD_DIR"
    mv "$NEW_DIR" "$PANEL_DIR"
    CREATED_NEW_DIR=0
    ok "${PANEL_DIR} is now ${TARGET_RELEASE}, 1.x moved to ${OLD_DIR}"
}

finish_upgrade() {
    STAGE="finish"
    section "Clearing caches and restarting services"
    artisan "$PANEL_DIR" optimize:clear
    if unit_exists "$FPM_SERVICE"; then systemctl restart "$FPM_SERVICE"; fi
    if [[ $WEBSERVER == apache ]]; then
        if unit_exists apache2; then systemctl reload apache2; elif unit_exists httpd; then systemctl reload httpd; fi
    fi
    if unit_exists "$QUEUE_SERVICE"; then systemctl start "$QUEUE_SERVICE"; fi

    section "Leaving maintenance mode"
    artisan "$PANEL_DIR" up
    ok "Panel is online"
    http_check
}

print_upgrade_summary() {
    section "Done - Pterodactyl ${TARGET_RELEASE} is installed"
    cat <<EOF
  Backups   : ${BACKUP_DIR}
  1.x files : ${OLD_DIR}
  Log       : ${LOG_FILE}

  Next steps:
   1. Open the panel and sign in. Check servers, console, files and SFTP.
   2. Review egg tags in Admin -> Eggs (nests were converted to tags).
   3. Keep ${OLD_DIR} and the backup until you are sure everything works.
   4. Wings on other nodes: 1.13.2+ works with 2.x; update with '$SELF update wings' on each node.

  Something wrong? Roll back to 1.x with:
    $SELF rollback ${BACKUP_DIR}
EOF
}

cmd_upgrade() {
    [[ $CHECK_ONLY -eq 0 ]] && start_logging upgrade
    upgrade_preflight
    print_upgrade_plan
    if [[ $CHECK_ONLY -eq 1 ]]; then
        info "Check finished (--check). Nothing was changed."
        return
    fi
    confirm_word "Have you read ${DOCS_UPGRADE} and do you want to upgrade to ${TARGET_RELEASE} now?" "UPGRADE" \
        || die "Aborted. Nothing was changed."

    ensure_php 8.3 1
    prepare_new_release
    enter_maintenance
    create_backup upgrade
    migrate_database
    switch_directories
    update_webserver_assets
    finish_upgrade
    STAGE="done"
    local upgrade_backup="$BACKUP_DIR"
    if [[ -n $(wings_bin) && $WITH_WINGS != no ]]; then
        if [[ $WITH_WINGS == yes ]] || confirm "Also update Wings on this machine?" n; then
            update_wings || warn "Wings update failed; the panel upgrade is complete."
        fi
    fi
    BACKUP_DIR="$upgrade_backup"
    print_upgrade_summary
    print_warnings
}

# ----------------------------------------------------------------------------
# status
# ----------------------------------------------------------------------------
cmd_status() {
    local v major latest wv wl
    section "Status"
    detect_os
    printf '  %-14s %s\n' "System" "$(env_get /etc/os-release PRETTY_NAME 2>/dev/null || uname -s)"
    if panel_installed; then
        v="$(panel_version "$PANEL_DIR")"; major="${v#v}"; major="${major%%.*}"
        latest="$(latest_tag "$PANEL_REPO" "$major")"
        printf '  %-14s %s in %s' "Panel" "${v:-unknown}" "$PANEL_DIR"
        if [[ -n $latest ]] && ver_gt "$latest" "$v"; then printf '  %s(update: %s)%s' "$C_YELLOW" "$latest" "$C_RESET"; fi
        if [[ $major == 1 ]]; then printf '  %s(2.x available: pterokit upgrade)%s' "$C_CYAN" "$C_RESET"; fi
        echo
        printf '  %-14s %s\n' "Panel URL" "$(env_get "$PANEL_DIR/.env" APP_URL)"
        printf '  %-14s %s\n' "Queue worker" "$(unit_active "$QUEUE_SERVICE" && echo "${QUEUE_SERVICE}: running" || echo "${QUEUE_SERVICE}: not running")"
    else
        printf '  %-14s %s\n' "Panel" "not installed in ${PANEL_DIR}"
    fi
    have php && printf '  %-14s %s\n' "PHP" "$(php -r 'echo PHP_VERSION;')"
    for s in nginx apache2 caddy mariadb mysql redis-server docker; do
        unit_exists "$s" && printf '  %-14s %s\n' "$s" "$(systemctl is-active "$s" 2>/dev/null || true)"
    done
    wv="$(wings_version)"
    if [[ -n $wv ]]; then
        wl="$(latest_tag "$WINGS_REPO" 1)"
        printf '  %-14s %s (%s)' "Wings" "$wv" "$(systemctl is-active wings 2>/dev/null || true)"
        [[ -n $wl ]] && ver_gt "$wl" "$wv" && printf '  %s(update: %s)%s' "$C_YELLOW" "$wl" "$C_RESET"
        echo
    else
        printf '  %-14s %s\n' "Wings" "not installed"
    fi
    echo
}

# ----------------------------------------------------------------------------
# Interactive menu
# ----------------------------------------------------------------------------
cmd_menu() {
    local choice
    tty_available || { usage; exit 1; }
    banner
    cmd_status
    cat >/dev/tty <<EOF
  ${C_BOLD}What do you want to do?${C_RESET}

   ${C_BOLD}1)${C_RESET} Install Panel
   ${C_BOLD}2)${C_RESET} Install Wings
   ${C_BOLD}3)${C_RESET} Install Panel + Wings (single machine)
   ${C_BOLD}4)${C_RESET} Update Panel (within 1.x or 2.x)
   ${C_BOLD}5)${C_RESET} Update Wings
   ${C_BOLD}6)${C_RESET} Upgrade Panel 1.x -> 2.x
   ${C_BOLD}7)${C_RESET} Back up the Panel
   ${C_BOLD}8)${C_RESET} Restore a backup / roll back
   ${C_BOLD}0)${C_RESET} Exit

EOF
    printf '  Choice: ' >/dev/tty
    read -r choice </dev/tty || choice=0
    case "$choice" in
        1) COMMAND=install; TARGET=panel; cmd_install ;;
        2) COMMAND=install; TARGET=wings; cmd_install ;;
        3) COMMAND=install; TARGET=all;   cmd_install ;;
        4) COMMAND=update;  TARGET=panel; cmd_update ;;
        5) COMMAND=update;  TARGET=wings; cmd_update ;;
        6) COMMAND=upgrade; cmd_upgrade ;;
        7) COMMAND=backup;  cmd_backup ;;
        8) COMMAND=rollback
           local latest_backup
           latest_backup="$(find "${BACKUP_ROOT%/}" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -n1 | cut -d' ' -f2- || true)"
           ROLLBACK_DIR=""
           ask ROLLBACK_DIR "Backup directory to restore" "${latest_backup%/}"
           cmd_rollback ;;
        *) exit 0 ;;
    esac
}

# ----------------------------------------------------------------------------
# Main
# ----------------------------------------------------------------------------
main() {
    parse_args "$@"
    check_root
    trap on_exit EXIT
    trap 'exit 130' INT TERM
    trap 'on_err $LINENO $?' ERR

    [[ $COMMAND != menu ]] && banner
    case "$COMMAND" in
        menu)     cmd_menu ;;
        install)  cmd_install ;;
        update)   cmd_update ;;
        upgrade)  cmd_upgrade ;;
        rollback) cmd_rollback ;;
        backup)   cmd_backup ;;
        status)   cmd_status ;;
    esac
}

main "$@"
