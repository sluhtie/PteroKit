<p align="center">
  <img src="assets/banner.svg" alt="PteroKit: install, update and upgrade Pterodactyl Panel and Wings" width="100%">
</p>

<p align="center">
  <a href="https://github.com/sluhtie/PteroKit/actions/workflows/lint.yml"><img alt="Lint" src="https://github.com/sluhtie/PteroKit/actions/workflows/lint.yml/badge.svg"></a>
  <a href="https://github.com/sluhtie/PteroKit/actions/workflows/e2e.yml"><img alt="E2E tests" src="https://github.com/sluhtie/PteroKit/actions/workflows/e2e.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-6366f1"></a>
  <img alt="Pterodactyl 1.x and 2.x" src="https://img.shields.io/badge/Pterodactyl-1.x%20%7C%202.x-22d3ee">
  <img alt="Ubuntu and Debian" src="https://img.shields.io/badge/Ubuntu%2022.04%20%7C%2024.04%20%7C%2026.04-Debian%2012%20%7C%2013-334155">
</p>

<p align="center">
  <b>One script for the whole Pterodactyl lifecycle:</b> install the Panel, Wings or both, keep them up to date,
  and move from 1.x to 2.x with backups and a one-command rollback.
</p>

<p align="center">
  <a href="docs/README.md">Documentation</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

---

## Quick start

One line, opens the menu:

```bash
sudo bash -c "$(curl -fsSL https://pterokit.cc)"
```

Commands and options work the same way, after a `pterokit` placeholder:

```bash
sudo bash -c "$(curl -fsSL https://pterokit.cc)" pterokit install all --domain panel.example.com --ssl
```

Prefer to keep the script (recommended for updates and rollbacks later)?

```bash
curl -fsSLo pterokit.sh https://pterokit.cc
chmod +x pterokit.sh
sudo ./pterokit.sh
```

`pterokit.cc` redirects to the script on GitHub, the same file as
`https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh`. You can use that URL instead.

Without arguments PteroKit shows what is installed and opens a menu:

<p align="center"><img src="assets/menu.svg" alt="PteroKit menu" width="680"></p>

## What it does

| | Command | What happens |
|---|---|---|
| 🧩 | `install panel` | Installs the Panel (2.x by default, 1.x on request) with PHP, MariaDB, Redis, NGINX/Apache/Caddy, optional Let's Encrypt, database, admin user, queue worker and cron. |
| 🪽 | `install wings` | Installs Docker and Wings, the systemd service, and configures it with an auto-deploy token. |
| 🖥️ | `install all` | Panel and Wings on one machine. Creates the location, node and allocations on the Panel and writes Wings' `config.yml` for you. |
| 🔄 | `update panel` | Updates within the same major version (1.x → newest 1.x, 2.x → newest 2.x) with a backup first. |
| 🔄 | `update wings` | Replaces the Wings binary and restarts it; puts the old one back if the new one does not start. |
| 🚀 | `upgrade` | Upgrades 1.x to 2.x the way the [official guide](https://docs.pterodactyl.io/v2/upgrading/upgrading-from-v1) describes: new directory, backup, migration, swap, web server `/assets/` block. Can update an old 1.x and Wings along the way. |
| 💾 | `backup` | Database dump, `.env`, panel files and web server config. |
| ⏪ | `rollback <dir>` | Restores any backup made by `update`, `upgrade` or `backup`. |
| 📋 | `status` | Versions, services and available updates. |

Every command that changes something shows a plan first and asks before it starts. `--yes` makes it non-interactive,
`--check` only runs the checks. Everything is logged to `/var/log/pterokit/`.

## Examples

```bash
# New 2.x panel with HTTPS on NGINX
sudo ./pterokit.sh install panel --domain panel.example.com --ssl --email you@example.com

# Panel and Wings on one server, fully unattended
sudo ./pterokit.sh install all --domain panel.example.com --ssl --email you@example.com \
     --allocations 25565-25600 --yes

# Wings on a separate node, using the auto-deploy token from the Panel
sudo ./pterokit.sh install wings --panel-url https://panel.example.com --token ptla_xxx --node 2

# Update whatever is installed on this machine
sudo ./pterokit.sh update

# Upgrade 1.x to 2.x: dry run first, then for real
sudo ./pterokit.sh upgrade --check
sudo ./pterokit.sh upgrade --update-1x-first --with-wings

# Something wrong? Go back
sudo ./pterokit.sh rollback /var/backups/pterokit/upgrade-20261214-210000
```

The full list of options is in [docs/options.md](docs/options.md) and in `./pterokit.sh --help`.

## Before upgrading to 2.x

- **Update your billing module (e.g. WHMCS) first.** 2.0 removes the nest endpoints of the Application API.
- **Themes, addons and code changes are not carried over.** Only `.env` is copied.
  Rebuild them as a [theme](https://docs.pterodactyl.io/v2/guides/customization/themes) or an
  [extension](https://docs.pterodactyl.io/v2/extensions) for 2.x.
- Nests become **tags**. Check the tags under *Admin → Eggs* afterwards.
- **Back up your `APP_KEY`** (`grep APP_KEY /var/www/pterodactyl/.env`) somewhere else.

## Documentation

- [Installation](docs/installation.md): Panel, Wings, both, SSL, unattended installs
- [Updating](docs/updating.md): Panel within 1.x/2.x, Wings
- [Upgrading from 1.x to 2.x](docs/upgrading.md): what changes, what the script does, what it does not carry over
- [Backup and rollback](docs/backup-and-rollback.md)
- [How it works](docs/how-it-works.md): the steps and safety nets, with diagrams
- [Options reference](docs/options.md)
- [Troubleshooting](docs/troubleshooting.md)

## Supported systems

Ubuntu 22.04, 24.04, 26.04 and Debian 12, 13 (the systems the Pterodactyl docs support), amd64 and arm64.
PteroKit installs PHP 8.3 or 8.4 from the repositories the official docs use.
Docker installs of the Panel are out of scope.

---

## Safety first

- The upgrade never touches your 1.x files: 2.x is prepared in a new directory while 1.x stays online.
- Every update and upgrade takes a backup before the first change. `rollback` puts it back.
- Failed migration? PteroKit offers to restore the database and brings 1.x back online.
- Web server changes are tested (`nginx -t`, `apachectl configtest`) and reverted if the test fails.
- `APP_KEY` is never regenerated on existing panels.
- After a failure, PteroKit can send an anonymous [error report](docs/error-reports.md), but only after showing it to
  you and asking. Turn it off with `--no-report` or `PTEROKIT_NO_REPORT=1`.

Read [How it works](docs/how-it-works.md) for the details.

## Contributing

Bug reports and pull requests are welcome, see [CONTRIBUTING.md](CONTRIBUTING.md).
Security issues: see [SECURITY.md](SECURITY.md).

## Disclaimer

PteroKit is a community project. It is not affiliated with or endorsed by the Pterodactyl project.
"Pterodactyl" is the name of that project; the PteroKit logo is an original design.
PteroKit runs as root and changes your system. It is provided as is, without warranty. Keep your own backups.

## License

[MIT](LICENSE)
