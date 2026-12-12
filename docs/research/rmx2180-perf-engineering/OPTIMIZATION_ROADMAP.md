# RMX2180 Prioritized Optimization Roadmap

Every proposed change below documents all 10 required engineering fields and respects the non-negotiable constraints (no root/Magisk, SELinux enforcing, dm-verity enforcing, thermal protections intact). **No optimization should be applied on the live device without explicit user approval.**

---

## Priority Tiering Overview

- **P0 — Built & Offline-Verified in `release-trim-20261212-1902` (Ready for User Flash Tonight):** Validation of `firmware/release-trim-20261212-1902` (`OPT-01` framework DEX stability fixes + `Session.setWallpaperZoomOut` null guard from `OPT-06` + conservative `swappiness=100` race fix, `schedutil` governor alignment, and `dm-6..25` `read_ahead_kb=128` from `KTM-01..03`).
- **P1 — Deferred Phase 1–4 Optimizations (Next Device Session):** Capture unplugged overnight baseline (`OPT-10`), post-trim missing provider cleanup (`OPT-02`), `OppoLauncher` Branch-Search job / jank reduction (`OPT-05`), Doze user-app whitelist pruning (`OPT-04`), and A/B ZRAM `swappiness=80` / `direct_swappiness=40` test (`OPT-03`).
- **P2 — Deferred Phase 2–6 Cleanups:** `OppoPowerMonitor` Qualcomm `IRpmh` caller guard, `InstantAppResolver` timeout tuning, and DuraSpeed vs HANS consolidation A/B test (`OPT-07`).
- **P3 — Speculative / Conditional:** Carrier stub `com.ses.entitlement.o2` test (`OPT-09`), PowerHAL `powerscntbl.xml` tuning (`KTM-04`, strictly after launcher jank is resolved).

---

## OPT-01 (P0): Deploy & Verify `release-trim-20261212-1833` Framework DEX Stability Fixes
1. **Problem being addressed:** Every boot of trimmed v3 suffers a 60s `CalendarProvider` BG ANR (`CAR-01`), WakeLock leak WTF, `OpenID` WTF, `ColorInputMethodManagerServiceEx` / `OplusWifiAssistantStateTraker` WTFs, `UserspaceRebootLogger` WTF, `OppoStorageManagerFeature` `/sys/fs/f2fs` error loop, and `151` DCS telemetry calls (`CAR-02..CAR-05`).
2. **Evidence & reproducible baseline:** `OBSERVED` 11 `anr_*` traces, 77 `system_server_wtf` dropbox records, 12 `system_app_wtf` records, 22 `OppoStorageManagerFeature` errors in live dumps.
3. **Root cause hypothesis:** Trimming OEM bloat (`DCS`, `OpenID`) + MTK `ext4`-only kernel triggers unhandled exceptions and signature-permission mismatch (`OPPO_COMPONENT_SAFE`) inside framework JARs.
4. **Exact component & configuration involved:** `/system/framework/{oplus-services,services,oppo-wifi-service,oplus-framework,oplus-service-jobscheduler}.jar` & `/system/system_ext/framework/coloros-internal-services.jar` patched via `scripts/patch_framework_dex.py` -> packaged in `firmware/release-trim-20261212-1833/super.img`.
5. **Expected benefits:** Eliminates `CalendarProvider` 60s boot stall/wakelock leak and clears >90% of `system_server_wtf` / `logcat E` boot errors cleanly without log suppression.
6. **Possible regressions:** Calendar widget/sync or Wi-Fi assistant behavior if guarded paths altered normal flow; host-blocking relies on `/system/etc/hosts` unless HttpDNS bypasses it.
7. **Dependencies & compatibility impact:** Re-signs `super` slices with testkey AVB hashtrees; preserves SELinux `Enforcing`, `dm-verity` `enforcing`, TWRP `install-recovery.sh` persistence.
8. **Rollback method:** Flash prior `super.img` (`release-trim-20261212-0836` or stock backup) via fastboot.
9. **Test procedure:** With user approval, flash `1833` `super.img` + `vbmeta.img`, wipe Dalvik/ART cache or clean-boot test, wait 2 min after `BOOT_COMPLETED`, capture `dropbox -p`, `ls -la /data/anr`, `logcat -d`, calendar sync/alarm, Wi-Fi/BT/LTE/Camera smoke tests.
10. **Pass/fail criteria:** **Pass:** Zero new `calendar` ANR, zero `system_server_wtf` for `OpenID`/`UserspaceRebootLogger`/`keyguard`/`connectivity`, zero `f2fs` error, `hosts` blocks telemetry domains cleanly, all core radios/camera work. **Fail:** Bootloop, framework crash, broken calendar/SMS/Wi-Fi.

---

## OPT-02 (P1): Eliminate Post-Trim Missing ContentProvider Lookups (`CAR-06`)
1. **Problem being addressed:** `OppoLauncher`, `com.coloros.persist.system`, and `SystemUI` repeatedly fail querying trimmed providers (`com.heytap.market.DesktopCardProvider`, `com.coloros.oppoguardelf.provider.OppoGuardElfRusProvider`, `com.nearme.romupdate.provider.db`, `com.nearme.instant.setting`).
2. **Evidence & reproducible baseline:** `OBSERVED` 77 `ActivityThread: Failed to find provider info` error lines in `logcat_all.txt` & `logcat_latest.txt`.
3. **Root cause hypothesis:** Trimmed APKs removed those providers, while stock framework/app callers keep polling/retrying Binder package lookups during boot and launcher interactions.
4. **Exact component & configuration involved:** Caller bytecode/feature flags in `/system_ext/priv-app/OppoLauncher/OppoLauncher.apk`, `/system_ext/priv-app/SafeCenter` (`persist.system`), `/my_product/etc/extension/` or framework RUS/DesktopCard check inside `oplus-services.jar` / `OppoLauncher`.
5. **Expected benefits:** Removes synchronous/asynchronous ActivityManager lookup overhead on launcher startup and reduces `Slow UI thread` spikes + log spam.
6. **Possible regressions:** Must preserve Launcher drawer, app icons, notification shade, and SafeCenter permissions UI.
7. **Dependencies & compatibility impact:** Modifying system APKs requires preserving signatures or keeping APK intact and toggling feature XML / framework short-circuit where callers check feature flags first.
8. **Rollback method:** Restore unmodified `/my_product` XML or framework/APK image inside `super.img`.
9. **Test procedure:** Disassemble exact caller methods offline first (`baksmali`) to inspect whether feature flags disable them cleanly; deploy change, reboot, check `logcat -d | grep "Failed to find provider info"`, test Launcher home/drawer/widgets/settings.
10. **Pass/fail criteria:** **Pass:** Zero `Failed to find provider info` errors for those 4 providers after 10 min interactive use; Launcher/SystemUI behave identically. **Fail:** Any Launcher crash, blank shelf/drawer, or SafeCenter FC.

---

## OPT-03 (P1): Resolve ZRAM `vm.swappiness` Init Race & Tune Reclaim Pressure (`KTM-01`)
1. **Problem being addressed:** Excessive swap turnover (`87,143 pswpout`, `36,171 workingset_refault`, `52,616 pgmajfault` in 45 min with 2.29 GB `MemAvailable`) and `init.mt6765.rc` vs `swap_enable.sh` race (`100` vs `160`).
2. **Evidence & reproducible baseline:** `OBSERVED` in `/proc/vmstat`, `vendor_hw_init.mt6765.rc` L155/L163, `vendor_swap_enable.sh`.
3. **Root cause hypothesis:** `swappiness=160` swaps out active app heap unnecessarily, triggering LZ4 decompressions on UI/IME/Launcher switch.
4. **Exact component & configuration involved:** `/vendor/bin/swap_enable.sh` (`swappiness=80`, `direct_swappiness=40`, keep `lz4_asm`, `page-cluster=0`, `use_dedup=1`, `2.5 GiB`) + remove conflicting `write /proc/sys/vm/swappiness 100` in `/vendor/etc/init/hw/init.mt6765.rc` L163.
5. **Expected benefits:** Lower major page-fault stalls during app switching and UI rendering (`Slow UI thread` reduction), smoother multitasking feel.
6. **Possible regressions:** Slightly higher cached-process eviction under extreme memory saturation (`>6` heavy apps open).
7. **Dependencies & compatibility impact:** Vendor image edit; requires re-signing `vendor.img` inside `super.img`. Compatible with PSI LMKD (`70 ms`).
8. **Rollback method:** Restore original `swap_enable.sh` (`160`/`60`) and `init.mt6765.rc` (`100`).
9. **Test procedure:** Run reproducible 10-app multitasking loop x3 cycles, record `/proc/vmstat` deltas (`pswpin`, `pswpout`, `workingset_refault`, `oom_kill`), `dumpsys gfxinfo`, and `am start -W`.
10. **Pass/fail criteria:** **Pass:** >=25% drop in `workingset_refault` & `pswpin` deltas at equal workload, `oom_kill == 0`, no camera capture stalls. **Fail:** Foreground/camera kills or degraded app retention.

---

## OPT-04 (P1): Prune Non-Essential Apps from Doze User Whitelist (`POWER_BASELINE` Finding)
1. **Problem being addressed:** 46+ user/stub packages sit in `dumpsys deviceidle` `Whitelist user apps:` (`Chrome`, `Maps`, `Gmail`, `htmlviewer`, `stk`, `printspooler`), exempting high-churn apps from Deep Doze maintenance batching.
2. **Evidence & reproducible baseline:** `OBSERVED` in `dumpsys deviceidle` (`mDeviceIdleWhitelist` = 39 app IDs; `Whitelist user apps` lists `com.android.chrome`, `com.google.android.apps.maps`, `com.google.android.gm`, etc.).
3. **Root cause hypothesis:** Stock `sysconfig` (`framework-sysconfig.xml` / ColorOS whitelist) pre-exempts preinstalled Google/OEM packages across Doze, allowing screen-off network/wakelock wakeups.
4. **Exact component & configuration involved:** Inspect `/system/etc/sysconfig/*`, `/my_heytap/etc/sysconfig/*`, `/data/system/deviceidle.xml` (`dumpsys deviceidle whitelist -pkg`) cleanly per app (**never** remove `WhatsApp`, `Clock`, `Phone/IMS/CellBroadcast`, `GMS`, `DownloadManager`).
5. **Expected benefits:** Longer uninterrupted Deep Doze residency and lower screen-off battery drain (`%/h`).
6. **Possible regressions:** Delayed background sync for removed apps (e.g., Gmail/Maps background refresh only runs during Doze maintenance windows).
7. **Dependencies & compatibility impact:** Reversing individual whitelist entries via `dumpsys deviceidle whitelist` or `/system/etc/sysconfig` does not affect binaries or SELinux.
8. **Rollback method:** Re-add package via `dumpsys deviceidle whitelist +<pkg>` or Settings -> Battery -> Optimize.
9. **Test procedure:** Capture 8h unplugged overnight baseline first (`POWER_BASELINE` protocol); apply whitelist pruning to `Chrome`/`Maps`/`Gmail`/unused stubs ONLY; repeat identical 8h unplugged overnight capture.
10. **Pass/fail criteria:** **Pass:** Higher `Deep Doze` time %, lower `Alarm` wakeups, WhatsApp & Clock notifications arrive on time, zero regressions. **Fail:** Missed alarms or broken GMS push notifications.

---

## OPT-05 (P1): Audit & Curate `OppoLauncher` (`io.branch.search` Jobs & Binder Stall) + `gfxinfo` Jank
1. **Problem being addressed:** `com.oppo.launcher` suffers **`60.00%` jank** (`50th=25 ms`, `95th=150 ms`, `High input latency: 55`, `Slow UI thread: 30` while `GPU 95th=8 ms`) and runs 6 `io.branch.search` JobScheduler jobs (`PingService` x4, `ScheduledQueryService`, `BundleUpdateService`).
2. **Evidence & reproducible baseline:** `OBSERVED` in `dumpsys gfxinfo com.oppo.launcher` and `dumpsys jobscheduler`.
3. **Root cause hypothesis:** UI-thread main-looper stalls from Branch Search SDK initialization/jobs, synchronous `SafeProvider` IPC, and missing `DesktopCardProvider`/`OppoGuardElfRusProvider` lookups (`OPT-02`).
4. **Exact component & configuration involved:** `com.oppo.launcher` `io.branch.search.*` exported services/receivers/jobs (verify via `dumpsys package com.oppo.launcher`) + Hosts blocking (`hosts.block`) + `OPT-02`.
5. **Expected benefits:** Lower launcher CPU wakeups, smaller RSS, and measurable reduction in `Slow UI thread` & janky frames.
6. **Possible regressions:** Breaking global search bar if Branch Search is tightly coupled to `Launcher` search box without null guards.
7. **Dependencies & compatibility impact:** Disable only verified isolated `io.branch.search` job services/receivers OR neutralize telemetry endpoints via hosts + config; preserve gesture navigation (`OppoLauncher` owns recents/gestures in Android 11!).
8. **Rollback method:** Re-enable disabled component (`pm enable`) or restore launcher config.
9. **Test procedure:** Inspect `OppoLauncher` manifest & code around `io.branch.search`; after change, run `dumpsys gfxinfo com.oppo.launcher reset`, perform 10 home/drawer/recents swipes, re-capture `gfxinfo` and `dumpsys jobscheduler`.
10. **Pass/fail criteria:** **Pass:** 0 Branch Search active jobs, janky frames drop significantly from 60% baseline, recents/home gestures work smoothly. **Fail:** Launcher crash or broken recent-apps gesture.

---

## OPT-06 (P2): Silence Unhandled Post-Trim / QCOM-HAL Errors (`PowerMonitorHidlHelper`, `InstantAppResolver`, `WallpaperZoomOut`)
1. **Problem being addressed:** `PowerMonitorHidlHelper` fails trying to bind Qualcomm `vendor.oplus.hardware.rpmh.V1_0.IRpmh` on MT6765 (`CAR-12`); `InstantAppResolverConnection` times out 10s+ (`CAR-07`); `WindowManager` logs `setWallpaperZoomOut` null-window WTF (`CAR-13`).
2. **Evidence & reproducible baseline:** `OBSERVED` `logcat` & `dropbox` hits (`4` IRpmh, `25` PackageManager Optimistic Bind errors, `14` WindowManager WTFs).
3. **Root cause hypothesis:** Missing MTK platform check (`isQcom` / feature guard) before `IRpmh.getService()`, and enabled instant-app resolver lookup without responding instant resolver component.
4. **Exact component & configuration involved:** `OppoPowerMonitor` (`IRpmh` lookup), `Settings.Global` (`instant_apps_enabled` / `PackageManager` resolver check), `WindowManagerService` / `Session.setWallpaperZoomOut` null check in `services.jar`.
5. **Expected benefits:** Eliminates binder timeout stalls during intent resolution and removes system_server WTF noise genuinely at root cause.
6. **Possible regressions:** Disabling `InstantAppResolver` prevents Android Instant Apps "Try Now" links from launching ephemerally (rarely used, standard GMS fallback opens web/Play Store).
7. **Dependencies & compatibility impact:** Preserve Play Store & Chrome link handling (`ACTION_VIEW`).
8. **Rollback method:** Restore original `services.jar` / `OppoPowerMonitor` / `settings` flag.
9. **Test procedure:** Test URL opening from WhatsApp/Messages into Chrome & Play Store, change wallpaper / lock-unlock screen, verify `logcat` & `dropbox` clean.
10. **Pass/fail criteria:** **Pass:** Zero `IRpmh`, zero `Optimistic bind failed`, zero `Requested window null` WTFs; deep links & wallpapers work cleanly. **Fail:** Broken link intents or SysUI/WM crash.

---

## OPT-07 (P2): A/B Evaluate DuraSpeed vs HANS + `Athena` Memory Compression Overlap
1. **Problem being addressed:** Four overlapping background-control systems (`LMKD` + `HANS` + `DuraSpeed` + `Athena`) run concurrently; `Athena` triggers `4` `REQUEST_MEMORY_COMPRESS` wakeups in 54 min; `exsystemservice` holds a `1m07s` `CLIENT_ID_UPDATE` wake-alarm.
2. **Evidence & reproducible baseline:** `OBSERVED` in `getprop`, `ps -A`, `dumpsys alarm`.
3. **Root cause hypothesis:** Overlapping background killers/freezers kill or freeze cached apps redundantly, reducing warm app-switch hit rate and causing extra cold reloads & ZRAM thrash.
4. **Exact component & configuration involved:** `persist.vendor.duraspeed.app.on` (`1` vs `0`) in `vendor/build.prop` (keeping `HANS` + `LMKD` + thermal controls intact) and auditing `Athena` compression alarm cadence.
5. **Expected benefits:** Fewer duplicate process kills, better warm app-resume speed, fewer `REQUEST_MEMORY_COMPRESS` wakeups.
6. **Possible regressions:** Slight increase in background RAM pressure if third-party background services stay alive longer without DuraSpeed's CPU-load killer.
7. **Dependencies & compatibility impact:** MediaTek `duraspeed` is optional user-space policy (`app.on=0`); **keep `LMKD` and `HANS` running**.
8. **Rollback method:** Reset `persist.vendor.duraspeed.app.on=1` in `vendor/build.prop`.
9. **Test procedure:** Execute 10-app multitasking loop + 8h idle drain test comparing `duraspeed.app.on=1` vs `0`, measuring warm-resume survival count, `oom_kill`, and idle drain %/h.
10. **Pass/fail criteria:** **Pass:** Equal or better overnight drain AND fewer unwanted kills / better app retention in recent tasks. **Fail:** Higher idle drain (>0.2%/h worse) or sluggish heavy foreground apps.

---

## OPT-08 (P2): Kernel-Adjacent I/O & Governor Verification (`KTM-02` + `KTM-03`)
1. **Problem being addressed:** Unverified active `cpufreq` governor (`"schedplus"` write vs `schedutil` exported) and un-reset `read_ahead_kb` on `dm-6..dm-25` (`super` dynamic slices).
2. **Evidence & reproducible baseline:** `OBSERVED` discrepancy between `vendor_hw_init.mt6765.rc` (`"schedplus"`, `dm-0..dm-5`) and sysfs/mounts (`schedutil`, `dm-13..dm-25`). Live runtime values `UNKNOWN` to `uid=2000`.
3. **Root cause hypothesis:** Boot-time `init` may fail writing `"schedplus"` and miss resetting `read_ahead_kb` on higher `dm-*` nodes created by dynamic partitions.
4. **Exact component & configuration involved:** `/vendor/etc/init/hw/init.mt6765.rc` (`scaling_governor`, `dm-6..dm-25/queue/read_ahead_kb`).
5. **Expected benefits:** Deterministic EAS `schedutil` scaling and lower random-read overhead on system/product/vendor eMMC slices.
6. **Possible regressions:** None if verified before edit; wrong governor string causes fallback to kernel default.
7. **Dependencies & compatibility impact:** Coupled with `fpsgo.ko`, `eas/enable=2`, and `dm-verity` `dm-*` devices.
8. **Rollback method:** Restore stock `init.mt6765.rc` lines.
9. **Test procedure:** First inspect live sysfs/dmesg via recovery diagnostic (with approval); only patch if mismatch confirmed; benchmark cold launch (`am start -W`) & `gfxinfo` after change.
10. **Pass/fail criteria:** **Pass:** Confirmed `schedutil` active & all `dm-*` `read_ahead_kb=128`, cold app launch equal or faster. **Fail:** Any boot error or latency increase.

---

## OPT-09 (P3): Carrier Stub Evaluation (`com.ses.entitlement.o2`)
1. **Problem being addressed:** `com.ses.entitlement.o2` stays pinned permanently at `oom=-800` (`6.0 MB` PSS) on a non-O2 Indonesian DSDS device.
2. **Evidence & reproducible baseline:** `OBSERVED` in `dumpsys activity oom` (`PERS #24`, `uid=1001`).
3. **Root cause hypothesis:** Generic global `system_ext` carrier entitlement APK sets `persistent=true` regardless of active SIM MCC/MNC.
4. **Exact component & configuration involved:** `/system/system_ext/priv-app/Entitlement/Entitlement.apk` (`com.ses.entitlement.o2`).
5. **Expected benefits:** Frees 1 permanent `-800` process slot (`~6 MB` RAM/ZRAM) and eliminates unused telephony persistent overhead.
6. **Possible regressions:** Could break carrier VoWiFi/VoLTE entitlement checks if user inserts a supported roaming/carrier SIM that queries SES.
7. **Dependencies & compatibility impact:** Shared `uid=1001` (`phone`) persistent manifest; inspect AndroidManifest & `CarrierConfig` bindings before disabling.
8. **Rollback method:** Keep APK enabled or re-enable via `pm enable`.
9. **Test procedure:** Inspect manifest/APK references to local Indonesian carriers; if unused, test `pm disable-user` (reversible) with dual-SIM VoLTE calls, SMS, and mobile data switches.
10. **Pass/fail criteria:** **Pass:** DSDS VoLTE, SMS, and mobile data register normally with zero RIL/IMS errors. **Fail:** VoLTE/VoWiFi registration failure -> revert immediately.

---

## OPT-10 (P3): Capture Unplugged Overnight Power & Interactive App Benchmark Baselines (`Pre-Requisite Gate`)
1. **Problem being addressed:** Current baseline has `5s 885ms` battery-only time (USB connected) and zero interactive `am start -W` timings; `KERNEL_TUNING_MATRIX` `KTM-04` (`powerscntbl.xml`) CANNOT be safely tuned without unplugged + active UI baselines.
2. **Evidence & reproducible baseline:** `OBSERVED` gap in `dumpsys batterystats` (`Time on battery: 5s 885ms`) and `UNKNOWN` cold-start timings.
3. **Root cause hypothesis:** Static USB telemetry cannot capture Deep Doze transitions, CCIF modem sleep, or real screen-off drain.
4. **Exact component & configuration involved:** Non-mutating test protocol using `adb shell dumpsys batterystats --reset` -> unplug USB -> 8h idle; plus `am start -W` & `gfxinfo framestats` macro.
5. **Expected benefits:** Establishes gold-standard `%/h` Deep Sleep & latency numbers so future optimizations prove real gains (`>0%` noise margin).
6. **Possible regressions:** None (measurement-only protocol).
7. **Dependencies & compatibility impact:** None.
8. **Rollback method:** N/A (read-only telemetry capture).
9. **Test procedure:** Run unplugged overnight test + 5-run cold/warm launch script across Chrome, Camera, Settings, WhatsApp, YouTube.
10. **Pass/fail criteria:** Reproducible CV `< 5%` across 5 launch runs and valid `>= 8h` unplugged `batterystats` window before any `P1..P3` firmware change is accepted.
