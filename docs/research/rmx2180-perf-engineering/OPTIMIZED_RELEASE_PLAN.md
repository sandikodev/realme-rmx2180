# RMX2180 Optimized Release Plan & Go/No-Go Assessment (Phase 7)

- **Target Release Package:** [release-trim-20261212-2030](../../../firmware/release-trim-20261212-2030/) (wired into [flash_trim.ps1](../../../scripts/flash_trim.ps1); subsequently superseded in canonical release by `release-trim-20261212-2340`, audited in [post-flash-2340-audit](../../../logs/post-flash-2340-audit/AUDIT.md))
- **Target Device / Base:** Realme C15 (`RMX2180` / `RMX2180_11_C.13`), unlocked bootloader, verified boot `orange`, `dm-verity` `enforcing`, SELinux `Enforcing`, zero root/Magisk, native persistent TWRP.
- **Release Scope Discipline:** Only **offline-verified / live-proven, zero-regression-risk fixes** are included for tonight's flash before returning the phone to its owner. Remaining speculative/experimental items remain strictly **deferred** until controlled Phase 1–7 A/B soak sessions.

---

## 1. Included Changes vs Deferred Scope Matrix

| Change Item | Status in `2030` | Evidence & Rationale |
|---|---|---|
| **108-target Partition Trim + OOBE/WhatsApp Guardrails** | **INCLUDED (`VERIFIED` live & offline)** | `108` bloat targets cleanly trimmed; `GoogleRestore`, `OobConfig`, `whatsapp.apk` preserved; `e2fsck -fn` clean. |
| **Framework `CalendarProvider` ANR Fix (`CAR-01`)** | **INCLUDED (`VERIFIED` live in `1902`)** | Allows `com.android.providers.calendar` past `OPPO_COMPONENT_SAFE` check in `oplus-services.jar` (`ColorListManagerImpl` UID checks remain intact). |
| **Framework & WindowManager Root-Cause Guards (`CAR-02..05`, `CAR-13`)** | **INCLUDED (`VERIFIED` offline; `keyguard`/`OpenID`/`UserspaceReboot`/`f2fs`/`WallpaperZoomOut` verified live in `1902`)** | Fixes `OpenID`, `UserspaceRebootLogger`, `OppoStorageManagerFeature` `/sys/fs/f2fs`, `ColorInputMethodManagerServiceEx` `keyguard`, **both** `OplusWifiAssistantStateTraker` & `OplusWifiAssistantStateTraker2` `connectivity`, and `WindowManager` `Session.setWallpaperZoomOut` null-window crash (`CommonDcsUploader.sendToUploadTest` absorber). |
| **`OplusStatistics` & DCS Removal + Baked `/system/etc/hosts`** | **INCLUDED (`VERIFIED` live in `1902`)** | Nops `151` `OplusStatistics.onCommon` + `3` DCS install broadcasts; removes stale `.odex/.vdex/.art`; bakes `34` ad/telemetry domains into `/system/etc/hosts` preserving `security.selinux` (`u:object_r:system_file:s0`). |
| **Native TWRP Persistence (`install-recovery.sh -> exit 0`)** | **INCLUDED (`VERIFIED`)** | Neutralizes `vendor_flash_recovery` inside verity-protected `vendor.img`. |
| **ZRAM & I/O / Governor Alignment + MTK DuraSpeed Removal (`KTM-01..03`, `OPT-03`, `OPT-07`)** | **INCLUDED (`VERIFIED` offline)** | Calibrates ZRAM to `swappiness=80`, `direct_swappiness=40` consistently in `swap_enable.sh` + `init.mt6765.rc` (`lz4_asm`, `2.5 GiB`, `page-cluster=0`); sets `"schedutil"`; extends `read_ahead_kb=128` across `dm-6..dm-25`; disables MTK DuraSpeed (`persist.vendor.duraspeed.support=0`, `app.on=0`, verified safe via `AmsExtImpl` null guards) so HANS + LMKD don't kill Maps/WhatsApp/Ojol doubly. |
| **Deferred Optimization Experiments (`OPT-02`, `OPT-04`, `OPT-05`, `OPT-09`, `KTM-04`)** | **DEFERRED (Phase 1–7 Continuation)** | Signed-APK missing-provider callers, `io.branch.search` isolation, Doze whitelist pruning, `ses.entitlement.o2`, and `powerscntbl.xml` retuning wait until unplugged overnight baselines (`OPT-10`) exist. |

---

## 2. Build Manifest & Cryptographic Checksums (`OBSERVED`)

Source `SHA256SUMS.txt` in `firmware/release-trim-20261212-2030/`:
```text
9c96defc72fb7f1d1049a115d349688ac8476da000fd730495e989f2e3e909e3  super.img
254c0f53ce80b06b01bf5d1618e340bc8cd33e6dc503559e3df0885cb3bfd281  vbmeta_system.img
64633656078087c1f8e1713aa342dddb259869b1f91107f08d61286153db9274  vbmeta_vendor.img
e32c9508b83b675067c85f9b4f428aa53a35280b0ce0d04e9755ba294a345c6b  vbmeta.img
9afe3d28eabdbc7c2f6f1be61c742c91982a970a46d4aae50970f0bc7379bf58  boot.img
```

**Offline Verification Evidence (`task-575` & `task-587`, exit 0):**
- Zero `Invalid sparse` or silent fallback warnings (`unexpected warnings/errors in build log: 0`).
- `ea_get` verified exact `security.selinux` labels across `hosts`, all 5 `fw_jars`, `install-recovery.sh` (`vendor_install_recovery_exec`, `0750`), `swap_enable.sh` (`vendor_swap_enable_shell_exec`), `init.mt6765.rc` (`vendor_configs_file`), and `vendor/build.prop` (`vendor_file`).
- `lpdump` partition extents **identical** to stock geometry across all 13 `super` partitions.
- `avbtool verify_image` passed on `vbmeta_system.img`, `vbmeta_vendor.img`, and stock `boot.img`; top `vbmeta.img` signature, keys (`loc 2=testkey`, `loc 4=testkey`, `loc 3=stock`), stock `dtbo` descriptor, and properties verified identical to expectations.
- `e2fsck -fn` clean across **all 13** `super` partitions (`$PARTITION_NAMES`).
- `sha256sum -c SHA256SUMS.txt` passed (`OK` on all 5 files).

---

## 3. Pre-Flash & Post-Flash Validation Checklists

### 3.1 Flash Execution (User-Initiated via Windows TWRP `fastbootd`)
1. Enter **TWRP -> Advanced -> Fastboot** (`adb reboot recovery` -> *Advanced* -> *Fastboot*; tap screen periodically to prevent USB gadget suspend during `super` transfer).
2. Run in PowerShell:
   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   & "\\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\scripts\flash_trim.ps1" -CheckOnly
   & "\\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\scripts\flash_trim.ps1"
   ```

### 3.2 Mandatory Immediate Smoke & Stability Regression Check (Before Returning Device Tonight)
1. **Boot & Verified Boot Check (`adb shell`):**
   - Verify `sys.boot_completed=1`, `getenforce=Enforcing`, `ro.boot.veritymode=enforcing`, `persist.vendor.duraspeed.support=0`.
2. **ANR / Crash / WTF Regression Check (2 min post-boot):**
   - `adb shell dumpsys dropbox -p | grep -E "system_app_anr|system_server_wtf|system_server_crash"` -> expect **0 new `CalendarProvider` ANR**, **0 `OpenID`/`UserspaceRebootLogger`/`keyguard`/`connectivity` (`Traker` & `Traker2`)/`WindowManager setWallpaperZoomOut` WTFs**.
3. **Core Functional Checks (Hand-test on device, ~3 min):**
   - Telephony & Data: Dual-SIM signal, place/receive test voice call, SMS send/receive, mobile data + Wi-Fi toggle.
   - Camera: Photo capture + flash + 1080p video start/stop + Gallery preview (unlocked screen).
   - Daily UX & Ojol Readiness: Chrome, WhatsApp message/notification delivery, Play Store, Google Maps GPS lock, target Ojol/Banking/E-Wallet apps, Bluetooth, Fingerprint + PIN unlock.
   - Battery Background Setting: Set target Ojol app & WhatsApp to *Allow background activity* in Battery settings.
4. **Recovery Persistence Check (once):**
   - `adb reboot recovery` -> confirm TWRP boots intact (`install-recovery.sh` `exit 0` active), then reboot System.

---

## 4. Rollback Instructions
If any regression appears tonight:
1. Boot **TWRP -> Advanced -> Fastboot**.
2. Flash prior verified `release-trim-20261212-1902` or `release-trim-20261212-0836` OR full stock images (`super.img` + `vbmeta_system.img` + `vbmeta_vendor.img` + `boot.img` + `vbmeta.img`):
   `& "\\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\scripts\flash_trim.ps1" -ReleaseDir "path\to\release-trim-20261212-1902"`

---

## 5. Final Evidence-Based Go / No-Go Assessment
- **Tonight Final Release (`release-trim-20261212-2030`): `GO` (Offline-Verified Clean Build, Zero Script Warnings).** All build/DEX/AVB/`e2fsck`/SELinux/SHA256 checks passed (`exit 0`); all observed crash/ANR/WTF root causes (`CAR-01..05`, `CAR-13`, both `WifiAssistant` constructors) are fixed alongside conservative ZRAM calibration (`swappiness=80/40`), `schedutil`, `dm-6..25` `read_ahead_kb=128`, exact stock SELinux xattrs, and DuraSpeed removal (`persist.vendor.duraspeed.support=0`).
- **Phase 1–7 Experimental Optimizations (`OPT-02`, `OPT-04`, `OPT-05`, `OPT-09`, `KTM-04`): `DEFERRED` (Correct Discipline).** Wait until device returns for unplugged overnight baselines and isolated single-variable A/B testing.
