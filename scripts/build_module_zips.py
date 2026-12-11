#!/usr/bin/env python3
"""Deterministic Magisk module zip builder for RMX2180 modules.

Builds flashable zips for debloat_rmx2180, adblock_rmx2180 and keep_twrp
from magisk/modules/<id>/ with fixed timestamps and sorted entries, so
rebuilding unchanged sources yields byte-identical zips (verifiable by
SHA256). Executable bits are preserved from the source files.

Output: magisk/<id>-20261211.zip (+ .sha256 sidecar, and ZIPS.sha256)
"""
import hashlib
import os
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAGISK_DIR = os.path.join(ROOT, "magisk")
DATE = (1980, 1, 1, 0, 0, 0)

MODULES = {
    "debloat_rmx2180": [
        "module.prop",
        "post-fs-data.sh",
        "service.sh",
        "README.md",
        "META-INF/com/google/android/update-binary",
        "META-INF/com/google/android/updater-script",
    ],
    "adblock_rmx2180": [
        "module.prop",
        "service.sh",
        "hosts.block",
        "README.md",
        "META-INF/com/google/android/update-binary",
        "META-INF/com/google/android/updater-script",
    ],
    "keep_twrp": [
        "module.prop",
        "README.md",
        "system/vendor/bin/install-recovery.sh",
        "META-INF/com/google/android/update-binary",
        "META-INF/com/google/android/updater-script",
    ],
}


def build(module_id: str, files: list) -> str:
    src_dir = os.path.join(MAGISK_DIR, "modules", module_id)
    out_path = os.path.join(MAGISK_DIR, f"{module_id}-20261211.zip")
    # Collect entries including directory entries for parent dirs.
    entries = {}
    for rel in files:
        full = os.path.join(src_dir, rel)
        if not os.path.isfile(full):
            raise SystemExit(f"FATAL: missing source file: {full}")
        parts = rel.split("/")[:-1]
        for i in range(1, len(parts) + 1):
            entries["/".join(parts[:i]) + "/"] = (True, 0o40755, None)
        entries[rel] = (False, os.stat(full).st_mode & 0o7777, full)
    with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in sorted(entries):
            is_dir, mode, full = entries[name]
            info = zipfile.ZipInfo(name, date_time=DATE)
            info.create_system = 3  # unix
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (mode & 0xFFFF) << 16
            if is_dir:
                info.external_attr |= 0x10
                z.writestr(info, b"")
            else:
                with open(full, "rb") as f:
                    z.writestr(info, f.read())
    h = hashlib.sha256(open(out_path, "rb").read()).hexdigest()
    with open(out_path + ".sha256", "w") as f:
        f.write(f"{h}  {os.path.basename(out_path)}\n")
    print(f"{os.path.basename(out_path)}  {h}")
    return h


def main() -> int:
    hashes = {}
    for mod, files in MODULES.items():
        hashes[mod] = build(mod, files)
    with open(os.path.join(MAGISK_DIR, "ZIPS.sha256"), "w") as f:
        for mod in MODULES:
            f.write(f"{hashes[mod]}  {mod}-20261211.zip\n")
    print("wrote", os.path.join(MAGISK_DIR, "ZIPS.sha256"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
