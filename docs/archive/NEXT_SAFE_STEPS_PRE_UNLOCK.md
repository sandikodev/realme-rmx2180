# Next safe steps (no unlock/flash/wipe performed)

## 0) Hard rules
- DO NOT flash anything until: full backup verified, correct build confirmed (RMX2180_11_C.13 only), and user explicitly confirms unlock/flash.
- Unlocking bootloader is likely to wipe data. A.85 boot.img is incompatible with C.13.
- Never touch livelihood/essential apps/data: com.gojek.partner, com.gojek.gopay, com.whatsapp, com.android.vending, com.google.android.gms, com.google.android.youtube, core phone/SMS/contacts/settings/system/launcher/keyboard, com.heytap.appplatform.

## 1) Backups (required before unlock/root/TWRP)
### A. User data (must be done by user; cannot be fully automated safely)
- Copy photos/videos/docs/WhatsApp media to PC/external storage.
- Export/verify WhatsApp backup (note: WhatsApp package currently inconsistent on device; do not `pm clear`).
- Record Google account/2FA/important app logins.

### B. Full raw partition backup via MTK BROM (mtkclient) - read-only
Use only read commands (`r`/`rl`/read partition). Do NOT use write/erase/flash commands.
Device must be powered off for BROM; USB cable ready. This is still invasive but read-only when using read commands.

Suggested layout:
```bash
mkdir -p /home/dev/realme-rmx2180/backups/mtk-$(date +%Y%m%d) && cd $_
python3 /home/dev/realme-rmx2180/tools/mtkclient/mtk.py r nvram,nvdata,nvcfg,persist,protect1,protect2,proinfo,md1img,spmfw,scp1,scp2,sspm_1,sspm_2,lk,lk2,tee1,tee2,boot,logo,dtbo,vbmeta,vbmeta_system,vbmeta_vendor,recovery,super,md_udc,otp,sec1,seccfg ./
# or use mtk_gui / individual partition reads as supported by current mtkclient
```
After readback:
- Compute SHA256 checksums of all dumped images.
- Keep at least 2 copies (PC + external disk).
- Verify critical files exist and non-zero: nvram/nvdata/persist/protect1/protect2/proinfo/seccfg/boot/vbmeta/super.

## 2) Magisk root (only after backup + unlock confirmation)
- Patch ONLY: `/home/dev/realme-rmx2180/magisk/boot_RMX2180_11_C.13_stock.img` (SHA256 in `docs/C13_IMAGE_SHA256SUMS.txt`).
- Keep matching C.13 `vbmeta` available: `/home/dev/realme-rmx2180/magisk/vbmeta_RMX2180_11_C.13_stock.img`.
- Do NOT use `/tmp/opencode/magisk_patched-31100_TfKGL_WRONG_A85_DO_NOT_FLASH.img`.
- Fastboot boot/flash steps require unlocked bootloader and explicit confirmation.

## 3) TWRP/stock-Android porting (RMX2185 base -> RMX2180)
Reference only (unofficial RMX2185): `twrp/images/*` and `twrp/device-tree/RMX2185-base`.
Before any build/flash test, adapt/verify:
- Device codename/props: RMX2180/RMX2185/RMX2189 unified claims; confirm fstab/partitions match RMX2180 C.13.
- Partition map/super layout from C.13 `super*.img`/dtbo/recovery; verify dynamic partitions and slot (A-only).
- Kernel/dtbo from C.13 stock boot/recovery (or known-compatible prebuilt); check touch/display panel, decrypt, MTP, adb.
- AVB/vbmeta: keep stock C.13 vbmeta; no blind disable.
- Test method after unlock confirmation: prefer `fastboot boot twrp.img` (temporary) before permanent flash.

## 4) Status / known blockers
- Bootloader currently locked/green.
- No verified RMX2180-specific C.13 TWRP build.
- XDA reports `fastboot_unlock_verify fail` / recovery loop risk on this family; proceed only with full backup and acceptance of risk.
