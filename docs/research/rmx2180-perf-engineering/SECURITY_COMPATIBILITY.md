# RMX2180 Security Posture & Application Compatibility Analysis

- **Hard Non-Negotiables Maintained:** SELinux `Enforcing` (`CONFIG_SECURITY_SELINUX=y`, runtime disable/permissive compiled out), `dm-verity` `enforcing` (`CONFIG_DM_VERITY=y`, `AVB` + `FEC`), File-Based Encryption (`aes-256-cts`), zero Magisk/root binaries or `su` daemons, `ro.debuggable=0`, `ro.secure=1`, `ro.adb.secure=1`.

---

## 1. Boot Chain, AVB, Encryption & SELinux State (`OBSERVED`)

| Control / Property | Observed Value | Integrity Assessment |
|---|---|---|
| Bootloader Lock State | `ro.boot.flash.locked=0`, `ro.boot.vbmeta.device_state=unlocked` | Unlocked bootloader (required for custom/trimmed `super` and TWRP). |
| Verified Boot State | `ro.boot.verifiedbootstate=orange` | Expected `orange` state with unlocked bootloader + custom `vbmeta` key (`testkey_rsa4096`). |
| `dm-verity` Mode | `ro.boot.veritymode=enforcing`, `ro.boot.veritymode.managed=yes` | Active & enforcing; tampered blocks fail verification cleanly rather than booting silently modified partitions. |
| SELinux Mode | `getenforce = Enforcing` (`CONFIG_SECURITY_SELINUX_DEVELOP` unset, `DISABLE` unset) | Strictly enforcing; zero runtime OS AVC denials observed (`SYSTEM_AUDIT` denials were strictly inside TWRP `u:r:recovery:s0`). |
| Userdata Encryption | `ro.crypto.state=encrypted`, `ro.crypto.type=file`, `ro.crypto.volume.filenames_mode=aes-256-cts` | FBE fully active (`dumpsys diskstats`: `File-based Encryption: true`). |
| Build Properties | `user/release-keys`, `ro.debuggable=0`, `ro.secure=1`, `ro.adb.secure=1`, security patch `2022-07-05` | Clean production release-keys properties; no `test-keys` prop leakage on system/vendor build.prop. |
| Persistent TWRP Mechanism | `/vendor/bin/install-recovery.sh` -> `exit 0` (`ro.boot` recovery persists in `recovery` partition) | `VERIFIED` non-root persistence without kernel or SELinux weakening (`logs/flash-trim-20261212/AUDIT.md`). |
| TEE / Hardware Security | `tee-1-1` (`Trustonic`), `gatekeeperd`, `keystore`, `hal_cryptoeng_oppo`, `mtk_secure_element_hal_service`, `fido`/`soter` running | Active. **Keymaster Attestation Gap (`OBSERVED`):** `TlcTeeKeyMaster` logs `Error: Cannot open file: /mnt/vendor/persist/attest_keybox.so` on `TEE_AttestKey`. |

---

## 2. Sensitive / Banking App & Play Integrity Risk Assessment

> [!WARNING]
> **Compliance Rule Check:** Booting cleanly, passing SafetyNet Basic in stock-like environments, or hiding root does NOT guarantee banking/sensitive app compatibility. Under current constraints (no Magisk/root, no Play Integrity spoofing modules), sensitive app compatibility is governed strictly by unmodified hardware/boot signals visible to Android APIs and TEE.

### Signals Exposed to Banking, Fintech, Enterprise & DRM Apps (`OBSERVED` / `HYPOTHESIS`)
1. **Verified Boot `orange` & Unlocked Bootloader (`OBSERVED`):**
   - Apps / Play Integrity checking `KeyStore` hardware key attestation (`X.509` extension `verifiedBootState=UNLOCKED` / `orange`) or `ro.boot.flash.locked=0` / `ro.boot.verifiedbootstate=orange` can directly detect an unlocked bootloader (`MEETS_DEVICE_INTEGRITY` / `MEETS_STRONG_INTEGRITY` will typically fail on Play Integrity v2 / Android 11 Keymaster attestation when bootloader is unlocked and stock vbmeta root-of-trust key is replaced).
   - **Impact:** Strict Indonesian mobile banking apps (e.g., apps enforcing Play Integrity `DEVICE` or `STRONG`, or querying TEE KeyAttestation directly) may refuse login or flag "device security compromised", **even with zero root/Magisk installed**.
2. **`TlcTeeKeyMaster` Missing `attest_keybox.so` (`OBSERVED`):**
   - `TlcTeeKeyMaster: Error: Cannot open file: /mnt/vendor/persist/attest_keybox.so` means `TEE_AttestKey` hardware attestation is impaired or unprovisioned on this unit's `persist` partition, further causing Keymaster hardware attestation challenges to fail or fall back (`UNKNOWN` exact banking app verdicts without testing each target app individually).
3. **Positive Baseline Signals Preserved (`VERIFIED`):**
   - No `su` binary, no Magisk app/zygisk mounts, no Xposed/LSPosed hooks, no `ro.debuggable=1`, no `test-keys` in `ro.build.tags`, SELinux `Enforcing`, `dm-verity` `enforcing`, FBE `encrypted`. Apps performing **only** root-binary/Magisk-mount/SELinux checks (without requiring locked bootloader or Strong Integrity) retain the best possible compatibility achievable without re-locking or proprietary keys.
4. **Widevine / Media DRM (`HYPOTHESIS` / `UNKNOWN`):**
   - `drm`, `mediadrm`, `hal_cryptoeng_oppo` are running (`OBSERVED`), but exact Widevine `L1` vs `L3` provisioning status (`DRM Info`) was **not queried** yet (`UNKNOWN` until verified directly).

---

## 3. Compatibility Recommendations (`RECOMMENDATION`)
1. **SC-01 (`RECOMMENDATION`):** Verify DRM level (`Widevine L1/L3`) and Play Integrity verdict tier (`BASIC` vs `DEVICE` vs `STRONG`) using read-only verification tools (Play Store Integrity checker / target user apps) — **never** falsify results from boot status alone.
2. **SC-02 (`RECOMMENDATION`):** Keep **Zero Root / Zero Zygisk / Zero Prop Spoofing** in firmware design; ensure `adbd` USB debugging stays disabled by end-user when running strict banking apps that scan `Settings.Global.ADB_ENABLED=1` or `development_settings_enabled=1`.
3. **SC-03 (`RECOMMENDATION`):** Audit `/mnt/vendor/persist/attest_keybox.so` read-only in TWRP/backup archive (`backup/` folder if any exists) to determine whether stock `persist` lacked `attest_keybox.so` from factory or experienced erasure/permission mismatch (`SELinux` context on `/mnt/vendor/persist`), without modifying `/mnt/vendor/persist` blindly.
4. **SC-04 (`DO NOT DO`):** Do NOT attempt to re-lock bootloader (`fastboot flashing lock`) while running modified `super` signed with non-OEM `testkey_rsa4096` — on MediaTek AVB, locking with non-OEM keys or modified `recovery` (TWRP) bricks boot verification immediately.
