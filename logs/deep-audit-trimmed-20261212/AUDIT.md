# Deep Audit Device Trimmed — 2026-12-12

Kondisi saat audit: firmware trim terpasang (super 0050, lihat
`logs/flash-trim-20261212/AUDIT.md`), factory reset + OOBE tuntas,
boot stock tanpa root, recovery stock (TWRP tertimpa saat boot
stock pertama), 4 preload ColorOS dari `/my_stock/del-app` sudah
di-uninstall via adb. Metode: checklist OSINT/performa Android
(permukaan fingerprint `Build.*`, sensor/codec/GPU/display,
telefoni, settings, daftar paket — literatur fingerprinting
Android: properti yang paling sering dibaca SDK adalah
`Build.FINGERPRINT`, operator telephony, `ANDROID_ID`, suhu
baterai, properti jaringan, dan `adb_enabled`) ditambah metrik
performa `dumpsys` resmi (meminfo, cpuinfo, procstats, gfxinfo,
batterystats). Raw dumps di `raw/` (nilai `android_id`, alamat
Bluetooth, dan MAC diredaksi sebelum disimpan).

## Identitas & build (fingerprint OSINT)

- `realme/RMX2180T2/RMX2180:11/RP1A.200720.011/1656996363764:user/release-keys`,
  Android 11 (SDK 30), `user/release-keys`, `ro.debuggable=0`, `ro.secure=1`.
- Hardware: MT6765G (8 core ARMv8, BogoMIPS 26.00), ABI arm64-v8a,
  RAM total 3.894.856K. Total properti terbaca aplikasi: 1.134
  (44 di antaranya keluarga gsm/telephony/ril.).
- Keamanan boot: `verifiedbootstate=orange`, `flash.locked=0`,
  `vbmeta.device_state=unlocked`, `veritymode=enforcing` —
  kombinasi yang selalu terbaca aplikasi sensitif apa pun trim
  sebersih apa pun (lihat guide 05 D8).
- Teleponi: operator kosong (tidak ada SIM aktif saat audit),
  `default_network=9,9,9,9`. Jaringan: wlan aktif (MAC diredaksi).
- Sensor: 22 h/w sensors terdaftar & aktif (Bosch bma253 accel,
  AKM akm09915 mag, MTK orientation/virtual-gyro, sensortek
  stk33502 light/proximity, step detector/counter, wake gesture;
  daftar lengkap di `raw/sensorservice.txt`). GPU: PowerVR Rogue
  GE8320, OpenGL ES 3.2 (SurfaceFlinger). Fitur: 169 feature,
  subset hardware lengkap incl. fingerprint, NFC? tidak ada
  (`com.android.nfc` satu-satunya paket disabled — varian tanpa NFC).

## Paket: klasifikasi sisa setelah trim

Total 214 paket. Per partisi asal: `/system` 50, system_ext 49,
product 43, vendor 9, my_heytap 20, my_stock 17, my_product 11,
my_region 2 (overlay), my_preload 1 (GoogleFiles), `/data/app` 1
(WhatsApp stub), overlay/apex lain 11.

**Drawer launcher (17 aktivitas):** Chrome, Kontak/Dialer,
Pesan, Settings, Play Store, Galeri, Phone Manager, Perekam
Suara, Maps, Gmail, YouTube, Kamera, Jam, Kalkulator, Files,
WhatsApp. Tidak ada ikon bloat sama sekali.

**Sisa `my_*` isinya inti yang disengaja:** GoogleRestore,
SetupWizard, OobConfig, GMS/GSF/Phonesky/WebView, Contacts,
InCallUI, MMS, Kamera sistem, BootReg, plus utilitas setara
AOSP (Clock, Calculator, Recorder, Gallery, Screenshot,
ScreenRecorder). Paket disabled hanya `com.android.nfc`.

## Performa terukur (baseline keadaan sekarang, bukan klaim)

- **Memori:** Used RAM 2.134.519K (PSS 1.656.003K + kernel
  478.516K), Free 2.150.746K, ZRAM 151.764K fisik untuk 499.200K
  swap. PSS terbesar: `system_server` 429MB, SystemUI 343MB,
  launcher 327MB, PhoneManager 237MB (procstats 3 jam:
  system avg 228MB persistent 99%).
- **CPU:** load rata-rata dumpsys tampak tinggi (17,4 — artefak
  loadavg MTK yang sudah dikenal sejak audit Dec-11; proses
  teratas justru sensor HAL 6% dan system_server 3%).
- **Grafis launcher:** 1.477 frame, janky 28,03%, p50 9ms /
  p90 30ms / p95 57ms / p99 150ms selama jendela sejak boot
  (termasuk animasi OOBE & provisioning — bukan steady-state idle).
- **Cold start** Settings pasca force-stop: TotalTime 631ms.
- **Boot:** boot_progress_enable_screen 230.657ms pada boot
  pertama pasca-reset (termasuk provisioning); boot-boot
  berikutnya jauh lebih singkat (Phase-1 flash teramati
  boot_completed ±60 detik dari reboot).

## Gap terhadap "vanilla AOSP" — apa yang tersisa dan kenapa

Yang **bukan** bloat lagi: seluruh aplikasi drawer dan preload
regional sudah bersih permanen di level partisi.

Yang **masih ColorOS** dan tidak bisa dipangkas dari partisi
tanpa risiko boot:
1. **Framework services OEM** di system_server (Athena,
   ExSystemService, CustCoreApp, UXDesign, AppPlatform, Dirac,
   EidService, statistik Oplus) — berakar di `/system` +
   system_ext + vendor; PSS-nya terukur di atas. Menghapusnya
   per-APK berisiko merusak boot/OOBE; menonaktifkannya butuh
   root. Inilah plafon "stock tapi serasa vanilla" jalur trim:
   yang hilang adalah *aplikasi*, bukan *framework*.
2. **PhoneManager** (`/my_region/app`, ikon drawer, PSS 237MB
   puncak) — dipertahankan di kedua jalur (modul maupun trim)
   karena ia security/permission center device; kandidat
   disable-user opsional via adb *dengan* uji regresi, bukan
   penghapusan partisi buta.
3. **Sensor HAL** sebagai konsumen CPU teratas + error AKM
   periodik — quirks driver MTK, di luar jangkauan trim partisi.
4. **Tanpa root tidak ada filter jaringan** — adblock modul mati
   bersama Magisk; telemetri aplikasi memang hilang bersama
   aplikasinya, tetapi trafik framework OEM (statistik
   system_server) kembali berjalan tak terfilter. Ini tradeoff
   eksplisit jalur no-root.

Rekomendasi lanjutan (tidak dieksekusi di audit ini): uji
`pm disable-user` satu-per-satu untuk kandidat non-inti dengan
rollback `enable` siap; animasi & background-process limit via
Settings bagi yang mengejar rasa "ngacir"; dan jalur vanilla
sejati tetap custom ROM (guide 03) bila framework ColorOS-nya
sendiri yang jadi sasaran.

## Rekayasa trim v3 (native TWRP tanpa Magisk)

Perubahan dari build 0050/0327 (script yang sama, gerbang sama):

- `/vendor/bin/install-recovery.sh` di dalam partisi vendor
  diganti `exit 0` mode 0755 via debugfs — payload yang sama
  persis dengan overlay modul keep_twrp, tetapi kini *di dalam*
  image vendor terverity itu sendiri. Layanan
  `vendor_flash_recovery` tetap jalan tiap boot dan langsung
  keluar tanpa menimpa partisi recovery.
- Hashtree vendor diregenerasi (salt stock `50aea61d…`, FEC 0)
  dan `vbmeta_vendor` di-resign testkey; chain top vbmeta loc 4
  kini menunjuk kunci testkey (loc 2 system juga testkey,
  loc 3 boot tetap stock, dtbo verbatim).
- Rilis kanonis `release-trim-20261212-0415` (dibangun ulang
  tanpa root sebagai user `dev` — build root-built `…-0401`
  dengan logika identik dihapus): super `56449710…`,
  vbmeta_system `bdd5a141…`, vbmeta_vendor `39e78002…`,
  vbmeta `e32c9508…` (tidak berubah), boot `9afe3d28…`.
  Terverifikasi offline
  penuh **dan** dengan unpack-ulang super hasil repack
  (skrip exit-0 terbaca di vendor hasil repack; ketiga
  hashtree cocok dengan vbmeta yang dikirim).
- Konsekuensi yang harus dipahami pemakai: TWRP kini bisa
  dipasang sekali ke partisi recovery dan **persisten native**
  — tanpa Magisk, tanpa keep_twrp, tanpa suppress runtime apa pun.
  OTA stock tetap tidak akan berjalan di atas trim mana pun.
