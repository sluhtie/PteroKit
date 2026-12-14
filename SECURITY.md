# Security policy

PteroKit runs as root and handles database passwords and the Panel's `APP_KEY`, so we take security reports seriously.

## Reporting a vulnerability

Please do **not** open a public issue. Use GitHub's
[private vulnerability reporting](https://github.com/sluhtie/ptero-update-script/security/advisories/new) instead.
You will get an answer within a few days.

Vulnerabilities in Pterodactyl itself belong to the Pterodactyl project, see their
[security policy](https://github.com/pterodactyl/panel/security/policy).

## Supported versions

Only the newest release of PteroKit gets fixes.

## What PteroKit does to keep secrets safe

- Backups, logs, the credentials file and Wings' `config.yml` are created readable by root only.
- MySQL credentials for PteroKit's own database work go through a temporary option file, not the command line.
- The rollback state file is only read if it is owned by root.
- Downloads come from GitHub releases of `pterodactyl/panel` and `pterodactyl/wings`, and the Panel archive's
  version is checked before it is used.
