# RMX2180 Systemless Debloat (`debloat_rmx2180`)

Modul Magisk *systemless* untuk menonaktifkan bloatware, adware OEM, dan layanan telemetri pada Stock ROM Realme UI / ColorOS berbasis partisi dinamis (`super`), tanpa menyentuh partisi fisik sistem dan 100% *reversible*.

---

## Cara Kerja
Pada Android 11+ dengan partisi dinamis (`super`), APK preload tidak hanya berada di `/system` atau `/product`, tetapi tersebar di mountpoint khusus vendor seperti `/my_preload`, `/my_stock`, `/my_heytap`, dan `/my_region`. Modul Magisk biasa (folder `system/`) sering tidak mencakup mountpoint `my_*` tersebut.

Modul ini menjalankan `post-fs-data.sh` pada fase boot awal (sebelum `Zygote` & `PackageManager` memindai APK) untuk melakukan:
```sh
if [ -d "$target" ]; then
  mount -o bind "$MODDIR/empty" "$target"
fi
```
Karena memakai pengecekan `if [ -d "$target" ]`, target yang tidak ada di suatu model HP akan **otomatis dilewati dengan aman**.

---

## Kompatibilitas & Kejujuran Pengujian

| Parameter | Status Terverifikasi |
| :--- | :--- |
| **Perangkat Teruji (100% Tested)** | **Realme C15 (`RMX2180` / `RMX2180T2`)**, SoC `MT6765` |
| **Versi Firmware / OS** | **`RMX2180_11.C.13_1130_202207051337`** — **Android 11 / Realme UI 2.0** |
| **Versi Magisk Teruji** | **Magisk `v25.1` dan `v31.1`** (mendukung `post-fs-data.sh` & `mount -o bind`) |

> **Catatan Jujur untuk Komunitas:**
> Modul ini **baru benar-benar diuji langsung** pada **1 perangkat dan 1 versi build** di atas (**Android 11 / `RMX2180_11_C.13`**).
> Kami mohon maaf belum cukup waktu untuk menyempurnakan dan menguji di **Android 10** maupun di seri **`RMX` lainnya** (`RMX2185`, `RMX2189`, dll.) karena keterbatasan perangkat fisik. Penggunaan di luar perangkat/build tersebut bersifat *use at your own risk* (meski secara teknis `if [ -d "$target" ]` akan melewati path yang tidak ada).

---

## Bantuan Pengerjaan & Layanan Komunitas
Jika Anda membutuhkan bantuan pengerjaan (debloat, backup BROM, TWRP, root/unroot, maupun perbaikan pada **merek atau seri smartphone lainnya**), kami sangat terbuka untuk membantu:
- **Matrix Care and Services:** `0882007952010` *(silakan kirimkan perangkat ke tempat kami)*
- **Dukungan:** Donasi seikhlasnya melalui platform seperti **Trakteer** (atau sejenisnya).

---

## Struktur Modul (Siap Git Submodule)

```text
debloat_rmx2180/
├── README.md
├── .gitignore
├── module.prop
├── post-fs-data.sh
└── empty/
```

---

## Daftar Target yang Dinonaktifkan (`post-fs-data.sh`)

1. **Adware & Preload Pihak Ketiga (`/my_preload`, `/my_region`, `/my_stock`):**
   - `FileManager` *(File Manager bawaan beriklan Facebook Ads & AdMob — digantikan Files by Google / DocumentsUI)*
   - `GLPictorial_Update` & `Pictorial` *(Glance lockscreen ads)*
   - `GlobalSearch` *(pencarian global Realme beriklan)*
   - `Baca_app`, `JNT`, `facebook-appmanager`, `facebook-installer`, `facebook-services`
   - `Gamecenter`, `GameSpace`, `KeKeMarket` *(App Market)*, `KeKeThemeSpace` *(Theme Store)*, `KeKePay`, `KeKeUserCenter`
   - `Browser` *(HeyTap Browser)*, `CloudService` *(HeyTap Cloud)*, `Music` *(HeyTap Music)*
2. **Utilitas & Fitur OEM Non-Kritis (`/my_stock`, `/system/system_ext`):**
   - `AfterSalesService`, `AssistantScreen`, `ChildrenSpace`, `FocusMode`, `HealthCheck`, `Karaoke`, `OppoCompass2`, `OppoOperationManualExp`, `OppoPhoneActivation`, `OppoQualityProtect`, `OppoTZUpdate`, `OppoWeather2`, `OppoWeatherService`, `PhoneNOAreaInquireProvider`, `SceneMode`, `SceneService`, `SmartDrive`, `SmartSideBar`, `SystemClone`, `WellbeingAssistant`, `realmeMovieShot`, `VideoGallery`, `HeyCast`, `OShare`, `DataMigrate`, `OppoMultiApp`, `WifiBackupAndRestore`, `VoiceCommand`, `VoiceUnlock`, `OppoEngineerMode`/`OppoEngineerCamera`/`OppoEngineerNetwork` (menu engineer pabrik), `BlackListApp`, `ColorfulEngine`
3. **Update Paksa, Logging, & Telemetri (`/my_stock`, `/system/system_ext`, `/system`, `/product`):**
   - `RomUpdate`, `OTA`, `SAUHelper`, `SystemAppUpdateService` *(mencegah OTA / app store menimpa recovery atau memasang ulang bloatware)*
   - `OppoDCS`, `OpenID`, `MDSService`, `PlayAutoInstallConfig`, `SecurePay`, `SecurityAnalysis`, `NumberRecognition`, `MCS` (HeyTap Message Center push), `OpenCapabilityService`
   - `OTrace`, `CrashBox`, `DebugLoggerUI`, `LogKit`, `HealthService`, `NetworkHealthService`, `DeepThinker`, `PostmanService`, `GnssDebugReport`, `com.google.mainline.telemetry`
4. **Stub & Aplikasi Google Opsional (`/my_heytap`, `/my_preload`):**
   - `ARCore_stub`, `AndroidAutoStub`, `GooglePrintRecommendationService`, `GoogleLocationHistory`, `SoundAmplifier`, `talkback`, `Wellbeing`, `BookmarkProvider`, `ChromePartnerProvider`, `EmailPartnerProvider`
   - `Photos_app`, `CalendarGoogle`, `Keep`, `SpeechServicesByGoogle`, `GoogleFeedback`, `TagGoogle`, `Velvet` *(Google App)*

### Aplikasi OEM di `/data/app` (dicabut oleh `service.sh` modul ini)

Sebagian preload OEM tidak berada di partisi sistem, melainkan terpasang ke
`/data/app` oleh installer OOBE saat boot pertama dari staging firmware
`/my_preload/del-app` + `/my_region/del-app` (sumber ditemukan saat build
firmware trim 2026-12-11; perilaku terpasang terverifikasi pasca factory
reset di device). Aplikasi semacam itu tidak bisa di-bind-mount
pada `post-fs-data` karena belum terpasang pada fase itu, jadi modul ini
mencabutnya di `late_start` (`service.sh`) — hanya untuk daftar eksplisit
berikut dan hanya bila path terpasangnya benar-benar di `/data/app`:
`BackupAndRestore`, `GameSpaceUI`, `OneKeyLockScreen`, `OppoVideoEditor`,
`HeyFun` (quickgame), `realme Link`, `RMStoreExp` (realme App Market),
`RMCommEXP` (realme Community), ditambah preload regional/Google yang
dipasang installer OOBE ke `/data/app`: Facebook, Lazada, Drive, Videos,
YT Music, Google News, Podcasts, Duo, Google One (semua bisa dipasang
ulang dari Play Store kapan pun). Aplikasi pesan pribadi pengguna
(mis. WhatsApp) **sengaja tidak disentuh** — tambahkan/hapus paket dari
daftar di `service.sh` sesuai selera.

### Known Harmless Log Noise (terverifikasi 2026-12-11, pasca-boot bersih)

Tidak ada crash pada build ini (buffer `crash` kosong, 0 `FATAL EXCEPTION`).
Baris log berikut muncul berulang dan **disengaja/diketahui jinak** — bukan tanda modul rusak:

| Gejala di logcat | Penyebab | Status |
| :--- | :--- | :--- |
| `Unable to start service com.nearme.statistics.rom/.service.ReceiverService: not found` | `system_server` (`OplusStatisticsImpl`) mencoba menyalakan layanan statistik/telemetri yang memang di-masking modul ini | Efek debloat yang disengaja; layanan absen, sistem lanjut normal |
| `Failed to find provider info for com.nearme.romupdate.provider.db` | Komponen sistem menanyakan provider basis data RomUpdate yang di-masking | Sama, jinak; OTA app memang dinonaktifkan oleh desain modul |
| `IDHelper ... com.oplus.stdid` error | SDK pihak ketiga meminta OAID dari aplikasi OpenID yang di-masking | Jinak; konsekuensi privasi yang diinginkan |
| `E Parcel: Reading a NULL string not supported` (Gboard/launcher) | Bug parcel IPC di GMS/ColorOS bawaan build C.13 | Bawaan OEM, tidak terkait debloat |
| `LoadedApk: Unable to instantiate appComponentFactory .../UXDesign.apk` | `androidx.core.app.CoreComponentFactory` tidak ter-bundle di APK UXDesign (cacat packaging OEM C.13); framework jatuh ke factory default dan aplikasi tetap jalan | Bawaan OEM; tidak bisa diperbaiki aman tanpa resign platform |
| `akm_err GetMagneticVectorDecomp failed!` (sensor kompas HAL) | HAL kompas AKM/MediaTek, sering terkait kalibrasi yang belum dilakukan | Bawaan HAL; kalibrasi kompas (mis. via Maps) dapat membantu, bukan efek debloat (aplikasi Compass UI memang di-masking, HAL-nya tidak) |
| `FirebaseCrashlytics: Settings request failed` | Domain analitik (`app-measurement.com`) diblokir `hosts.block` modul adblock | Sesuai desain adblock; SDK jatuh ke settings cache |
| `OppoStorageManagerFeature: NameNotFoundException: com.baidu.input_oppo`, `libEGL: Invalid file path for libcolorx-loader.so`, `short_ic_volt_thresh EACCES`, churn `LightsService` saat boot | Komponen/berkas opsional ColorOS yang tidak ada di build ekspor C.13 | Noise bawaan OEM |

> Prinsip: mengaktifkan lagi paket telemetri/OTA/OpenID hanya untuk
> menghilangkan baris log di atas akan mengembalikan perilaku yang justru
> ingin dibuang modul ini. Diamkan dan dokumentasikan, jangan dikejar.

### Urutan Pasang yang Benar Setelah Factory Reset

Reset pabrik **selalu** menghapus `/data/adb/modules` — modul harus dipasang
ulang, dan urutannya tidak bisa dibalik (terverifikasi 2026-12-11):

1. Selesaikan OOBE awal apa adanya (modul memang belum bisa aktif sebelum
   Magisk app menginisialisasi environment-nya sekali di sistem yang berjalan;
   memasang file modul dari TWRP sebelum itu tidak akan dimuat daemon).
2. Buka aplikasi Magisk sekali agar environment terinisialisasi
   (`/data/adb/magisk/util_functions.sh`, binary `su`, registrasi modul).
3. Pasang modul (zip via Magisk app / `magisk --install-module`, atau
   file-push dari TWRP seperti `scripts/install_keep_twrp_from_twrp.ps1`).
4. **Reboot** — baru sekarang `post-fs-data.sh` berjalan sebelum
   PackageManager memindai aplikasi, sehingga APK bloat tidak terdaftar
   sama sekali (verifikasi: direktori target kosong karena bind-mount,
   `pm path <paket>` kosong, log di `/data/adb/debloat_rmx2180.log`).

Memasang modul dari TWRP sebelum Magisk app pernah dibuka pasca-reset akan
gagal di `update-binary` ("Please install Magisk v18.0+!") — itu perilaku
standar installer Magisk, bukan kerusakan zip.

### Komponen Inti yang Sengaja Dipertahankan
`GmsCore`, `GoogleServicesFramework`, `Play Store`, `WebViewGoogle`, `Gboard`, `DocumentsUIGoogle`, `Chrome`, `Gmail2`, `Maps`, `YouTube`, `GoogleFiles`, `Contacts`, `InCallUI`, `Mms`, `OppoCamera`, `OppoGallery2`, `OppoLauncher`, `AppPlatform`, `Athena`, `OppoGuardElf`, `SafeCenter`, `SecurityPermission`, `FileEncryption`, `LockAssistant`, `SOSHelper`, `GoogleRestore` (`com.google.android.apps.restore` — **wajib**: tanpa aplikasi ini Google Setup Wizard crash-loop di `ChooseRestoreTokenWrapper` dan macet di “Getting your phone ready…”, terverifikasi 2026-12-11), `OobConfig` (konfigurasi OOBE partner untuk wizard).

---

## Hasil Verifikasi Terukur (`RMX2180_11_C.13`, Magisk `31.1`)
- **Active bind-mounts:** `94` mount aktif di C.13 (97 entri target; 3 tidak ada di build ini dan dilewati guard) + pencabutan 17 aplikasi preload `/data/app` oleh `service.sh`.
- **RAM bebas (`free -m`):** Meningkat dari `146 MB` bebas (`483 MB` Swap terpakai) menjadi **`752 MB` bebas (`0 MB` Swap terpakai)**.
- **Stabilitas:** `sys.boot_completed = 1`, **`0` crash** di `logcat -b crash`.

---

## Cara Mengembalikan Satu Aplikasi & Perluasan ke HP Lain
- **Mengembalikan 1 aplikasi tertentu:** Hapus baris targetnya di `post-fs-data.sh` lalu reboot.
- **Menonaktifkan sementara semua debloat:** Matikan modul di **Magisk App → Modules** lalu reboot.
- **Adaptasi ke HP lain:** Jalankan `adb shell "pm list packages -f"` di perangkat target, lalu tambahkan path folder APK bloatware baru ke daftar loop `post-fs-data.sh`.

---

## Changelog
- **2026-12-11 (versionCode 2)** — Cabut masking `GoogleRestore` + `OobConfig` setelah diagnosis hang Setup Wizard deferred (“Finish setup” macet di “Getting your phone ready…” karena `No restore app to handle cloud restore` → crash-loop `ChooseRestoreTokenWrapper`). Setelah perbaikan, deferred setup terverifikasi selesai normal (restore dilewati via “Can't complete these steps” bila tidak ada device sumber; masking kelompok OTA tetap dan tidak menghambat penyelesaian wizard). Script kini juga punya guardrail runtime (menolak mem-masking kedua paket itu walau daftar diedit kelak) dan menulis log hasil ke `/data/adb/debloat_rmx2180.log` (`applied/skipped_absent/skipped_critical`). Diperluas dari inventaris live pasca-reset: +7 target terkonfirmasi masih terpasang (`MCS`, `BlackListApp`, `ColorfulEngine`, `OpenCapabilityService`, `OppoEngineerMode`/`Camera`/`Network`) dan `service.sh` baru untuk mencabut 8 preload OEM di `/data/app`.
- **v1.0** — Rilis awal dengan 95 target bind-mount lintas `/my_preload`, `/my_stock`, `/my_heytap`, `/my_region`, `/system/system_ext`, `/system`, dan `/product`; terverifikasi di `RMX2180_11_C.13`.
