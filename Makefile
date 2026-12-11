# RMX2180 workspace shortcuts. Run `make <target>` from the repo root.
.DEFAULT_GOAL := help

.PHONY: help modules verify-release clean-scratch

help: ## Show available targets
	@grep -E '^[a-z-]+:.*?## ' $(MAKEFILE_LIST) | awk -F ':.*?## ' '{printf "  %-16s %s\n", $$1, $$2}'

modules: ## Rebuild all Magisk module zips deterministically (+ hashes)
	python3 scripts/build_module_zips.py

verify-release: ## Verify release folder integrity (checksums, zip contents, script syntax)
	bash scripts/verify_release.sh

clean-scratch: ## Remove regenerable scratch (firmware/build-trim, /tmp/opencode stems)
	rm -rf firmware/build-trim /tmp/opencode/twrp-repack-build /tmp/opencode/inspect-* /tmp/opencode/verifytest
	@echo "scratch cleaned"
