# RMX2180 Memory, ZRAM, LMKD & Lifecycle Analysis

- **RAM Tier:** 4 GB class (`MemTotal: 3,894,856 kB` ≈ `3.71 GiB` usable; `CmaTotal: 278,528 kB`; `IonTotalUsed: 65,984 kB`).
- **Scope Note:** Under unrooted `user` ADB shell (`uid=2000`), direct reads of `/sys/block/zram0/*`, `/proc/sys/vm/*`, and `/proc/pressure/*` return `Permission denied` (`UNKNOWN` direct sysfs readback). ZRAM geometry, algorithm, and swappiness rules are `OBSERVED` from live `/proc/meminfo`, `vmstat`, `dumpsys meminfo`, `getprop`, and offline `vendor.img:/bin/swap_enable.sh` + `vendor_hw_init.mt6765.rc`.

---

## 1. Live Memory & ZRAM Baseline (`OBSERVED`)

| Metric | Live Observed Value | Source |
|---|---|---|
| `MemTotal` / `MemFree` / `MemAvailable` | `3,894,856 kB` / `400,188 kB` / `2,287,592 kB` (`58.7%` available) | `/proc/meminfo` |
| `Cached` / `Buffers` / `SwapCached` | `1,930,376 kB` / `41,788 kB` / `66,928 kB` | `/proc/meminfo` |
| `AnonPages` / `Mapped` | `878,608 kB` / `1,054,104 kB` | `/proc/meminfo` |
| `Slab` (`SReclaimable` / `SUnreclaim`) | `208,724 kB` (`67,568 kB` / `141,156 kB`) | `/proc/meminfo` |
| `KernelStack` / `PageTables` | `40,988 kB` / `49,272 kB` | `/proc/meminfo` |
| `CmaTotal` / `CmaFree` | `278,528 kB` / `264 kB` (`99.9%` allocated/in-use!) | `/proc/meminfo` |
| `Used RAM` (`dumpsys meminfo`) | `2,392,213K` (`1,899,533K` used PSS + `492,680K` kernel) | `dumpsys meminfo` |
| `ZRAM` Allocation (`dumpsys meminfo`) | **`55,424K` physical (`nr_zspages=13,853`) holding `186,596K` swapped out of `2,621,436K` (2.5 GiB)** -> **`3.37x` effective ratio** | `dumpsys meminfo`, `vmstat` |
| Swap / Reclaim Activity (~45 min uptime) | `pswpin 35,252`, `pswpout 87,143`, `pgmajfault 52,616`, `workingset_refault 36,171`, **`oom_kill 0`**, `speculative_pgfault 2,639,784` | `/proc/vmstat` |

### Key Paging & Refault Observations (`OBSERVED` / `HYPOTHESIS`)
1. **High Swap Turnover vs Available RAM:** Even with `2.29 GB` `MemAvailable`, the kernel performed **`87,143` page swap-outs (`~340 MB`) and `35,252` page swap-ins (`~138 MB`)**, with **`36,171` workingset refaults** in ~45 min.
2. **Swap-heavy Persistent Daemons:** Nearly all minor persistent processes have ~80–95% of their RSS pushed into ZRAM immediately (`se.dirac.acs`: `7.1 MB` PSS / `6.8 MB` SwapPss; `com.oppo.multimedia.dirac`: `6.5 MB` / `6.2 MB`; `com.ses.entitlement.o2`: `6.0 MB` / `5.7 MB`; `com.android.se`: `6.4 MB` / `6.0 MB`; `com.coloros.persist.system`: `33 MB` / `12 MB`).
3. **CMA Nearly Full (`264 kB` free of `272 MiB`):** Almost the entire `278.5 MB` CMA region is consumed/pinned; `HYPOTHESIS`: heavy camera/display/ION reservations shrink movable non-CMA pool under camera launch.

---

## 2. ZRAM Configuration & `init` Race Condition

`OBSERVED` across `config.gz`, `vendor_hw_init.mt6765.rc`, `vendor_hw_init.ago.rc`, and `vendor_swap_enable.sh`:
- **Kernel ZRAM Capabilities (`config.gz`):**
  - `CONFIG_ZRAM=y`, `CONFIG_ZSMALLOC=y`, `CONFIG_CRYPTO_LZ4=y`, `CONFIG_CRYPTO_LZ4_ASM=y`, `CONFIG_CRYPTO_ZSTD=y`, `CONFIG_CRYPTO_LZO=y`.
  - `# CONFIG_ZRAM_WRITEBACK is not set` (no backing-dev writeback support compiled).
  - `# CONFIG_KSM is not set`, `CONFIG_SPECULATIVE_PAGE_FAULT=y`, `CONFIG_PSI=y`.
- **Vendor `swap_enable.sh` (`OPLUS_FEATURE_ZRAM_OPT`):**
  - Sets `comp_algorithm=lz4_asm`, `swappiness=160`, `direct_swappiness=60`, `page-cluster=0`, `use_dedup=1`, `disksize=2684354560` (**2.5 GiB** for `MemTotal <= 4194304`), then runs `mkswap` + `swapon`.
- **Init Race Condition (`VERIFIED` in `vendor_hw_init.mt6765.rc` L152–163):**
  - `L155: start swap_enable_init` launches `/vendor/bin/swap_enable.sh` **asynchronously** during `on fs` / `post-fs-data`.
  - `L163: write /proc/sys/vm/swappiness 100` runs in the `init` trigger block right after `start swap_enable_init`.
  - Depending on timing between `init` writing `100` and `swap_enable.sh` writing `160`, final runtime `vm.swappiness` is nondeterministically **`100` or `160`** (`UNKNOWN` exact live value because `/proc/sys/vm/swappiness` is `Permission denied` to shell `uid=2000`).
- **Compaction Alarms (`OBSERVED`):** `com.coloros.athena` fired **`REQUEST_MEMORY_COMPRESS`** 4 times and `BOOT_MEM_OPTIMIZE` 1 time via wake-alarms in 54 min (`dumpsys alarm`), periodically invoking ZRAM reclaim/compaction even while `oom_kill=0`. `my_product:/etc/extension/feature_com.coloros.athena.xml` explicitly configures `athena.ams.max.cached.processes="String:6|32-4|16-3|8"` and `athena.kill.memoryguard.custom.clean.threshold="String:3-1000,1100|4-1300,1400|6-2000,2100|8-2500,2600"` (for 4 GB tier: `1300–1400 MB` trigger).
- **Release Remediation (`VERIFIED` Offline):** In `scripts/build_trimmed_firmware.sh`, `/vendor/bin/swap_enable.sh` is conservatively unified with `init.mt6765.rc` at deterministic **`vm.swappiness=100`** (eliminating the `100` vs `160` race to stock MTK baseline without introducing aggressive swap-starvation risk). Deeper tuning (`80`, `direct_swappiness=40`) stays staged in `OPTIMIZATION_ROADMAP.md` (`OPT-03`) for Phase 3 A/B testing.

---

## 3. LMKD, MemCG & OOM Adj Architecture

`OBSERVED` in `getprop`, `vendor/build.prop`, and `dumpsys activity oom`:
- **LMKD PSI Properties:** `ro.lmk.psi_complete_stall_ms=70`, `ro.lmk.swap_free_low_percentage=20`, `ro.lmk.downgrade_pressure=60`, `persist.sys.lmk.reportkills=true`, `ro.config.oplus.low_ram=true`, **`ro.config.per_app_memcg=false`**, `sys.sysctl.extra_free_kbytes=40500`.
- **OOM Adj Thresholds (`dumpsys activity oom`):**
  - `-900` (`73,728K`), `0 FG` (`73,728K`), `100 VIS` (`92,160K`), `200 PERC` (`96,768K`), `250 PERC_LOW` (`112,896K`), `300..900` (`276,480K`), `999 CACHED_MAX` (`322,560K`).
- **DALVIK / ART Heap Limits:** `heapstartsize=8m`, `heapgrowthlimit=256m`, `heapsize=512m`, `heapminfree=512k`, `heapmaxfree=8m`, `heaptargetutilization=0.75`.
- **Per-App MemCG Disabled (`OBSERVED`):** `ro.config.per_app_memcg=false` disables per-app cgroup memory accounting for LMKD, forcing LMKD to rely exclusively on global PSI pressure (`70 ms` complete stall) and vmpressure/minfree heuristics, alongside **3 competing OEM reclaimers** (DuraSpeed, HANS freezer, Athena).

---

## 4. Top Resident Memory Consumers (`dumpsys meminfo` + `oom`)

| Process | Adj / State | Total PSS | Notes |
|---|---|---|---|
| `system_server` (`1481`) | `-900 PER` | `244,784K` | Framework + OPLUS services |
| `com.android.systemui` (`1892`) | `-800 BFGS` | `229,379K` | Persistent SystemUI |
| `com.google.android.gms` (`3051`) | Background/Bound | `212,402K` | GMS Core |
| `com.oppo.launcher` (`2282`) | `HOME` / FG | `168,220K` | ColorOS Launcher (+6 Branch Search jobs) |
| `com.google.android.inputmethod.latin` | Active IME | `113,883K` | Gboard (heavy for 4 GB tier) |
| `com.google.android.youtube` (`6716`) | Cached / Recent | `110,420K` | User/System app |
| `com.android.vending` + `:background` | Recent + BG | `175,555K` (`99.8M + 75.7M`) | Play Store 2 processes |
| `com.android.phone` (`2256`) | `-800 PER` | `42,000K` | Telephony (`12 MB` SwapPss) |
| `com.coloros.persist.system` (`2518`) | `0 BFGS` | `33,000K` | Bound via `SafeProvider` by Launcher (`12 MB` SwapPss) |
| Carrier / Audio Persistent Stack (`se.dirac.acs`, `oppo.multimedia.dirac`, `ses.entitlement.o2`, `customize.coreapp`, `exsystemservice`, `persist.multimedia`, `smartratswitch`, `android.se`) | `-800 PER` | `~55 MB` sum (`~49 MB` SwapPss) | 8 always-resident background services taking process slots and Binder IPC |

---

## 5. ZRAM Optimization Evaluation (`RECOMMENDATION` / `HYPOTHESIS`)

- **Algorithm (`lz4_asm` vs `zstd`):**
  - `VERIFIED`: `lz4_asm` uses ARM64 assembly optimized LZ4 achieving **3.37x** observed compression on live data while minimizing CPU time on slow Cortex-A53 cores. Switching blindly to `zstd` (`CONFIG_CRYPTO_ZSTD=y`) increases compression ratio (~3.8–4.2x typical) at **2–4x higher compression/decompression latency**, risking higher `High input latency` and `Slow UI thread` stalls on 720p MT6765G unless tested empirically with `ZRAM` fill > 1.5 GB.
- **Swappiness Race (`100` vs `160` vs `60–80`) & Working-Set Protection:**
  - `HYPOTHESIS`: Because `pgmajfault=52,616` and `workingset_refault=36,171` are already elevated at 58% `MemAvailable` during light load, **`swappiness=160`** over-eagerly evicts anonymous heap/app state into ZRAM prematurely, trading cheap clean page-cache retention for CPU-expensive decompressions on resume.
  - `RECOMMENDATION`: Standardize `vm.swappiness` deterministically (resolving the `init.mt6765.rc` vs `swap_enable.sh` race) to **`80–100`** (`direct_swappiness=40–60`), keep `lz4_asm` as default (test `zstd` only A/B under heavy multi-app workload), keep `page-cluster=0`, evaluate `1.5–2.0 GiB` vs `2.5 GiB` ZRAM size if `ZRAM` usage never exceeds ~1.5 GiB without thrashing, and reduce unnecessary `-800` persistent processes / `Athena` `REQUEST_MEMORY_COMPRESS` wakeups rather than tuning swap aggressively.
