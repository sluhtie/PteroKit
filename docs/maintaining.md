# Maintaining PteroKit

Notes for the people who maintain this repository.

## Repository setup (once)

Most GitHub settings are stored in [`scripts/configure-repo.sh`](../scripts/configure-repo.sh). Run it on your own
machine with the GitHub CLI signed in as the owner:

```bash
gh auth login
bash scripts/configure-repo.sh
```

It sets the description, homepage, topics, merge options, security features (private vulnerability reporting,
Dependabot alerts and fixes, secret scanning with push protection), a read-only default token for Actions and a
ruleset that protects `main` (no force pushes or deletion, Lint must pass; admins can bypass).

Two settings have no API, set them in the browser:

1. *Settings → Social preview*: upload [`assets/social-preview.png`](../assets/social-preview.png).
2. The gear next to *About* on the repository page: choose which sections the sidebar shows.

## Workflows

| Workflow | When | What |
|---|---|---|
| [Lint](../.github/workflows/lint.yml) | every push and PR | `bash -n`, ShellCheck, smoke test, CHANGELOG version, relative docs links |
| [E2E](../.github/workflows/e2e.yml) | PRs touching the script, pushes to `main`, Mondays 04:17 UTC, by hand | Real installs, updates, upgrades and rollbacks on Ubuntu 22.04/24.04/26.04 and Debian 12/13 with NGINX, Apache and Caddy, plus Panel + Wings on a runner with systemd and Docker |
| [Release](../.github/workflows/release.yml) | tag `v*` | Publishes `pterokit.sh`, `ptero-upgrade.sh` and `SHA256SUMS` with the CHANGELOG section as notes |
| Dependabot | monthly | Updates the Actions used by the workflows |

The weekly E2E run is the early warning for upstream changes: a new Pterodactyl release, a changed repository or
package, or a new OS image. When it fails, check the failing job's log; the PteroKit log is printed at the end.

### Running the E2E tests yourself

On a throwaway VM or container (never on a real server, the tests install and delete things):

```bash
# in a container without systemd
install -m 755 tests/systemctl-stub.sh /usr/local/bin/systemctl
bash tests/e2e.sh fresh nginx      # or: upgrade apache, fresh caddy, ...

# on a VM with systemd and Docker
bash tests/e2e.sh all nginx
```

## Releasing

1. Update `PTEROKIT_VERSION` in `pterokit.sh` and add a section to `CHANGELOG.md`.
2. If a new Pterodactyl or Wings release came out, update `FALLBACK_PANEL_V2`, `FALLBACK_PANEL_V1` and `FALLBACK_WINGS`.
3. Merge to `main` with green CI.
4. Tag and push:

   ```bash
   git tag -a v2.0.1 -m "PteroKit v2.0.1"
   git push origin v2.0.1
   ```

The Release workflow checks that the tag matches `PTEROKIT_VERSION` before it publishes.
