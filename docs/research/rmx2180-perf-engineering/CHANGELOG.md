# RMX2180 Performance Engineering Audit Changelog

All dates strictly follow workspace/device timestamps recorded in tool outputs.

## [Final Clean Release v3.3 — Build Script Hardened] - 2026-12-12 (20:30)
### Fixed in `scripts/build_trimmed_firmware.sh`
- Switched all SELinux label capture and verification from `debugfs ea_list` to `debugfs ea_get <path> security.selinux` with fail-fast assertions (fixes silent truncation bug where `ea_list` omitted values `>= 43` bytes and previously dropped `swap_enable.sh` from `vendor_swap_enable_shell_exec` to generic `vendor_file`).
- Restored exact stock SELinux xattr (`u:object_r:vendor_install_recovery_exec:s0`), `mode 0750`, `uid 0`, `gid 0` on `/vendor/bin/install-recovery.sh` (previously unlabeled `0755`).
- Converted unpacked raw partition inputs with `img2simg` before passing `--image` to `lpmake`, eliminating all `13x Invalid sparse file format at header magic` diagnostics.
- Set disk-backed `export TMPDIR="$WORK/tmp"` (preventing `libsparse` temp writes from exhausting the `2.0G` `/tmp` `tmpfs`) and deleted `$WORK/super_stock.img` immediately after `lpunpack`.
- Extended final `e2fsck -fn` check to all `13` partitions in `super`.
- Rebuilt & verified `firmware/release-trim-20261212-2030/` (`task-575`, exit `0`, zero errors/warnings); updated `scripts/flash_trim.ps1` default `$ReleaseDir` to `release-trim-20261212-2030`.

### Verified On-Device Post-Flash (`SWYHEY99CQTS95N7`, `release-trim-20261212-2030`, `21:37–21:42 WIB`)
- Verified clean boot (`ro.boot.vbmeta.digest=dee10902...`, `veritymode=enforcing`, `getenforce=Enforcing`, `verifiedbootstate=orange`, `flash.locked=0`).
- `dumpsys dropbox` on `21:37` boot contains **ONLY `SYSTEM_BOOT` and `SYSTEM_AUDIT`** (`0` AVC denials, **`0` `system_server_wtf`**, **`0` `system_app_wtf`**, **`0` `system_app_anr`**, **`0` `crash`/`tombstone`**).
- Verified `persist.vendor.duraspeed.support=0`, `persist.vendor.duraspeed.app.on=0`, `NO_DURASPEED_SERVICE`, `NO_DURASPEED_ALARM`; `init.svc.swap_enable_init=stopped` and `init.svc.vendor_flash_recovery=stopped` with preserved `vendor_swap_enable_shell_exec` & `vendor_install_recovery_exec` SELinux labels (`0` AVC).
- Verified `workingset_refault=0`, `pswpin=0`, `pswpout=0`, `oom_kill=0`, `MemAvailable=2,107,396 kB`, `SwapTotal=2,621,436 kB`, Wi-Fi `ConnectedState`, `adx.ads.oppomobile.com -> 127.0.0.1`, `camerahalserver` (`8` camera devices), `214` packages (`WhatsApp`, `Camera`, `Play Store`, `GMS`, `Chrome`). Note `SIM` slots still `ABSENT` during lab dump.

## [Final Tonight Release v3.2] - 2026-12-12 (20:08)
### Added / Fixed
- `scripts/patch_framework_dex.py` (`oppo-wifi-service.jar`): Added premature `getSystemService("connectivity")` guard to `OplusWifiAssistantStateTraker.<init>` (`0x165..0x16F`), closing the last remaining `1x` boot `system_server_wtf` seen in live `1902` verification.
- `scripts/build_trimmed_firmware.sh` (`vendor.img`):
  - Calibrated ZRAM reclaim consistently to `vm.swappiness=80`, `vm.direct_swappiness=40` in `/vendor/bin/swap_enable.sh` + `/vendor/etc/init/hw/init.mt6765.rc` (better retention for Google Maps, WhatsApp, and ride-hailing apps on 4 GB RAM).
  - Disabled redundant MediaTek DuraSpeed background killer (`persist.vendor.duraspeed.support=0`, `persist.vendor.duraspeed.app.on=0` in `/vendor/build.prop`, verified safe via `AmsExtImpl` null guards in `mediatek-services.jar`), preventing `duraspeed.jar` load and preventing dual process-killing alongside ColorOS `HANS` + `LMKD`.
- Rebuilt & verified `firmware/release-trim-20261212-2008/` (`task-510`, exit 0: geometry identical, AVB chains valid, `e2fsck -fn` clean, `sha256sum -c` OK).
- Updated `scripts/flash_trim.ps1` default `$ReleaseDir` to `release-trim-20261212-2008`.

## [Release Candidate v3.1 & Phase 0–7 Documentation] - 2026-12-12 (19:12)
### Added
- Completed remaining Phase 4, Phase 6, and Phase 7 blueprint deliverables in `docs/research/rmx2180-perf-engineering/`:
  - `POWER_OPTIMIZATION_ANALYSIS.md`: Separated P0 safe fixes from deferred Phase 4 Doze/Athena/PowerHAL experiments pending unplugged 8h baseline.
  - `RUNTIME_RELIABILITY.md`: Documented ART/HWUI/SurfaceFlinger/Launcher frame-pacing decomposition and daily-driver reliability risk gates.
  - `OPTIMIZED_RELEASE_PLAN.md`: Complete release manifest, SHA256 checksums, AVB/`e2fsck` verification proof, post-flash smoke checklist, banking risk warning, rollback plan, and GO/Deferred decision matrix.
- Updated `PERFORMANCE_BASELINE.md` with strict non-pooled comparison against `logs/deep-audit-trimmed-20261212/AUDIT.md` (`super 0050`), `PACKAGE_SERVICE_MATRIX.md` with safe reversible `pm` commands, `MEMORY_ZRAM_ANALYSIS.md` with `feature_com.coloros.athena.xml` `memoryguard` thresholds (`1300-1400 MB`), and `CRASH_ANR_REGISTER.md` with `CAR-13` remediation.

### Changed (Offline Build `firmware/release-trim-20261212-1902/`)
- Extended `scripts/patch_framework_dex.py` (`services.jar::classes2.dex`): Added null-window guard inside `Session.setWallpaperZoomOut(IBinder, float)` (absorbing +4B in `CommonDcsUploader.sendToUploadTest()V`), eliminating `WindowManager: Requested window null does not exist` (`CAR-13`) at root cause.
- Extended `scripts/build_trimmed_firmware.sh` (`vendor.img` via `debugfs` preserving SELinux xattrs, `uid`, `gid`, and `mode`):
  - Unified `/vendor/bin/swap_enable.sh` `vm.swappiness=100` to eliminate the `100` vs `160` init race conservatively.
  - Corrected `vendor/etc/init/hw/init.mt6765.rc` `scaling_governor` from nonexistent `"schedplus"` (verified `0` hits in kernel binary) to `"schedutil"`.
  - Extended post-boot `read_ahead_kb 128` from `dm-0..dm-5` across `dm-6..dm-25` (covering `super` dynamic slices `dm-13..dm-25`).
- Rebuilt & verified `firmware/release-trim-20261212-1902/` (`task-400`, exit 0: geometry identical, AVB `vbmeta_system`/`vbmeta_vendor`/`boot`/top `vbmeta` valid, `e2fsck -fn` clean).
- Updated `scripts/flash_trim.ps1` default `$ReleaseDir` to `release-trim-20261212-1902`.

### Verified On-Device Post-Flash (`SWYHEY99CQTS95N7`, `19:52–20:02 WIB`)
- Flashed `release-trim-20261212-1902` cleanly via TWRP `fastbootd`; booted to `sys.boot_completed=1` (`ro.boot.vbmeta.digest=40c8e59d...`, `veritymode=enforcing`, `getenforce=Enforcing`).
- Verified **0 new ANRs** in `/data/anr` (`CalendarReceiver` ran cleanly without `SecurityException` or WakeLock leak), **0 `OpenID`/`UserspaceRebootLogger`/`keyguard`/`WindowManager setWallpaperZoomOut` WTFs**, **0 `OppoStorageManagerFeature` `/sys/fs/f2fs` errors**, **0 fatal/SIGSEGV/tombstone crashes**, ZRAM active (`~234 MB` in swap), `adx.ads.oppomobile.com` resolving to `127.0.0.1` via baked `/system/etc/hosts`, all core services (`hans`, `oiface`, `horae`, `lmkd`, `camerahalserver`, `audioserver`, `tee-1-1`, `keystore`, `gatekeeperd`) `running`, Wi-Fi connected, `214` packages (`WhatsApp`, `Camera`, `Play Store`, `GMS`, `Chrome`) intact. Note `1` remaining benign boot `system_server_wtf` from `OplusWifiAssistantStateTraker.<init>:675` (without `2` suffix) and SIM slots currently `ABSENT,ABSENT` (`gsm.sim.state`) during lab check.

## [Audit Baseline v1] - 2026-12-12
### Added
- Created dedicated research directory `docs/research/rmx2180-perf-engineering/` with all 11 baseline engineering deliverables:
  - `DEVICE_PROFILE.md`: Verified MT6765G inverted CPU cluster topology (`cpu0..3` = `900–2301 MHz`, `cpu4..7` = `400–1800 MHz`), PowerVR GE8320, 720x1600 native panel vs `[1080,2400]` compatibility property, 6000 mAh battery, `ext4`-only storage (no `f2fs`), Trustonic TEE, and `uid=2000` sysfs visibility boundaries.
  - `FIRMWARE_ARCHITECTURE.md`: Mapped `boot.img` (`ramdisk.cpio`, `fstab.mt6765`, `oplus.fstab`), `super` dynamic logical partitions (`dm-13..25`), AVB/dm-verity chain, persistent TWRP mechanism (`/vendor/bin/install-recovery.sh`), and overlapping MTK/OPLUS daemons (`hans`, `duraspeed`, `athena`, `oiface`, `horae`, `thermald`, `orms`).
  - `PERFORMANCE_BASELINE.md`: Documented CPU caps (`1814/1579 MHz`), diagnosed false-positive `Load: 16.95` baseline caused by 17 permanent MTK `D`-state kernel kthreads, quantified `com.oppo.launcher` `60.00%` CPU/UI-thread jank (`GPU p95 = 8 ms`), and recorded eMMC `read_ahead_kb` behavior.
  - `POWER_BASELINE.md`: Captured `power_profile.xml` current model (`228 mA` peak per C0 core), identified `android.system.suspend` SELinux denial hiding kernel wakelocks, `Wakeup 177:SPM:191:CCIF_AP_DATA`, `exsystemservice` / `athena` / `GMS` wake-alarms, 46+ Doze-whitelisted user apps, `horae` / `sys_high_temp_protect` thresholds, and documented the USB-attached capture gap (`5s 885ms` on battery).
  - `MEMORY_ZRAM_ANALYSIS.md`: Captured live `MemTotal: 3,894,856 kB`, `ZRAM 55,424K phys / 186,596K swap (3.37x)`, `87,143 pswpout` / `36,171 workingset_refault` / `52,616 pgmajfault` with `oom_kill=0`, and uncovered the `init.mt6765.rc` (`100`) vs `swap_enable.sh` (`160`) swappiness race condition.
  - `PACKAGE_SERVICE_MATRIX.md`: Inventoried 214 active + 1 disabled packages across all partitions, mapped `-800`/`-700` persistent services (`ses.entitlement.o2`, `dirac`, `exsystemservice`, `persist.system`), and logged 5 missing-provider/resolver lookup errors caused by trim v3.
  - `KERNEL_TUNING_MATRIX.md`: Audited `/proc/config.gz`, `init.mt6765.rc`, `powerscntbl.xml`, and defined 10-field tuning specs `KTM-01`..`KTM-04` (`swappiness` race/reclaim tuning, `schedplus`/`schedutil` audit, `dm-6..25` `read_ahead_kb`, deferred PowerHAL tuning).
  - `CRASH_ANR_REGISTER.md`: Cataloged all 18 crash/ANR/WTF/error signatures (`CAR-01`..`CAR-18`), distinguishing active bugs (`CalendarProvider` boot ANR, `SystemServiceRegistry` / `UserspaceRebootLogger` / `OpenID` WTFs, `/sys/fs/f2fs` error — patched offline in `1833`) from post-trim provider misses (`CAR-06`), hardware keybox gap (`CAR-08`), manual `scrcpy` tombstones (`CAR-17`), and TWRP-only recovery AVC audits (`CAR-18`).
  - `SECURITY_COMPATIBILITY.md`: Documented unlocked/orange AVB + enforcing `dm-verity` + SELinux `Enforcing` + FBE `aes-256-cts` + `TlcTeeKeyMaster` `/mnt/vendor/persist/attest_keybox.so` failure and realistic banking/Play Integrity implications.
  - `OPTIMIZATION_ROADMAP.md`: Structured P0–P3 roadmap (`OPT-01`..`OPT-10`) with complete 10-field specifications for every proposed change.

### Status Constraints
- **Live device NOT modified** during this audit (`SWYHEY99CQTS95N7` remains untouched on pre-1833 trimmed v3).
- Prior offline build `firmware/release-trim-20261212-1833/` remains staged on disk, un-flashed pending explicit user approval.
