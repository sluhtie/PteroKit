# Contributing to PteroKit

Thanks for helping! Bug reports, docs fixes and pull requests are welcome.

## Reporting a bug

Open an [issue](https://github.com/sluhtie/ptero-update-script/issues/new/choose) and include:

- the command you ran and the PteroKit version (`./pterokit.sh --version`),
- your OS (`cat /etc/os-release`) and Panel/Wings versions (`./pterokit.sh status`),
- the log from `/var/log/pterokit/` with passwords, tokens and your `APP_KEY` removed.

## Pull requests

1. Keep it one file: `pterokit.sh` must keep working when downloaded on its own.
2. Follow the official docs at [docs.pterodactyl.io](https://docs.pterodactyl.io). Link the page your change is based on.
3. Never regenerate `APP_KEY` on an existing panel, and take a backup before changing a working installation.
4. Every prompt needs a flag, so `--yes` runs stay possible.
5. Script output is English. Docs are English; the README also has a German section.
6. Run the checks before pushing:

   ```bash
   bash -n pterokit.sh ptero-upgrade.sh
   shellcheck pterokit.sh ptero-upgrade.sh
   ```

7. Test on a throwaway VM or container (Ubuntu 24.04 is the reference). Say in the PR what you tested.

## Style

- Bash 4+, `set -Eeuo pipefail`, 4-space indentation.
- Use the helpers: `info`, `ok`, `warn`, `die`, `section`, `confirm`, `ask`, `choose`.
- Set `STAGE` before a step that changes the system, so the exit handler knows what to undo.
- Avoid `cmd | grep -q` (with `pipefail` it can fail randomly); use `grep -c ... >/dev/null`.
- Update `CHANGELOG.md` and the docs with your change.
