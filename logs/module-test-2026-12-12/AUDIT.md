# Audit On-Device Modul Magisk Terbaru — 2026-12-12

Device: RMX2180 (SWYHEY99CQTS95N7), C.13, Magisk 31.1, bootloader unlocked.
Skenario: device masih stock bloated + modul lama terpasang. Modul debloat
baru (hash `8ec3e519…57120`, perbaikan path SmartDrive/SystemClone) di-push
dan diinstall via `magisk --install-module`, logcat dibersihkan, device
di-reboot, ditunggu settle, lalu audit penuh. Akses root adb shell diberikan
pengguna (Superuser Access = "Apps and ADB" + toggle Shell ON).

## Hasil fungsi modul

- Baseline (modul lama): `applied=94 skipped_absent=3` — 3 absen itu
  persis SmartDrive/SystemClone (path `app/` salah) + priv-app/OpenID.
- Setelah update + reboot: **`applied=96 skipped_absent=0
  skipped_critical=0`**, `service.sh done` tanpa satu pun baris FAILED;
  ke-17 paket preload `/data/app` sudah absen (WhatsApp tetap ada,
  sesuai kebijakan).
- `verify_modules.sh` (resmi, sebagai root): **17 PASS, 0 FAIL** —
  termasuk masking baru SmartDrive/SystemClone/OpenID, GoogleRestore
  utuh, restore app terinstall, firewall adblock aktif untuk launcher
  (uid 10098) & PhoneManager (uid 10208), overlay keep_twrp efektif.
- Adblock log bersih; hosts sync *skipped* karena toggle Systemless
  Hosts di app Magisk masih OFF (tindakan pengguna, bukan bug modul).

## Audit logcat (boot bersih ini, `logcat-boot-after-debloat-fix.txt`)

8.712 baris (semua buffer sejak `logcat -c` + reboot):

- **Crash buffer: 0 baris. `FATAL EXCEPTION`: 0. `fatal signal`: 0.
  Tombstone baru: tidak ada** (satu-satunya tombstone bertanggal
  01:12 — sebelum sesi ini — adalah abort injeksi scrcpy
  `ClassNotFoundException: com.genymobile.scrcpy.CleanUp` uid 2000,
  tidak terkait modul sama sekali).
- **Atributable ke modul/Magisk kami: NOL.** Tidak ada baris logcat
  dari script modul, tidak ada `MOUNT FAILED`, tidak ada kegagalan
  `pm uninstall`, tidak ada error berkonteks `u:r:magisk`
  (3 penyebutan paket Magisk hanyalah query debug ColorOS).
- 1 ANR transien: `com.android.providers.calendar` timeout menangani
  broadcast BOOT_COMPLETED sesaat setelah boot. Provider-nya bukan
  target trim mana pun, query kalender normal setelahnya, dan trace
  ANR serupa sudah ada berulang sejak 2026-12-11 (sebelum update ini)
  → contention boot bawaan OEM, bukan efek modul.
- Sisa E/W (754 E / 1.439 W) semuanya terklasifikasi noise OEM/Google
  yang sudah terdokumentasi, contoh terbesar: `LightsService` (log
  debug level-E bawaan), `Parcel: Reading a NULL string` (142×, bug
  OEM), `Bundle` dari GMS Phenotype (864 baris, tercatat berbahaya-
  jinak), `ActivityThread: Failed to find provider` untuk
  statistik/RomUpdate yang memang di-masking (konsekuensi yang
  disengaja), sensor AKM, `LoadedApk` UXDesign, `avc: denied` awal
  boot pada properti init (82, tanpa konteks magisk/module),
  `EmergencyBufferRefreshC`, `DisplayPowerController`,
  `OplusCustomizeRestrictionManagerService`. dmesg: tanpa panic/BUG/Oops.

Catatan kejujuran audit: "nol warning sama sekali" tidak tercapai dan
memang tidak mungkin di ColorOS stock — bahkan tanpa modul kita,
framework OEM/Google sendiri menulis ratusan warning di atas.
Kriteria yang terbukti: **nol anomali yang disebabkan modul/Magisk**,
dan setiap kategori residual di atas punya penyebab non-modul yang
teridentifikasi.

## Konteks aplikasi sensitif (mbanking dsb.)

Fakta device saat audit: `ro.boot.flash.locked=0`,
`verifiedbootstate=orange`, `sys.oem_unlock_allowed=1`, app Magisk
terpasang (`com.topjohnwu.magisk` terlihat di daftar paket), denylist
Magisk **kosong** (0 entri), modul terpasang hanya 3 modul kita
(debloat/adblock/keep_twrp — tidak ada modul penyembunyi root seperti
Shamiko). Modul kita tidak melakukan penyembunyian root apa pun dan
memang tidak dirancang untuk itu.

Implikasi: aplikasi perbankan/sensitif umumnya memeriksa kunci
bootloader, integritas Play (STRONG praktis pasti gagal; DEVICE pun
sangat mungkin gagal oleh vbmeta flags-disable + custom boot image),
keberadaan paket Magisk, binary `su`, dan jejak mount — kombinasi yang
ada di device ini adalah sinyal tamper klasik. verdict untuk pengguna
awam: **tidak aman/berisiko untuk mbanking di HP yang sama**; jangan
pernah memberi izin root ke aplikasi perbankan; jalur aman adalah
perangkat terpisah yang tidak dimodifikasi, atau web banking resmi
dengan kesadaran risiko. Detail penjelasan awam ada di laporan sesi.
