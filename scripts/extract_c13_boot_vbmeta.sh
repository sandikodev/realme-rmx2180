#!/usr/bin/env bash
# Safe offline extraction helper for Realme C15 (RMX2180) C.13 stock firmware.
# Extracts the OFP package from the stock ZIP and decrypts partition images
# (including boot.img and vbmeta.img) using bkerler/oppo_decrypt.
#
# SAFETY: Strictly offline file operations only. Never touches, unlocks,
# reboots, or flashes any connected device.

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ZIP_PATH="${PROJECT_DIR}/firmware/stock-c13/RMX2180export_11_C.13_2022070513370000.zip"
EXPECTED_ZIP_BYTES=6951301238
WORK_DIR="${PROJECT_DIR}/firmware/extracted/c13"
OFP_STAGE_DIR="${WORK_DIR}/ofp_archive"
DECRYPT_DIR="${WORK_DIR}/images"
OPPO_DECRYPT="${PROJECT_DIR}/tools/oppo_decrypt/ofp_mtk_decrypt.py"

DRY_RUN=0
if [[ "${1:-}" == "--check" || "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=1
elif [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  cat <<'EOF'
Usage: extract_c13_boot_vbmeta.sh [--check|--dry-run]

Safely verifies and extracts RMX2180_11_C.13 stock firmware offline:
  1. Checks RMX2180export_11_C.13_2022070513370000.zip exists & matches 6951301238 bytes
  2. Checks python3 + Cryptodome (pycryptodomex) and unzip are available
  3. Lists/extracts the .ofp file from the ZIP into firmware/extracted/c13/ofp_archive/
  4. Runs oppo_decrypt/ofp_mtk_decrypt.py into firmware/extracted/c13/images/
  5. Verifies boot.img and vbmeta*.img presence and prints SHA-256 checksums

Options:
  --check, --dry-run   Verify tools, ZIP size, and list ZIP contents without extracting
EOF
  exit 0
fi

echo "[*] Project root : ${PROJECT_DIR}"
echo "[*] Firmware ZIP : ${ZIP_PATH}"
echo "[*] Output dir   : ${DECRYPT_DIR}"

# 1. Dependency checks
for bin in python3 unzip sha256sum stat; do
  if ! command -v "${bin}" >/dev/null 2>&1; then
    echo "[!] Missing required command: ${bin}" >&2
    exit 1
  fi
done

if [[ ! -f "${OPPO_DECRYPT}" ]]; then
  echo "[!] Missing oppo_decrypt script: ${OPPO_DECRYPT}" >&2
  echo "    Clone it: git clone https://github.com/bkerler/oppo_decrypt.git ${PROJECT_DIR}/tools/oppo_decrypt" >&2
  exit 1
fi

if ! python3 -c "from Cryptodome.Cipher import AES" >/dev/null 2>&1; then
  echo "[!] Missing Python module 'Cryptodome' (pycryptodomex) required by ofp_mtk_decrypt.py" >&2
  echo "    Install with: pip3 install -r ${PROJECT_DIR}/tools/oppo_decrypt/requirements.txt" >&2
  echo "    (or: uv pip install pycryptodomex pycryptodome docopt)" >&2
  exit 1
fi
echo "[+] Python3 + Cryptodome.Cipher.AES: OK"

# 2. Firmware ZIP checks
if [[ ! -f "${ZIP_PATH}" ]]; then
  echo "[!] Stock C.13 ZIP not found at: ${ZIP_PATH}" >&2
  echo "    Download (resumable):" >&2
  echo "    curl -L -C - -o \"${ZIP_PATH}\" \"https://rms01.realme.net/sw/RMX2180export_11_C.13_2022070513370000.zip\"" >&2
  exit 1
fi

ACTUAL_BYTES=$(stat -c%s "${ZIP_PATH}")
echo "[*] ZIP size     : ${ACTUAL_BYTES} bytes (expected ${EXPECTED_ZIP_BYTES} bytes)"
if [[ "${ACTUAL_BYTES}" -ne "${EXPECTED_ZIP_BYTES}" ]]; then
  echo "[!] Firmware ZIP appears incomplete (${ACTUAL_BYTES} / ${EXPECTED_ZIP_BYTES} bytes)." >&2
  echo "    Resume download with:" >&2
  echo "    curl -L -C - -o \"${ZIP_PATH}\" \"https://rms01.realme.net/sw/RMX2180export_11_C.13_2022070513370000.zip\"" >&2
  exit 1
fi

echo "[*] Listing ZIP contents..."
unzip -l "${ZIP_PATH}"

if [[ "${DRY_RUN}" -eq 1 ]]; then
  echo "[+] Dry-run check complete. No files were extracted."
  exit 0
fi

# 3. Extract OFP from ZIP
mkdir -p "${OFP_STAGE_DIR}" "${DECRYPT_DIR}"
echo "[*] Extracting ZIP contents to ${OFP_STAGE_DIR} (skipping existing files)..."
unzip -n "${ZIP_PATH}" -d "${OFP_STAGE_DIR}"

OFP_FILE=$(find "${OFP_STAGE_DIR}" -maxdepth 3 -type f -iname "*.ofp" | head -n 1 || true)
if [[ -z "${OFP_FILE}" ]]; then
  echo "[!] No .ofp file found inside ${OFP_STAGE_DIR}." >&2
  echo "    Check extracted contents manually in ${OFP_STAGE_DIR}." >&2
  exit 1
fi
echo "[+] Found OFP    : ${OFP_FILE}"

# 4. Decrypt OFP using oppo_decrypt
echo "[*] Running ofp_mtk_decrypt.py (this extracts all firmware partitions)..."
python3 "${OPPO_DECRYPT}" "${OFP_FILE}" "${DECRYPT_DIR}"

# 5. Verify target images (boot & vbmeta)
echo "[*] Checking extracted boot and vbmeta images..."
FOUND_ANY=0
while IFS= read -r -d '' img; do
  FOUND_ANY=1
  sha256sum "${img}"
done < <(find "${DECRYPT_DIR}" -maxdepth 2 -type f \( -iname "boot*.img" -o -iname "vbmeta*.img" -o -iname "recovery*.img" \) -print0 | sort -z)

if [[ "${FOUND_ANY}" -eq 0 ]]; then
  echo "[!] Expected boot/vbmeta images were not found in ${DECRYPT_DIR}." >&2
  ls -la "${DECRYPT_DIR}"
  exit 1
fi

echo "[+] Done. Verify boot.img / vbmeta.img before any future patching (never use A.85 boot.img on C.13)."
