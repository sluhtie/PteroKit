# Troubleshooting

Every run writes a log to `/var/log/pterokit/`. The last lines of a failed run name the stage it stopped in and
what PteroKit did about it.

After a failure PteroKit offers to send an anonymous [error report](error-reports.md). If you send it, mention the
report ID in your issue.

## "No terminal available to ask ..."

PteroKit was started without a terminal (cron, CI, a pipe without `/dev/tty`). Pass `--yes` and every value it would
ask for as a flag.

## Composer: "Your requirements could not be resolved" / missing extension

Run `composer check-platform-reqs --no-dev` in the Panel directory. Install what is missing, for example
`apt install php8.3-intl`, and run PteroKit again. 2.x needs PHP 8.3+ with `intl`.

## "This database is missing N Pterodactyl Panel 1.x migration(s)"

Nothing was changed. Update 1.x first, then upgrade:

```bash
sudo ./pterokit.sh update panel
sudo ./pterokit.sh upgrade
```

or in one go: `sudo ./pterokit.sh upgrade --update-1x-first`.

## "pterodactyl-2.0 already exists" / "pterodactyl-1.x already exists"

A previous upgrade attempt left a directory behind. If the Panel runs fine, move it away
(`mv /var/www/pterodactyl-2.0 /root/`) and start again.

## Let's Encrypt fails

- The domain must point at this server (`dig +short panel.example.com`), and port 80 must be reachable.
- Behind Cloudflare's proxy, HTTP validation fails. Use a DNS challenge, see the
  [official SSL guide](https://docs.pterodactyl.io/v2/guides/tutorials/ssl-certificates), then run
  `sudo ./pterokit.sh install webserver --ssl`.

## NGINX: "socket() [::]:80 failed (97: Address family not supported by protocol)"

The machine has no IPv6. PteroKit leaves out the `[::]` listeners when it detects this; for an existing config,
remove the `listen [::]:...` lines and run `nginx -t && systemctl reload nginx`.

## The Panel shows a 500 error after an update

```bash
cd /var/www/pterodactyl
tail -n 50 storage/logs/laravel-$(date +%F).log
php artisan optimize:clear
chown -R www-data:www-data /var/www/pterodactyl/*
```

Still broken? Roll back: `sudo ./pterokit.sh rollback /var/backups/pterokit/<backup>`.

## Wings does not start

```bash
journalctl -u wings -n 50 --no-pager
wings --debug
```

Common causes: `/etc/pterodactyl/config.yml` missing (configure Wings, see [Installation](installation.md#install-wings)),
Docker not running, or HTTPS enabled for the node without a certificate in `/etc/letsencrypt/live/<node domain>/`.

## The node's heart stays red

The browser connects to Wings directly. Check that port 8080 is open, that the node address resolves to this
server, and that the node uses HTTPS if the Panel does.

## Still stuck?

Open an [issue](https://github.com/sluhtie/PteroKit/issues/new/choose) with the log attached
(remove passwords and your `APP_KEY` first). For problems with Pterodactyl itself, ask the
[Pterodactyl community](https://docs.pterodactyl.io/v2/project/community).
