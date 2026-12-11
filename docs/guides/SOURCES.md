# Sources, Tool Versions & Reference Notes

All links and commit hashes recorded below were verified during offline setup. No device flashing, unlocking, or wiping was performed.

---

## 1. Official Stock Firmware (RMX2180 C.13 Export ID)

| Item | Details |
| :--- | :--- |
| **Package** | `RMX2180export_11_C.13_2022070513370000` |
| **Download URL** | `https://rms01.realme.net/sw/RMX2180export_11_C.13_2022070513370000.zip` |
| **Verified Content-Length** | `6,951,301,238` bytes (`~6.47 GiB`), `Accept-Ranges: bytes` |
| **Server Last-Modified** | `Mon, 08 Aug 2022 16:04:06 GMT` |
| **Local Target Path** | `/home/dev/realme-rmx2180/firmware/stock-c13/RMX2180export_11_C.13_2022070513370000.zip` |
| **Target Build** | `RMX2180_11_C.13` (`RMX2180_11.C.13_1130_202207051337`), patch `2022-07-05`, Android 11 / Realme UI 2.0 |

> [!WARNING]
> An earlier Magisk-patched image on the device (`/sdcard/Download/magisk_patched-31100_TfKGL.img`) came from **A.85 (Android 10)** and is **incompatible** with C.13. Only use `boot.img` / `vbmeta.img` extracted from C.13 (and cross-checked against BROM readback).

---

## 2. Cloned Tools (`/home/dev/realme-rmx2180/tools/`)

### `oppo_decrypt` (OFP MTK Decryption)
- **Repository:** `https://github.com/bkerler/oppo_decrypt.git`
- **Local Path:** `/home/dev/realme-rmx2180/tools/oppo_decrypt`
- **Commit Hash:** `3456e850fb408f4dfab43e9788970c9be2caa743` (`2025-01-12 01:21:03 +0100` — `Merge pull request #96 from raqibuzzaman86/master`)
- **Python Dependency Status (Host Python 3.14.4):**
  - `ofp_mtk_decrypt.py` requires `Cryptodome.Cipher.AES` (`pycryptodomex`): **INSTALLED & VERIFIED** (`AES OK`).
  - `ofp_qc_decrypt.py` additionally uses `docopt` (currently missing on system Python, not required for MT6765 MTK `.ofp`).

### `mtkclient` (MediaTek BROM Readback / Inspection)
- **Repository:** `https://github.com/bkerler/mtkclient.git` (cloned with `--depth 1`)
- **Local Path:** `/home/dev/realme-rmx2180/tools/mtkclient`
- **Commit Hash:** `f591dcffa90684ea6e6973c373dd06a8a0a5c640` (`2026-11-25 18:22:40 +0100` — `Merge pull request #424 from ea29ia/fix/misc-bugfixes`)
- **Python Dependency Status (Host Python 3.14.4):**
  - Present: `pycryptodomex` (`Cryptodome`), `pyserial` (`serial`), `colorama`.
  - Missing on global Python: `pyusb`, `capstone`, `keystone-engine`, `unicorn`, `pyside6`, `mfusepy`, `pycryptodome` (`Crypto`).
  - Recommendation: Create an isolated venv with `uv` (`/home/dev/.local/bin/uv`) and install `tools/mtkclient/requirements.txt` before running Phase 1 BROM dumps.

### Local Helper Script
- **Path:** `/home/dev/realme-rmx2180/tools/extract_c13_boot_vbmeta.sh`
- **Purpose:** Offline verification, ZIP unpacking, `ofp_mtk_decrypt.py` execution, and SHA-256 checksum reporting for `boot*.img` and `vbmeta*.img`.

---

## 3. TWRP Device Tree & Unofficial Recovery References

### Unified Base Tree: `twrp_realme_RMX2185`
- **Repository:** `https://github.com/HemanthJabalpuri/twrp_realme_RMX2185.git`
- **Local Path:** `/home/dev/realme-rmx2180/twrp/device-tree/RMX2185-base` (shallow clone of default branch `android-11`)
- **Commit Hash:** `bcc288eb878e315c860c06b7748c91c2e3305331` (`2022-10-03 21:03:36 +0530` — `RMX2185: Update for twrp-12.1 and Android 13 decryption`)
- **Upstream Branches:** `android-11` (default, UI2/12.1 decryption), `android-10.0`, `nocrypt-twrp-11`
- **Key Reference Facts Observed in Tree:**
  - Platform: `mt6765` / bootloader board `oppo6765` (`arm64-v8a` + `armeabi-v7a`)
  - Boot header v2 (`BOARD_BOOT_HEADER_VERSION := 2`), prebuilt `kernel`, `dtbo`, `dtb/mt6765.dtb`
  - Dynamic partitions: `BOARD_SUPER_PARTITION_SIZE := 7327449088`, `BOARD_RECOVERYIMAGE_PARTITION_SIZE := 102760448`
  - Crypto/FBE: Trustonic `android.hardware.keymaster@4.0-service.trustonic`, `vendor.oplus.hardware.cryptoeng@1.0-service`, `mcDriverDaemon` + `mcRegistry` blobs, `TW_USE_FSCRYPT_POLICY := 1`, `TW_OZIP_DECRYPT_KEY := 0000`
  - Note for RMX2180 port: `TARGET_OTA_ASSERT_DEVICE` is currently `RMX2185,rmx2185` and prebuilt kernel/dtbo/dtb must be checked against RMX2180 C.13 stock images.

### Unofficial SourceForge RMX2180 Recovery Files (Reference Only)
- **URL:** `https://sourceforge.net/projects/rmx2180/files/Recovery/`
  - RSS feed checked (`https://sourceforge.net/projects/rmx2180/rss?path=/Recovery`) lists: `/Recovery/TWRP-v3.7.1_12+.zip`
- **Related SourceForge Project:** `https://sourceforge.net/projects/realme-c15/files/Recovery/` and `https://sourceforge.net/projects/realme-c15/files/Twrp/`
- **Caveat:** Unofficial binaries; always unpack and verify kernel/DTBO/fstab compatibility with C.13 before testing.

---

## 4. Unlock Caveats & Community References (XDA / MTK)

- **Realme In-Depth Test APK on C.13:** Community reports on XDA note that the In-Depth Test APK frequently crashes on launch or rejects `RMX2180` on Android 11 / Realme UI 2.0 (`C.13`) with *"This phone model does not support in-depth test"* / *"application not submitted"*.
- **`fastboot_unlock_verify fail` / `"the serial is not match"`:** Documented on XDA RMX2180 threads as a verification bootloop triggered when bootloader unlock state or fastboot entry fails signature/serial checks. Requires full `mtkclient` BROM backup (`seccfg`, `lk`, `boot`, `vbmeta`, `nvram`/`nvdata`) and stock C.13 OFP recovery plan before attempting any unlock.
