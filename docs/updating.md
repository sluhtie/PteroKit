# Updating

```bash
sudo ./pterokit.sh update          # everything installed on this machine
sudo ./pterokit.sh update panel
sudo ./pterokit.sh update wings
```

## Panel

`update panel` keeps your major version: a 1.x Panel gets the newest 1.x release, a 2.x Panel the newest 2.x release.
To move from 1.x to 2.x use [`upgrade`](upgrading.md); the in-place update steps would leave a 2.x Panel offline,
so PteroKit refuses to cross major versions here.

What it does, following the official update guides for
[1.x](https://docs.pterodactyl.io/v1/panel/updating) and [2.x](https://docs.pterodactyl.io/v2/panel/updating):

1. Checks the current version, the newest release, PHP (8.2+ for 1.x, 8.3+ with `intl` for 2.x), the database
   connection and free disk space. Installs missing PHP extensions if you agree.
2. Shows the plan and asks for confirmation.
3. `php artisan down`
4. Takes a [backup](backup-and-rollback.md) (database, `.env`, files, web server config).
5. Downloads the release, checks that the archive really contains that version, and unpacks it over the Panel.
6. `composer install --no-dev --optimize-autoloader`, `view:clear`, `config:clear`
7. `migrate --seed --force` (use `--no-seed-eggs` to keep the default eggs as they are)
8. Sets ownership, `queue:restart`, restarts PHP-FPM, `php artisan up`, HTTP check.

Useful flags:

| Flag | Effect |
|---|---|
| `--check` | Only show what would happen |
| `--release v2.0.1` | Install exactly this release (same major version) |
| `--force` | Reinstall even if the Panel is already on the target release |
| `--no-backup` | Skip the backup (not recommended) |
| `--yes` | No questions |

If the update fails after the Panel went into maintenance mode, PteroKit prints the
`rollback` command for the backup it just took.

> [!NOTE]
> 2.x also ships `php artisan p:upgrade`, which does the same in-place update. PteroKit does not use it, so that it can
> take a backup first and offer a rollback.

## Wings

`update wings`:

1. Reads the installed version (`wings version`) and the newest release on GitHub.
2. Downloads the binary for your CPU (amd64 or arm64) and checks that it runs.
3. Keeps the old binary as `/usr/local/bin/wings.bak`, replaces it and restarts Wings.
4. If Wings does not come back, puts the old binary back and starts it again.

Running game servers are not affected. Wings 1.13.2 and newer works with the 2.x Panel.

## Automatic updates

PteroKit does not install a timer by itself, because a Panel update briefly takes the Panel offline.
If you want one, a weekly cron job is enough:

```bash
# /etc/cron.d/pterokit - Sundays at 04:00
0 4 * * 0 root /root/pterokit.sh update --yes >/dev/null 2>&1
```

Every run writes a log to `/var/log/pterokit/`.
