# Phased Execution Plan — Realme C15 (RMX2180 / C.13)

This plan separates **safe offline preparation** from **irreversible or high-risk device operations**. Do not advance past Phase 0 until all prerequisites and backups are verified.

---

## Phase 0: Offline Prep & Firmware Verification (CURRENT — SAFE)
- **Goal:** Assemble tools, TWRP reference tree, and stock C.13 firmware images without touching the phone.
- **Tasks:**
  - Clone `oppo_decrypt` and `mtkclient` under `tools/`.
  - Clone `twrp_realme_RMX2185` under `twrp/device-tree/RMX2185-base` for RMX2180/RMX2185/RMX2189 unified UI2 analysis.
  - Download official C.13 export package (`RMX2180export_11_C.13_2022070513370000.zip`, 6.47 GB).
  - Run `tools/extract_c13_boot_vbmeta.sh` to decrypt the `.ofp` and extract C.13 `boot.img`, `vbmeta.img`, and related partition images into `firmware/extracted/c13/images/`.
- **Exit Criteria:** Validated C.13 `boot.img` and `vbmeta.img` on disk with recorded SHA-256 checksums; zero device modifications.

---

## Phase 1: Full User & BROM Partition Backup (REQUIRED BEFORE UNLOCK)
- **Goal:** Protect user data and unique device calibration/IMEI partitions before any bootloader change.
- **Tasks:**
  1. **User Data:** Back up photos, videos, documents, messages, app data, and 2FA tokens off the device (ADB pull / MTP / local export). **Bootloader unlock wipes `/data`.**
  2. **BROM Raw Partition Dump (`mtkclient` read-only):**
     - Back up critical per-device and bootloader partitions into `backup/` before touching `seccfg` or flashing anything:
       - Unique calibration/modem/identity: `nvram`, `nvdata`, `nvcfg`, `protect1`, `protect2`, `proinfo`, `persist`, `para`, `misc`
       - Boot/security/state: `preloader`, `lk`, `lk2`, `tee1`, `tee2`, `seccfg`, `boot`, `recovery`, `vbmeta`, `vbmeta_system`, `vbmeta_vendor`, `dtbo`, `logo`, `frp`, `metadata`
       - OEM/Oppo/Realme reserves: `oppo_custom` / `oplusreserve1..5` (as present in GPT)
- **Risks & Caveats:**
  - Never lose `nvram` / `nvdata` / `proinfo` / `protect1` / `protect2` — losing them destroys IMEI/baseband and cannot be restored from stock OFP.
  - Ensure `mtkclient` uses read-only commands (`rl` / `r`) during backup; do **not** run write/erase/unlock commands in this phase.

---

## Phase 2: Obtain & Cross-Verify C.13 `boot.img` and `vbmeta.img`
- **Goal:** Ensure the exact `boot.img` and `vbmeta.img` matching the installed `RMX2180_11_C.13` build are ready.
- **Tasks:**
  - Compare SHA-256 of OFP-extracted `boot.img` and `vbmeta.img` against the BROM-dumped `boot` and `vbmeta` partitions from the phone.
  - Confirm why `/sdcard/Download/magisk_patched-31100_TfKGL.img` must be **quarantined/deleted from flashing workflow**: it was patched from an **A.85 (Android 10)** `boot.img`, which has incompatible kernel/ramdisk/AVB headers for Android 11 C.13.
- **Exit Criteria:** Exact match (or verified compatibility) between stock C.13 OFP images and device readback.

---

## Phase 3: Bootloader Unlock (HIGH RISK — WIPES DATA)
- **Goal:** Transition `flash.locked=1` to unlocked bootloader state safely with known recovery path.
- **Known RMX2180 / C.13 Risks & Caveats:**
  1. **Official In-Depth Test APK failures on C.13:** Users report the Realme In-Depth Test APK crashing, returning *"this phone model does not support in-depth test"*, or failing server submission on C.13 / Realme UI 2.0.
  2. **`fastboot_unlock_verify fail` / `"the serial is not match"` bootloop:** Reported on XDA for RMX2180 when bootloader state / `seccfg` / fastboot unlock verification mismatches occur (especially when fastboot entry or unlock state is inconsistent with signed partitions/tokens).
  3. **Data Wipe:** Unlocking triggers a mandatory userdata wipe.
  4. **Verified Boot / AVB:** Unlocking alone does not disable `dm-verity` unless `vbmeta` verification is disabled or patched; mismatched `boot`/`recovery` on locked or partially unlocked states causes immediate boot failure.
- **Mitigation & Execution Notes:**
  - Only proceed after Phase 1 BROM dump (`seccfg`, `lk`, `boot`, `vbmeta`, `nvram`) is safely stored and verified.
  - Evaluate whether official In-Depth Test works on this specific unit first; if blocked on C.13, carefully evaluate `mtkclient` BROM `seccfg` unlock (`da seccfg unlock`) vs firmware downgrade/upgrade considerations — recognizing that `mtkclient` unlock bypasses Realme's cloud token and can trigger `lk` verification quirks if `vbmeta` / `lk` expectations aren't handled.
  - Keep full C.13 stock OFP + `mtkclient` backup ready to restore `seccfg`/stock partitions if a `fastboot_unlock_verify fail` loop occurs.

---

## Phase 4: Magisk Root on Stock C.13
- **Goal:** Achieve clean root on stock Realme UI 2.0 C.13.
- **Tasks:**
  - Transfer verified **C.13** `boot.img` to device (or patch via Magisk on host/device) and save output to `magisk/`.
  - Prepare disabled-verity `vbmeta.img` (or `fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img`) if required by C.13 AVB chain.
  - Test booting or flashing patched `boot.img` alongside verified `vbmeta` handling; keep stock C.13 `boot.img` and `vbmeta.img` on hand for one-command rollback.
- **Caveats:**
  - Do **not** use `magisk_patched-31100_TfKGL.img` (A.85).
  - Verify `getprop ro.build.display.id` and Magisk status after boot.

---

## Phase 5: TWRP Port for RMX2180 (Realme UI 2.0)
- **Goal:** Build and validate a working TWRP recovery for RMX2180 on Android 11 / Realme UI 2.0.
- **Tasks:**
  - Inspect `twrp/device-tree/RMX2185-base` (`HemanthJabalpuri/twrp_realme_RMX2185`), including branches/commits for Realme UI 2.0 (`UI2`) vs UI 1.0.
  - Diff RMX2185 base against C.13 stock `recovery.img` / `boot.img` / `dtbo.img` / `vendor` fstab:
    - Dynamic partitions (`super`, `system`, `vendor`, `product`, `odm`, `my_product`, etc. in Realme UI 2.0)
    - Prebuilt kernel + DTB/DTBO offsets and `BoardConfig.mk` flags
    - Touchscreen driver / firmware init in recovery
    - FBE (file-based encryption) / keymaster / gatekeeper blobs for Android 11 UI 2.0 `/data` decryption
  - Cross-check unofficial SourceForge RMX2180 recovery builds (`https://sourceforge.net/projects/rmx2180/files/Recovery/`) strictly as reference (unpack and inspect before trusting).
  - Build TWRP (`twrp/out/`), test boot (`fastboot boot` if supported, else flash `recovery` with stock `recovery.img` backup ready).
- **Caveats:**
  - UI 1.0 (Android 10) TWRP builds typically fail `/data` decryption or mount layouts on UI 2.0 (Android 11); ensure UI 2.0 fstab & crypto blobs are matched.

---

## Phase 6: Project Treble GSI Evaluation
- **Goal:** Evaluate booting a stock-Android / AOSP GSI without building a full custom ROM first.
- **Tasks:**
  - Inspect C.13 vendor properties (`ro.treble.enabled`, `ro.vndk.version`, `ro.product.cpu.abilist`, dynamic partition sizes in `super`).
  - Identify compatible GSI target (ARM64, A-only / VNDK-matched Android 11+ or Phh/TrebleDroid-based GSI fitting within `super`).
  - Flash GSI `system.img` via `fastbootd` (with `vbmeta` verification disabled) and test hardware subsystems:
    - RIL / dual-SIM / mobile data / VoLTE (MediaTek IMS quirks)
    - Wi-Fi, Bluetooth, GPS
    - Audio, microphone, earpiece, speaker, Bluetooth call audio
    - Display brightness, auto-brightness, fingerprint sensor, camera(s), USB/MTP, charging
- **Caveats:**
  - Dynamic partition size limits on `super` may require resizing or removing OEM `my_*` overlays or choosing a smaller/vanilla/GApps-trimmed GSI.
  - MediaTek VoLTE/IMS and Realme fingerprint/brightness overlays often need Phh Treble Settings / Magisk props.

---

## Phase 7: Full Custom ROM Port / Device Tree Evaluation
- **Goal:** Decide whether GSI + overlays suffices or a full LineageOS / AOSP device tree port is worthwhile.
- **Tasks:**
  - Extract vendor proprietary blobs from C.13 `super` (`rom/vendor/`).
  - Locate/audit MT6765 Android 11 kernel source (`rom/kernel/`) and unified Realme C11/C12/C15 (`RMX2185`/`RMX2180`/`RMX2189`) device trees (`rom/device/`).
  - Weigh maintenance effort (SELinux denials, MTK proprietary HIDL/AIDL HALs, RIL/IMS, camera HAL) against GSI results from Phase 6.
