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
  <a href="#english">English</a> ·
  <a href="#deutsch">Deutsch</a> ·
  <a href="docs/README.md">Documentation</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

---

## English

### Quick start

One line, opens the menu:

```bash
sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh)"
```

Commands and options work the same way, after a `pterokit` placeholder:

```bash
sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh)" pterokit install all --domain panel.example.com --ssl
```

Prefer to keep the script (recommended for updates and rollbacks later)?

```bash
curl -fsSLo pterokit.sh https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh
chmod +x pterokit.sh
sudo ./pterokit.sh
```

Without arguments PteroKit shows what is installed and opens a menu:

<p align="center"><img src="assets/menu.svg" alt="PteroKit menu" width="680"></p>

### What it does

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

### Examples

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

### Documentation

- [Installation](docs/installation.md): Panel, Wings, both, SSL, unattended installs
- [Updating](docs/updating.md): Panel within 1.x/2.x, Wings
- [Upgrading from 1.x to 2.x](docs/upgrading.md): what changes, what the script does, what it does not carry over
- [Backup and rollback](docs/backup-and-rollback.md)
- [How it works](docs/how-it-works.md): the steps and safety nets, with diagrams
- [Options reference](docs/options.md)
- [Troubleshooting](docs/troubleshooting.md)

### Supported systems

Ubuntu 22.04, 24.04, 26.04 and Debian 12, 13 (the systems the Pterodactyl docs support), amd64 and arm64.
PteroKit installs PHP 8.3 or 8.4 from the repositories the official docs use.
Docker installs of the Panel are out of scope.

---

## Deutsch

### Schnellstart

Ein Befehl, öffnet das Menü:

```bash
sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh)"
```

Befehle und Optionen gehen genauso, hinter einem Platzhalter `pterokit`:

```bash
sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh)" pterokit install all --domain panel.example.com --ssl
```

Script lieber behalten (empfohlen, z. B. für spätere Updates und Rollbacks)?

```bash
curl -fsSLo pterokit.sh https://raw.githubusercontent.com/sluhtie/PteroKit/main/pterokit.sh
chmod +x pterokit.sh
sudo ./pterokit.sh
```

Ohne Argumente zeigt PteroKit an, was installiert ist, und öffnet ein Menü.

### Was PteroKit kann

| Befehl | Was passiert |
|---|---|
| `install panel` | Installiert das Panel (standardmäßig 2.x, auf Wunsch 1.x) mit PHP, MariaDB, Redis, NGINX/Apache/Caddy, optional Let's Encrypt, Datenbank, Admin-User, Queue-Worker und Cron. |
| `install wings` | Installiert Docker und Wings samt systemd-Service und richtet Wings mit dem Auto-Deploy-Token ein. |
| `install all` | Panel und Wings auf einem Server. Legt Location, Node und Allocations im Panel an und schreibt die `config.yml` für Wings. |
| `update panel` | Aktualisiert innerhalb der Hauptversion (1.x → neueste 1.x, 2.x → neueste 2.x), vorher mit Backup. |
| `update wings` | Tauscht das Wings-Binary und startet neu; startet die neue Version nicht, kommt die alte zurück. |
| `upgrade` | Upgrade von 1.x auf 2.x nach der [offiziellen Anleitung](https://docs.pterodactyl.io/v2/upgrading/upgrading-from-v1): neues Verzeichnis, Backup, Migration, Tausch, `/assets/`-Block im Webserver. Aktualisiert bei Bedarf vorher ein altes 1.x und danach Wings. |
| `backup` | Datenbank-Dump, `.env`, Panel-Dateien und Webserver-Konfiguration. |
| `rollback <ordner>` | Stellt jedes Backup von `update`, `upgrade` oder `backup` wieder her. |
| `status` | Versionen, Dienste und verfügbare Updates. |

Jeder Befehl, der etwas ändert, zeigt vorher einen Plan und fragt nach. Mit `--yes` läuft alles ohne Rückfragen,
mit `--check` werden nur die Prüfungen ausgeführt. Alles wird nach `/var/log/pterokit/` geloggt.

### Beispiele

```bash
# Neues 2.x-Panel mit HTTPS auf NGINX
sudo ./pterokit.sh install panel --domain panel.example.com --ssl --email du@example.com

# Panel + Wings auf einem Server, komplett ohne Rückfragen
sudo ./pterokit.sh install all --domain panel.example.com --ssl --email du@example.com \
     --allocations 25565-25600 --yes

# Wings auf einem eigenen Node mit dem Auto-Deploy-Token aus dem Panel
sudo ./pterokit.sh install wings --panel-url https://panel.example.com --token ptla_xxx --node 2

# Alles aktualisieren, was auf diesem Server installiert ist
sudo ./pterokit.sh update

# Upgrade 1.x -> 2.x: erst prüfen, dann ausführen
sudo ./pterokit.sh upgrade --check
sudo ./pterokit.sh upgrade --update-1x-first --with-wings

# Zurück zum Stand vor dem Upgrade
sudo ./pterokit.sh rollback /var/backups/pterokit/upgrade-20261214-210000
```

### Vor dem Upgrade auf 2.x

- **Billing-Modul (z. B. WHMCS) zuerst aktualisieren.** 2.0 entfernt die Nest-Endpunkte der Application API.
- **Themes, Addons und eigene Code-Änderungen werden nicht übernommen.** Nur die `.env` wird kopiert.
  In 2.x baust du so etwas als [Theme](https://docs.pterodactyl.io/v2/guides/customization/themes) oder
  [Extension](https://docs.pterodactyl.io/v2/extensions) neu.
- Nests werden zu **Tags**. Prüfe danach unter *Admin → Eggs* die Tags.
- **Sichere deinen `APP_KEY`** (`grep APP_KEY /var/www/pterodactyl/.env`) an einem anderen Ort.

Die ausführliche Dokumentation ist auf Englisch, damit sie zur Ausgabe des Scripts und zur offiziellen Doku passt:
[docs/](docs/README.md).

---

## Safety first

- The upgrade never touches your 1.x files: 2.x is prepared in a new directory while 1.x stays online.
- Every update and upgrade takes a backup before the first change. `rollback` puts it back.
- Failed migration? PteroKit offers to restore the database and brings 1.x back online.
- Web server changes are tested (`nginx -t`, `apachectl configtest`) and reverted if the test fails.
- `APP_KEY` is never regenerated on existing panels.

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
