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
SCRIPTEOF

chmod +x "${PROJECT_NAME}/scripts/run_mfaudit.sh"

cat > "${PROJECT_NAME}/scripts/update_controls.sh" <<'SCRIPTEOF'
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
data/archive/runs/           Per-run manifests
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
4. Create versioned manifest per validation run
5. Execute MFAudit
6. Preserve report.pdf, controls_results.csv and controls_results.json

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
- create a per-run manifest file

Example archive layout:

```text
data/archive/files/
├── <sha256>.IRRDBU00
└── <sha256>.SETROPTS

data/archive/runs/SYSTEM_NAME/20260521_214500/
└── manifest.txt
```

The manifest records:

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
- keep report.pdf, controls_results.csv and controls_results.json as execution output

Example run output:

```text
data/runs/SYSTEM_NAME/20260521_215000/
├── report.pdf
├── controls_results.csv
└── controls_results.json
```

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

## Current architecture

```text
Source files
  -> validate_input.sh
  -> hash evidence
  -> archive only new unique files
  -> write per-run manifest
  -> run_mfaudit.sh
  -> MFAudit execution
  -> PDF, CSV and JSON output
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

The manifest records:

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
- creates isolated run output directories
- preserves report.pdf, controls_results.csv and controls_results.json

## Output structure

```text
data/runs/<system>/<timestamp>/
├── report.pdf
├── controls_results.csv
└── controls_results.json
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
└── controls_results.json
```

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

.PHONY: help validate run all clean update-controls verify-evidence

all: validate run

validate:
	./scripts/validate_input.sh

run:
	./scripts/run_mfaudit.sh

update-controls:
	./scripts/update_controls.sh

help:
	@echo "Available targets:"
	@echo "  make                 Validate input and run MFAudit"
	@echo "  make validate        Validate and archive evidence"
	@echo "  make run             Execute MFAudit"
	@echo "  make clean           Remove run outputs"
	@echo "  make update-controls Download latest controls from MFaudit"
	@echo "  make verify-evidence Verify archived evidence hashes"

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
