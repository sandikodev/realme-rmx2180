# RMX2180 Kernel, Sysctl & Property Tuning Matrix

- **Scope:** Evaluation of existing kernel build flags (`/proc/config.gz`), `init.mt6765.rc` / `swap_enable.sh` tunables, MTK `powercontable.xml` / `powerscntbl.xml` boosts, and proposed candidate tunings (all strictly respecting SELinux `Enforcing`, `dm-verity` `enforcing`, thermal limits, and non-root deployment).

---

## 1. Current Kernel & Sysctl Baseline (`OBSERVED`)

| Subsystem | Parameter / Path | Observed Value / Source | Assessment |
|---|---|---|---|
| **Scheduler / EAS** | `/sys/devices/system/cpu/eas/enable` | `2` (`init.mt6765.rc` EAS+ hybrid) | Optimal for MTK WALT + EAS; keep enabled. |
| **Scheduler Cost** | `/proc/sys/kernel/sched_migration_cost_ns` | `200000` (0.2 ms) | Fast task migration across clusters; reasonable for 2x4 A53. |
| **CPU Governor** | `policy0`/`policy4` `scaling_governor` | `init.mt6765.rc` wrote nonexistent `"schedplus"` (`kernel` binary count=`0`), falling back to `CONFIG_CPU_FREQ_DEFAULT_GOV_SCHEDUTIL=y` (`schedutil` count=`6`) | **Fixed offline (`build_trimmed_firmware.sh`):** Updated `init.mt6765.rc` `"schedplus"` -> `"schedutil"` so init writes cleanly without `EINVAL`. |
| **CPU Freq Capping** | `cpu0..3` `scaling_max_freq` / `cpu4..7` | `1814 MHz` (hw `2301`) / `1579 MHz` (hw `1800`) | Active idle/PPM/thermal cap; investigate cause before changing. |
| **CPU Freq Stats** | `CONFIG_CPU_FREQ_STAT` | **Unset** -> `KernelCpuSpeedReader` logs 22 `ENOENT` errors | Minor log noise + disables per-freq `batterystats` breakdown; requires kernel recompile (out of scope for stock boot) or framework log suppression. |
| **ZRAM Algorithm** | `/sys/block/zram0/comp_algorithm` | `lz4_asm` (`swap_enable.sh`), `use_dedup=1`, `2.5 GiB` | Low CPU latency on Cortex-A53 (`3.37x` observed ratio). |
| **ZRAM Swappiness** | `/proc/sys/vm/swappiness` & `direct_swappiness` | **Was Race:** `init.mt6765.rc` (`100`) vs `swap_enable.sh` (`160`) + `direct_swappiness=60` | **Fixed offline (`build_trimmed_firmware.sh`):** Aligned `swap_enable.sh` deterministically to **`100`** (eliminating race & `160` over-swap conservatively); Phase 3 `80`/`40` A/B test queued in `OPT-03`. |
| **Page Cluster** | `/proc/sys/vm/page-cluster` | `0` (`swap_enable.sh` & `init.ago.rc`) | Optimal (1 page = 4 KB per swap fault; zero wasted read-ahead on compressed ZRAM). |
| **Dirty Writeback** | `/proc/sys/vm/dirty_writeback_centisecs` | `300` (3.0 s) | Frequent eMMC writeback wakeup; conservative for crash safety, slight flash/wake cost. |
| **Extra Free Kbytes** | `sys.sysctl.extra_free_kbytes` | `40500` (~40 MB) | Healthy headroom for atomic allocations/camera buffers. |
| **Block Queue (eMMC)** | `mmcblk0` & `dm-0..25` `read_ahead_kb` / `nr_requests` | Boot `2048` / `256` -> Post-boot `128` / `128`; `CONFIG_DEFAULT_IOSCHED="cfq"` | **Fixed offline (`build_trimmed_firmware.sh`):** Extended `read_ahead_kb=128` write from `dm-0..5` to **`dm-6..25`** covering `super` logical slices (`dm-13..25`). |
| **LMKD** | `ro.lmk.psi_complete_stall_ms`, `swap_free_low_percentage`, `downgrade_pressure` | `70` ms, `20%`, `60%`; `per_app_memcg=false` | Reasonable stock thresholds (`oom_kill=0` so far). |
| **MTK PowerHAL Boost** | `powerscntbl.xml` (`LAUNCH`, `ACT_SWITCH`, `PACK_SWITCH`) | Cluster0/1 `min=3000000`, `DRAM_OPP=0`, `TA uclamp=100` | Very aggressive short burst to max clock + DRAM max OPP on every UI switch (`228 mA` per C0 core!). |
| **Async Suspend** | `/sys/power/pm_async`, `pm_freeze_timeout` | `0`, `2000` ms | Synchronous device suspend (`0`) avoids race conditions at slight resume latency cost; keep `0` unless verified. |
| **I/O Prefetch (`iorapd`)** | `ro.iorapd.enable` | `false` (`stopped`) | Keeps RAM clean on 4 GB tier; keep `false`. |

---

## 2. Detailed Proposed Tuning Matrix (10-Field Change Specification)

### KTM-01: Resolve `vm.swappiness` Init Race & Tune Reclaim Pressure (`RECOMMENDATION`)
1. **Problem:** High ZRAM swap turnover (`87,143 pswpout`, `35,252 pswpin`, `36,171 workingset_refault`, `52,616 pgmajfault` in 45 min) and nondeterministic `swappiness` (`100` vs `160`) while `58.7%` RAM (`2.29 GB`) is still available.
2. **Evidence & Reproducible Baseline:** `OBSERVED` in `vendor_hw_init.mt6765.rc` L155/L163 (`start swap_enable_init` racing `write /proc/sys/vm/swappiness 100`), `vendor_swap_enable.sh` (`echo 160 > swappiness`, `echo 60 > direct_swappiness`), and `/proc/vmstat` baseline counts after 45 min uptime.
3. **Root Cause Hypothesis:** `swappiness=160` (`direct_swappiness=60`) skews kswapd/direct-reclaim heavily toward swapping anonymous app heap into ZRAM even when clean file cache could be dropped cheaply, forcing frequent LZ4 decompression faults on app/UI resume.
4. **Exact Component & Configuration:** `/vendor/bin/swap_enable.sh` and `/vendor/etc/init/hw/init.mt6765.rc` L163 (`vm.swappiness` -> unified single writer `80`, `vm.direct_swappiness` -> `40`, keeping `page-cluster=0` and `lz4_asm`).
5. **Expected Benefits:** Lower ZRAM swap-in CPU stalls, fewer major faults on Launcher/SystemUI/keyboard resume, lower `Slow UI thread` spikes.
6. **Possible Regressions:** Slightly lower cached background app count if file cache is preferred over anon swap on long multi-app sessions.
7. **Dependencies & Compatibility:** Zero HAL/API dependency; preserves AVB/dm-verity when re-signed cleanly inside `vendor.img`.
8. **Rollback Method:** Restore stock `swappiness=160`, `direct_swappiness=60` in `swap_enable.sh` and `100` in `init.mt6765.rc`, rebuild/reflash `super` / `vendor`.
9. **Test Procedure:** Boot clean, run standardized 10-app switching loop (Chrome, YouTube, Maps, Camera, WhatsApp, Gmail, Play Store, Settings, Gallery, Clock) x3 cycles; record `/proc/vmstat` (`pswpin`, `pswpout`, `workingset_refault`, `oom_kill`), `dumpsys meminfo`, and `am start -W` warm/cold latencies.
10. **Pass/Fail Criteria:** Pass if >=25% reduction in `workingset_refault` & `pswpin`, `oom_kill == 0`, camera burst opens cleanly without killing foreground/launcher, and no app launch latency regression.

### KTM-02: Verify & Harmonize `cpufreq` Governor Setup (`init.mt6765.rc`) (`RECOMMENDATION`)
1. **Problem:** `init.mt6765.rc` L1020–1021 writes `"schedplus"` to `policy0/4` `scaling_governor`, yet `scaling_available_governors` only advertises `conservative powersave performance schedutil` (current live value `UNKNOWN` to `uid=2000`).
2. **Evidence & Reproducible Baseline:** `OBSERVED` in `cpu_sched_therm.txt` (`scaling_available_governors=conservative powersave performance schedutil`) vs `vendor_hw_init.mt6765.rc` (`"schedplus"`).
3. **Root Cause Hypothesis:** On kernel `4.19.127+`, either MTK aliased/renamed `schedplus` to `schedutil` in mainline migration or the `init` write fails with `EINVAL`, potentially leaving the kernel boot default governor active instead of EAS `schedutil`.
4. **Exact Component & Configuration:** `/vendor/etc/init/hw/init.mt6765.rc` L1020–1021 (`scaling_governor`) — audit via `dmesg` / `init` error inspection first (`UNKNOWN` today) before touching; if rejected, explicitly set `"schedutil"`.
5. **Expected Benefits:** Guarantees EAS-coupled `schedutil` frequency selection runs as intended rather than falling back to a boot default governor.
6. **Possible Regressions:** None if `schedutil` is already active; behavior shift if kernel was inadvertently stuck on `interactive` or `conservative`.
7. **Dependencies & Compatibility:** Coupled with `/sys/devices/system/cpu/eas/enable=2` and MTK `fpsgo.ko`.
8. **Rollback Method:** Revert `init.mt6765.rc` L1020–1021 to `"schedplus"`.
9. **Test Procedure:** Inspect boot `dmesg` via TWRP/recovery (with user approval) or kernel log for `write .../scaling_governor` errors; compare governor frequencies under idle vs scrolling load.
10. **Pass/Fail Criteria:** Pass if active governor on both `policy0` and `policy4` is confirmed `schedutil`, zero `init` write errors, and UI jank improves or stays equal with equal/lower idle residency at higher OPPs.

### KTM-03: Reset Post-Boot `read_ahead_kb=128` on All Logical `dm-6..25` Devices (`RECOMMENDATION`)
1. **Problem:** `init.mt6765.rc` drops `read_ahead_kb` from `2048` to `128` on `mmcblk0` and `dm-0..dm-5` at `boot_completed`, omitting `dm-6..dm-25` (`super` houses `system`, `vendor`, `product`, `odm`, `my_*` on `dm-13..dm-25`).
2. **Evidence & Reproducible Baseline:** `OBSERVED` in `/proc/mounts` (`dm-13`..`dm-25` host all active read-only partitions) and `vendor_hw_init.mt6765.rc` L993–1000 (only covers `dm-0..dm-5`). Note live `read_ahead_kb` on `dm-13..dm-25` is `UNKNOWN` without sysfs read access.
3. **Root Cause Hypothesis:** Stock MTK `init.mt6765.rc` pre-dated OPLUS `super` dynamic partition count (`9` `my_*` slices pushing `dm-*` up to `dm-25`), possibly leaving `read_ahead_kb=2048` on `/system`/`/vendor`/`/my_*` eMMC blocks, increasing read amplification on random APK/DEX reads under RAM pressure.
4. **Exact Component & Configuration:** `/vendor/etc/init/hw/init.mt6765.rc` `on property:sys.boot_completed=1` block (extend `dm-0..dm-5` cleanup to cover `dm-6..dm-25` if verified `>128`).
5. **Expected Benefits:** Lower eMMC page-cache thrashing and lower random-read tail latency during cold app/service start.
6. **Possible Regressions:** Slightly lower sequential read throughput if large sequential reads occur on `ro` images (negligible on APK/shared-lib execution).
7. **Dependencies & Compatibility:** Safe on `ext4` read-only dm-verity partitions; no effect on dm-verity FEC/hashes.
8. **Rollback Method:** Remove `dm-6..dm-25` writes from `init.mt6765.rc`.
9. **Test Procedure:** Verify current `read_ahead_kb` across `dm-*` in TWRP/root-free diagnostic or boot trace, apply `128` consistently, and benchmark `am start -W` cold launch across 5 apps.
10. **Pass/Fail Criteria:** Pass if cold launch latency improves or holds within +/-3% and `/proc/vmstat` shows no extra page faults or I/O wait stalls.

### KTM-04: Evaluate PowerHAL `powerscntbl.xml` Excessive Max-Clock Boost (`HYPOTHESIS` / Deferred `RECOMMENDATION`)
1. **Problem:** Every `ACT_SWITCH`, `PACK_SWITCH`, `LAUNCH`, and `PROCESS_CREATE` scenario forces BOTH clusters to `3000000` kHz (`2301 MHz` = `228 mA/core` on C0, `1800 MHz` = `95 mA/core` on C1) plus `DRAM_OPP_MIN=0` + `TA uclamp=100`.
2. **Evidence & Reproducible Baseline:** `OBSERVED` in `vendor/etc/powerscntbl.xml` vs `power_profile.xml` (showing C0 at `2301 MHz` draws `4.1x` more current per core than `900 MHz` `55 mA`, and `1.8x` more than `1814 MHz` `127 mA`).
3. **Root Cause Hypothesis:** Unconditional dual-cluster ceiling clamping spikes transient current, accelerates thermal budget consumption (`horae`), and provides diminishing returns on small UI navigation transitions (`ACT_SWITCH`).
4. **Exact Component & Configuration:** `/vendor/etc/powerscntbl.xml` (`MTKPOWER_HINT_ACT_SWITCH` / `PACK_SWITCH` cluster0/1 mins; leave `LAUNCH` untouched initially or cap C1/C0 sensibly only after A/B measurement).
5. **Expected Benefits:** Reduced active power per navigation interaction and cooler skin temperatures under multi-app use.
6. **Possible Regressions:** Increased frame drops (`Missed Vsync` / `Slow UI thread`) during activity transitions if capped too low — especially given launcher already exhibits `60%` jank!
7. **Dependencies & Compatibility:** Controlled by `vendor.mediatek.hardware.mtkpower@1.0-service`.
8. **Rollback Method:** Restore original `vendor/etc/powerscntbl.xml`.
9. **Test Procedure:** Do NOT change until launcher jank (UI thread/Trim noise) is fixed first; afterwards A/B test `gfxinfo framestats` + `am start -W` + battery current drain during UI automation script.
10. **Pass/Fail Criteria:** Reject if p95 frame time or cold/warm activity switch latency increases by >5%; pass only if UI smoothness holds equal AND active mAh improves.
