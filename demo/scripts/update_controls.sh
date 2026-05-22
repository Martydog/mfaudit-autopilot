#!/usr/bin/env bash
set -euo pipefail

# -----------------------------------------------------------------------------
# download_controls.sh
#
# This script downloads the latest MFAudit controls.yaml file directly from
# the official MFAudit GitHub repository and stores it locally in the
# ./mfaudit-autopilot/controls directory.
#
# Purpose:
# - ensure a consistent and repeatable control baseline;
# - simplify MFAudit environment setup;
# - avoid manual downloads or copy/paste actions;
# - support automated and reproducible audit workflows.
#
# Result:
# ./controls/mfaudit-controls.yaml
#
# Reminder:
# Update the .env configuration to reference the downloaded controls file.
# -----------------------------------------------------------------------------

TARGET="controls/mfaudit-controls.yaml"
SOURCE_URL="https://raw.githubusercontent.com/wizardofzos/mfaudit/main/mfaudit/controls/controls.yaml"

if [[ -f "${TARGET}" ]]; then
  read -rp "[WARNING] ${TARGET} already exists. Overwrite? [y/N]: " answer

  case "${answer}" in
    [Yy]|[Yy][Ee][Ss])
      ;;
    *)
      echo "[INFO] Download cancelled."
      exit 0
      ;;
  esac
fi

if curl -fsSL "${SOURCE_URL}" -o "${TARGET}"; then
  echo "[OK] MFAudit controls downloaded successfully."
  echo
  echo "[REMINDER] Update your .env file to reference:"
  echo "           ${TARGET}"
else
  echo "[ERROR] Failed to download controls."
  exit 1
fi
