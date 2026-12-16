<p align="center"><img src="../assets/logo.svg" alt="PteroKit logo" width="96"></p>

# PteroKit documentation

PteroKit is a single Bash script that installs, updates and upgrades [Pterodactyl](https://pterodactyl.io)
Panel and Wings on Ubuntu and Debian. Every step follows the official documentation at
[docs.pterodactyl.io](https://docs.pterodactyl.io).

| Guide | Read it when you want to |
|---|---|
| [Installation](installation.md) | set up a new Panel, a new Wings node, or both on one machine |
| [Updating](updating.md) | move to the newest release of your major version (1.x or 2.x), or update Wings |
| [Upgrading from 1.x to 2.x](upgrading.md) | move an existing 1.x Panel to 2.x |
| [Backup and rollback](backup-and-rollback.md) | take a backup, or go back after an update or upgrade |
| [How it works](how-it-works.md) | understand each step and the safety nets |
| [Options reference](options.md) | look up a command or flag |
| [Troubleshooting](troubleshooting.md) | fix a failed run |
| [Error reports](error-reports.md) | know what a report after a failed run contains, or turn reports off |
| [Maintaining](maintaining.md) | maintain this repository: settings, workflows, releases |

## Getting PteroKit

The quickest way runs the newest version straight from GitHub:

```bash
sudo bash -c "$(curl -fsSL https://pterokit.cc)"
# with a command: ... pterokit <command> [options], for example
sudo bash -c "$(curl -fsSL https://pterokit.cc)" pterokit status
```

The whole script is downloaded before it starts, so a broken connection cannot run half of it. `pterokit` only
fills the slot `bash -c` uses as the script name.

`https://pterokit.cc` redirects curl and wget to `https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh`, which is the same file;
in a browser it opens the GitHub repository. If the domain is not reachable, use the GitHub URL directly:

```bash
sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh)"
```

To keep a copy on the server (handy for updates and rollbacks):

```bash
curl -fsSLo pterokit.sh https://pterokit.cc
chmod +x pterokit.sh
sudo ./pterokit.sh --help
```

To read the script before running it (recommended for anything that runs as root):

```bash
less pterokit.sh
```

You can also pin a version by downloading from a tag instead of `main`, for example
`https://raw.githubusercontent.com/sluhtie/PteroKit/v2.0.0/pterokit.sh`.

## Where things go

| Path | What |
|---|---|
| `/var/www/pterodactyl` | Panel (change with `--dir`) |
| `/var/backups/pterokit/<kind>-<timestamp>/` | Backups (change with `--backup-dir`) |
| `/var/log/pterokit/` | One log file per run |
| `/root/pterokit-credentials.txt` | Passwords created by `install panel` (root only) |
| `/etc/pterodactyl/config.yml` | Wings configuration |
| `/usr/local/bin/wings` | Wings binary |
