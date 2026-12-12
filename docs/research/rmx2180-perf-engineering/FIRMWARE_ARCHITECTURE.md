# RMX2180 Firmware Architecture & Partition Topology

- **Baseline Firmware:** `RMX2180_11_C.13` (`RP1A.200720.011`, Android 11, VNDK 30, First API Level 29, Treble enabled)
- **Active Test Build:** Stock-derived trimmed v3 (offline hardened `1833` build created at `firmware/release-trim-20261212-1833/`, not yet flashed to live device).

---

## 1. Dynamic (`super`) & Boot Partition Layout

### 1.1 Boot Image (`boot.img`, 32 MiB = 33,554,432 B)
`OBSERVED` via unpack of `boot.img` and pure-Python `newc` CPIO inspection of `ramdisk.cpio`:
- Components: `kernel` (`37,562,880 B` uncompressed ARM64 Image), `dtb` (`140,627 B`), `ramdisk.cpio` (`2,048,768 B`, 15 entries).
- First-stage ramdisk entries: `init` (`2,030,856 B`), `avb/{q,r,s}-gsi.avbpubkey`, `fstab.mt6765` (`system`, `vendor`, `product`, `/metadata`), `oplus.fstab` (mounts `odm` and all `my_*` logical partitions with `avb_keys=/vendor/etc/oplus_avb.pubkey`), and `system/etc/recovery.fstab`.
- **Kernel Config Highlights (`/proc/config.gz`):**
  - `CONFIG_DM_VERITY=y`, `CONFIG_DM_VERITY_AVB=y`, `CONFIG_DM_VERITY_FEC=y`
  - `CONFIG_SECURITY_SELINUX=y`, `# CONFIG_SECURITY_SELINUX_DISABLE is not set`, `# CONFIG_SECURITY_SELINUX_DEVELOP is not set` (enforcing cannot be disabled at runtime)
  - `CONFIG_ZRAM=y`, `CONFIG_ZSMALLOC=y`, `CONFIG_CRYPTO_LZ4=y`, `CONFIG_CRYPTO_LZ4_ASM=y`, `CONFIG_CRYPTO_ZSTD=y`, `# CONFIG_ZRAM_WRITEBACK is not set`
  - `CONFIG_PSI=y`, `CONFIG_SCHED_WALT=y`, `CONFIG_SCHED_TUNE=y`, `CONFIG_MTK_SCHED_EXTENSION=y`, `CONFIG_MTK_FPSGO_V3=y`, `CONFIG_SPECULATIVE_PAGE_FAULT=y`
  - `# CONFIG_CPU_FREQ_STAT is not set`, `# CONFIG_F2FS_FS is not set`, `# CONFIG_IOSCHED_BFQ is not set`, `CONFIG_DEFAULT_IOSCHED="cfq"`, `CONFIG_MQ_IOSCHED_KYBER=y`, `CONFIG_MQ_IOSCHED_DEADLINE=y`.

### 1.2 Logical Partitions Inside `super`
`OBSERVED` via live `/proc/mounts` and `build_trimmed_firmware.sh` `lpdump`:
- Core AOSP/MTK (`dm-13`..`dm-16`, `ext4 ro,relatime,noasync_discard`): `/`, `/vendor`, `/product`, `/odm`.
- OPLUS Overlay Partitions (`dm-17`..`dm-25`, mounted both at `/mnt/vendor/my_*` and bind/symlinked at `/my_*`, `ext4 ro`): `my_product`, `my_engineering`, `my_company`, `my_carrier`, `my_region`, `my_heytap`, `my_stock`, `my_preload`, `my_manifest`.
- Writable Partitions: `/data` (FBE `aes-256-cts`, `ext4`), `/metadata` (`md_udc`, `ext4 rw`), `/mnt/vendor/opporeserve` (`opporeserve2`, `ext4 rw`).

---

## 2. AVB / dm-verity Signing Chain

`OBSERVED` from `scripts/build_trimmed_firmware.sh` and live `getprop`:
- **Stock immutable chains:** `boot`, `dtbo`, `vbmeta_vendor`, and `vbmeta_system` retain stock OEM signatures; `my_heytap`, `my_preload`, `my_region`, `my_stock`, `my_product`, `odm`, `product`, `vendor` use OPLUS/AVB chains (`oplus.fstab` specifies `avb_keys=/vendor/etc/oplus_avb.pubkey`).
- **Regenerated chains in trimmed build:** `build_trimmed_firmware.sh` erases old footers on `system`/`product`/`vendor`, adds hashtrees (`--do_not_generate_fec` on `system`/`product` to fit size limits), signs `vbmeta` with `testkey_rsa4096.pem` using chained descriptors for `vbmeta_system` and `vbmeta_vendor`, and disables verification flags ONLY as required where custom vbmeta chains differ — while keeping `ro.boot.veritymode=enforcing` active (`OBSERVED` on live device).
- **Persistent TWRP mechanism (`VERIFIED`):** `logs/flash-trim-20261212/AUDIT.md` documents that `/vendor/bin/install-recovery.sh` is neutralized (`exit 0`) in vendor image so stock `vendor_flash_recovery` does not overwrite TWRP in `recovery` on boot.

---

## 3. Proprietary Performance, Power & Thermal Daemons

`OBSERVED` across `getprop` (`init.svc.*`), `/system/system_ext/etc/init/`, and `/vendor/etc/init/hw/`:

| Daemon / Component | Binary / Prop Trigger | Role in RMX2180 Architecture |
|---|---|---|
| **HANS** (`/system_ext/bin/hans`) | `persist.vendor.enable.hans=true` (`running`) | OPLUS app freezer via `/dev/freezer` & `/dev/cpuctl/bg`; freezes background apps aggressively when cached/screen-off. |
| **Athena** (`com.coloros.athena`) | System app (`running`) | ColorOS RAM cleaner, ZRAM memory compaction alarm (`REQUEST_MEMORY_COMPRESS`), process reclaim/kill coordinator. |
| **DuraSpeed** | `persist.vendor.duraspeed.support=1`, `app.on=1` | MediaTek background app suppression & `/proc/cpu_loading/*` monitor; overlaps functionally with HANS + AOSP AppStandby. |
| **Oiface** (`/system_ext/bin/oiface`) | `persist.sys.oiface.enable=2`, `hardcoder=oiface` (`running`) | Game/UI boost daemon controlling `/dev/stune/top-app/schedtune.boost` and `/dev/cpuctl/top-app/cpu.uclamp.min`. |
| **Horae** (`/system_ext/bin/horae`) | `persist.sys.horae.enable=1` (`running`) | OPLUS shell-temperature thermal arbiter (`horae_MT6765.conf`); drives `sys_thermal_control_config.xml` gears (CPU, GPU, brightness, charge, modem, camera). |
| **MTK PowerHAL + FPSGO** | `power-hal-1-0`, `mtkpower@1.0`, `fpsgo.ko` (`running`) | Boosts `CLUSTER_0`/`CLUSTER_1` mins to `3.0 GHz` (capped to max OPP), DDR OPP `0`, `TA uclamp=100` on `LAUNCH` / `ACT_SWITCH` / `PACK_SWITCH` / `PROCESS_CREATE` (`powerscntbl.xml`). |
| **MTK Thermal Daemons** | `thermal`, `thermald`, `thermalloadalgod`, `thermal_mnt_hal_service` (`running`) | Reads `/vendor/etc/.tp/thermal.conf` (obfuscated `.mtc`/MTK format) and `.thermal_policy_{00,03,05,08}`. Note `sys.thermal.enable=false` is an OPLUS prop, while native MTK thermal daemons & `horae` are both active. |
| **ORMS** (`orms-hal-1-0`) | `running` | OPLUS Resource Management Service HAL coordinating app/scene resource requests. |
| **OplusTheia / OppoPowerMonitor** | `oppo_theias`, `com.oppo.oppopowermonitor` (`running`) | Fault/hang telemetry (`theia_socket`) and screen-off drain / ambient temp polling (`update_ambient_temperature`, alarms). |
| **AEE / Loggers** | `aee_aed`, `aee_aed64`, `mobile_log_d`, `connsyslogger`, `criticallog`, `common_dcs` (`running`) | MTK Exception Engine + connectivity loggers + OPLUS DCS daemons running continuously in background. |
| **iorapd** (`/system/bin/iorapd`) | `ro.iorapd.enable=false` (`stopped`) | Intentionally disabled by stock firmware (`stopped`). |

### Key Architectural Overlap Finding (`OBSERVED` / `HYPOTHESIS`)
- **Stacked Process Killers / Freezers:** RMX2180 runs **four** overlapping memory/background managers simultaneously: kernel PSI-driven **LMKD**, MediaTek **DuraSpeed** (`cpu_loading` + background killer), OPLUS **HANS** (`/dev/freezer` freezer), and ColorOS **Athena** (`com.coloros.athena` + `REQUEST_MEMORY_COMPRESS`).
- **Dual Thermal Stack:** MediaTek `thermald` + `thermalloadalgod` (kernel TZ + PPM) runs beneath OPLUS `horae` + `sys_high_temp_protect_realme_206A6.xml`.
- **Framework vs Partition Trim Dependency:** Some framework classes inside `/system/framework/oplus-services.jar`, `services.jar`, and `oppo-wifi-service.jar` make direct Binder/File/Context calls assuming OEM telemetry (`DCS`/`OpenID`), Qualcomm-only HALs (`IRpmh`), or stock `f2fs` mounts exist (`OBSERVED` in `dropbox` and `logcat`), requiring surgical bytecode guards rather than blind package deletion.
