#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_SCRIPT="${SCRIPT_DIR}/backup.sh"
CRON_FILE="/etc/cron.d/openalgo-backup"

cat > "${CRON_FILE}" << EOF
# OpenAlgo daily backup
# Runs at 03:30 server time (if server TZ is UTC, this is 09:00 IST)
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin

30 3 * * * root ${BACKUP_SCRIPT}
EOF

chmod 644 "${CRON_FILE}"
echo "[install-backup-cron] Installed ${CRON_FILE}"
