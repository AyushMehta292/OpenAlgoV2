# OpenAlgoV2 — Dual-Instance Official OpenAlgo Deployment

Clean, isolated dual-instance deployment of the latest official [OpenAlgo](https://github.com/marketcalls/openalgo) Docker image (`marketcalls/openalgo:latest`) on Akamai Cloud (Linode), separating **Delta Exchange** (Crypto) and **Fyers** (Indian Equities/F&O) into two independent containers, databases, cookie namespaces, and subdomains.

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
- Uses the official upstream `marketcalls/openalgo:latest` image for fast, low-memory upgrades on a 2 GB RAM VM (`OPENBLAS_NUM_THREADS=1`, `STRATEGY_MEMORY_LIMIT_MB=1024`, `shm_size: 256m`).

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

## Day-2 Operations (On the VM at `/opt/openalgo-v2`)

```bash
# Pull latest official OpenAlgo image and restart both instances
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
├── docker-compose.yml                 # Dual-instance compose (openalgo-delta + openalgo-fyers)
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
│   ├── bootstrap-env.sh               # Generates unique .env secrets on the VM
│   ├── deploy.sh                      # Pulls image, starts stack, configures Nginx, checks health
│   ├── enable-ssl.sh                  # Issues Let's Encrypt certs & enables HTTPS
│   └── healthcheck.sh                 # Verifies containers, HTTP endpoints, Nginx, RAM/disk
└── strategies/
    └── btc_15m_regime_trend.py        # Reference 15m BTC perpetual strategy (env-var API key only)
```
