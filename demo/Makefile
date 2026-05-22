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
