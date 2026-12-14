# Installation

PteroKit installs Pterodactyl the way the official
[Panel guide](https://docs.pterodactyl.io/v2/panel/getting-started) and
[Wings guide](https://docs.pterodactyl.io/v2/wings/installing) describe.
Run it on a fresh server: it installs packages, creates a database and writes web server configuration.

- [Requirements](#requirements)
- [Install the Panel](#install-the-panel)
- [Install Wings](#install-wings)
- [Install both on one machine](#install-both-on-one-machine)
- [HTTPS](#https)
- [Unattended installs](#unattended-installs)
- [After installing](#after-installing)

## Requirements

- Ubuntu 22.04, 24.04 or 26.04, or Debian 12 or 13, amd64 or arm64
- root access
- For HTTPS: a domain whose DNS record points at the server, and port 80 open for Let's Encrypt
- For Wings: a machine that can run Docker (KVM works; OpenVZ and LXC usually do not)

## Install the Panel

```bash
sudo ./pterokit.sh install panel
```

PteroKit asks for:

| Question | Default | Flag |
|---|---|---|
| Major version | 2 | `--panel-version 1` or `--release v1.15.3` |
| Domain or IP | the machine's FQDN or first IP | `--domain` |
| Web server | NGINX | `--webserver nginx\|apache\|caddy` |
| HTTPS | yes (not for IP addresses) | `--ssl` / `--no-ssl` |
| Admin email | `admin@<domain>` | `--email` |
| Admin username | `admin` | `--admin-user` |
| Admin password | generated | `--admin-password` |
| Timezone | system timezone | `--timezone` |
| Telemetry | yes | `--telemetry` / `--no-telemetry` |

It then shows the plan and, once you confirm:

1. Adds the PHP repository if your system needs one (Ondřej's PPA on Ubuntu 22.04, Sury on Debian), plus the
   Redis and MariaDB repositories on Debian 12 and Caddy's repository for Caddy.
2. Installs PHP 8.3 (or 8.4 with `--php 8.4`) with all extensions, MariaDB, Redis, the web server and Composer.
3. Requests a Let's Encrypt certificate (NGINX and Apache; Caddy gets its own).
4. Creates the database `panel` and the user `pterodactyl@127.0.0.1` with a random password.
5. Downloads the newest release of the chosen major version, runs `composer install` and `key:generate`.
6. Configures the environment (`p:environment:setup` and `p:environment:database`) with Redis for cache, sessions and queue.
   In an interactive run it offers `p:environment:mail` for SMTP.
7. Runs `migrate --seed`, creates the admin user and sets file ownership.
8. Adds the cron entry and the `pteroq` queue worker.
9. Writes the web server configuration from the official templates, tests it and restarts the web server.

All passwords are written to `/root/pterokit-credentials.txt` (mode 600). Move them into your password manager and
delete the file.

> [!IMPORTANT]
> Back up your `APP_KEY` (`grep APP_KEY /var/www/pterodactyl/.env`) somewhere off the server.
> Without it encrypted data such as API keys and node tokens cannot be recovered, even from a database backup.

### Installing 1.x

Use `--panel-version 1` (newest 1.x) or `--release v1.15.3`. PteroKit then uses the 1.x configuration (no
`/assets/` block). You can move it to 2.x later with [`upgrade`](upgrading.md).

## Install Wings

On each node:

```bash
sudo ./pterokit.sh install wings
```

PteroKit checks the virtualization and kernel, installs Docker with `get.docker.com`, downloads the newest Wings
release for your CPU and creates `wings.service`.

Wings then needs its configuration from the Panel. You have three options:

1. **Auto-deploy token** (recommended). In the Panel open *Admin → Nodes → your node → Configuration*, click
   *Generate Token* and pass the values:

   ```bash
   sudo ./pterokit.sh install wings --panel-url https://panel.example.com --token ptla_xxx --node 2
   ```

2. **Panel on the same machine.** PteroKit offers to create the node for you, see the next section.
3. **Later.** Copy the configuration to `/etc/pterodactyl/config.yml` and run `systemctl enable --now wings`.

For a node with its own domain and HTTPS, add `--domain node.example.com --ssl --email you@example.com`.
PteroKit then requests a certificate with Certbot's standalone mode and restarts Wings on every renewal.

## Install both on one machine

```bash
sudo ./pterokit.sh install all --domain panel.example.com --ssl --email you@example.com --allocations 25565-25600
```

After the Panel is installed PteroKit:

1. creates a location `main` if none exists,
2. creates a node named after the hostname (`--node-name`), using the Panel domain as its address (`--node-fqdn`),
   all memory and disk of the machine, port 8080 for the API and 2022 for SFTP,
3. adds the allocations you asked for (`--allocations 25565-25600` or `--allocations 203.0.113.5:25565-25600`),
4. writes `/etc/pterodactyl/config.yml` with `php artisan p:node:configuration` and starts Wings.

The node uses HTTPS when a Let's Encrypt certificate for its address exists. With Caddy, Caddy keeps its
certificates to itself: create one for Wings with Certbot or put Wings on another domain.

Open these ports in your firewall: 80 and 443 (Panel), 8080 (Wings API), 2022 (SFTP) and your allocation ports.

## HTTPS

- **NGINX and Apache:** `certbot certonly --nginx|--apache` with a deploy hook that reloads the web server.
- **Caddy:** Caddy requests and renews the certificate itself.
- If Let's Encrypt cannot issue a certificate (DNS not pointing at the server, port 80 blocked, Cloudflare proxy),
  PteroKit asks whether to continue with HTTP. You can add HTTPS later with:

  ```bash
  sudo ./pterokit.sh install webserver --ssl
  ```

  This rewrites the web server configuration, requests the certificate and updates `APP_URL`.
  For Cloudflare's proxy, use a DNS challenge as described in the
  [official SSL guide](https://docs.pterodactyl.io/v2/guides/tutorials/ssl-certificates).

## Unattended installs

Pass every answer as a flag and add `--yes`:

```bash
sudo ./pterokit.sh install all --yes \
  --domain panel.example.com --ssl --email you@example.com \
  --admin-user admin --admin-password 'Change-Me-123' \
  --timezone Europe/Berlin --no-telemetry --allocations 25565-25600
```

With `--yes`, a missing value without a default stops the run with a clear message instead of waiting for input.

## After installing

- Sign in with the admin user and check *Admin → Nodes*: the heart next to the node turns green when Wings is reachable.
- Configure email if you skipped it: `cd /var/www/pterodactyl && php artisan p:environment:mail`.
- Keep PteroKit around for [updates](updating.md): `sudo ./pterokit.sh update`.
