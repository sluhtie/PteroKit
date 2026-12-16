# Options reference

```text
sudo ./pterokit.sh [command] [target] [options]
```

## Commands

| Command | Description |
|---|---|
| *(none)* / `menu` | Status and interactive menu |
| `install panel` | Install the Panel |
| `install wings` | Install Docker and Wings |
| `install all` | Panel and Wings on one machine, including node and allocations |
| `install webserver` | (Re)configure NGINX, Apache or Caddy for an installed Panel, e.g. to add HTTPS |
| `update` | Update whatever is installed (Panel and/or Wings) |
| `update panel` | Newest release of the Panel's major version |
| `update wings` | Newest Wings release |
| `upgrade` | Panel 1.x to 2.x |
| `backup` | Back up the Panel |
| `rollback <dir>` | Restore a backup |
| `status` | Installed versions, services, available updates |
| `help` | Help text |

## General options

| Option | Default | Description |
|---|---|---|
| `-d, --dir <path>` | `/var/www/pterodactyl` | Panel directory |
| `-r, --release <tag>` | newest | Panel release, e.g. `v2.0.0` or `v1.15.3` |
| `--wings-release <tag>` | newest | Wings release, e.g. `v1.13.6` |
| `-b, --backup-dir <path>` | `/var/backups/pterokit` | Where backups are created |
| `-w, --webserver <name>` | auto / `nginx` | `nginx`, `apache`, `caddy` or `none` |
| `-u, --web-user <user>` | owner of the Panel dir, else `www-data` | Web server user |
| `-q, --queue-service <name>` | `pteroq` | Queue worker unit |
| `-p, --php <version>` | `8.3` | PHP version to install (`8.3` or `8.4`) |
| `-y, --yes` | | Accept every prompt, use defaults |
| `--report` / `--no-report` | ask | After a failure: send / never send an anonymous [error report](error-reports.md). With `--yes`, nothing is sent unless `--report` is given |
| `-c, --check` | | `update`/`upgrade`: only run the checks |
| `-f, --force` | | `update`: reinstall the same release, allow downgrades |
| `--no-backup` | | `update`: skip the backup |
| `--seed-eggs` / `--no-seed-eggs` | update: seed, upgrade: ask | Update the default eggs |
| `-h, --help` | | Help |
| `-V, --version` | | PteroKit version |

## Install options

| Option | Default | Description |
|---|---|---|
| `--panel-version <1\|2>` | `2` | Major version to install |
| `--domain <fqdn\|ip>` | FQDN or first IP | Panel domain; for `install wings` the node's domain |
| `--ssl` / `--no-ssl` | ask (HTTP for IPs) | HTTPS with Let's Encrypt (Caddy: automatic) |
| `--email <address>` | `admin@<domain>` | Admin and Let's Encrypt email |
| `--admin-user <name>` | `admin` | Admin username |
| `--admin-password <pw>` | generated | 8+ characters, upper and lower case, a number |
| `--timezone <tz>` | system | Panel timezone |
| `--db-name <name>` | `panel` | Database name |
| `--db-user <name>` | `pterodactyl` | Database user |
| `--db-password <pw>` | generated | Database password |
| `--telemetry` / `--no-telemetry` | ask | Anonymous Pterodactyl telemetry |

## Wings options

| Option | Description |
|---|---|
| `--panel-url <url>` | Panel URL for `wings configure` |
| `--token <token>` | Auto-deploy token |
| `--node <id>` | Node ID |
| `--node-name <name>` | `install all`: node name (default: hostname) |
| `--node-fqdn <fqdn>` | `install all`: node address (default: Panel domain) |
| `--allocations <spec>` | `25565-25600` or `203.0.113.5:25565-25600` (at most 1000 ports) |

## Upgrade options

| Option | Description |
|---|---|
| `--update-1x-first` | Update an old 1.x to the newest 1.x before upgrading, without asking |
| `--with-wings` | Update Wings on this machine afterwards, without asking |
| `--without-wings` | Do not touch Wings |

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Success, or nothing to do |
| `1` | Stopped by a check or a failed step (see the log) |
| `130` | Interrupted (Ctrl+C) |
