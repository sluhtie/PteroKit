# Upgrading from 1.x to 2.x

```bash
sudo ./pterokit.sh upgrade --check   # dry run
sudo ./pterokit.sh upgrade
```

PteroKit follows the official guide [Upgrading From 1.x](https://docs.pterodactyl.io/v2/upgrading/upgrading-from-v1)
step by step and adds checks, a backup, automatic recovery and a rollback. Read
[Changes From 1.x](https://docs.pterodactyl.io/v2/upgrading/changes-from-v1) first.

## Before you upgrade

- **Billing module:** 2.x removes `/api/application/nests/...`. Update the WHMCS module (or ask the developer of
  yours) before upgrading.
- **Themes, addons, code changes** are not carried over. Only `.env` is copied to 2.x. Rebuild them as
  [themes](https://docs.pterodactyl.io/v2/guides/customization/themes) or
  [extensions](https://docs.pterodactyl.io/v2/extensions). PteroKit warns when it sees Blueprint or local git changes.
- **Database:** 2.x is tested with MariaDB 10.11/11 and MySQL 8/9. PteroKit warns about older versions.
- **Try it on a copy first**, as the official guide recommends
  ([Testing the Upgrade](https://docs.pterodactyl.io/v2/upgrading/testing-the-upgrade)).

## What PteroKit does

1. **Checks**, without changing anything: OS, tools, Panel version, Blueprint/code changes, database access,
   pending 1.x migrations, PHP 8.3+ and extensions (including `intl`), web server, queue worker, database version,
   disk space, Wings on this machine, and the newest 2.x release.
2. **Old 1.x?** 2.x needs Panel 1.12.0 or newer with all 1.x migrations applied. If yours is older,
   PteroKit offers to run [`update panel`](updating.md) first (`--update-1x-first` does it without asking).
3. Shows the **plan** and asks you to type `UPGRADE`.
4. Installs **PHP 8.3/8.4** and missing extensions if needed, and switches NGINX to the new PHP-FPM socket
   (tested with `nginx -t`, reverted on failure).
5. **Downloads 2.x into `/var/www/pterodactyl-2.0`**, copies `.env` and runs `composer install` while 1.x is still online.
6. **Maintenance mode** and stops the queue worker.
7. **Backup** to `/var/backups/pterokit/upgrade-<timestamp>/`.
8. **Migrates the database** from the new directory. Optionally updates the default eggs (`--seed-eggs`).
9. **Swaps the directories:** 1.x becomes `/var/www/pterodactyl-1.x`, 2.x becomes `/var/www/pterodactyl`.
10. **Adds the `/assets/` block** to NGINX or Apache (config test, automatic revert). For Caddy it prints the lines to add.
11. Clears caches, restarts PHP-FPM and the queue worker, **leaves maintenance mode** and checks the Panel answers.
12. Offers to **update Wings** on this machine (`--with-wings` / `--without-wings`).

Game servers keep running the whole time. Only the Panel is offline, usually for under a minute.

## If something fails

| Failed during | What PteroKit does |
|---|---|
| Checks or download | Nothing was changed. The half-finished `pterodactyl-2.0` directory is removed. |
| Backup | Brings 1.x back online. The database was not touched. |
| Migration | Offers to restore the database from the backup it just took, then brings 1.x back online. |
| After the swap | Prints the `rollback` command. |

A migration that stops with *"This database is missing N Pterodactyl Panel 1.x migration(s)"* changed nothing.
Run `sudo ./pterokit.sh update panel`, then start the upgrade again.

## After upgrading

1. Sign in and check servers, console, files and SFTP.
2. Review the egg tags under *Admin → Eggs*. Nests became tags: built-in games get their game's tag,
   custom nests with two or more eggs become a tag, a custom nest with one egg does not.
3. Keep `/var/www/pterodactyl-1.x` and the backup until you are sure everything works.
4. Update Wings on your other nodes when you are ready: `sudo ./pterokit.sh update wings`.

To go back, see [Backup and rollback](backup-and-rollback.md). Never use `php artisan migrate:rollback`.

## Coming from ptero-upgrade.sh

PteroKit replaces `ptero-upgrade.sh`. The old file still works: it runs `pterokit.sh upgrade` with your options, and
`--rollback` also accepts backups made by `ptero-upgrade.sh` (in `/root/ptero-upgrade-<date>/`).
