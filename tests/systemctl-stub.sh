#!/usr/bin/env bash
# Minimal systemctl replacement for CI containers without systemd.
# Starts the services PteroKit needs directly and remembers their state.
# Install with: install -m 755 tests/systemctl-stub.sh /usr/local/bin/systemctl
STATE=/run/systemctl-stub
mkdir -p "$STATE"

known() {
    case "$1" in
        mariadb|mysql|redis-server|nginx|apache2|caddy|php*-fpm|docker|cron) return 0 ;;
    esac
    [[ -f /etc/systemd/system/$1.service || -f /lib/systemd/system/$1.service ]]
}

run() { # action unit
    local a="$1" u="${2%.service}"
    case "$u" in
        mariadb|mysql)
            case "$a" in
                start|restart) service mariadb "$a" >/dev/null 2>&1 || service mysql "$a" >/dev/null 2>&1 ;;
                stop) service mariadb stop >/dev/null 2>&1 || true ;;
            esac ;;
        redis-server)
            case "$a" in
                start|restart) pgrep -x redis-server >/dev/null || redis-server --daemonize yes >/dev/null ;;
                stop) pkill -x redis-server || true ;;
            esac ;;
        nginx)
            case "$a" in
                start) pgrep -x nginx >/dev/null || nginx ;;
                restart) nginx -s stop 2>/dev/null; sleep 1; nginx ;;
                reload) if pgrep -x nginx >/dev/null; then nginx -s reload; else nginx; fi ;;
                stop) nginx -s stop 2>/dev/null || true ;;
            esac ;;
        apache2)
            case "$a" in
                start) apache2ctl start ;;
                restart|reload) apache2ctl restart || apache2ctl start ;;
                stop) apache2ctl stop || true ;;
            esac ;;
        caddy)
            case "$a" in
                start|restart|reload) caddy stop >/dev/null 2>&1; caddy start --config /etc/caddy/Caddyfile --adapter caddyfile ;;
                stop) caddy stop || true ;;
            esac ;;
        php*-fpm)
            local bin="php-fpm${u#php}"; bin="${bin%-fpm}"
            case "$a" in
                start|restart|reload) pkill -f "php-fpm: master" || true; sleep 1; mkdir -p /run/php; "$bin" -D ;;
                stop) pkill -f "php-fpm: master" || true ;;
            esac ;;
        cron)
            case "$a" in start|restart) pgrep -x cron >/dev/null || cron ;; esac ;;
    esac
    case "$a" in
        start|restart|reload) touch "$STATE/$u" ;;
        stop) rm -f "$STATE/$u" ;;
    esac
    return 0
}

cmd="${1:-}"; shift || true
case "$cmd" in
    list-unit-files)
        u="${1%.service}"; known "$u" && echo "$u.service enabled enabled"; exit 0 ;;
    is-active)
        quiet=0; [[ ${1:-} == --quiet ]] && { quiet=1; shift; }
        u="${1%.service}"
        if [[ -f $STATE/$u ]]; then ((quiet)) || echo active; exit 0; fi
        ((quiet)) || echo inactive; exit 3 ;;
    enable)
        now=0; [[ ${1:-} == --now ]] && { now=1; shift; }
        for u in "$@"; do ((now)) && run start "$u"; done; exit 0 ;;
    start|stop|restart|reload)
        for u in "$@"; do run "$cmd" "$u"; done; exit 0 ;;
    *) exit 0 ;;
esac
