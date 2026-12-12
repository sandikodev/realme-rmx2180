# RMX2180 Package & Service Classification Matrix

- **Installed Package Inventory:** **214 active packages** (plus 1 explicitly disabled: `com.android.nfc`) observed via `pm list packages -f` and `dumpsys package` on live trimmed v3 (`12` fewer or `~79` directories trimmed relative to stock C.13 via `build_trimmed_firmware.sh`).
- **Breakdown by Partition (`OBSERVED`):** `/system` (`99`), `/product` (`43`), `/my_heytap` (`18` / `21` incl. overlays), `/my_stock` (`17`), `/apex` (`11`), `/my_product` (`10`/`11`), `/vendor` (`9`), `/data` (`3`: GMS update, Play Store update, WhatsApp stub), `/my_region` (`2`), `/my_preload` (`1`: `GoogleFiles`), `/system_ext` (`1`: `oplus-framework-res`).

---

## 1. Classification Criteria
- **CORE / ESSENTIAL (`DO NOT TOUCH`):** Telephony, SIM/IMS/VoLTE, RIL, Wi-Fi/BT/GNSS/Sensors, Keystore/TEE/FIDO/Soter, SystemUI, PackageInstaller, WebView, GMS Core & Play Store, MediaProvider, OOBE (`GoogleRestore`, `OobConfig`).
- **KEEP (ACTIVE OEM INTEGRATION):** Services maintaining core ColorOS hardware/display/battery/camera integrations cleanly (`OppoCamera`, `OppoExServiceUI`, `ColorEyeProtect`, `ColorScreenshot`, `Clock`, `Calculator`, `Files`, `Launcher` after cleaning telemetry/Branch jobs).
- **EVALUATE / CONSOLIDATE (PERFORMANCE OR NOISE OVERHEAD):** Persistent background processes, overlapping reclaimers, carrier stubs unused locally, or processes emitting missing-provider lookups due to trimmed dependencies.
- **ALREADY SAFELY TRIMMED IN v3 (WITH HARDENED STUBS/GUARDS IN `1833`):** `AppMarket`/`heytap.market`, `RomUpdate`/`nearme.romupdate`, `DCS`/`Statistics`, `OplusPush`, `HeyTap Cloud`, `GameSpace`, `Browser`, `Feedback`, `OpenID`/`ad` bloat, `OppoGuardElf` (note: partially trimmed/referenced—see dependency notes below).

---

## 2. Package & System Service Matrix (`OBSERVED` / `RECOMMENDATION`)

| Component / Package | Partition / Type | Runtime Footprint / Role | Classification | Evidence & Dependency Impact |
|---|---|---|---|---|
| `com.android.phone`, `com.mediatek.ims`, `com.mediatek.telephony`, `com.mediatek.gba`, `com.mediatek.capctrl.service`, `com.mediatek.smartratswitch` | `/system` (`-800`/`-700`) | Cellular voice/data, VoLTE/IMS, RAT switching (`42M` + `12M` + `7M`) | **ESSENTIAL** | Required for DSDS calling, SMS, mobile data, VoLTE. |
| `com.google.android.gms`, `com.android.vending`, `com.google.android.gsf` | `/data` + `/my_heytap` | Play Services (`212M`), Play Store (`175M` total), push (`GCM`), location | **ESSENTIAL** | Preserves Play Store, FCM push notifications, Google auth. Note high idle partial wakelock (`43s` history). |
| `com.whatsapp` | `/my_preload` -> `/data` | Messaging stub preserved per policy | **KEEP** | Explicitly guarded in `build_trimmed_firmware.sh`. |
| `com.oppo.camera`, `camerahalserver`, `camerasloganserver` | `/system` + `/vendor` | OEM camera stack & HAL | **ESSENTIAL** | Preserves full camera, HDR, portrait, video stabilization, high-temp protections. |
| `com.oplus.customize.coreapp`, `com.heytap.appplatform` | `/system` (`-800` / framework) | OPLUS framework hooks & restriction service | **KEEP (CAUTION)** | `OplusCustomizeRestrictionManagerService` logs `84` restriction queries cleanly, no crash; removing breaks OEM framework callers. |
| `com.ses.entitlement.o2` | `/system_ext/priv-app/Entitlement` (`-800 PER`) | O2/Telefonica European carrier VoWiFi/VoLTE entitlement client (`6.0 MB` PSS) | **EVALUATE / DISABLE CANDIDATE** | `OBSERVED` permanently resident at `oom=-800` (`pid 2235`, `uid 1001`) on Indonesian DSDS device. Disabling or verifying carrier dependency saves a permanent `-800` slot, **IF** local SIM VoLTE/VoWiFi does not bind it (requires carrier test before touching). |
| `se.dirac.acs`, `com.oppo.multimedia.dirac` | `/my_product` (`-800 PER`) | Dirac audio enhancement services (`7.1 MB` + `6.5 MB` PSS) | **KEEP / CONDITIONAL** | Active OEM audio tuning (`ro.odm.dirac.max_active.powersound=3`). Removing may alter speaker/headphone EQ or break audio effects. |
| `com.coloros.persist.system` (`SafeCenter` `SafeProvider`) | `/system_ext` (`0 BFGS`, `33M`) | Provides `SafeProvider` synchronously bound by `OppoLauncher` & startup manager | **KEEP (OPTIMIZE CALLS)** | Removing breaks Launcher/permissions; audit `SafeCenter.StartupManager` auto-launch policies instead. |
| `com.coloros.athena` | `/system_ext/app/Athena` | RAM cleaner / `REQUEST_MEMORY_COMPRESS` wake-alarm (`5` wakeups) | **EVALUATE (TUNE)** | Competes with PSI LMKD + DuraSpeed + HANS (`OBSERVED`); tuning/throttling `REQUEST_MEMORY_COMPRESS` is safer than deletion because framework calls `Athena` intents. |
| `com.oppo.oppopowermonitor` & `com.coloros.oppoguardelf` | `/system_ext/app` + trimmed/partial | Power monitor alarms (`update_ambient_temperature`, `SaveDisplayStatsReceiver`) & `PowerMonitorHidlHelper` (`IRpmh` exception) | **EVALUATE (SURGICAL FIX)** | `OBSERVED`: `PowerMonitorHidlHelper` logs 4 `IRpmh` HAL errors (Qualcomm HAL missing on MTK); `OppoLauncher` logs missing `OppoGuardElfRusProvider` (trimmed target). Fix broken callers/providers instead of deleting blindly. |
| `com.coloros.exsystemservice` | `/system_ext/priv-app` (`-800 PER`, `7.4M`) | OPLUS extended system service (`CLIENT_ID_UPDATE` `1m07s` alarm!) + `OplusNetworkingControlService` | **KEEP + FIX NOISE/ALARM** | Needed by network control (`oplus_networking`); emits 1 first-boot `OplusNetworkingControlService` WTF and triggers a long `CLIENT_ID_UPDATE` alarm. |
| `com.oppo.launcher` | `/system_ext/priv-app` (`168M`) | Stock home launcher (`60.0%` cold/transition jank; 6 `io.branch.search` jobs; looks up trimmed `DesktopCardProvider`) | **KEEP + OPTIMIZE** | Keep Launcher for OEM gesture nav; investigate disabling `io.branch.search` components (`pm disable-user` only for sub-components if safe after test, or DNS-block via hosts, + stub/guard missing `DesktopCardProvider`). |
| `com.android.providers.calendar` | `/system/priv-app` (`u0a66`) | Calendar storage (`100%` boot ANR on live pre-1833 build!) | **ESSENTIAL + FIXED OFFLINE** | `VERIFIED` root cause in `oplus-services.jar` `OPPO_COMPONENT_SAFE` check; patched in `release-trim-20261212-1833` (pending flash). |
| `com.coloros.uxdesign` (`AutoCheckService`), `com.daemon.shelper`, `com.coloros.bootreg`, `com.oppo.lfeh` | `/system_ext` & `/my_stock` | Theme/UX background job (`1`), debug helper, boot reg, fault handler | **EVALUATE** | Inspect manifests/intent callers before any change; `uxdesign` runs a periodic JobScheduler job even when idle. |
| `com.mediatek.lbs.em2.ui`, `com.mediatek.engineermode`, `com.mediatek.mdmconfig` | `/system` | MTK Engineering / Location EM2 UI | **KEEP** | Zero idle RAM when closed; essential for hardware diagnostics. |
| `com.android.nfc` | `/system` | Disabled package (`pm list packages -d`) | **KEEP DISABLED** | Hardware SKU lacks/disables NFC (`OBSERVED` already disabled). |
| **Native Daemons:** `duraspeed`, `hans`, `oiface`, `horae`, `oppo_theias`, `mobile_log_d`, `connsyslogger`, `common_dcs` | `/system_ext/bin`, `/vendor/bin` | Background killer, app freezer, boost daemon, thermal daemon, fault/MTK loggers | **EVALUATE CAREFULLY** | **DuraSpeed** + **HANS** + **Athena** overlap. **Never disable `horae` or `thermald`/`thermalloadalgod`**. Test `persist.vendor.duraspeed.app.on=0` (A/B) while keeping `hans` and `lmkd`. |

---

## 3. Broken Post-Trim References Detected (`OBSERVED`)
Because trimmed v3 deleted ~79 APKs (`AppMarket`, `RomUpdate`, `DCS`, `OppoGuardElf`, `Instant`, etc.), live processes emit lookup misses:
1. `ActivityThread`: `Failed to find provider info for com.nearme.romupdate.provider.db` (from `com.coloros.persist.system`)
2. `ActivityThread`: `Failed to find provider info for com.heytap.market.DesktopCardProvider` (from `com.oppo.launcher`)
3. `ActivityThread`: `Failed to find provider info for com.coloros.oppoguardelf.provider.OppoGuardElfRusProvider` (from `com.oppo.launcher`)
4. `ActivityThread`: `Failed to find provider info for com.nearme.instant.setting` (from `com.android.systemui`)
5. `PackageManager`: `InstantAppResolverConnection: [Optimistic Bind] Didn't bind to resolver in time!`

### Engineering Strategy (`RECOMMENDATION`)
Rather than restoring bloatware APKs OR leaving failing Binder/ContentResolver loops active, suppress telemetry/missing-RUS callers cleanly in framework DEX (already proven pattern in `scripts/patch_framework_dex.py`) or neutralize their feature XML flags in `/my_product` so callers short-circuit cleanly with zero exception/wakeup cost.

---

## 4. Candidate Ranking & Reversible Safe Test Plan (Phase 2 Handoff)

| Rank | Candidate | Action Scope (Phase 2) | Safe Reversible Commands (Post-Baseline Only) |
|---|---|---|---|
| **1** | Framework Telemetry & Broken Hooks (`OplusStatistics`, `OpenID`, `f2fs`, `CalendarProvider`, `WallpaperZoomOut`) | Already eliminated cleanly in `patch_framework_dex.py` | Applied via `build_trimmed_firmware.sh`; rollback = reflash prior `super` + `vbmeta*`. |
| **2** | Missing Provider Lookups (`CAR-06`: `DesktopCardProvider`, `OppoGuardElfRusProvider`, `romupdate.provider.db`, `nearme.instant.setting`) | Disassemble callers (`OppoLauncher`, `SafeCenter`, `SystemUI`) to disable caller flags safely | Keep out of blind `pm disable-user` — would break Home/SafeCenter/SystemUI! |
| **3** | `com.oppo.launcher` (`io.branch.search` JobScheduler jobs) | Audit Branch Search component manifest inside `OppoLauncher` | Test component disable ONLY if manifest proves isolated from search bar; hosts already blocks ping domains. |
| **4** | `com.ses.entitlement.o2` (`-800`, 6 MB) & `com.coloros.uxdesign` (`AutoCheckService` job) | Reversible per-user disable test with DSDS VoLTE & Theme verification | Test: `adb shell pm disable-user --user 0 <pkg>`<br>Rollback: `adb shell pm enable --user 0 <pkg>` |
| **5** | `com.coloros.phonemanager` | **DO NOT partition-remove** (holds SafeCenter/permission center UX); evaluate `pm disable-user` only with full Permission/Autostart test | Test: `adb shell pm disable-user --user 0 com.coloros.phonemanager`<br>Rollback: `adb shell pm enable --user 0 com.coloros.phonemanager` |
