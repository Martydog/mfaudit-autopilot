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
