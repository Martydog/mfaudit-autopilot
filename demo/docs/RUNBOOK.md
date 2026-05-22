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
