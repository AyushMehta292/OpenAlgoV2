#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

echo "[deploy] 1. Bootstrapping .env files if missing..."
bash "${ROOT_DIR}/scripts/bootstrap-env.sh"

echo "[deploy] 2. Pulling latest official OpenAlgo image..."
docker compose pull

echo "[deploy] 3. Starting openalgo-delta and openalgo-fyers..."
docker compose up -d

echo "[deploy] 4. Installing Nginx reverse-proxy configs..."
cp "${ROOT_DIR}/nginx/openalgo-zones.conf" /etc/nginx/conf.d/openalgo-zones.conf

for inst in delta fyers; do
    domain="${inst}.alphafoxservices.com"
    if [[ -f "/etc/letsencrypt/live/${domain}/fullchain.pem" ]]; then
        cp "${ROOT_DIR}/nginx/openalgo-${inst}.https.conf" "/etc/nginx/sites-available/openalgo-${inst}"
        echo "[deploy] Installed HTTPS vhost for ${domain}"
    else
        cp "${ROOT_DIR}/nginx/openalgo-${inst}.http.conf" "/etc/nginx/sites-available/openalgo-${inst}"
        echo "[deploy] Installed HTTP vhost for ${domain} (run scripts/enable-ssl.sh after DNS is added)"
    fi
    ln -sfn "/etc/nginx/sites-available/openalgo-${inst}" "/etc/nginx/sites-enabled/openalgo-${inst}"
done

nginx -t
systemctl reload nginx

echo "[deploy] 5. Waiting for both instances to become healthy (first boot migrations can take 60-150s)..."
for i in $(seq 1 60); do
    delta_ok=$(curl -sf http://127.0.0.1:5001/auth/check-setup >/dev/null 2>&1 && echo 1 || echo 0)
    fyers_ok=$(curl -sf http://127.0.0.1:5002/auth/check-setup >/dev/null 2>&1 && echo 1 || echo 0)
    if [[ "${delta_ok}" == "1" && "${fyers_ok}" == "1" ]]; then
        echo "[deploy] Both openalgo-delta (5001) and openalgo-fyers (5002) are responding!"
        break
    fi
    echo "[deploy] Waiting... (${i}/60) delta=${delta_ok} fyers=${fyers_ok}"
    sleep 5
done

bash "${ROOT_DIR}/scripts/healthcheck.sh"
