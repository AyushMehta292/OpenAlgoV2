# openalgo-alpha:2.0.4.1-uifix2

OpenAlgo 2.0.4.1 (marketcalls/openalgo commit `f9b012e`, image
`marketcalls/openalgo@sha256:e398006551519a2761ccf6f5e70c326d09c15a48ae742f1f3587bb09cd48354d`)
with a rebuilt frontend carrying `uifix.patch`. Same two fixes as
`2.0.3.8-uifix1`:

- Order Book and Trade Book: the time column shows date + time in IST, e.g.
  `30-Nov-2026 05:30:02 am` (Fyers `orderDateTime`, Delta ISO/epoch `created_at`,
  and the other broker shapes; unreadable values are shown raw, never "Invalid Date").
- Positions: P&L % uses `average_price x quantity x lot_size` as the investment (Delta
  contract sizes 0.001 BTC / 0.01 ETH), is derived from the REST P&L when no live LTP has
  arrived, and string quantities are coerced. Closed positions (qty 0) still show 0%.

## What changed versus uifix1

`uifix.patch` is regenerated against `f9b012e`. `useLivePrice`, `Positions` and the new
`lib/` files applied unchanged; `OrderBook.tsx` and `TradeBook.tsx` conflicted only on the
import block (upstream added `keyedRows`) and on surrounding row markup, so the same
three edits were re-made by hand (shared timestamp helper, `formatTime`, `whitespace-nowrap`).
The old patch no longer applies with `git apply`.

Checked against upstream `f9b012e` and `fe64a4d` (main on 9 Dec): neither fix has landed
upstream, so the patch is still needed.

## Why f9b012e and not the release commit

The v2.0.4.1 GitHub release points at `3806091` ("auto-build frontend dist"), but Docker Hub
has no image tag for it. `f9b012e` is its parent and the nearest official image; the only
difference is the committed `frontend/dist`, which the image build replaces anyway.

## Rebuild (reproducible)

```bash
git clone https://github.com/marketcalls/openalgo && cd openalgo
git checkout f9b012efd673aad7f8f42c93f8107a6bb456cc13
git apply /path/to/uifix.patch
cd frontend && npm ci && npm run build && cd ..     # Node 22, as in upstream's Dockerfile
mkdir ctx && cp -a frontend/dist ctx/dist && cp /path/to/Dockerfile ctx/
docker build -t openalgo-alpha:2.0.4.1-uifix2 ctx
```

The image is not on any registry. On the VM, build it from the prebuilt `dist` (no Node
needed there); see the deploy steps below.

## Deploy (on the VM, in /opt/openalgo-v2)

Do this after Indian market close (after 15:30 IST) and when no Delta strategy is mid-trade.
Nothing here is automatic; run each step by hand and stop if a check fails.

1. **Pre-checks**
   ```bash
   docker ps --filter name=openalgo- --format '{{.Names}} {{.Image}} {{.Status}}'
   free -m; df -h /            # want >= 6 GB free disk and the box idle
   docker exec openalgo-delta ls /app/strategies >/dev/null   # containers reachable
   ```
   In both portals confirm no open orders you care about and no running Python strategies.
2. **Backup both instances** (SQLite `.backup` copies, plus keys and `.env`):
   ```bash
   bash scripts/backup.sh
   cp /var/backups/openalgo/$(date +%F).tar.gz /var/backups/openalgo/pre-2.0.4.1-$(date +%F-%H%M).tar.gz
   ```
   The copy keeps the pre-upgrade archive out of the 14-day cleanup of the daily file.
3. **Get the patched frontend onto the VM** (from the machine that built it):
   ```bash
   scp openalgo-2.0.4.1-uifix2-dist.tar.gz root@VM:/tmp/
   # on the VM
   sha256sum /tmp/openalgo-2.0.4.1-uifix2-dist.tar.gz     # compare with the PR description
   mkdir -p /tmp/ctx-2.0.4.1 && tar -xzf /tmp/openalgo-2.0.4.1-uifix2-dist.tar.gz -C /tmp/ctx-2.0.4.1
   cp upgrades/2.0.4.1-uifix2/Dockerfile /tmp/ctx-2.0.4.1/
   ```
4. **Build the image.** This pulls the ~730 MB base by digest and adds one layer. It does
   not touch the running containers, but it is disk and network heavy, so run it when idle.
   ```bash
   docker build -t openalgo-alpha:2.0.4.1-uifix2 /tmp/ctx-2.0.4.1
   docker image ls | grep openalgo      # old image openalgo-alpha:2.0.3.8-uifix1 must still be listed
   ```
5. **Merge this PR / `git pull` the compose change** (default image becomes `openalgo-alpha:2.0.4.1-uifix2`).
   Alternatively skip the merge for a trial and set `OPENALGO_IMAGE=openalgo-alpha:2.0.4.1-uifix2` in the shell.
6. **Upgrade one instance at a time, Delta first** (never `docker compose pull`, never `scripts/deploy.sh`; the
   image is local-only):
   ```bash
   docker compose up -d --pull never openalgo-delta
   docker logs -f --since 1m openalgo-delta     # wait for "Running database migrations" -> all migrations OK -> healthy
   docker inspect -f '{{.State.Health.Status}}' openalgo-delta
   curl -sf http://127.0.0.1:5001/auth/check-setup
   ```
   Sign in to delta.alphafoxservices.com, open Positions, Order Book and Trade Book and confirm the
   date column and P&L %. Check `/` shows version 2.0.4.1. Then repeat for `openalgo-fyers` (port 5002).
7. **Fyers**: if the portal shows the broker as logged out after the restart, redo the usual broker login.
   Doing this after market close costs nothing for the day.
8. Run `bash scripts/healthcheck.sh`.

Expected downtime: about 1 to 3 minutes per instance (container start + migrations; compose
`start_period` is 120 s). Instances are upgraded one after the other, so each is only down for its own restart.

## Rollback

The previous image `openalgo-alpha:2.0.3.8-uifix1` stays on the VM; do not run `docker image prune` or
`docker system prune` until the new version has run for a few days.

```bash
OPENALGO_IMAGE=openalgo-alpha:2.0.3.8-uifix1 docker compose up -d --pull never openalgo-delta   # or openalgo-fyers
```

Or revert the compose change and run `docker compose up -d --pull never <service>`.

The 2.0.4.1 migrations only add agent tables and columns (no existing trading tables change) and the
old image was started on a migrated database in testing, so the DB can stay as is. If a database is
ever damaged, stop the container, restore `db/*.db` from the `pre-2.0.4.1-*.tar.gz` archive taken in step 2
into the `openalgo-v2_<instance>_db` volume, then start the old image.

Older rollback targets: `openalgo-alpha:2.0.3.8-uifix1` (previous), then 2.0.3.6
`marketcalls/openalgo@sha256:8a4c01b3667dc3d39c967a8e65dfe985ab535342efa3966575a0b24a144fcbbf`.
