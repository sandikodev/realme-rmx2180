# RMX2180 Power, Battery, Wakelock & Thermal Baseline

- **Capture Limitations (Critical Scope Disclosure):** During the initial ADB audit, the phone was plugged into USB (`plug=2`, `battery=100%`, `status=Not charging`). `dumpsys batterystats` had only **`5s 885ms` time on battery** and **`0 mAh` discharge** over a `45m 12s` total window (`Total run time: 45m 12s 648ms realtime, 45m 5s 776ms uptime`). Therefore, true **unplugged screen-off %/h drain and deep-sleep residency are currently `UNKNOWN`** and must be captured cleanly via an unplugged idle protocol before tuning acceptance.

---

## 1. Power Model & Battery Hardware Baseline

- `OBSERVED`: `/my_product/etc/power_profile/power_profile.xml` (`project:206A6`):
  - Battery capacity: **`6000 mAh`**
  - Display: `screen.on=61 mA`, `screen.full=299 mA`, `ambient.on=27 mA`
  - CPU idle/awake: `cpu.suspend=5 mA`, `cpu.idle=3.67 mA`, `cpu.active=7.32 mA`, `cpu.awake=8 mA`
  - Cluster 0 (`cpu0..3`, 900–2301 MHz): `55 mA` (min) -> `127 mA` (1814 MHz) -> **`228 mA`** (2301 MHz per core)
  - Cluster 1 (`cpu4..7`, 400–1800 MHz): `34 mA` (min) -> `82 mA` (1579 MHz) -> **`95 mA`** (1800 MHz per core)
  - Radios: `wifi.idle=7.5 mA`, `wifi.rx=107.9 mA`, `wifi.tx=212.4 mA`; `modem.sleep=1 mA`, `modem.idle=2 mA`, `modem.rx=83 mA`, `modem.tx=109–199 mA`
- `OBSERVED` from `power_monitor_config.xml`: Target screen-off baseline thresholds are `basic.current=4.8 mA`, `single.sim=14.5 mA`, `multi.sim=15.3 mA`, alert threshold `HighCurrentThresholdScreenOff=50.0 mA`, `ApSuspendRatioLowThreshold=80.0%`, `MpssSuspendRatioLowThreshold=70.0%`.

---

## 2. Wakelocks, Alarms & Background Wakeups (`OBSERVED`)

### 2.1 Kernel Wakelock Visibility Gap (`OBSERVED` / `UNKNOWN`)
- `OBSERVED`: `logcat` shows `android.system.suspend@1.0-service: Error opening kernel wakelock stats for: wakeup124: Permission denied` (`wakeup17`, `wakeup123`, `wakeup124`, `wakeup125`).
- `OBSERVED`: Consequently, `dumpsys batterystats` omits the `All kernel wake locks:` table (`UNKNOWN` exact kernel wakelock breakdown from unprivileged ADB).
- `OBSERVED` wakeup source in `batterystats`: `Wakeup reason 177:SPM:191:CCIF_AP_DATA` (MTK cellular/modem CCIF data wakeup).

### 2.2 Partial Wakelocks & Per-PID Wake Time (`dumpsys batterystats` & `power`)
- `OBSERVED`:
  - `PID 3051` (`com.google.android.gms`): `43s 149ms` wake time in history (`GCM_READ`, `*gms_scheduler*/LocationHistoryActiveProcessingService`).
  - `PID 1481` (`system_server`): `32s 293ms` cumulative wake events; `PID 0` (kernel): `9s 529ms`; `PID 2256` (`com.android.phone`): `1s 194ms` (`*telephony-radio*`); `PID 3083` (`com.coloros.athena`): `778ms`.
  - **Bug-induced Wakelock Leak (`VERIFIED`):** `com.android.providers.calendar` leaked `WakeLock finalized while still held: com.android.providers.calendar.CalendarReceiver` and stalled 60s on every boot due to `SecurityException` in `oplus-services.jar` (patched offline in `release-trim-20261212-1833`, not yet flashed).
  - `PowerManager`: `no_cached_wake_locks=true` enabled (`OBSERVED`), 0 active WakeLocks at idle snapshot.

### 2.3 Top Background Alarm Wakeups (~54 min uptime window)
`OBSERVED` in `dumpsys alarm`:

| Package / UID | Alarms / Wakeups | Running Time | Notable Triggers |
|---|---|---|---|
| `1000:android` | `12` wakeups | `1m 13s` | `NETWORK_STATS_POLL`, `TIME_TICK` (21x), `JS FastIdleness` (3x), `BatteryIdleController.ACTION_SCREENOFF_IDLE` (3x), `hans` (2x), `WifiHealthMonitor` |
| `1000:com.coloros.exsystemservice` | **`3` wakeups** | **`1m 7s 796ms`** | `CLIENT_ID_UPDATE` (`1m 7.6s` single wake!), `OppoPowerMonitorStart` (2x) |
| `1000:com.coloros.athena` | **`5` wakeups** | `96ms` | `REQUEST_MEMORY_COMPRESS` (**4x**), `BOOT_MEM_OPTIMIZE` (1x) |
| `u0a116:com.google.android.gms` | **`4` wakeups** | `900ms` | `GCM_RECONNECT` (3x), `ACTION_CHECK_QUEUE`, `TRIGGER_IDLE` |
| `1000:com.oppo.oppopowermonitor` | **`2` wakeups** | `115ms` | `update_ambient_temperature`, `SaveDisplayStatsReceiver` |
| `1000:com.coloros.oppoguardelf` | `1` wakeup | `73ms` | `SaveBatteryStatsReceiver` |

### 2.4 Scheduled Background Jobs (`dumpsys jobscheduler`)
`OBSERVED` total pending/active jobs across packages (top sources):
- `android` (12), `com.google.android.youtube` (12 WorkManager jobs), `com.google.android.apps.nbu.files` (9 jobs incl. `GrowthKitJobService`, `MediaStoreScanService`), `com.android.vending` (8), **`com.oppo.launcher` (6 `io.branch.search` jobs: `PingService` x4, `ScheduledQueryService`, `BundleUpdateService`)**, `com.google.android.inputmethod.latin` (6), `com.google.android.apps.maps` (4), `com.google.android.gm` (3).

---

## 3. Doze / App Standby & Whitelist Audit

- `OBSERVED`: `mLightEnabled=true`, `mDeepEnabled=true`, `app_standby_enabled=1`, `mUseMotionSensor=true` (`SIGNIFICANT_MOTION`), `inactive_to=+30m0s0ms`, `motion_inactive_to=+10m0s0ms`, `idle_after_inactive_to=+30m0s0ms`.
- `OBSERVED` (**Bloat/Power Finding**): `dumpsys deviceidle` **`Whitelist user apps:`** contains **46+ packages**, including **`com.android.chrome`**, **`com.google.android.apps.maps`**, **`com.google.android.gm`**, **`com.oppo.launcher`**, **`com.whatsapp`**, **`com.coloros.alarmclock`**, **`com.google.android.inputmethod.latin`**, and multiple AOSP stubs (`com.android.htmlviewer`, `com.android.stk`, `com.android.backupconfirm`, `com.android.printspooler`).
- `HYPOTHESIS`: Because `framework-sysconfig.xml` / ColorOS Doze policy puts user apps (Chrome, Maps, Gmail) in `Whitelist (user)` (`mDeviceIdleWhitelist` = 39 app-IDs), those apps bypass Deep Doze network/job/alarm deferral unless manually battery-optimized, increasing background wakeups on screen-off. (Note: `WhatsApp`, `Clock`, `Phone/IMS/CellBroadcast`, `GMS` must stay exempt or carefully managed to preserve notifications/alarms).

---

## 4. Thermal Control Baseline

- `OBSERVED`: `battery/temp=310` (`31.0 C`). Thermal zones `thermal_zone12+` are `Permission denied` to `uid=2000`.
- `OBSERVED`: Dual control:
  1. **Native MTK:** `thermal`, `thermald`, `thermalloadalgod`, `thermal_mnt_hal_service` reading `.thermal_policy_{00,03,05,08}` & `thermal.conf`. (`vendor_power_app_cfg.xml` switches to `PERF_RES_THERMAL_POLICY=8` for camera/gaming apps).
  2. **OPLUS Horae + HighTempProtect:** `sys_high_temp_protect_realme_206A6.xml` defines FirstStep `49.0 C in / 47.0 C out`, HighTemp `60.0 C in / 58.0 C out`, Shutdown **`75.0 C`**, Flash disable `46.0 C`, Camera/Video stop **`51.0 C`**. `sys_thermal_control_config.xml` defines staged `tempGear` (`6..9+`) throttling CPU, GPU, brightness, charging, hotspot, and camera.
- **Constraint Check:** Do not alter or bypass any thermal trip points (`46 C / 49 C / 51 C / 60 C / 75 C`).

---

## 5. Required Offline Unplugged Power Test Protocol (Pending Approval)
1. Charge to >= 90%, run `adb shell dumpsys batterystats --reset`, disconnect USB completely, turn screen off, leave stationary for >= 8 hours overnight (Wi-Fi on, SIM idle).
2. Capture `adb shell dumpsys batterystats` & `dumpsys deviceidle` immediately upon wake to obtain verified `Deep Doze %`, `Screen off discharge (mAh/h)`, `Partial wakelocks`, and `CCIF` wakeup frequency.
