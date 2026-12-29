# Changelog

All notable changes to PteroKit. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed
- `install panel` failed on Debian 12 because packages.redis.io no longer serves its signing key (HTTP 403). Redis now
  comes from Debian's own repository, as on the other systems.
- Panel and Wings downloads are tried again when the connection drops, instead of stopping the run.
- A weak admin password no longer stops the installer, it asks again. A weak `--admin-password` still stops it.
- `update`, `upgrade` and `backup` on a machine without a panel now say so and point to `install panel`, instead of
  listing missing tools.
- `update panel` refused to update a 2.0.0 beta to 2.0.0 ("is newer than v2.0.0"). Version checks now treat
  pre-releases as older than their release, and `status` only shows an update when the new version is newer.

### Changed
- The repository is now `sluhtie/PteroKit` (was `sluhtie/ptero-update-script`). Old links keep working through
  GitHub's redirect.
- README is English only; the German section was removed. The upgrade checklist from it is now in English.

### Added
- Opt-in error reports: after a failed run, PteroKit shows a short anonymous report (version, command, step, system,
  error and the last 40 log lines, with passwords, domains, e-mail and IP addresses removed) and asks before sending it.
  `--no-report`, `PTEROKIT_NO_REPORT=1` or `DO_NOT_TRACK=1` turn it off, `--report` sends without asking.
  The receiver is in `report-server/`, see `docs/error-reports.md`.
- Short start command through the project domain: `sudo bash -c "$(curl -fsSL https://pterokit.cc)"`.
  The GitHub raw URL keeps working.
- One-line start: `sudo bash -c "$(curl -fsSL .../pterokit.sh)"`. Hints printed by PteroKit then show that command
  instead of a file path.
- End-to-end tests in CI on Ubuntu 22.04/24.04/26.04 and Debian 12/13 with NGINX, Apache and Caddy, plus Panel and
  Wings on a runner with systemd and Docker. Runs weekly to catch upstream changes.
- Release workflow with checksums, Lint workflow with docs link check, Dependabot for Actions.
- `scripts/configure-repo.sh` and `docs/maintaining.md` for repository setup and releases; social preview image.

## [2.0.0] - 2026-12-14

`ptero-upgrade.sh` becomes **PteroKit** (`pterokit.sh`): one script for installing, updating and upgrading.

### Added
- Interactive menu with a status overview when started without arguments.
- `install panel`: full Panel install (2.x by default, 1.x with `--panel-version 1`) with PHP, MariaDB, Redis,
  NGINX/Apache/Caddy, Let's Encrypt, database, admin user, queue worker and cron, following the official guide.
- `install wings`: Docker, Wings, systemd service, `wings configure` with an auto-deploy token, standalone
  certificates for nodes with their own domain.
- `install all`: Panel and Wings on one machine, including location, node, allocations and `config.yml`.
- `install webserver`: (re)configure the web server for an installed Panel, e.g. to add HTTPS later.
- `update panel`: in-place update within 1.x or 2.x with backup, version check of the downloaded archive and rollback.
- `update wings`: binary swap with automatic restore if the new version does not start.
- `backup` and a general `rollback` that restores backups of `update`, `upgrade` and `backup`.
- `status`: installed versions, services and available updates.
- `upgrade --update-1x-first` updates an old 1.x before upgrading; `--with-wings` updates Wings afterwards.
- Leaves out NGINX `[::]` listeners on machines without IPv6.
- Logo, banner, full documentation in `docs/`, issue templates, contributing and security policy.

### Changed
- Targets Pterodactyl **2.0.0 stable** (released 2026-12-10). Pre-releases are only installed when named with `--release`.
- Newest releases are looked up per major version (GitHub API, then `git ls-remote`, then built-in fallback);
  GitHub's "latest" link is never used for the Panel.
- Backups moved to `/var/backups/pterokit/<kind>-<timestamp>/`, logs to `/var/log/pterokit/`.
- `ptero-upgrade.sh` is now a small wrapper that runs `pterokit.sh upgrade`.

### Compatibility
- `rollback` still accepts backups made by `ptero-upgrade.sh` 1.x.

## [1.1.0] - 2026-11-30

- Updated for the 2.0 upgrade guide at v2.0.0-beta.3: `intl` extension, PHP 8.3/8.4, `/assets/` web server block
  for NGINX, Apache and Caddy, database version check.

## [1.0.0] - 2026-10-28

- First release of `ptero-upgrade.sh`: upgrade a native Panel 1.x to the 2.0 beta with checks, backup and rollback.

[2.0.0]: https://github.com/sluhtie/PteroKit/compare/v1.1.0...v2.0.0
[1.1.0]: https://github.com/sluhtie/PteroKit/releases/tag/v1.1.0
[1.0.0]: https://github.com/sluhtie/PteroKit/releases/tag/v1.0.0
