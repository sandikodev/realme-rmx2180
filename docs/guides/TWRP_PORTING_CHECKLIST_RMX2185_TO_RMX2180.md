# TWRP porting checklist (RMX2185 base -> RMX2180 RMX2180_11_C.13)

## Status
- **SELESAI (2026-12-11):** porting tuntas dan terverifikasi di device nyata via jalur repack magiskboot dari image RMX2185 UI2 (`scripts/repack_twrp_magiskboot.sh`); artefak rilis di `twrp/release-20261211-1005/`. Identitas props, fstab lengkap (product/my_*), dan konfigurasi persist/metadata sudah diperbaiki dan diuji (termasuk factory reset + OOBE penuh).
- Build TWRP penuh dari source tree ini (CI workflow `.github/workflows/build-twrp.yml`) **belum dijalankan** — tree belum pernah dipasang ke build tree lokal mana pun. Bila dijalankan, image hasilnya memakai prebuilt kernel/DTB/DTBO stock C.13 dari tree ini (berbeda dari kernel base RMX2185 pada repack) sehingga wajib validasi ulang penuh sebelum dipakai.

## Must-verify before any boot test
1. **Identity/props**
   - Confirm `ro.product.device/vendor/device` and build props for RMX2180 (RMX2180T2) vs RMX2185; adjust device tree names/overrides.
   - Current target build: `RMX2180_11_C.13` (Android 11, 2022-07-05), MT6765, A-only.

2. **Partition layout (from C.13 stock images)**
   - Use extracted C.13 images: `firmware/extracted/c13/images/` (boot/recovery/vbmeta/super/dtbo/etc.).
   - Confirm partition names/fstab entries match RMX2180: super, vbmeta, vbmeta_system, vbmeta_vendor, boot, recovery, dtbo, persist, nvram/nvdata/nvcfg, metadata, userdata.
   - Confirm dynamic partitions in super (system/vendor/product/oppo_product etc.) from C.13 `super*.img` metadata.

3. **Kernel/recovery base**
   - Prefer extracting kernel+dtb/dtbo from C.13 stock `boot.img`/`recovery.img` (or known-compatible prebuilt).
   - Verify touch panel, display, USB/adb, MTP, fastbootd.

4. **Decryption / data**
   - RMX2185 tree may assume specific FBE/FDE behavior; verify against RMX2180 C.13 (Android 11). Start with no-decrypt test build only for temporary boot.

5. **AVB / vbmeta**
   - Keep/verify stock C.13 vbmeta (`magisk/vbmeta_RMX2180_11_C.13_stock.img`). Do not blindly disable verification.

6. **Test order (after full backup + explicit unlock confirmation)**
   - `fastboot boot twrp.img` first (temporary). Do NOT `fastboot flash recovery` first.
   - Verify: can read partitions, touch works, backup works, no unintended writes.
   - Only then consider permanent flash.

## Local reference artifacts
- Stock C.13 boot/vbmeta/recovery: `firmware/extracted/c13/images/`, copies in `magisk/`.
- RMX2185 images (reference): `twrp/images/TWRP-3.6.0_11-RMX2185-UI2-20220104.img` (SHA256 in `docs/hashes/TWRP_IMAGE_SHA256SUMS.txt`), nocrypt download pending/verify.
- RMX2185 device tree: `twrp/device-tree/RMX2185-base/`.
