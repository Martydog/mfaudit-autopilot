#!/usr/bin/env bash
set -euo pipefail

PROJECT_NAME="${1:-mfaudit-autopilot}"

echo "[INFO] Creating project structure: ${PROJECT_NAME}"

mkdir -p "${PROJECT_NAME}/controls"
mkdir -p "${PROJECT_NAME}/data/archive/files"
mkdir -p "${PROJECT_NAME}/data/archive/runs"
mkdir -p "${PROJECT_NAME}/data/runs"
mkdir -p "${PROJECT_NAME}/docs"
mkdir -p "${PROJECT_NAME}/scripts"

touch "${PROJECT_NAME}/data/archive/files/.gitkeep"
touch "${PROJECT_NAME}/data/archive/runs/.gitkeep"
touch "${PROJECT_NAME}/data/runs/.gitkeep"

cat > "${PROJECT_NAME}/.env.example" <<'ENVEOF'
MFAUDIT_SYSTEM_NAME=SYSTEM_NAME

IRRDBU00_PATH=/path/to/IRRDBU00.SYSTEM_NAME.LATEST
SETROPTS_PATH=/path/to/SETROPTS.SYSTEM_NAME.LATEST

MFAUDIT_RUNS_DIR=data/runs
MFAUDIT_ARCHIVE_DIR=data/archive

MFAUDIT_CONTROLS=controls/custom-controls.yaml
MFAUDIT_FORMATS=CSV,PDF,JSON

MFAUDIT_ANONYMIZE=false
ENVEOF

cat > "${PROJECT_NAME}/controls/custom-controls.yaml" <<'YAMLEOF'
controls: []
YAMLEOF

cat > "${PROJECT_NAME}/scripts/validate_input.sh" <<'SCRIPTEOF'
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
SCRIPTEOF

chmod +x "${PROJECT_NAME}/scripts/validate_input.sh"

cat > "${PROJECT_NAME}/scripts/run_mfaudit.sh" <<'SCRIPTEOF'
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

json_string() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//\"/\\\"}"
  printf '%s' "${value}"
}

write_manifest() {
  local exit_code="$1"
  local latest_flag="$2"

  {
    echo "{"
    echo '  "schema_version": "1.0",'
    echo '  "tool": "mfaudit-autopilot",'
    echo "  \"system_name\": \"$(json_string "${MFAUDIT_SYSTEM_NAME}")\","
    echo "  \"run_timestamp\": \"$(json_string "${RUN_TIMESTAMP}")\","
    echo "  \"report_date\": \"$(json_string "${REPORT_DATE}")\","
    echo "  \"run_dir\": \"$(json_string "${RUN_DIR}")\","
    echo "  \"latest_pointer_updated\": ${latest_flag},"
    echo "  \"exit_code\": ${exit_code},"
    echo '  "inputs": {'
    echo '    "irrdbu00": {'
    echo "      \"path\": \"$(json_string "${IRRDBU00_PATH}")\","
    echo "      \"sha256\": \"$(json_string "${IRRDBU00_SHA256}")\""
    echo '    },'
    echo '    "setropts": {'
    echo "      \"path\": \"$(json_string "${SETROPTS_PATH}")\","
    echo "      \"sha256\": \"$(json_string "${SETROPTS_SHA256}")\""
    echo '    }'
    echo '  },'
    echo '  "controls": ['

    local i
    local control_suffix

    for i in "${!CONTROL_PATHS[@]}"; do
      control_suffix=""

      if [[ "${i}" -lt "$((${#CONTROL_PATHS[@]} - 1))" ]]; then
        control_suffix=","
      fi

      cat <<EOF
    {
      "path": "$(json_string "${CONTROL_PATHS[$i]}")",
      "sha256": "$(json_string "${CONTROL_HASHES[$i]}")"
    }${control_suffix}
EOF
    done

    echo '  ],'
    echo "  \"formats\": \"$(json_string "${MFAUDIT_FORMATS_NORMALIZED}")\","
    echo "  \"anonymize\": ${MFAUDIT_ANONYMIZE},"
    echo '  "output_files": ['

    local output_files=()
    local output_file

    while IFS= read -r -d '' output_file; do
      output_files+=("${output_file}")
    done < <(
      find "${RUN_DIR}" \
        -maxdepth 1 \
        -type f \
        ! -name manifest.json \
        -printf '%f\0' \
        | sort -z
    )

    local output_suffix

    for i in "${!output_files[@]}"; do
      output_suffix=""

      if [[ "${i}" -lt "$((${#output_files[@]} - 1))" ]]; then
        output_suffix=","
      fi

      echo "    \"$(json_string "${output_files[$i]}")\"${output_suffix}"
    done

    echo '  ]'
    echo "}"
  } > "${RUN_DIR}/manifest.json"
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
require_command "sha256sum"
require_command "awk"
require_command "find"
require_command "sort"
require_command "ln"
require_command "readlink"

REPORT_DATE="$(date +%Y-%m-%d)"
RUN_TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
RUN_BASE_DIR="${MFAUDIT_RUNS_DIR}/${MFAUDIT_SYSTEM_NAME}"
RUN_DIR="${RUN_BASE_DIR}/${RUN_TIMESTAMP}"
LATEST_LINK="${RUN_BASE_DIR}/latest"

mkdir -p "${RUN_DIR}"

IRRDBU00_SHA256="$(sha256sum "${IRRDBU00_PATH}" | awk '{print $1}')"
SETROPTS_SHA256="$(sha256sum "${SETROPTS_PATH}" | awk '{print $1}')"

IFS="," read -ra CONTROL_FILES <<< "${MFAUDIT_CONTROLS}"
CONTROL_ARGS=()
CONTROL_PATHS=()
CONTROL_HASHES=()

for control in "${CONTROL_FILES[@]}"; do
  control="${control#"${control%%[![:space:]]*}"}"
  control="${control%"${control##*[![:space:]]}"}"

  require_file "${control}" "Control file"
  CONTROL_ARGS+=(--controls "${control}")
  CONTROL_PATHS+=("${control}")
  CONTROL_HASHES+=("$(sha256sum "${control}" | awk '{print $1}')")
done

if [[ "${#CONTROL_ARGS[@]}" -eq 0 ]]; then
  echo "[ERROR] MFAUDIT_CONTROLS must contain at least one control file"
  exit 1
fi

ANONYMIZE_ARGS=()
if [[ "${MFAUDIT_ANONYMIZE}" == "true" ]]; then
  ANONYMIZE_ARGS+=(--anonymize)
fi

echo "[INFO] Starting MFAudit"
echo "[INFO] IRRDBU00: ${IRRDBU00_PATH}"
echo "[INFO] IRRDBU00 SHA256: ${IRRDBU00_SHA256}"
echo "[INFO] SETROPTS: ${SETROPTS_PATH}"
echo "[INFO] SETROPTS SHA256: ${SETROPTS_SHA256}"
echo "[INFO] Controls: ${MFAUDIT_CONTROLS}"
echo "[INFO] Formats: ${MFAUDIT_FORMATS_NORMALIZED}"
echo "[INFO] Output: ${RUN_DIR}"

set +e
mfaudit \
  --irrdbu00 "${IRRDBU00_PATH}" \
  --setropts "${SETROPTS_PATH}" \
  "${CONTROL_ARGS[@]}" \
  --system-name "${MFAUDIT_SYSTEM_NAME}" \
  --report-date "${REPORT_DATE}" \
  --format "${MFAUDIT_FORMATS_NORMALIZED}" \
  --out "${RUN_DIR}" \
  "${ANONYMIZE_ARGS[@]}"
MFAUDIT_EXIT_CODE="$?"
set -e

if [[ "${MFAUDIT_EXIT_CODE}" -eq 0 ]]; then
  ln -sfn "${RUN_TIMESTAMP}" "${LATEST_LINK}"
  write_manifest "${MFAUDIT_EXIT_CODE}" "true"
  echo "[INFO] MFAudit completed"
else
  write_manifest "${MFAUDIT_EXIT_CODE}" "false"
  echo "[ERROR] MFAudit failed with exit code ${MFAUDIT_EXIT_CODE}"
  echo "[INFO] Failed run manifest: ${RUN_DIR}/manifest.json"
  exit "${MFAUDIT_EXIT_CODE}"
fi

echo "[INFO] Output directory: ${RUN_DIR}"
echo "[INFO] Run manifest: ${RUN_DIR}/manifest.json"
echo "[INFO] Latest run pointer: ${LATEST_LINK}"
ls -la "${RUN_DIR}"
SCRIPTEOF

chmod +x "${PROJECT_NAME}/scripts/run_mfaudit.sh"

cat > "${PROJECT_NAME}/scripts/show_last_run.sh" <<'SCRIPTEOF'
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

if [[ -z "${MFAUDIT_RUNS_DIR:-}" ]]; then
  echo "[ERROR] Missing variable: MFAUDIT_RUNS_DIR"
  exit 1
fi

if [[ -z "${MFAUDIT_SYSTEM_NAME:-}" ]]; then
  echo "[ERROR] Missing variable: MFAUDIT_SYSTEM_NAME"
  exit 1
fi

LATEST_LINK="${MFAUDIT_RUNS_DIR}/${MFAUDIT_SYSTEM_NAME}/latest"

if [[ ! -L "${LATEST_LINK}" ]]; then
  echo "[ERROR] No latest run found: ${LATEST_LINK}"
  exit 1
fi

RUN_PATH="$(readlink -f "${LATEST_LINK}")"
MANIFEST="${RUN_PATH}/manifest.json"

echo "[INFO] Latest run"
echo "[INFO] Run directory: ${RUN_PATH}"
echo

if [[ ! -f "${MANIFEST}" ]]; then
  echo "[ERROR] manifest.json not found: ${MANIFEST}"
  exit 1
fi

cat "${MANIFEST}"
SCRIPTEOF

chmod +x "${PROJECT_NAME}/scripts/show_last_run.sh"

cat > "${PROJECT_NAME}/scripts/compare_last_run.sh" <<'SCRIPTEOF'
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

if [[ -z "${MFAUDIT_RUNS_DIR:-}" ]]; then
  echo "[ERROR] Missing variable: MFAUDIT_RUNS_DIR"
  exit 1
fi

if [[ -z "${MFAUDIT_SYSTEM_NAME:-}" ]]; then
  echo "[ERROR] Missing variable: MFAUDIT_SYSTEM_NAME"
  exit 1
fi

RUN_BASE="${MFAUDIT_RUNS_DIR}/${MFAUDIT_SYSTEM_NAME}"

if [[ ! -d "${RUN_BASE}" ]]; then
  echo "[ERROR] Run directory not found: ${RUN_BASE}"
  exit 1
fi

mapfile -t RUNS < <(
  find "${RUN_BASE}" \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    ! -name latest \
    | sort
)

if [[ "${#RUNS[@]}" -lt 2 ]]; then
  echo "[ERROR] Need at least 2 runs for comparison"
  exit 1
fi

CURRENT_RUN="${RUNS[-1]}"
PREVIOUS_RUN="${RUNS[-2]}"

PREVIOUS_MANIFEST="${PREVIOUS_RUN}/manifest.json"
CURRENT_MANIFEST="${CURRENT_RUN}/manifest.json"

if [[ ! -f "${PREVIOUS_MANIFEST}" ]]; then
  echo "[ERROR] Missing previous manifest: ${PREVIOUS_MANIFEST}"
  exit 1
fi

if [[ ! -f "${CURRENT_MANIFEST}" ]]; then
  echo "[ERROR] Missing current manifest: ${CURRENT_MANIFEST}"
  exit 1
fi

echo "[INFO] Previous run: ${PREVIOUS_RUN}"
echo "[INFO] Current run:  ${CURRENT_RUN}"
echo

echo "[INFO] Manifest comparison"
echo "------------------------------------------------------------"
diff -u "${PREVIOUS_MANIFEST}" "${CURRENT_MANIFEST}" || true

PREVIOUS_JSON="${PREVIOUS_RUN}/controls_results.json"
CURRENT_JSON="${CURRENT_RUN}/controls_results.json"
PREVIOUS_CSV="${PREVIOUS_RUN}/controls_results.csv"
CURRENT_CSV="${CURRENT_RUN}/controls_results.csv"

if [[ -f "${PREVIOUS_JSON}" && -f "${CURRENT_JSON}" ]]; then
  echo
  echo "[INFO] JSON findings comparison"
  echo "------------------------------------------------------------"
  diff -u "${PREVIOUS_JSON}" "${CURRENT_JSON}" || true
elif [[ -f "${PREVIOUS_CSV}" && -f "${CURRENT_CSV}" ]]; then
  echo
  echo "[INFO] CSV findings comparison"
  echo "------------------------------------------------------------"
  diff -u "${PREVIOUS_CSV}" "${CURRENT_CSV}" || true
else
  echo
  echo "[INFO] No comparable findings file found. Expected controls_results.json or controls_results.csv in both runs."
fi
SCRIPTEOF

chmod +x "${PROJECT_NAME}/scripts/compare_last_run.sh"

cat > "${PROJECT_NAME}/scripts/update_controls.sh" <<'SCRIPTEOF'
#!/usr/bin/env bash
set -euo pipefail

# -----------------------------------------------------------------------------
# update_controls.sh
#
# This script downloads the latest MFAudit controls.yaml file directly from
# the official MFAudit GitHub repository and stores it locally in the
# ./controls directory.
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
SCRIPTEOF

chmod +x "${PROJECT_NAME}/scripts/update_controls.sh"

cat > "${PROJECT_NAME}/README.md" <<'READMEEOF'
# MFAudit Autopilot

Repeatable execution and evidence orchestration layer around MFAudit.

## Purpose

MFAudit Autopilot provides:

- repeatable MFAudit execution
- evidence validation and archiving
- SHA-256 integrity verification
- deduplicated evidence storage
- CSV, PDF and JSON execution workflow
- isolated runs by system and timestamp
- machine-readable run manifests
- latest-run review
- previous-run comparison
- support for multiple control sets
- repeatable control baseline downloads

MFAudit itself remains responsible for:

- parsing RACF input data
- executing controls
- generating audit results

## Project structure

```text
controls/                    MFAudit YAML control files
data/archive/files/          Deduplicated archived evidence files
data/archive/runs/           Per-validation manifests
data/runs/                   MFAudit execution output
docs/                        Documentation
scripts/                     Operational scripts
Makefile                     Operational command wrapper
```

## Initial setup

Create environment file:

```bash
cp .env.example .env
```

Edit configuration:

```bash
vi .env
```

Example configuration:

```env
MFAUDIT_SYSTEM_NAME=SYSTEM_NAME

IRRDBU00_PATH=/path/to/IRRDBU00.SYSTEM_NAME.LATEST
SETROPTS_PATH=/path/to/SETROPTS.SYSTEM_NAME.LATEST

MFAUDIT_RUNS_DIR=data/runs
MFAUDIT_ARCHIVE_DIR=data/archive

MFAUDIT_CONTROLS=controls/custom-controls.yaml
MFAUDIT_FORMATS=CSV,PDF,JSON

MFAUDIT_ANONYMIZE=false
```

## Downloading official MFAudit controls

Download the latest official MFAudit controls.yaml directly from GitHub:

```bash
make update-controls
```

This downloads:

```text
controls/mfaudit-controls.yaml
```

After downloading, update `.env` to reference the downloaded control file:

```env
MFAUDIT_CONTROLS=controls/mfaudit-controls.yaml
```

If the file already exists, overwrite confirmation is required.

## Control files

Multiple control files are supported through comma-separated values:

```env
MFAUDIT_CONTROLS=controls/control-set-1.yaml,controls/control-set-2.yaml
```

## Output formats

Output formats are configured through a comma-separated list without spaces:

```env
MFAUDIT_FORMATS=CSV,PDF,JSON
```

Supported values:

```text
CSV
PDF
JSON
```

## Execution flow

1. Validate source evidence
2. Calculate SHA-256 hashes
3. Archive evidence only once per unique hash
4. Create validation manifest
5. Execute MFAudit
6. Create run manifest
7. Update the latest-run pointer
8. Preserve report.pdf, controls_results.csv and controls_results.json

## Using Makefile

Recommended workflow:

```bash
make
```

Equivalent to:

```bash
make validate
make run
```

Available targets:

```text
make help
make validate
make run
make update-controls
make last-run
make compare-last-run
make verify-evidence
make clean
```

## validate_input.sh

Purpose:

- validate required environment variables
- validate source evidence exists
- validate evidence is not empty
- calculate SHA-256 hashes
- archive evidence files only once per unique hash
- create a per-validation manifest file

Example archive layout:

```text
data/archive/files/
├── <sha256>.IRRDBU00
└── <sha256>.SETROPTS

data/archive/runs/SYSTEM_NAME/20260521_214500/
└── manifest.txt
```

The validation manifest records:

- system name
- execution timestamp
- original source paths
- SHA-256 hashes
- archive file locations

## run_mfaudit.sh

Purpose:

- execute MFAudit
- validate required environment variables
- validate configured input files
- validate control file references
- validate MFAUDIT_ANONYMIZE is true or false
- validate MFAUDIT_FORMATS contains only CSV, PDF or JSON
- separate output per execution run
- support multiple control files
- preserve MFAudit PDF, CSV and JSON outputs
- create a machine-readable `manifest.json`
- update the `latest` symlink after a successful run

Example run output:

```text
data/runs/SYSTEM_NAME/20260521_215000/
├── report.pdf
├── controls_results.csv
├── controls_results.json
└── manifest.json

data/runs/SYSTEM_NAME/latest -> 20260521_215000
```

## Run manifest

Each MFAudit run writes:

```text
data/runs/<system>/<timestamp>/manifest.json
```

The manifest records:

- schema version
- system name
- run timestamp
- report date
- run directory
- input evidence paths
- input evidence SHA-256 hashes
- control file paths
- control file SHA-256 hashes
- output formats
- anonymization setting
- MFAudit exit code
- generated output files
- whether the latest pointer was updated

This makes every run reviewable and supports later comparison.

## Last run review

Show the most recent successful run manifest:

```bash
make last-run
```

This reads:

```text
data/runs/<system>/latest/manifest.json
```

## Run comparison

Compare the latest run with the previous run:

```bash
make compare-last-run
```

The comparison shows:

- manifest differences
- changed evidence hashes
- changed control hashes
- changed formats or settings
- JSON finding differences when `controls_results.json` exists in both runs
- CSV finding differences when JSON is not available but `controls_results.csv` exists in both runs

This is useful for baseline drift detection, repeatability checks and audit review.

## update_controls.sh

Purpose:

- download the latest official MFAudit controls.yaml
- simplify initial setup
- provide a repeatable control baseline
- avoid manual GitHub downloads
- support overwrite confirmation for existing files

Downloaded file:

```text
controls/mfaudit-controls.yaml
```

## verify-evidence target

Run:

```bash
make verify-evidence
```

This verifies:

- archived files still match their SHA-256 filename
- evidence integrity has not changed

## Storage optimization

Large IRRDBU00 files are archived only once per unique SHA-256 hash.

This prevents unnecessary duplicate evidence storage between runs.

## Notes

- No local staging/input directory is used
- MFAudit reads directly from configured source paths
- MFAudit must already be installed in the active Python environment
- Archived evidence is referenced by SHA-256 hash
- Successful runs update `data/runs/<system>/latest`
- Failed runs still write a `manifest.json`, but do not update `latest`
READMEEOF

cat > "${PROJECT_NAME}/docs/ARCHITECTURE.md" <<'ARCHIEOF'
# Architecture

## Design goals

- Keep MFAudit as the audit engine
- Keep shell scripts operational and simple
- Preserve evidence integrity using SHA-256
- Avoid repeated storage of large IRRDBU00 files
- Separate execution runs by timestamp and system
- Support multiple control sets
- Record machine-readable run metadata
- Support latest-run review and previous-run comparison

## Current architecture

```text
Source files
  -> validate_input.sh
  -> hash evidence
  -> archive only new unique files
  -> write validation manifest
  -> run_mfaudit.sh
  -> MFAudit execution
  -> write run manifest.json
  -> update latest symlink
  -> PDF, CSV and JSON output
  -> show_last_run.sh / compare_last_run.sh
```

## Evidence handling

Evidence files are archived content-addressed by SHA-256:

```text
data/archive/files/<sha256>.IRRDBU00
data/archive/files/<sha256>.SETROPTS
```

Each validation run creates a manifest:

```text
data/archive/runs/<system>/<timestamp>/manifest.txt
```

The validation manifest records:

- system name
- timestamp
- original source paths
- SHA-256 hashes
- archive file locations

This allows later integrity verification of archived evidence.

## MFAudit execution

`run_mfaudit.sh`:

- validates required variables
- validates input files
- validates control file references
- parses comma-separated control lists
- calculates input evidence hashes
- calculates control file hashes
- creates isolated run output directories
- runs MFAudit
- writes `manifest.json`
- updates `data/runs/<system>/latest` after successful execution
- preserves report.pdf, controls_results.csv and controls_results.json

## Run manifest

Each execution run writes:

```text
data/runs/<system>/<timestamp>/manifest.json
```

The run manifest records:

- schema version
- system name
- run timestamp
- report date
- run directory
- IRRDBU00 path and SHA-256 hash
- SETROPTS path and SHA-256 hash
- control file paths and SHA-256 hashes
- requested output formats
- anonymization setting
- MFAudit exit code
- generated output files
- latest-pointer update status

Failed runs still write a manifest, but do not update the `latest` symlink.

## Latest run pointer

Successful runs update:

```text
data/runs/<system>/latest -> <timestamp>
```

This gives operational scripts and users a stable pointer to the most recent successful run.

## Run comparison

`compare_last_run.sh` compares the newest two timestamped run directories under:

```text
data/runs/<system>/
```

It compares:

- `manifest.json`
- `controls_results.json`, when present in both runs
- `controls_results.csv`, when JSON is not available but CSV is present in both runs

The comparison is intentionally simple and transparent. It uses standard `diff -u` output so the result is easy to review and paste into audit notes or change records.

## Output structure

```text
data/runs/<system>/<timestamp>/
├── report.pdf
├── controls_results.csv
├── controls_results.json
└── manifest.json

data/runs/<system>/latest -> <timestamp>
```
ARCHIEOF

cat > "${PROJECT_NAME}/docs/RUNBOOK.md" <<'RUNBOOKEOF'
# Runbook

## Initial setup

Create local environment file:

```bash
cp .env.example .env
```

Edit configuration:

```bash
vi .env
```

## Validate and archive input files

```bash
./scripts/validate_input.sh
```

Validation checks:

- .env exists
- required variables exist
- IRRDBU00 exists
- SETROPTS exists
- files are not empty
- sha256sum is available

## Execute MFAudit

```bash
./scripts/run_mfaudit.sh
```

Execution checks:

- .env exists
- required variables exist
- IRRDBU00 exists
- SETROPTS exists
- control files exist
- MFAUDIT_ANONYMIZE is true or false
- MFAUDIT_FORMATS contains only CSV, PDF or JSON
- mfaudit command is available

A successful run updates:

```text
data/runs/<system>/latest
```

A failed run still writes:

```text
data/runs/<system>/<timestamp>/manifest.json
```

but does not update the latest-run pointer.

## Expected archive output

```text
data/archive/files/
├── <sha256>.IRRDBU00
└── <sha256>.SETROPTS

data/archive/runs/<system>/<timestamp>/
└── manifest.txt
```

## Expected MFAudit output

```text
data/runs/<system>/<timestamp>/
├── report.pdf
├── controls_results.csv
├── controls_results.json
└── manifest.json

data/runs/<system>/latest -> <timestamp>
```

## Review latest run

```bash
make last-run
```

Equivalent to:

```bash
./scripts/show_last_run.sh
```

This prints the latest successful run manifest.

## Compare latest run with previous run

```bash
make compare-last-run
```

Equivalent to:

```bash
./scripts/compare_last_run.sh
```

This compares:

- previous run manifest against current run manifest
- previous JSON findings against current JSON findings, when available
- previous CSV findings against current CSV findings, when JSON is not available

Use this when you want to verify whether a run changed because of:

- new source evidence
- changed controls
- changed MFAudit output formats
- changed anonymization settings
- new, removed or changed findings

## Verify evidence integrity manually

Example:

```bash
sha256sum data/archive/files/<sha256>.IRRDBU00
```

The calculated hash should match the filename and the manifest entry.

## Troubleshooting

### Missing .env

```bash
cp .env.example .env
```

### Missing IRRDBU00 or SETROPTS

Verify paths configured in `.env`.

### Empty source file

Regenerate source export.

### MFAudit command not found

Activate the correct virtual environment.

### Missing output files

Review MFAudit output from `run_mfaudit.sh`.

### No latest run found

Run MFAudit successfully first:

```bash
make run
```

### Compare says at least two runs are needed

Run MFAudit at least twice successfully for the configured system.
RUNBOOKEOF

cat > "${PROJECT_NAME}/.gitignore" <<'GITEOF'
.env

__pycache__/
*.pyc

data/archive/files/*
data/archive/runs/*
data/runs/*

!data/archive/files/.gitkeep
!data/archive/runs/.gitkeep
!data/runs/.gitkeep
GITEOF

cat > "${PROJECT_NAME}/Makefile" <<'MAKEEOF'
SHELL := /usr/bin/env bash
.DEFAULT_GOAL := all

.PHONY: help validate run all clean update-controls last-run compare-last-run verify-evidence

all: validate run

validate:
	./scripts/validate_input.sh

run:
	./scripts/run_mfaudit.sh

update-controls:
	./scripts/update_controls.sh

last-run:
	./scripts/show_last_run.sh

compare-last-run:
	./scripts/compare_last_run.sh

help:
	@echo "Available targets:"
	@echo "  make                   Validate input and run MFAudit"
	@echo "  make validate          Validate and archive evidence"
	@echo "  make run               Execute MFAudit"
	@echo "  make update-controls   Download latest controls from MFAudit"
	@echo "  make last-run          Show latest successful run manifest"
	@echo "  make compare-last-run  Compare latest run with previous run"
	@echo "  make verify-evidence   Verify archived evidence hashes"
	@echo "  make clean             Remove run outputs"

clean:
	rm -rf data/runs/*

verify-evidence:
	@find data/archive/files -type f \( -name "*.IRRDBU00" -o -name "*.SETROPTS" \) | while read -r file; do \
		hash="$$(basename "$$file" | cut -d "." -f1)"; \
		calculated="$$(sha256sum "$$file" | awk '{print $$1}')"; \
		if [[ "$$hash" == "$$calculated" ]]; then \
			echo "[OK] $$file"; \
		else \
			echo "[FAILED] $$file"; \
			echo "         expected: $$hash"; \
			echo "         actual:   $$calculated"; \
			exit 1; \
		fi; \
	done
MAKEEOF

echo "[INFO] Project created successfully"
echo "[INFO] Next steps:"
echo "       cd ${PROJECT_NAME}"
echo "       cp .env.example .env"
echo "       vi .env"
echo "       make"
