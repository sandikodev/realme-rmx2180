import glob
import hashlib
import os
import sys


def verify_dir(backup_dir: str) -> int:
    sha_files = sorted(glob.glob(os.path.join(backup_dir, "*.sha2")))
    if not sha_files:
        print(f"No .sha2 files found in: {backup_dir}")
        return 1
    ok = fail = 0
    for s in sha_files:
        target = s[:-5]
        if not os.path.exists(target):
            print(f"MISSING: {os.path.basename(target)}")
            fail += 1
            continue
        try:
            expected = open(s, "r", encoding="utf-8-sig").read().strip().split()[0].lower()
        except (IndexError, OSError) as e:
            print(f"FAIL: {os.path.basename(target)} (unreadable .sha2: {e})")
            fail += 1
            continue
        h = hashlib.sha256()
        with open(target, "rb") as f:
            for chunk in iter(lambda: f.read(4 * 1024 * 1024), b""):
                h.update(chunk)
        actual = h.hexdigest().lower()
        if actual == expected:
            print(f"OK: {os.path.basename(target)}")
            ok += 1
        else:
            print(f"FAIL: {os.path.basename(target)}")
            fail += 1
    print(f"Summary: {ok} OK, {fail} FAIL")
    return 0 if fail == 0 else 2


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: python verify_twrp_backup.py <twrp-backup-folder>")
        print("       (a BACKUPS parent containing dated backup folders also works)")
        return 1
    root = sys.argv[1]
    if glob.glob(os.path.join(root, "*.sha2")):
        return verify_dir(root)
    # Fallback: verify every immediate subfolder that looks like a backup.
    subdirs = sorted(
        d for d in glob.glob(os.path.join(root, "*"))
        if os.path.isdir(d) and glob.glob(os.path.join(d, "*.sha2"))
    )
    if not subdirs:
        print(f"No .sha2 files found in: {root} (nor in its subfolders)")
        return 1
    worst = 0
    for d in subdirs:
        print(f"--- {os.path.basename(d)} ---")
        worst = max(worst, verify_dir(d))
    return worst


if __name__ == "__main__":
    sys.exit(main())
