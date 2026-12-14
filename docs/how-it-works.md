# How it works

PteroKit is one Bash file without dependencies beyond what a Debian/Ubuntu server has. It runs with
`set -Eeuo pipefail`: any failing command stops the run, and an exit handler decides what to undo based on the
stage the run reached.

## Commands at a glance

```mermaid
flowchart LR
    start([sudo ./pterokit.sh]) --> menu{Menu or command}
    menu --> install[install panel / wings / all]
    menu --> update[update panel / wings]
    menu --> upgrade[upgrade 1.x to 2.x]
    menu --> backup[backup]
    menu --> rollback[rollback]
    menu --> status[status]
    update -. backup first .-> backup
    upgrade -. backup first .-> backup
    backup -. restore .-> rollback
```

## The upgrade, step by step

```mermaid
flowchart TD
    A[Checks: OS, PHP, DB, migrations, web server, disk, release] --> B{Panel older than 1.12<br/>or pending migrations?}
    B -- yes --> U[update panel to newest 1.x<br/>with backup] --> C
    B -- no --> C[Plan + type UPGRADE]
    C --> D[Install PHP 8.3 / extensions if needed]
    D --> E[Download 2.x into pterodactyl-2.0<br/>copy .env, composer install]
    E --> F[Maintenance mode, stop queue worker]
    F --> G[Backup: DB dump, .env, files, web server config]
    G --> H[Migrate the database from the 2.x directory]
    H --> I[Swap: 1.x to pterodactyl-1.x, 2.x into place]
    I --> J[Add /assets/ block, test, reload]
    J --> K[Clear caches, restart PHP-FPM + queue, leave maintenance]
    K --> L{Wings on this machine?}
    L -- yes, if wanted --> W[update wings]
    L -- no --> Z([Done])
    W --> Z

    E -. fails .-> X1[Remove pterodactyl-2.0<br/>1.x untouched]
    G -. fails .-> X2[1.x back online<br/>DB untouched]
    H -. fails .-> X3[Offer DB restore<br/>1.x back online]
    J -. config test fails .-> X4[Revert config<br/>print the block to add]
```

## Safety nets

| Situation | What happens |
|---|---|
| Not root, unknown OS, missing tools | Stops before changing anything. |
| No terminal and no `--yes` | Stops instead of hanging on a question. |
| Release archive contains another version than requested | Stops before maintenance mode. |
| `update` across major versions | Refused; use `upgrade`. |
| Downgrade | Refused unless `--force`. |
| Not enough disk space for backup / second copy | Stops before changing anything. |
| Database dump incomplete | Stops; the Panel goes back online. |
| Web server config test fails | The previous config is restored. |
| New Wings does not start | The previous binary is restored and started. |
| Rollback state file not owned by root | Refused (the state file is sourced). |

Prompts read from `/dev/tty`, so `bash <(curl ...)` and pipes work. `--yes` accepts every prompt and uses defaults;
a value without a default must be passed as a flag.

## Version lookup

PteroKit asks the GitHub releases API for the newest `vX.Y.Z` tag of the major version it needs, and falls back to
`git ls-remote` and then to a built-in version if GitHub cannot be reached. Pre-releases are only installed when
you name them with `--release`. GitHub's "latest" link is never used for the Panel, because it can point at the
other major version.

## Logging

Every run that changes something writes its full output to `/var/log/pterokit/<command>-<timestamp>.log` (mode 600).
When PteroKit itself talks to MySQL (backups, restores, checks), it reads the credentials from the Panel's `.env`
and passes them through a temporary option file in a private directory instead of the command line.

## What PteroKit does not do

- Docker-based Panel installs, and moving from a native install to Docker.
- Non-Debian distributions (other systems get a warning; package installs are left to you).
- Carrying themes, Blueprint extensions or code changes from 1.x to 2.x.
- Firewall configuration.
