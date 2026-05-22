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
require_var "MFAUDIT_RUNS_DIR"
require_var "MFAUDIT_CONTROLS"
require_var "MFAUDIT_FORMATS"
require_var "MFAUDIT_ANONYMIZE"

if [[ "${MFAUDIT_ANONYMIZE}" != "true" && "${MFAUDIT_ANONYMIZE}" != "false" ]]; then
  echo "[ERROR] MFAUDIT_ANONYMIZE must be true or false"
  exit 1
fi

IFS="," read -ra FORMAT_VALUES <<< "${MFAUDIT_FORMATS}"
FORMAT_ARGS=()

for format in "${FORMAT_VALUES[@]}"; do
  format="${format#"${format%%[![:space:]]*}"}"
  format="${format%"${format##*[![:space:]]}"}"
  format="${format^^}"

  case "${format}" in
    CSV|PDF|JSON)
      FORMAT_ARGS+=("${format}")
      ;;
    *)
      echo "[ERROR] Unsupported MFAUDIT_FORMATS value: ${format}"
      echo "[ERROR] Supported values: CSV, PDF, JSON"
      exit 1
      ;;
  esac
done

if [[ "${#FORMAT_ARGS[@]}" -eq 0 ]]; then
  echo "[ERROR] MFAUDIT_FORMATS must contain at least one format"
  exit 1
fi

MFAUDIT_FORMATS_NORMALIZED="$(IFS=,; echo "${FORMAT_ARGS[*]}")"

require_file "${IRRDBU00_PATH}" "IRRDBU00"
require_file "${SETROPTS_PATH}" "SETROPTS"
require_command "mfaudit"

REPORT_DATE="$(date +%Y-%m-%d)"
RUN_TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
RUN_DIR="${MFAUDIT_RUNS_DIR}/${MFAUDIT_SYSTEM_NAME}/${RUN_TIMESTAMP}"

mkdir -p "${RUN_DIR}"

IFS="," read -ra CONTROL_FILES <<< "${MFAUDIT_CONTROLS}"
CONTROL_ARGS=()

for control in "${CONTROL_FILES[@]}"; do
  control="${control#"${control%%[![:space:]]*}"}"
  control="${control%"${control##*[![:space:]]}"}"

  require_file "${control}" "Control file"
  CONTROL_ARGS+=(--controls "${control}")
done

ANONYMIZE_ARGS=()
if [[ "${MFAUDIT_ANONYMIZE}" == "true" ]]; then
  ANONYMIZE_ARGS+=(--anonymize)
fi

echo "[INFO] Starting MFAudit"
echo "[INFO] IRRDBU00: ${IRRDBU00_PATH}"
echo "[INFO] SETROPTS: ${SETROPTS_PATH}"
echo "[INFO] Controls: ${MFAUDIT_CONTROLS}"
echo "[INFO] Formats: ${MFAUDIT_FORMATS_NORMALIZED}"
echo "[INFO] Output: ${RUN_DIR}"

mfaudit \
  --irrdbu00 "${IRRDBU00_PATH}" \
  --setropts "${SETROPTS_PATH}" \
  "${CONTROL_ARGS[@]}" \
  --system-name "${MFAUDIT_SYSTEM_NAME}" \
  --report-date "${REPORT_DATE}" \
  --format "${MFAUDIT_FORMATS_NORMALIZED}" \
  --out "${RUN_DIR}" \
  "${ANONYMIZE_ARGS[@]}"

echo "[INFO] MFAudit completed"
echo "[INFO] Output directory: ${RUN_DIR}"
ls -la "${RUN_DIR}"
