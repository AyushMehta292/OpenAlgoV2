#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXPECTED_IP="172.105.49.203"
EMAIL="${CERTBOT_EMAIL:-}"

DOMAINS=("delta.alphafoxservices.com" "fyers.alphafoxservices.com")

echo "[ssl] Verifying DNS A records point to ${EXPECTED_IP}..."
for domain in "${DOMAINS[@]}"; do
    resolved="$(getent ahostsv4 "${domain}" 2>/dev/null | awk '{print $1}' | head -n1 || true)"
    if [[ "${resolved}" != "${EXPECTED_IP}" ]]; then
        echo "[ssl] ERROR: ${domain} resolves to '${resolved:-<unresolved>}', expected '${EXPECTED_IP}'." >&2
        echo "[ssl] Add the GoDaddy A record first, wait for propagation, and re-run this script." >&2
        exit 1
    fi
    echo "[ssl] OK: ${domain} -> ${resolved}"
done

mkdir -p /var/www/html

for inst in delta fyers; do
    domain="${inst}.alphafoxservices.com"
    echo "[ssl] Requesting Let's Encrypt ECDSA certificate for ${domain}..."
    if [[ -n "${EMAIL}" ]]; then
        certbot certonly --webroot -w /var/www/html \
            --key-type ecdsa --non-interactive --agree-tos \
            --email "${EMAIL}" -d "${domain}"
    else
        certbot certonly --webroot -w /var/www/html \
            --key-type ecdsa --non-interactive --agree-tos \
            --register-unsafely-without-email -d "${domain}"
    fi

    cp "${ROOT_DIR}/nginx/openalgo-${inst}.https.conf" "/etc/nginx/sites-available/openalgo-${inst}"
    ln -sfn "/etc/nginx/sites-available/openalgo-${inst}" "/etc/nginx/sites-enabled/openalgo-${inst}"
    echo "[ssl] Upgraded Nginx vhost for ${domain} to HTTPS."
done

nginx -t
systemctl reload nginx

echo "[ssl] Verifying HTTPS endpoints..."
for domain in "${DOMAINS[@]}"; do
    code="$(curl -sk -o /dev/null -w '%{http_code}' "https://${domain}/auth/check-setup")"
    echo "[ssl] https://${domain}/auth/check-setup -> HTTP ${code}"
done

echo "[ssl] Done! Auto-renewal is handled by systemd certbot.timer."
