#!/usr/bin/env bash
# Host-side integrity verification of the timestamped TWRP release folder.
# Usage: scripts/verify_release.sh [release-dir]
# Default: twrp/release-20261211-1005 (update when a newer release exists)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REL="${1:-$ROOT/twrp/release-20261211-1005}"
fail=0
check() { # description, command...
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi
}

echo "== release folder: $REL =="
[ -d "$REL" ] || { echo "FATAL: release dir not found"; exit 1; }

echo "-- image checksum --"
( cd "$REL" && sha256sum -c SHA256SUMS.txt ) || fail=1

echo "-- release zip integrity --"
ZIP="$REL"/TWRP-*.zip
check "zip integrity" unzip -tq $ZIP

echo "-- module zips vs ZIPS.sha256 --"
( cd "$REL/modules" && sha256sum -c ZIPS.sha256 ) || fail=1

for z in debloat_rmx2180-20261211 adblock_rmx2180-20261211 keep_twrp-20261211; do
  check "$z contains update-binary" \
    bash -c "unzip -l '$REL/modules/$z.zip' | grep -q 'META-INF/com/google/android/update-binary'"
done
check "debloat zip contains service.sh" \
  bash -c "unzip -l '$REL/modules/debloat_rmx2180-20261211.zip' | grep -q 'service.sh'"
check "keep_twrp zip contains payload" \
  bash -c "unzip -l '$REL/modules/keep_twrp-20261211.zip' | grep -q 'system/vendor/bin/install-recovery.sh'"

echo "-- scripts syntax --"
for s in scripts/repack_twrp_magiskboot.sh scripts/verify_modules.sh scripts/extract_c13_boot_vbmeta.sh; do
  check "bash -n $s" bash -n "$ROOT/$s"
done
check "py_compile verify_twrp_backup.py" python3 -m py_compile "$ROOT/scripts/verify_twrp_backup.py"
check "py_compile build_module_zips.py" python3 -m py_compile "$ROOT/scripts/build_module_zips.py"

if [ "$fail" -eq 0 ]; then echo "RELEASE VERIFY: ALL PASS"; else echo "RELEASE VERIFY: FAILURES (see above)"; fi
exit "$fail"
