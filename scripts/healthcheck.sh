#!/usr/bin/env bash
set -euo pipefail

echo "=== Docker Containers ==="
docker ps --filter "name=openalgo-" --format "table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"

echo ""
echo "=== Direct Local Health Checks ==="
printf "openalgo-delta (127.0.0.1:5001): "
curl -sf http://127.0.0.1:5001/auth/check-setup && echo "" || echo "FAILED"

printf "openalgo-fyers (127.0.0.1:5002): "
curl -sf http://127.0.0.1:5002/auth/check-setup && echo "" || echo "FAILED"

echo ""
echo "=== Nginx Host-Header Routing Checks ==="
printf "delta.alphafoxservices.com -> "
curl -s -o /dev/null -w "HTTP %{http_code}\n" -H "Host: delta.alphafoxservices.com" http://127.0.0.1/auth/check-setup

printf "fyers.alphafoxservices.com -> "
curl -s -o /dev/null -w "HTTP %{http_code}\n" -H "Host: fyers.alphafoxservices.com" http://127.0.0.1/auth/check-setup

echo ""
echo "=== Memory & Disk ==="
free -h
df -h /
