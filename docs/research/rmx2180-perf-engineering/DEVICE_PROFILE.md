# RMX2180 Device Hardware & Platform Profile

- **Audit Target:** Realme C15 (`RMX2180` / `RMX2180T2`, project code `206A6`)
- **Firmware Baseline:** `RMX2180_11_C.13` (Realme UI 2.0 / Android 11 / SDK 30), running stock-derived trimmed v3 (pre-1833 live image; `firmware/release-trim-20261212-1833/` built offline only)
- **Audit Mode:** Strictly read-only inspection via ADB (unrooted `shell` uid=2000), unpacked partition images, and `boot.img` inspection.

---

## 1. Platform & SoC Specification

| Subsystem | Observed Value / Architecture | Source & Tag |
|---|---|---|
| Model / Product | `RMX2180` / `RMX2180T2` (`ro.product.hw=206A6`, `dsds`) | `OBSERVED` (`getprop`) |
| Build Fingerprint | `realme/RMX2180T2/RMX2180:11/RP1A.200720.011/1656996363764:user/release-keys` | `OBSERVED` (`getprop`) |
| SoC / Platform | MediaTek Helio G35 (`mt6765` / MT6765G), ARMv8-A `arm64-v8a`, `armeabi-v7a`, `armeabi` | `OBSERVED` (`getprop`, `my_product`) |
| CPU Topology | Octa-core Cortex-A53 in 2 heterogeneous clock clusters (**inverted numbering** vs typical big.LITTLE):<br>- **Cluster 0 (`cpu0..3`, performance cluster):** `900 – 2301 MHz` (16 OPP steps; capped at `1814 MHz` during idle capture)<br>- **Cluster 1 (`cpu4..7`, efficiency cluster):** `400 – 1800 MHz` (16 OPP steps; capped at `1579 MHz` during idle capture) | `OBSERVED` (`cpufreq` sysfs + `power_profile.xml`) |
| CPU ISA Features | `fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid` | `OBSERVED` (`/proc/cpuinfo`) |
| GPU | Imagination PowerVR GE8320 (`ro.hardware.egl=meow`), Skia OpenGL HWUI pipeline | `OBSERVED` (`getprop`, `gfxinfo`) |
| RAM | 4 GB class (`MemTotal: 3,894,856 kB` ≈ `3.71 GiB` usable; `CmaTotal: 278,528 kB` ≈ `272 MiB`) | `OBSERVED` (`/proc/meminfo`) |
| Storage | eMMC (`11230000.mmc` / `/dev/block/mmcblk0`), ~54 GB `/data` (`50,405,024 kB` total, 96% free, `Latency: 1ms`), `ext4` + FBE (`aes-256-cts`), NO `f2fs` in kernel | `OBSERVED` (`dumpsys diskstats`, `/proc/filesystems`, `getprop`) |
| Display | `720 x 1600` px logical & physical viewport, `320 dpi` (`ro.sf.lcd_density=320`), `60.0 Hz` (`peak_refresh_rate=60.0`) | `OBSERVED` (`dumpsys display`, `vendor/build.prop`) |
| Battery | 6000 mAh nominal (`battery.capacity=6000`, `CHARGE_COUNTER=6000000`, `CHARGE_FULL=4000`, `voltage_now=4429 mV`, Li-ion) | `OBSERVED` (`power_supply/battery`, `power_profile.xml`) |
| Kernel | `Linux 4.19.127+ #1 SMP PREEMPT Tue Jul 5 12:35:11 CST 2022 aarch64`, clang 11.0.1, `HZ=250`, `NO_HZ`, `PREEMPT` | `OBSERVED` (`uname`, `dropbox`, `/proc/config.gz`) |
| Radio / Modem | `M_V3_P10`, Dual-SIM (`dsds`), MTK CCCI + `mtkfusionrild`, VoLTE/IMS enabled | `OBSERVED` (`SYSTEM_BOOT`, `ps_threads`, `getprop`) |

---

## 2. Inverted CPU Cluster Topology Caveat

- `OBSERVED`: In `/sys/devices/system/cpu/` and `/my_product/etc/power_profile/power_profile.xml`:
  - `cpu0..3` (`cluster0`) has the **higher** clock ceiling (`900–2301 MHz`) and higher modeled per-core active draw (`55–228 mA` per core).
  - `cpu4..7` (`cluster1`) has the **lower** clock ceiling (`400–1800 MHz`) and lower modeled per-core active draw (`34–95 mA` per core).
- `VERIFIED`: `vendor_hw_init.mt6765.rc` confirms this inverted layout in its `cpuset` assignments:
  - `/dev/cpuset/background/cpus = 4-7` (pins background tasks strictly to the lower-clocked efficiency cluster)
  - `/dev/cpuset/system-background/cpus = 2-7`
  - `/dev/cpuset/foreground/cpus = 0-7` and `/dev/cpuset/top-app/cpus = 0-7`.
- **Engineering implication (`RECOMMENDATION`):** Never apply generic big.LITTLE tuning guides that assume `cpu0..3` are LITTLE cores and `cpu4..7` are BIG cores; doing so on MT6765G would pin background services onto the high-power `2.3 GHz` cores.

---

## 3. Sensor Inventory

`OBSERVED` via `dumpsys sensorservice` (22 hardware/virtual sensors, 0 disabled clients, 0 active idle connections during screen-off capture):
- Accelerometer: `BOSCH bma253` (16–250 Hz, FIFO 4500/3000, non-wakeUp)
- Magnetometer: `akm akm09915` (100 Hz, no batching, non-wakeUp)
- Light & Proximity: `sensortek stk33502` (on-change; proximity is `wakeUp` with FIFO 4500/100)
- Virtual / MTK Composite Sensors: `ORIENTATION` (MTK), `virtual_gyro` (62.5–125 Hz, software fusion — emits `akm_err CalcAngularRate Failed` / `AKL_CalcFusion ERROR: -1` during active rotation/display transitions), `SIGNIFICANT_MOTION` (wakeUp), `STEP_DETECTOR` / `STEP_DETECTOR_WAKEUP`, `STEP_COUNTER`, `WAKE_GESTURE`, `GLANCE_GESTURE`, `Gravity Sensor`.

---

## 4. Display Metrics Discrepancy

- `OBSERVED`: `dumpsys display` and `vendor/build.prop` (`ro.sf.lcd_density=320`) confirm native panel geometry is **720x1600**.
- `OBSERVED`: `my_product/etc/sys_resolution_switch_config.xml` configures `<screenwidth>720</screenwidth>` with `scaleinfo` `1.5, 0.6666667, 320` for `CompatFhd` compatibility apps (`com.kiloo.subwaysurf`, `com.ngame.allstar.eu`).
- `OBSERVED`: `persist.sys.oppo.displaymetrics` reports `[1080,2400]` as an ColorOS legacy internal display-metrics compatibility property (`scale=1.5x` relative to 720x1600).
- `HYPOTHESIS`: Realme UI preserves internal `1080x2400` metric scaling compatibility for `CompatFhd` apps while rendering SurfaceFlinger natively at `720x1600`. Because UI renders at 720p, GPU cost on PowerVR GE8320 stays very low (`4 ms` median, `8 ms` p95 on launcher), making **CPU/UI thread work**, not pixel fill-rate, the primary responsiveness bottleneck.

---

## 5. Security & Boot State Summary

- `OBSERVED`: `ro.boot.flash.locked=0`, `ro.boot.verifiedbootstate=orange`, `ro.boot.veritymode=enforcing`, `ro.boot.veritymode.managed=yes`, `ro.crypto.state=encrypted` (`file` / FBE `aes-256-cts`), `getenforce=Enforcing`, `ro.debuggable=0`, `ro.adb.secure=1`.
- `OBSERVED`: Trustonic TEE (`ro.vendor.mtk_trustonic_tee_support=1`, `tee-1-1` running) with `hal_cryptoeng_oppo`, `keystore`, `gatekeeperd`, `mtk_secure_element_hal_service`, `fido`/`soter` active. `TlcTeeKeyMaster` logs `Error: Cannot open file: /mnt/vendor/persist/attest_keybox.so` on `TEE_AttestKey`.
- `OBSERVED`: Unprivileged `shell` (`uid=2000`) is blocked by SELinux/DAC from reading `/sys/block/zram0/*`, `/proc/sys/vm/*`, `/proc/pressure/*`, `/sys/class/thermal/thermal_zone12+`, `/data/tombstones`, and `/data/anr/anr_*`. Metrics relying on those nodes are explicitly tagged `UNKNOWN` where not corroborated by offline firmware scripts or `/proc/meminfo`/`dumpsys`.
