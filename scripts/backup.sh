#!/usr/bin/env bash
set -euo pipefail

INSTANCES="delta fyers"
BACKUP_ROOT="/var/backups/openalgo"
LOG_FILE="/var/log/openalgo-backup.log"
RETENTION_DAYS=14
DATE_DIR=$(date +%Y-%m-%d)
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "${LOG_FILE}"
}

error_exit() {
    log "ERROR: $*"
    exit 1
}

backup_sqlite_db() {
    local src_db="$1"
    local dst_db="$2"
    local container="$3"

    if command -v sqlite3 &>/dev/null; then
        sqlite3 "${src_db}" ".backup '${dst_db}'"
    else
        local container_path
        container_path=$(echo "${src_db}" | sed "s|^${VOL_PATH}|/app/db|")
        docker exec "${container}" python -c "
import sqlite3
src = sqlite3.connect('${container_path}')
dst = sqlite3.connect('${dst_db}')
src.backup(dst)
dst.close()
src.close()
" 2>/dev/null || {
            docker exec "${container}" python3 -c "
import sqlite3
src = sqlite3.connect('${container_path}')
dst = sqlite3.connect('${dst_db}')
src.backup(dst)
dst.close()
src.close()
"
        }
    fi
}

log "=== OpenAlgo Backup Started ==="

for inst in ${INSTANCES}; do
    log "Processing instance: ${inst}"
    
    BACKUP_DIR="${BACKUP_ROOT}/${DATE_DIR}/${inst}"
    mkdir -p "${BACKUP_DIR}"/{db,keys}
    
    DB_VOLUME="openalgo-v2_${inst}_db"
    KEYS_VOLUME="openalgo-v2_${inst}_keys"
    CONTAINER="openalgo-${inst}"
    
    VOL_PATH=$(docker volume inspect "${DB_VOLUME}" --format '{{.Mountpoint}}' 2>/dev/null) || \
        error_exit "Failed to inspect volume ${DB_VOLUME}"
    
    KEYS_VOL_PATH=$(docker volume inspect "${KEYS_VOLUME}" --format '{{.Mountpoint}}' 2>/dev/null) || \
        error_exit "Failed to inspect volume ${KEYS_VOLUME}"
    
    for db_file in "${VOL_PATH}"/*.db; do
        if [[ -f "${db_file}" ]]; then
            db_name=$(basename "${db_file}")
            log "  Backing up SQLite: ${db_name}"
            backup_sqlite_db "${db_file}" "${BACKUP_DIR}/db/${db_name}" "${CONTAINER}"
        fi
    done
    
    for duckdb_file in "${VOL_PATH}"/*.duckdb; do
        if [[ -f "${duckdb_file}" ]]; then
            db_name=$(basename "${duckdb_file}")
            log "  Copying DuckDB: ${db_name}"
            cp "${duckdb_file}" "${BACKUP_DIR}/db/${db_name}"
        fi
    done
    
    log "  Backing up keys volume"
    cp -a "${KEYS_VOL_PATH}/." "${BACKUP_DIR}/keys/"
    
    ENV_FILE="${ROOT_DIR}/instances/${inst}/.env"
    if [[ -f "${ENV_FILE}" ]]; then
        log "  Backing up .env"
        cp "${ENV_FILE}" "${BACKUP_DIR}/.env"
    fi
    
    log "  Instance ${inst} backup complete"
done

log "Creating daily archive..."
ARCHIVE="${BACKUP_ROOT}/${DATE_DIR}.tar.gz"
tar -czf "${ARCHIVE}" -C "${BACKUP_ROOT}" "${DATE_DIR}"
chmod 600 "${ARCHIVE}"
rm -rf "${BACKUP_ROOT}/${DATE_DIR}"
log "Archive created: ${ARCHIVE}"

log "Cleaning up archives older than ${RETENTION_DAYS} days..."
find "${BACKUP_ROOT}" -name "*.tar.gz" -type f -mtime +${RETENTION_DAYS} -delete

log "=== OpenAlgo Backup Completed Successfully ==="
