# Audit Test-Flash Firmware Trim — 2026-12-12

Rilis yang diuji: `release-trim-20261212-0050`
(super `911a028b…`, vbmeta_system `7af344db…`, vbmeta `453c1b51…`,
boot stock `9afe3d28…`). Jalur flash: fastbootd TWRP
(Advanced → Fastboot) dari folder repo via UNC — tidak ada salinan
file di host Windows. Interop WSL→PowerShell sempat putus
(`accept4 failed 110`) saat peluncuran pertama; flash `super`
dijalankan sebagai proses terpisah dengan log di folder ini
(`super.err`: 25/25 chunk OKAY, 511,68 dtk, 0 FAILED), lalu
`vbmeta_system`, `boot`, `vbmeta` OKAY semua. Reboot ke sistem
±60 detik sampai `boot_completed=1`.

## Fase 1 — data dipertahankan (sebelum wipe)

- `ro.boot.veritymode=enforcing`, managed=yes; partisi dm-* ro —
  verity aktif di atas hashtree hasil regenerasi.
- Filesystem: semua target trim absen secara fisik
  (SmartDrive/SystemClone/OpenID/Velvet/OTA/GnssDebugReport/
  telemetry/GameSpace/`my_region/del-app`); `/my_preload/del-app`
  hanya menyisakan `whatsapp/` (stub dipertahankan by design);
  `GoogleRestore.apk` + `OobConfig.apk` hadir.
- Paket: Facebook/Lazada tidak ada; `com.whatsapp` utuh di
  `/data/app`; GoogleRestore terdaftar; Play Store utuh;
  `su` tidak ada (boot stock — root hilang by design paket trim).
- Logcat boot (`logcat-boot-after-trim.txt`, 9.147 baris):
  crash buffer 0, FATAL 0, fatal signal 0, error verity/AVB/EXT4
  nol; satu ANR transien CalendarProvider pola lama sejak 11 Des
  (bukan dari trim); noise lain identik baseline stock/modul.

## Fase 2 — factory reset + OOBE di atas trim

`adb reboot recovery` mendarat di **stock Realme UI Recovery**,
bukan TWRP: boot stock pertama pasca-flash menjalankan
`install-recovery.sh` bawaan dan menimpa partisi recovery
(keep_twrp tidak aktif tanpa Magisk — tradeoff guide 02 yang kini
teramati langsung). Wipe dilakukan dari stock recovery atas
persetujuan eksplisit pengguna. Boot pasca-wipe stabil
(bukan bootloop — terverifikasi enumerasi adb `unauthorized`
stabil 90+ detik; analog "jig" level rendahnya adalah BROM).

Hasil OOBE:
- Wizard BootReg + Google SetupWizard + deferred setup
  ("Initial setup is completed") **tuntas sampai launcher**
  (`user_setup_complete=1`, `oppo_user_setup_complete=1` di
  namespace secure, notifikasi deferred hilang) — jalur
  `GoogleRestore` yang dulu crash-loop kini bersih:
  `ChooseRestoreTokenWrapper` 0 hit, "No restore app" 0 hit.
- Preload regional **tidak terpasang ulang**: Facebook, Lazada,
  Drive, Videos, YT Music, News, Podcasts, Duo, Google One
  semuanya absen dari PM. Stub WhatsApp dari
  `/my_preload/del-app/whatsapp` terpasang di `/data/app`
  (downloader 169KB; aplikasi penuh via Play Store) — sesuai desain.
- **Temuan lanjutan — staging ketiga terlewat:**
  `/my_stock/del-app` berisi BackupAndRestore, GameSpaceUI,
  OneKeyLockScreen, OppoVideoEditor yang terpasang ulang oleh
  provisioning OOBE (path `/data/app/…`). Build 0050 hanya
  memangkas `del-app` di my_preload + my_region. Keempatnya
  dicabut langsung dari device (`adb uninstall`, Success ×4);
  `pm list -3` final hanya menyisakan WhatsApp. Script trim
  diperbaiki (+`/my_stock/del-app`), firmware dibangun ulang
  sebagai `release-trim-20261212-0327` yang menyupersede
  `…-0050` (super `53373404…`,
  vbmeta_system `77b8de76…` — berubah karena root digest ext4
  memang berubah antar-run — vbmeta/boot tidak berubah),
  terverifikasi offline penuh termasuk `del-app` my_stock absen.
  Device yang berjalan saat ini memakai super 0050 dengan
  keempat aplikasi itu sudah dicabut dari `/data`; flashing
  ulang 0327 hanya perlu bila staging-nya ingin absen permanen
  dari partisi.
- Logcat OOBE (`logcat-oobe-after-trim.txt`, 11.954 baris):
  crash 0, FATAL 0, ANR 0, error verity/EXT4 0, error
  bootreg/setupwizard 0. Tag-E terbesar adalah aktivitas
  provisioning normal (Play/Finsky, SQLiteLog OOBE, Parcel,
  sensor, LightsService).

## Flash v3 (0327→0415) + bukti persistensi TWRP native — 2026-12-12

Rilis v3 (`release-trim-20261212-0415`, dibangun rootless sebagai
user `dev`): sama dengan 0327 plus `/vendor/bin/install-recovery.sh`
di dalam image vendor diganti `exit 0` dan `vbmeta_vendor`
di-resign testkey (chain loc 4 testkey). Terverifikasi offline
penuh + unpack-ulang repack sebelum flash.

Urutan eksekusi:
1. TWRP ditulis ke partisi recovery via BROM/mtkclient
   (`w recovery`, 100% — jalur LK fastboot tidak ter-enumerasi
   sama sekali di host ini; lihat guide 05 A2/F1).
2. Masuk TWRP (trik tombol), aktifkan fastbootd TWRP.
   Flash `super` dua kali gagal di kisaran chunk 20/25
   (`usb_read failed` / `AdbWriteEndpointSync failed`, error 31)
   — pola gadget TWRP tertidur/USB suspend seperti kasus transfer
   lama; percobaan ketiga lolos penuh (527s) setelah konektor
   USB dibalik ke orientasi awal dan layar dijaga bangun dengan
   tap layar (bukan Power). `vbmeta_system`, `vbmeta_vendor`,
   `boot`, `vbmeta` OKAY semua.
3. Boot sistem v3: `boot_completed=1`, veritymode=enforcing,
   digest vbmeta baru `29562902…`, data utuh (`pm -3` hanya
   WhatsApp stub).
4. **Bukti persistensi:** `adb reboot recovery` → menu TWRP
   (terkonfirmasi visual pengguna + adb `twrp.version=3.6.0_11-0`)
   setelah satu boot sistem; lalu `twrp reboot system`, boot
   sistem, `adb reboot recovery` **lagi → TWRP lagi**. Skrip
   vendor yang dimatikan secara native memang menghentikan
   penimpaan recovery — tanpa Magisk, tanpa keep_twrp, tanpa
   suppress runtime apa pun. Device ditinggalkan boot ke sistem
   normal di atas trim v3.
