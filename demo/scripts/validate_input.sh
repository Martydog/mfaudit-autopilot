#!/usr/bin/env bash
set -euo pipefail

ENV_FILE=".env"

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "[ERROR] Missing .env file. Copy .env.example to .env first."
  exit 1
fi

set -a
source "${ENV_FILE}"
set +a

require_var() {
  local name="$1"
  if [[ -z "${!name:-}" ]]; then
    echo "[ERROR] Missing variable: ${name}"
    exit 1
  fi
}

require_file() {
  local path="$1"
  local label="$2"

  if [[ ! -f "${path}" ]]; then
    echo "[ERROR] ${label} not found: ${path}"
    exit 1
  fi

  if [[ ! -s "${path}" ]]; then
    echo "[ERROR] ${label} is empty: ${path}"
    exit 1
  fi
}

require_command() {
  local command_name="$1"
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "[ERROR] Required command not found: ${command_name}"
    exit 1
  fi
}

require_var "IRRDBU00_PATH"
require_var "SETROPTS_PATH"
require_var "MFAUDIT_SYSTEM_NAME"
require_var "MFAUDIT_ARCHIVE_DIR"

require_file "${IRRDBU00_PATH}" "IRRDBU00"
require_file "${SETROPTS_PATH}" "SETROPTS"

require_command "sha256sum"
require_command "awk"

RUN_TIMESTAMP="$(date +%Y%m%d_%H%M%S)"

ARCHIVE_FILES_DIR="${MFAUDIT_ARCHIVE_DIR}/files"
ARCHIVE_RUN_DIR="${MFAUDIT_ARCHIVE_DIR}/runs/${MFAUDIT_SYSTEM_NAME}/${RUN_TIMESTAMP}"

mkdir -p "${ARCHIVE_FILES_DIR}"
mkdir -p "${ARCHIVE_RUN_DIR}"

IRRDBU00_SHA256="$(sha256sum "${IRRDBU00_PATH}" | awk '{print $1}')"
SETROPTS_SHA256="$(sha256sum "${SETROPTS_PATH}" | awk '{print $1}')"

IRRDBU00_ARCHIVE_FILE="${ARCHIVE_FILES_DIR}/${IRRDBU00_SHA256}.IRRDBU00"
SETROPTS_ARCHIVE_FILE="${ARCHIVE_FILES_DIR}/${SETROPTS_SHA256}.SETROPTS"

if [[ ! -f "${IRRDBU00_ARCHIVE_FILE}" ]]; then
  echo "[INFO] Archiving IRRDBU00"
  cp -p "${IRRDBU00_PATH}" "${IRRDBU00_ARCHIVE_FILE}"
else
  echo "[INFO] IRRDBU00 already archived for this hash"
fi

if [[ ! -f "${SETROPTS_ARCHIVE_FILE}" ]]; then
  echo "[INFO] Archiving SETROPTS"
  cp -p "${SETROPTS_PATH}" "${SETROPTS_ARCHIVE_FILE}"
else
  echo "[INFO] SETROPTS already archived for this hash"
fi

cat > "${ARCHIVE_RUN_DIR}/manifest.txt" <<MANIFEST
system=${MFAUDIT_SYSTEM_NAME}
timestamp=${RUN_TIMESTAMP}

irrdbu00_source_path=${IRRDBU00_PATH}
irrdbu00_sha256=${IRRDBU00_SHA256}
irrdbu00_archive_file=${IRRDBU00_ARCHIVE_FILE}

setropts_source_path=${SETROPTS_PATH}
setropts_sha256=${SETROPTS_SHA256}
setropts_archive_file=${SETROPTS_ARCHIVE_FILE}
MANIFEST

echo "[INFO] Input validation completed"
echo "[INFO] IRRDBU00: ${IRRDBU00_PATH}"
echo "[INFO] IRRDBU00 SHA256: ${IRRDBU00_SHA256}"
echo "[INFO] SETROPTS: ${SETROPTS_PATH}"
echo "[INFO] SETROPTS SHA256: ${SETROPTS_SHA256}"
echo "[INFO] Run manifest: ${ARCHIVE_RUN_DIR}/manifest.txt"
