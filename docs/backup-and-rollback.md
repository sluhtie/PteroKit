# Backup and rollback

## Backups

`update panel` and `upgrade` take a backup before their first change. You can also take one at any time:

```bash
sudo ./pterokit.sh backup
```

A backup is a directory under `/var/backups/pterokit/` (change with `--backup-dir`), readable only by root:

| File | Content |
|---|---|
| `panel.sql` | `mysqldump --single-transaction --routines --triggers` of the Panel database |
| `panel.env` | The Panel's `.env`, including `APP_KEY` |
| `panel-files.tar.gz` | The whole Panel directory |
| `webserver.conf` | The Panel's NGINX, Apache or Caddy configuration, if found |
| `pterokit.state` | What was backed up, from which version, and which services to restart |

PteroKit checks free disk space first and verifies that the dump completed.

> [!IMPORTANT]
> A backup on the same server does not protect you from losing the server. Copy at least `panel.env` and
> `panel.sql` somewhere else.

## Rollback

```bash
sudo ./pterokit.sh rollback /var/backups/pterokit/upgrade-20261214-210000
```

Or pick *Restore a backup* in the menu, which suggests the newest backup.

PteroKit shows what it will restore and asks you to type `ROLLBACK`. Then it:

1. puts the Panel into maintenance mode and stops the queue worker,
2. moves the current Panel to `/var/www/pterodactyl-replaced-<timestamp>`,
3. restores the files: after an upgrade it moves `/var/www/pterodactyl-1.x` back, otherwise it unpacks
   `panel-files.tar.gz`,
4. drops and restores the database from `panel.sql`,
5. restores the web server configuration if it changed,
6. clears caches, restarts PHP-FPM and the queue worker and leaves maintenance mode.

Everything changed in the Panel after the backup is lost. Some things live outside the Panel and stay changed:

- Servers created after the backup still exist on your Wings nodes. Delete their files by hand.
- Database passwords rotated after the backup no longer match. Rotate them again.
- Backups of game servers made after the backup stay in your backup storage.

Do not use `php artisan migrate:rollback` to undo an upgrade; it cannot.
