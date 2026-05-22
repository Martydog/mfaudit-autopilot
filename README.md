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
