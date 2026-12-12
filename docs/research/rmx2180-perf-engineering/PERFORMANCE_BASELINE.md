# RMX2180 Performance Baseline (CPU, Scheduler, UI & I/O)

- **Firmware Under Test:** `RMX2180_11_C.13` stock-derived trimmed v3 (uptime ~45 min during capture, USB attached, screen-off/idle snapshots + launcher gfxinfo).
- **Method:** Read-only `dumpsys cpuinfo`, `dumpsys gfxinfo`, `dumpsys diskstats`, `dumpsys activity oom`, `ps -A -T`, sysfs `cpufreq`, `init.mt6765.rc`, and `powerscntbl.xml`.

---

## 1. Scheduler, CPU Frequency & Boost Baseline

| Parameter | Observed Baseline | Source & Tag |
|---|---|---|
| Kernel Scheduler | EAS (`eas/enable=2`), WALT (`CONFIG_SCHED_WALT=y`), `sched_migration_cost_ns=200000`, `HZ=250` | `OBSERVED` (`config.gz`, `init.mt6765.rc`) |
| Requested vs Exposed Governor | `init.mt6765.rc` writes `"schedplus"` on `sys.boot_completed=1`; sysfs exposes `conservative powersave performance schedutil` (current value `UNKNOWN` due to `chmod 0660` root/system restriction) | `OBSERVED` / `UNKNOWN` (`cpu_sched_therm.txt`, `init.mt6765.rc`) |
| `cpufreq` Cluster 0 (`cpu0..3`) | Hardware `900 – 2301 MHz`; observed `scaling_min_freq=900000`, `scaling_max_freq=1814000`, `scaling_cur_freq=900000`, transition latency `1000 ns` | `OBSERVED` (`cpu_sched_therm.txt`) |
| `cpufreq` Cluster 1 (`cpu4..7`) | Hardware `400 – 1800 MHz`; observed `scaling_min_freq=400000`, `scaling_max_freq=1579000`, `scaling_cur_freq=542000`, transition latency `1000 ns` | `OBSERVED` (`cpu_sched_therm.txt`) |
| `CONFIG_CPU_FREQ_STAT` | **Disabled** (`# CONFIG_CPU_FREQ_STAT is not set`); `/sys/.../stats/time_in_state` returns `ENOENT` | `OBSERVED` (`config.gz`, `logcat`) |
| `cpusets` (post-boot) | `background=4-7`, `system-background=2-7`, `foreground=0-7`, `top-app=0-7` | `OBSERVED` (`init.mt6765.rc`) |
| PowerHAL Boost Scenarios | `LAUNCH`, `ACT_SWITCH`, `PACK_SWITCH`, `PROCESS_CREATE` boost both clusters to `3000000` (ceiling), `DRAM_OPP_MIN=0`, `SCHED_UCLAMP_MIN_TA=100` | `OBSERVED` (`vendor_powerscntbl.xml`) |

### Key Anomaly Diagnosed: Load Average ~17 at Idle (`VERIFIED`)
- `OBSERVED`: `dumpsys cpuinfo` reports `Load: 16.95 / 17.11 / 16.73` while aggregate CPU consumption across all processes is under **6%** (`system_server 2.5%`, `systemui 1%`, `surfaceflinger 0.7%`).
- `VERIFIED`: `ps -A` reveals **17 MediaTek kernel worker kthreads** permanently resting in `D` (`TASK_UNINTERRUPTIBLE`) state (`fb_flush`, `panic_flush`, `ddp_irq_log_kth`, `disp_idlemgr`, `decouple_trigge`, `amms_task`, `hang_detect`, `tee_irq_bh`, `chre_kthread`, `scp_power_reset`, `ccci_fsm1`, `ccci_poll1`, `gauge_coulomb_t`, `battery_thread`, `power_misc_thre`, `ipi_cpu_dvfs_rt`, `shortc_thread`).
- **Implication:** Linux adds uninterruptible `D` tasks directly to load average; therefore **16.7–17.1 is the false-positive idle baseline**, not CPU saturation.

### Key Cap / Thermal Observation (`OBSERVED` / `HYPOTHESIS`)
- `OBSERVED`: `cpu0..3` `scaling_max_freq` is `1,814,000 kHz` (below hardware max `2,301,000 kHz`, a ~21% cap) and `cpu4..7` `scaling_max_freq` is `1,579,000 kHz` (below `1,800,000 kHz`), while battery temp was `31.0 C` (`temp=310`).
- `HYPOTHESIS`: Either PowerHAL idle/screen-off power table, PPM (`userlimit_max_cpu_freq`), or MTK thermal policy is capping max OPPs even at `31.0 C`; root verification of `/proc/ppm/policy/*` is blocked under `uid=2000`.

---

## 2. UI Rendering & Launcher Jank Baseline (`dumpsys gfxinfo com.oppo.launcher`)

`OBSERVED` across `115` measured frames on `com.oppo.launcher` (Skia OpenGL pipeline, `720x1600` @ 60 Hz, 16.67 ms frame budget):

| Metric | Observed Value | Interpretation |
|---|---|---|
| Total Frames / Janky Frames | `115` / `69` (**`60.00%` jank**) | Severe frame-pacing degradation during cold/transition frames |
| Frame Time Percentiles (Total) | `50th: 25 ms`, `90th: 105 ms`, `95th: 150 ms`, `99th: 250 ms` | Median frame already misses 16.67 ms (60 Hz) budget |
| GPU Time Percentiles | `50th: 4 ms`, `90th: 7 ms`, `95th: 8 ms`, `99th: 12 ms` | **GPU is NOT the bottleneck** (well under 16.67 ms even at p99) |
| Primary Jank Causes | `High input latency: 55`, `Slow UI thread: 30`, `Frame deadline missed: 30`, `Slow issue draw commands: 14`, `Missed Vsync: 8`, `Slow bitmap uploads: 0` | **CPU main-thread / binder / background contention bottleneck** |
| View Hierarchy / GPU Mem | `173` views (`208.56 kB` RenderNode), `2.72 MB` total GPU mem | Lightweight view tree |

### Root Contributors to Launcher UI-Thread Contention (`OBSERVED` / `HYPOTHESIS`)
1. `OBSERVED`: `com.oppo.launcher` synchronously binds `com.coloros.persist.system` (`SafeProvider`, 33 MB PSS, `bfg`) and schedules 6 `io.branch.search` background jobs (`PingService` x4, `ScheduledQueryService`, `BundleUpdateService`).
2. `OBSERVED`: Missing trimmed content providers (`ActivityThread: Failed to find provider info for com.heytap.market.DesktopCardProvider` and `com.coloros.oppoguardelf.provider.OppoGuardElfRusProvider`) logged by PID `2282` (`com.oppo.launcher`) during launcher startup.
3. `OBSERVED`: WindowManager transition overhead (`1.0x` animation scale) combined with heavy boot-time ZRAM swap-in/major faults (`52,616 pgmajfault` in 45 min uptime; e.g., `persist.system` `2,425` minor / `6` major faults in a 3m26s CPU window).
4. `HYPOTHESIS`: Reducing post-trim binder failures, disabling `io.branch.search` telemetry/search jobs in `com.oppo.launcher`, and keeping launcher + system UI uncompressed in RAM (reducing swap pressure) will cut `Slow UI thread` spikes significantly.

---

## 3. Storage & I/O Baseline

- `OBSERVED`: `dumpsys diskstats` reports `Latency: 1ms [512B Data Write]`, `Data-Free: 48,789,668K / 50,405,024K (96% free)`, `System-Free: 174,276K / 2,179,904K (7% free)`.
- `OBSERVED`: `init.mt6765.rc` boots with `read_ahead_kb=2048` and `nr_requests=256`, then drops to `read_ahead_kb=128` and `nr_requests=128` on `mmcblk0` and `dm-0..dm-5` at `sys.boot_completed=1`, plus `dirty_writeback_centisecs=300` (3 s flush cadence).
- `OBSERVED`: Kernel uses `CFQ` (`CONFIG_DEFAULT_IOSCHED="cfq"`) for legacy blk, with `kyber` and `mq-deadline` compiled for blk-mq (`BFQ` disabled).
- `OBSERVED`: `ro.iorapd.enable=false` (`iorapd` stopped). Read-ahead `128 KB` is conservative and appropriate for flash latency, whereas `dm-13..dm-25` (logical super partitions) may still retain boot `read_ahead_kb` if not explicitly reset in `init.mt6765.rc` (`UNKNOWN` because `/sys/block/*/queue` permissions/visibility were incomplete for dm-13..25).

---

## 4. Reproducible Benchmark Gaps (`UNKNOWN` Pending Interactive Test)
- Cold/warm app launch latency (`am start -W` across Dialer, Camera, Chrome, WhatsApp, Settings) — **not yet run** on the current live image (`UNKNOWN` today; reference `super 0050` Settings cold start was `631 ms` below).
- Frame pacing (`gfxinfo framestats reset` + controlled scroll macro across Settings / Launcher / Chrome) — **not yet run**; required before declaring any tuning pass/fail.

---

## 5. Comparison With Prior Audit (`logs/deep-audit-trimmed-20261212/AUDIT.md` — `super 0050`)

> [!IMPORTANT]
> Per engineering discipline, prior `super 0050` measurements and current live trimmed v3 measurements **must NOT be pooled or averaged together**: `super 0050` measured a freshly wiped OOBE-complete device with **no active SIM**, USB-detached/3h `procstats`, and stock pre-patch `1755`/`0050` behavior; the current snapshot reflects **settled DSDS + updated GMS/Play Store** over ~45 min USB-connected uptime.

| Dimension | Prior Audit (`super 0050`, OOBE Reset / No SIM) | Current Live Snapshot (Trim v3, DSDS + Wi-Fi, 45m) | Comparative Insight |
|---|---|---|---|
| **Used RAM / Kernel / ZRAM** | `2,134,519K` (`1,656,003K` PSS + `478,516K` kernel); ZRAM `151,764K` phys / `499,200K` swap (`3.29x`) | `2,392,213K` (`1,899,533K` PSS + `492,680K` kernel); ZRAM `55,424K` phys / `186,596K` swap (`3.37x`) | Consistent `~3.3–3.4x` LZ4 compression ratio across both workloads; current uptime shows less accumulated ZRAM swap because uptime was 45m vs 3h post-OOBE. |
| **Top Process PSS** | `system_server` `429M`, `SystemUI` `343M`, `launcher` `327M`, `PhoneManager` `237M` (peak) | `system` `245M`, `SystemUI` `229M`, `gms` `212M`, `launcher` `168M`, `gboard` `114M` | Initial OOBE provisioning inflated `PhoneManager`/`SystemUI`/`launcher` PSS in `0050`; steady-state PSS is lower while updated `gms`/`vending` consume `~388M` combined. |
| **CPU Load Artifact** | `Load ~17.4`, Sensor HAL `6%`, `system_server` `3%` | `Load 16.95 / 17.11 / 16.73`, `system_server` `2.5%`, `systemui` `1%` | Confirms **~17.0 is a persistent MTK `D`-state kthread artifact**, independent of user workload. |
| **Launcher `gfxinfo`** | `1,477` frames, `28.03%` jank (`p50=9ms`, `p95=57ms`, `p99=150ms`) | `115` cold/transition frames, `60.00%` jank (`p50=25ms`, `p95=150ms`, `GPU p95=8ms`) | Cold 115-frame window amplifies startup binder stall (`55` high input latency, `30` slow UI thread), whereas steady-state 1,477 frames smooth out median to `9ms` — proves startup binder stalls (`OPT-02`/`OPT-05`) are the real target. |
| **Cold Start / Boot** | Settings `TotalTime 631 ms`; OOBE first boot `230,657 ms`; subsequent boots `~60 s` | Settings cold start `UNKNOWN` on current session | Must re-run `am start -W` macro cleanly post-flash. |
