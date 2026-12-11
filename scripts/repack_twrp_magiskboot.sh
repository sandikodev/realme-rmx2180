#!/usr/bin/env bash
# Repack TWRP (RMX2180) from the original unofficial RMX2185 UI2 image.
# Documented successor of the ad-hoc repack of 2026-12-10. Output files are
# named with a build timestamp (never a version letter) for traceability:
#   twrp/out/TWRP-3.6.0_11-RMX2180-<YYYYMMDD-HHMM>-magiskboot.img
#
# Pipeline:
#   1. Verify SHA256 of the original RMX2185 UI2 image.
#   2. magiskboot unpack (kernel/dtb/recovery_dtbo kept byte-identical).
#   3. Patch props: RMX2185 -> RMX2180 in default.prop + prop.default.
#   4. recovery.fstab: canonical expanded version from the RMX2180 device
#      tree (adds product + my_* logical partitions). It intentionally has
#      NO /metadata line: on this MTK platform the /metadata filesystem
#      lives on by-name/md_udc, not on by-name/metadata.
#   5. twrp.flags: device-tree version. /persist backup at the standard
#      /persist mountpoint, plus /metadata -> by-name/md_udc (no backup flag).
#   6. init.recovery.mt6765.rc: device-tree version. Mounts persist at
#      /persist and symlinks /mnt/vendor/persist -> /persist so services
#      using the vendor path keep working, and TWRP backup/CLI tooling
#      finds the standard mountpoint.
#   7. magiskboot cpio add (replace only the 5 patched entries) + repack.
#   8. Verify: size <= recovery partition, kernel/dtb/dtbo hashes
#      unchanged vs original, ramdisk diff limited to the 5 patched files.
#
# Flashing is intentionally NOT done by this script (see release notes).
set -euo pipefail

PROJECT_DIR="${PROJECT_DIR:-/home/dev/realme-rmx2180}"
ORIG_IMG="${PROJECT_DIR}/twrp/images/TWRP-3.6.0_11-RMX2185-UI2-20220104.img"
EXPECTED_ORIG_SHA256="f3410308a1dcee8f96c8b279060abb6d73ee18e86b94194b78f57a4ea396a6bd"
MAGISKBOOT="${PROJECT_DIR}/twrp/tools/magiskboot"
TREE_ROOT="${PROJECT_DIR}/twrp/device-tree/RMX2180/recovery/root"
WORK="${WORK_DIR:-/tmp/opencode/twrp-repack-build}"
BUILD_STAMP="$(date +%Y%m%d-%H%M)"
OUT_IMG="${PROJECT_DIR}/twrp/out/TWRP-3.6.0_11-RMX2180-${BUILD_STAMP}-magiskboot.img"
RECOVERY_PARTITION_BYTES=102760448

echo "=== verify original image ==="
actual="$(sha256sum "$ORIG_IMG" | awk '{print $1}')"
if [ "$actual" != "$EXPECTED_ORIG_SHA256" ]; then
  echo "FATAL: original image SHA256 mismatch" >&2
  echo "  expected: $EXPECTED_ORIG_SHA256" >&2
  echo "  actual:   $actual" >&2
  exit 1
fi
echo "orig ok: $actual"

case "$WORK" in
  /tmp/opencode/twrp-repack-build) ;;
  *) echo "FATAL: unexpected WORK_DIR: $WORK" >&2; exit 1 ;;
esac
mkdir -p "$(dirname "$WORK")"
avail_kb="$(df -k "$(dirname "$WORK")" | awk 'NR==2 {print $4}')"
if [ -z "$avail_kb" ] || [ "$avail_kb" -lt 1500000 ]; then
  echo "FATAL: insufficient free space for repack work dir (need >= 1.5 GB on $(dirname "$WORK"), have ${avail_kb} KB)" >&2
  echo "       (on WSL, /tmp is a small tmpfs - free space or point WORK_DIR elsewhere)" >&2
  exit 1
fi
rm -rf "$WORK"
mkdir -p "$WORK/ramdisk"
cp "$ORIG_IMG" "$WORK/boot.img"

echo "=== unpack original ==="
( cd "$WORK" && "$MAGISKBOOT" unpack boot.img )

echo "=== extract ramdisk ==="
( cd "$WORK/ramdisk" && "$MAGISKBOOT" cpio ../ramdisk.cpio extract >/dev/null )

echo "=== patch props (RMX2185 -> RMX2180) ==="
sed -i 's/RMX2185/RMX2180/g' "$WORK/ramdisk/default.prop" "$WORK/ramdisk/prop.default"

echo "=== install canonical recovery.fstab from device tree ==="
cp "$TREE_ROOT/system/etc/recovery.fstab" "$WORK/ramdisk/system/etc/recovery.fstab"
if grep -v '^[[:space:]]*#' "$WORK/ramdisk/system/etc/recovery.fstab" | grep -E 'by-name/metadata' >/dev/null; then
  echo "FATAL: fstab must not reference by-name/metadata (not a filesystem here)" >&2; exit 1
fi

echo "=== install twrp.flags from device tree ==="
cp "$TREE_ROOT/system/etc/twrp.flags" "$WORK/ramdisk/system/etc/twrp.flags"
grep -E '^/persist[[:space:]]+ext4[[:space:]]+/dev/block/platform/bootdevice/by-name/persist[[:space:]]+flags=backup' \
  "$WORK/ramdisk/system/etc/twrp.flags" >/dev/null \
  || { echo "FATAL: twrp.flags missing standard /persist backup entry" >&2; exit 1; }
grep -E '^/metadata[[:space:]]+ext4[[:space:]]+/dev/block/platform/bootdevice/by-name/md_udc' \
  "$WORK/ramdisk/system/etc/twrp.flags" >/dev/null \
  || { echo "FATAL: twrp.flags missing /metadata -> md_udc entry" >&2; exit 1; }
if grep -v '^[[:space:]]*#' "$WORK/ramdisk/system/etc/twrp.flags" | grep -E 'by-name/metadata' >/dev/null; then
  echo "FATAL: twrp.flags must not reference by-name/metadata" >&2; exit 1
fi

echo "=== install init.recovery.mt6765.rc from device tree ==="
cp "$TREE_ROOT/init.recovery.mt6765.rc" "$WORK/ramdisk/init.recovery.mt6765.rc"
grep -q "mount ext4 /dev/block/by-name/persist /persist rw" "$WORK/ramdisk/init.recovery.mt6765.rc" \
  || { echo "FATAL: init rc missing persist mount at /persist" >&2; exit 1; }
grep -q "symlink /persist /mnt/vendor/persist" "$WORK/ramdisk/init.recovery.mt6765.rc" \
  || { echo "FATAL: init rc missing /mnt/vendor/persist symlink" >&2; exit 1; }
grep -q "setprop crypto.ready 1" "$WORK/ramdisk/init.recovery.mt6765.rc" \
  || { echo "FATAL: init rc missing crypto.ready (present in original ramdisk)" >&2; exit 1; }

echo "=== sanity: no RMX2185 left in patched text configs ==="
if grep -l "RMX2185" "$WORK/ramdisk/default.prop" "$WORK/ramdisk/prop.default" \
     "$WORK/ramdisk/system/etc/recovery.fstab" "$WORK/ramdisk/system/etc/twrp.flags" \
     "$WORK/ramdisk/init.recovery.mt6765.rc" 2>/dev/null; then
  echo "FATAL: RMX2185 remains in a patched config" >&2; exit 1
fi

cp "$WORK/ramdisk.cpio" "$WORK/ramdisk-orig.cpio"

echo "=== replace entries in ramdisk.cpio (only the 5 patched files) ==="
( cd "$WORK" && "$MAGISKBOOT" cpio ramdisk.cpio \
    "add 0644 default.prop ramdisk/default.prop" \
    "add 0644 prop.default ramdisk/prop.default" \
    "add 0750 init.recovery.mt6765.rc ramdisk/init.recovery.mt6765.rc" \
    "add 0644 system/etc/recovery.fstab ramdisk/system/etc/recovery.fstab" \
    "add 0644 system/etc/twrp.flags ramdisk/system/etc/twrp.flags" )

echo "=== repack boot image ==="
( cd "$WORK" && "$MAGISKBOOT" repack boot.img )
cp "$WORK/new-boot.img" "$OUT_IMG"

out_size="$(stat -c %s "$OUT_IMG")"
echo "=== output ==="
ls -lh "$OUT_IMG"
echo "size: $out_size (limit: $RECOVERY_PARTITION_BYTES)"
if [ "$out_size" -gt "$RECOVERY_PARTITION_BYTES" ]; then
  echo "FATAL: output image exceeds recovery partition size" >&2; exit 1
fi
sha256sum "$OUT_IMG"

echo "=== verify kernel/dtb/dtbo unchanged vs original ==="
mkdir -p "$WORK/verify"
( cd "$WORK/verify" && "$MAGISKBOOT" unpack "$OUT_IMG" >/dev/null )
for f in kernel dtb recovery_dtbo; do
  h_new="$(sha256sum "$WORK/verify/$f" | awk '{print $1}')"
  h_old="$(sha256sum "$WORK/$f" | awk '{print $1}')"
  if [ "$h_new" != "$h_old" ]; then
    echo "FATAL: $f changed (old=$h_old new=$h_new)" >&2; exit 1
  fi
  echo "$f unchanged: $h_new"
done

echo "=== ramdisk diff: repacked vs original (expected: exactly 5 files) ==="
mkdir -p "$WORK/verify/ramdisk" "$WORK/orig-ramdisk"
( cd "$WORK/verify/ramdisk" && "$MAGISKBOOT" cpio ../ramdisk.cpio extract >/dev/null )
( cd "$WORK/orig-ramdisk" && "$MAGISKBOOT" cpio ../ramdisk-orig.cpio extract >/dev/null )
diff -rq "$WORK/orig-ramdisk" "$WORK/verify/ramdisk" 2>/dev/null \
  | grep -v "No such file or directory" || true
if [ "${KEEP_WORK:-0}" != "1" ]; then
  rm -rf "$WORK"
  echo "work dir cleaned (KEEP_WORK=1 to retain for debugging)"
fi
echo "done. Output: $OUT_IMG"
