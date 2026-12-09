# OpenAlgoV2 — Dual-Instance Official OpenAlgo Deployment

Clean, isolated dual-instance deployment of the official [OpenAlgo](https://github.com/marketcalls/openalgo) Docker image on Akamai Cloud (Linode), separating **Delta Exchange** (Crypto) and **Fyers** (Indian Equities/F&O) into two independent containers, databases, cookie namespaces, and subdomains.

The image is **pinned by digest** in `docker-compose.yml` (currently OpenAlgo **2.0.4.1** plus the Alpha UI patch, image `openalgo-alpha:2.0.4.1-uifix2` built on `marketcalls/openalgo@sha256:e398006551519a2761ccf6f5e70c326d09c15a48ae742f1f3587bb09cd48354d`; see `upgrades/`). Upgrades are deliberate — see [Upgrading OpenAlgo](#upgrading-openalgo). `scripts/deploy.sh` refuses to run against an unpinned `:latest` tag.

> **No GitHub Actions:** All deployment and upgrades run directly on the VM via `scripts/deploy.sh` (zero GitHub Actions usage/billing).
> **Zero Secrets in Git:** `instances/*/.env` is gitignored. Unique `APP_KEY`, `API_KEY_PEPPER`, and `FERNET_SALT` secrets are generated locally on the VM by `scripts/bootstrap-env.sh`.

---

## Architecture

| Instance | Container | Subdomain | HTTP Port (Loopback) | WebSocket Port (Loopback) | Broker (`VALID_BROKERS`) | Volumes |
|---|---|---|---|---|---|---|
| **Delta Exchange** | `openalgo-delta` | `delta.alphafoxservices.com` | `127.0.0.1:5001` | `127.0.0.1:8766` | `deltaexchange` | `delta_{db,log,strategies,keys,tmp}` |
| **Fyers** | `openalgo-fyers` | `fyers.alphafoxservices.com` | `127.0.0.1:5002` | `127.0.0.1:8767` | `fyers` | `fyers_{db,log,strategies,keys,tmp}` |

### Why Separate Instances?
- Each instance has its own SQLite/DuckDB volumes, API keys (`/apikey`), `APP_KEY`, `API_KEY_PEPPER`, `FERNET_SALT`, and browser session cookies (`openalgo_delta_session` vs `openalgo_fyers_session`).
- Strategies and API calls on Delta Exchange never collide with Fyers sessions or master contracts.
- Uses a digest-pinned official `marketcalls/openalgo` image (OpenAlgo 2.0.3.6) so a 2 GB RAM VM is not silently upgraded. Thread and memory caps stay `OPENBLAS_NUM_THREADS=1`, `STRATEGY_MEMORY_LIMIT_MB=1024`, `shm_size: 256m`.

---

## Step 1: Add GoDaddy DNS Records (`alphafoxservices.com`)

Add these two **A** records in GoDaddy DNS Management:

| Type | Name | Value | TTL |
|---|---|---|---|
| `A` | `delta` | `172.105.49.203` | `600` (or Default) |
| `A` | `fyers` | `172.105.49.203` | `600` (or Default) |

---

## Step 2: Enable HTTPS (After DNS Propagates)

Once both `delta.alphafoxservices.com` and `fyers.alphafoxservices.com` resolve to `172.105.49.203`, run on the VM:

```bash
cd /opt/openalgo-v2
sudo bash scripts/enable-ssl.sh
```

(Optional: pass `CERTBOT_EMAIL=you@example.com sudo -E bash scripts/enable-ssl.sh` to receive renewal notices.)

This verifies DNS propagation, issues Let's Encrypt ECDSA certificates via webroot `/var/www/html`, upgrades both Nginx vhosts to HTTPS + HTTP→HTTPS redirect + HSTS + `wss://`, and reloads Nginx.

---

## Step 3: Broker Developer Portal Callback URLs & First-Time Setup

Update the Redirect / Callback URL in your broker developer apps:

- **Delta Exchange:** `https://delta.alphafoxservices.com/deltaexchange/callback`
  *(Delta Exchange authenticates via API Key & Secret in OpenAlgo UI → Broker Configuration; set this URL if prompted.)*
- **Fyers:** `https://fyers.alphafoxservices.com/fyers/callback`
  *(Update the Redirect URI in your Fyers API Dashboard to match this exact URL.)*

Then open each instance in your browser:
1. `https://delta.alphafoxservices.com` → Create admin account → Configure Delta Exchange API keys → Log in → Generate your Delta OpenAlgo API key at `/apikey`.
2. `https://fyers.alphafoxservices.com` → Create admin account → Configure Fyers App ID & Secret → Log in → Generate your Fyers OpenAlgo API key at `/apikey`.
3. **Keep Analyzer Mode (Sandbox) ON** while testing strategies so no real orders are placed.

---

## Upgrading OpenAlgo

Do **not** run `docker compose pull` against `marketcalls/openalgo:latest`. A new upstream build would be applied to both live brokers without review.

1. Confirm the new official image digest (and changelog) you want, for example:
   `docker buildx imagetools inspect marketcalls/openalgo:latest` (or a version tag) and record the `Digest: sha256:…`.
2. Update the pin in `docker-compose.yml` (the `x-openalgo-image` default) to `marketcalls/openalgo@sha256:<new-digest>`, and adjust the version comment. Commit and merge that change first.
3. On the VM: `cd /opt/openalgo-v2 && git pull && sudo bash scripts/deploy.sh`.

To test a digest without committing, set `OPENALGO_IMAGE=marketcalls/openalgo@sha256:<digest>` in the environment when you run `scripts/deploy.sh`. Both services share the same image.

`scripts/deploy.sh` pulls only the pinned (or `OPENALGO_IMAGE`) reference and exits if the resolved image is an unpinned `:latest` tag.

---

## Logging

### Docker Container Logs
Container stdout/stderr logs use the `json-file` driver with:
- **Max size:** 10 MB per log file
- **Max files:** 5 rotated files (~50 MB total per container)

### Application File Logs
When `LOG_TO_FILE = 'True'` in `.env`:
- Logs are written to the `*_log` named volumes (`delta_log`, `fyers_log`)
- Logs rotate daily and are retained for 14 days (`LOG_RETENTION = '14'`)
- View logs: `docker exec openalgo-delta ls -la /app/log/`

**Note:** Changing logging settings in `.env` or `docker-compose.yml` requires recreating the containers:
```bash
cd /opt/openalgo-v2 && sudo bash scripts/deploy.sh
```

---

## Backups

### Automated Daily Backups
Install the daily backup cron job (runs at 03:30 server time):
```bash
sudo bash /opt/openalgo-v2/scripts/install-backup-cron.sh
```

The backup script (`scripts/backup.sh`) creates consistent backups of:
- All SQLite databases (using `sqlite3 .backup` for consistency)
- DuckDB files (direct copy)
- Keys volumes (API keys, certificates)
- Instance `.env` files

### Backup Location & Retention
- **Location:** `/var/backups/openalgo/YYYY-MM-DD.tar.gz`
- **Retention:** 14 days (older archives are automatically deleted)
- **Permissions:** Archives are `chmod 600` (root-only readable)
- **Log file:** `/var/log/openalgo-backup.log`

### Manual Backup
```bash
sudo bash /opt/openalgo-v2/scripts/backup.sh
```

### Restore from Backup
1. Stop the containers:
   ```bash
   cd /opt/openalgo-v2 && docker compose down
   ```

2. Extract the backup:
   ```bash
   cd /var/backups/openalgo
   tar -xzf YYYY-MM-DD.tar.gz
   ```

3. Restore databases (replace volume paths as needed):
   ```bash
   DELTA_DB_VOL=$(docker volume inspect openalgo-v2_delta_db --format '{{.Mountpoint}}')
   cp /var/backups/openalgo/YYYY-MM-DD/delta/db/*.db "${DELTA_DB_VOL}/"
   cp /var/backups/openalgo/YYYY-MM-DD/delta/db/*.duckdb "${DELTA_DB_VOL}/"
   ```

4. Restore keys:
   ```bash
   DELTA_KEYS_VOL=$(docker volume inspect openalgo-v2_delta_keys --format '{{.Mountpoint}}')
   cp -a /var/backups/openalgo/YYYY-MM-DD/delta/keys/. "${DELTA_KEYS_VOL}/"
   ```

5. Restore `.env` (if needed):
   ```bash
   cp /var/backups/openalgo/YYYY-MM-DD/delta/.env /opt/openalgo-v2/instances/delta/.env
   ```

6. Start the containers:
   ```bash
   sudo bash /opt/openalgo-v2/scripts/deploy.sh
   ```

---

## Day-2 Operations (On the VM at `/opt/openalgo-v2`)

```bash
# Restart both instances on the already-pinned image (does not pick up a new upstream build)
cd /opt/openalgo-v2 && sudo bash scripts/deploy.sh

# After merging a digest-pin change, pull that commit and then deploy
cd /opt/openalgo-v2 && git pull && sudo bash scripts/deploy.sh

# Check container status, local health endpoints, Nginx routing, and RAM/disk
bash /opt/openalgo-v2/scripts/healthcheck.sh

# Tail logs for a specific instance
docker logs -f --tail 100 openalgo-delta
docker logs -f --tail 100 openalgo-fyers

# Restart a single instance
docker compose -f /opt/openalgo-v2/docker-compose.yml restart openalgo-delta
docker compose -f /opt/openalgo-v2/docker-compose.yml restart openalgo-fyers
```

---

## Repository Layout

```text
├── docker-compose.yml                 # Dual-instance compose; image pinned by sha256 digest
├── instances/
│   ├── delta/.env.example             # Delta Exchange config template (no secrets)
│   └── fyers/.env.example             # Fyers config template (no secrets)
├── nginx/
│   ├── openalgo-zones.conf            # Shared Nginx rate-limit zones
│   ├── openalgo-delta.http.conf       # Delta HTTP vhost (pre-SSL)
│   ├── openalgo-delta.https.conf      # Delta HTTPS vhost (post-SSL)
│   ├── openalgo-fyers.http.conf       # Fyers HTTP vhost (pre-SSL)
│   └── openalgo-fyers.https.conf      # Fyers HTTPS vhost (post-SSL)
├── scripts/
│   ├── backup.sh                      # Creates consistent daily backups of DBs, keys, and .env
│   ├── bootstrap-env.sh               # Generates unique .env secrets on the VM
│   ├── deploy.sh                      # Pulls the pinned image, starts stack, configures Nginx, checks health
│   ├── enable-ssl.sh                  # Issues Let's Encrypt certs & enables HTTPS
│   ├── healthcheck.sh                 # Verifies containers, HTTP endpoints, Nginx, RAM/disk
│   └── install-backup-cron.sh         # Installs daily 03:30 backup cron job
└── strategies/
    └── btc_15m_regime_trend.py        # Reference 15m BTC perpetual strategy (env-var API key only)
```
