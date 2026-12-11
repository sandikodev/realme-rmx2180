# Realme C15 (RMX2180) — Recovery, Root & ROM Porting Workspace

> [!CAUTION]
> **CRITICAL SAFETY WARNINGS**
> 1. **DO NOT flash `/sdcard/Download/magisk_patched-31100_TfKGL.img`** — that image was patched from an **A.85 (Android 10)** `boot.img` and is **incompatible** with the phone's **C.13 (Android 11 / Realme UI 2.0)** firmware. Flashing it risks an immediate bootloop or brick.
> 2. **Bootloader is currently LOCKED** (`flash.locked=1`, `verifiedbootstate=green`). Never attempt `fastboot flash` of unsigned or patched images while locked.
> 3. **Unlocking wipes `/data` (factory reset)** and carries device-specific risks on C.13 (see [PLAN.md](PLAN.md)). Back up all user files and full BROM partitions first.
> 4. **Current workspace status:** Offline preparation & research only. **No device unlock, flash, wipe, or destructive operation has been performed.**

## Device Profile

| Property | Value |
| :--- | :--- |
| **Device** | Realme C15 |
| **Model / Variant** | `RMX2180` (`RMX2180T2`) |
| **SoC** | MediaTek Helio G35 (`MT6765`) |
| **Android Version** | Android 11 |
| **OS / UI** | Realme UI 2.0 |
| **Current Build** | `RMX2180_11_C.13` (`RMX2180_11.C.13_1130_202207051337`) |
| **Security Patch** | `2022-07-05` |
| **Region** | ID / Export (`RMX2180export`) |
| **Partition Scheme** | A-only, Dynamic Partitions (`super`), AVB 2.0 (`vbmeta`) |
| **Bootloader State** | Locked (`vbmeta` locked, `verifiedbootstate=green`, `flash.locked=1`) |

## Project Purpose

Prepare a clean, verifiable workspace to:
1. Obtain and decrypt the official **RMX2180export_11_C.13** stock firmware (`boot.img`, `vbmeta.img`, and `super`/vendor components).
2. Perform a complete BROM partition backup (including calibration/IMEI partitions) before touching bootloader state.
3. Evaluate bootloader unlock paths safely and mitigate known C.13 / `fastboot_unlock_verify fail` hazards.
4. Port and verify **TWRP** for RMX2180 (Realme UI 2.0 / Android 11) based on `HemanthJabalpuri/twrp_realme_RMX2185`.
5. Root stock C.13 cleanly via a C.13-matched Magisk `boot.img`.
6. Evaluate **Project Treble GSI** compatibility and potential full custom ROM device/vendor/kernel tree porting.

## Workspace Layout

```text
/home/dev/realme-rmx2180/
├── backup/                  # Future: user backups & mtkclient BROM raw dumps (nvram, seccfg, etc.)
├── docs/                    # Project documentation (README.md, PLAN.md, SOURCES.md)
├── firmware/
│   ├── stock-c13/           # Official RMX2180export_11_C.13_2022070513370000.zip
│   └── extracted/c13/       # Decrypted OFP images (boot.img, vbmeta.img, super.*, etc.)
├── magisk/                  # Future: C.13-matched Magisk patched boot.img (never A.85!)
├── rom/
│   ├── device/              # Device tree research/porting notes
│   ├── gsi/                 # Treble GSI evaluation & test images
│   ├── kernel/              # MT6765 Android 11 kernel references
│   └── vendor/              # Vendor blobs / VNDK inspection from C.13
├── tools/
│   ├── oppo_decrypt/        # bkerler/oppo_decrypt (OFP MTK decryption)
│   ├── mtkclient/           # bkerler/mtkclient (BROM backup/inspection)
│   └── extract_c13_boot_vbmeta.sh  # Safe offline C.13 OFP extraction script
└── twrp/
    ├── device-tree/
    │   └── RMX2185-base/    # HemanthJabalpuri/twrp_realme_RMX2185 reference tree
    └── out/                 # Future TWRP build outputs
```

## Quick Start (Offline Prep Only)

- Verify extraction prerequisites and C.13 firmware ZIP status without unpacking:
  ```bash
  /home/dev/realme-rmx2180/tools/extract_c13_boot_vbmeta.sh --check
  ```
- Once the C.13 ZIP download (`6,951,301,238` bytes) completes, extract `boot.img` and `vbmeta.img`:
  ```bash
  /home/dev/realme-rmx2180/tools/extract_c13_boot_vbmeta.sh
  ```
