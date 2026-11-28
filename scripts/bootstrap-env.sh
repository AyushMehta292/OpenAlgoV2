#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

gen_secret() {
    python3 -c 'import secrets; print(secrets.token_hex(32))'
}

bootstrap_instance() {
    local name="$1"
    local dir="${ROOT_DIR}/instances/${name}"
    local example="${dir}/.env.example"
    local target="${dir}/.env"

    if [[ -f "${target}" ]]; then
        echo "[bootstrap] ${target} already exists; keeping existing secrets."
        chown 1000:1000 "${target}" 2>/dev/null || true
        chmod 600 "${target}"
        return 0
    fi

    if [[ ! -f "${example}" ]]; then
        echo "[bootstrap] ERROR: Missing template ${example}" >&2
        exit 1
    fi

    cp "${example}" "${target}"
    chown 1000:1000 "${target}" 2>/dev/null || true
    chmod 600 "${target}"

    local app_key pepper salt
    app_key="$(gen_secret)"
    pepper="$(gen_secret)"
    salt="$(gen_secret)"

    python3 - "${target}" "${app_key}" "${pepper}" "${salt}" <<'PY'
import sys
path, app_key, pepper, salt = sys.argv[1:5]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()
text = text.replace("OPENALGO_PLACEHOLDER_APP_KEY_REGENERATE_BEFORE_USE", app_key)
text = text.replace("OPENALGO_PLACEHOLDER_API_KEY_PEPPER_REGENERATE_BEFORE_USE", pepper)
text = text.replace("OPENALGO_PLACEHOLDER_FERNET_SALT_REGENERATE_BEFORE_USE", salt)
with open(path, "w", encoding="utf-8") as f:
    f.write(text)
PY

    echo "[bootstrap] Generated ${target} with unique APP_KEY, API_KEY_PEPPER, and FERNET_SALT."
}

bootstrap_instance delta
bootstrap_instance fyers
