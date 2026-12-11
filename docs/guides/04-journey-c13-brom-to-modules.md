# 04 — Perjalanan Tiga Hari: Dari In-Depth Test yang Buntu ke BROM, TWRP RMX2180, dan Modul Magisk

**Penulis:** `sandikodev` (developer/engineer pemilik device & proyek),
dikerjakan bersama asisten AI. **Weekend kerja:** Selasa sore
(ba'da ashar, ±8–9 Desember 2026) sampai Sabtu 12 Desember 2026.
**Device:** Realme C15 `RMX2180` (MT6765), firmware stock tertinggi
`RMX2180_11_C.13` (Android 11 / Realme UI 2.0), serial unit
`SWYHEY99CQTS95N7`.

Artikel ini adalah rekonstruksi perjalanan itu apa adanya dari bukti
di repo ini — kronologi penuh di
[`logs/twrp-verify-2026-12-11/REPORT.md`](../../logs/twrp-verify-2026-12-11/REPORT.md),
alur kerja terverifikasi di [`docs/WORKFLOW.md`](../WORKFLOW.md), dan
peta workspace di [`STRUCTURE.md`](../../STRUCTURE.md). Siapa pun yang
mengikuti repo ini dari atas ke bawah seharusnya bisa mengulang
jalurnya tanpa bertanya ke kami.

> **Cara membaca:** bagian 1–3 adalah *jalan buntu* resmi. Bagian 4–8
> adalah *jalan tikus* BROM dan semua yang lahir darinya. Bagian 9
> membedah satu misteri fastboot yang baru terjawab di hari terakhir.
> Bagian 10–12 adalah doktrin lingkungan kerja dan peta eksplorasi
> berikutnya.

---

## 1. Titik berangkat: HP stock yang bloated

Semua dimulai dari HP yang masih utuh bawaan pabrik: bootloader
terkunci, recovery stock Realme UI, dan lautan aplikasi OEM — App
Market, Game Center/Space, tema, telemetri, OTA-app, preload
Facebook/Lazada/Drive/dkk. yang terpasang ke `/data/app` saat OOBE,
ditambah `GoogleRestore`/`OobConfig` yang ternyata mengikat Setup
Wizard. Tujuannya jelas sejak awal dan menjadi garis lurus seluruh
perjalanan:

1. **Unlock bootloader**,
2. **TWRP permanen** (tidak tertimpa recovery stock setiap boot),
3. **Root via Magisk** dengan cara *systemless* (partisi stock utuh),
4. **Bloatware hilang bersih** — pertama lewat modul, lalu dieksplorasi
   versi permanennya di level partisi.

Modal pengetahuannya adalah jalur yang beredar di internet dan forum
XDA — dan di situlah masalah pertama muncul.

## 2. Jalan resmi yang buntu: In-Depth Test di C.13

Jalur normal unlock Realme adalah meminta izin resmi:

1. Aktifkan **Developer Options → OEM unlocking + USB debugging**.
2. Install **Realme In-Depth Test APK**, ajukan permohonan unlock,
   tunggu persetujuan server, lalu device reboot ke fastboot dan
   perintah unlock dijalankan.
3. Masuk fastboot lewat `adb reboot fastboot` atau kombinasi tombol.

Di firmware `RMX2180_11_A.85` (Android 10), thread XDA
“UBL + Root Realme C15” melaporkan jalur ini **normal**: In-Depth
Test jalan, reboot fastboot bisa. Di unit kami yang sudah berada di
`RMX2180_11_C.13` (Android 11 / Realme UI 2.0), hasilnya berbeda:

- APK In-Depth Test **bermasalah bahkan pada versi terbaru yang
  diunduh** — permohonan tidak pernah sampai pada tahap yang bisa
  disetujui. (Catatan jujur: kami belum menguji matriks versi APK;
  apakah ada versi tertentu yang bekerja di C.13 masih pertanyaan
  terbuka — lihat roadmap di bagian 12.)
- Masuk fastboot secara manual pun ditolak di level bootloader:
  `Vol Down + Power` memunculkan
  **`"the serial is not match, fastboot_unlock_verify fail"`**
  (restart berulang di layar fail jika ditahan), dan
  `adb reboot bootloader` langsung kembali ke System Launcher.
  Perilaku ini terverifikasi dan tercatat di
  [`01-brom-backup-and-recovery.md`](01-brom-backup-and-recovery.md).
- Laporan komunitas yang dikumpulkan di fase pra-unlock
  (`docs/archive/PLAN_PRE_UNLOCK.md`, `docs/guides/SOURCES.md`)
  konsisten: di C.13 / Realme UI 2.0, In-Depth Test kerap crash,
  menolak model (`"this phone model does not support in-depth test"`),
  atau gagal submit ke server.

**Hipotesis kerja kami saat itu:** kegagalan ini terikat firmware —
A.85 baik-baik saja, C.13 tidak. Sebagian hipotesis itu bertahan
sampai hari terakhir (bagian 9 membedah lapisan keduanya), tetapi
satu hal sudah pasti sejak sore itu: **menunggu izin cloud pada
firmware ini adalah jalan buntu.** Perjalanan berbelok.

## 3. Belok ke BROM: lantai basement MediaTek

MediaTek menyediakan pintu basement bernama **BROM** (Boot ROM),
yang bisa dijangkau dari PC *sebelum* Android/bootloader normal
bangun — cukup matikan HP total, tahan **Vol Up + Vol Down**, lalu
colok USB. Lewat `mtkclient` (alat Python/BROM GPL dari proyek
`mtkclient`), PC bisa membaca dan menulis partisi langsung,
melewati persetujuan cloud Realme sama sekali.

Urutan mainnya disiplin dan tidak bisa dibalik (detail di guide 01
dan `scripts/backup_brom.ps1`):

1. **Backup dulu, tulis belakangan.** Dump seluruh partisi kritis
   (47 file, ±2GB: `boot`, `recovery`, `vbmeta*`, `dtbo`, `lk/lk2`,
   `seccfg`, `nvram/nvdata/nvcfg`, `protect1/2`, `persist`,
   `proinfo`, `tee/gz/scp`, dll.) + SHA256. Script menunggu dulu di
   PC, *baru* kabel dicolok sambil tahan Vol Up+Vol Down — port BROM
   hanya hidup 1–3 detik menunggu handshake, dan urutan terbalik =
   sesi gagal yang terlihat seperti hardware rusak.
2. **Unlock di level DA:** `mtk.py da vbmeta 3` menaikkan Download
   Agent (payload Kamakiri untuk MT6765), mem-patch vbmeta
   (verification + verity off) dan membuka kunci `seccfg`.
3. **Tanam TWRP:** `mtk.py w recovery <TWRP-…RMX2185-UI2.img>` lalu
   `reset` — dan saat itu juga cabut kabel lalu masuk recovery
   dengan **trik tombol dua tahap** (tahan Vol Down+Power di layar
   `fastboot_unlock_verify fail`, lalu saat restart tekan
   Vol Up + Vol Down + Power sampai isyarat teks `recovery` muncul
   di bawah logo). Jangan biarkan HP masuk System dulu, karena
   `/vendor/bin/install-recovery.sh` bawaan akan menimpa recovery
   kembali ke Realme UI Recovery.
4. **Tanam Magisk** dari TWRP → root aktif. *Boom* — dari titik ini
   semua modul di repo bisa lahir.

Catatan lapangan yang layak diabadikan: sesi BROM bisa gagal dengan
cara yang tampak seperti hardware mati — `Handshake failed`
berulang karena urutan colok, atau layar hitam total **Code 43**
karena SoC nyangkut di SRAM DA setelah jump yang di-kill. Obatnya
PMIC reset (tahan Power 15–20 detik), charge tembok, port USB 2.0
langsung tanpa hub — didokumentasikan di guide 01 dan benar-benar
terjadi pada kami.

## 4. TWRP RMX2180 lahir dari tree RMX2185

Keluarga ini satu platform: **C11 `RMX2185`, C12 `RMX2189`, C15
`RMX2180`** sama-sama MT6765/Helio G35, dan komunitas menyatukannya
di bawah tree `RMX2185`. Image TWRP unified RMX2185 UI2 memang
nyala di RMX2180 — secara harfiah bisa dipakai. Tapi “bisa nyala”
bukan “beres”, dan bagian inilah yang membuat kami tidak puas dan
akhirnya memperbaiki portingnya:

- **Nama MTP masih `RMX2185` di Windows** — setelah ditelusuri,
  device-nya sudah benar (`realme/RMX2180` di props dan gadget
  configfs); yang salah adalah *cache node WPD Windows* per
  VID/PID/serial. Dihapus elevated, nama ter-generasi ulang
  `RMX2180`. Pelajaran: jangan pernah menuduh ramdisk sebelum
  memeriksa sisi host.
- **Defect A — backup `/persist` kosong.** `twrp.flags` memasang
  persist di `/persist` sementara init rc lebih dulu me-mount-nya
  di `/mnt/vendor/persist` (untuk mobicore/fingerprint), sehingga
  folder yang di-backup TWRP kosong. Opsi mountpoint
  `/mnt/vendor/persist` langsung (P1) **ditolak oleh matcher
  host-side `adb backup --twrp`**; solusi final (P2) mount di
  `/persist` + symlink `/mnt/vendor/persist -> /persist` —
  diverifikasi tar backup persis berisi 7 file kalibrasi asli.
- **Defect B — metadata menunjuk partisi yang salah.** Di tree
  RMX2185, entri `/metadata` mengarah ke `md_udc` (p14); dugaan awal
  salah alamat. Probe live + dump BROM membalikkan kesimpulan:
  **isi metadata asli memang di `md_udc`**, sedangkan
  `by-name/metadata` (p15) superblock-nya nol. Build antara yang
  “memperbaiki” ke p15 adalah regresi; build final mengembalikan
  md_udc tanpa flag backup, dengan *runtime guardrail* agar tidak
  ada yang pernah me-wipe metadata sambil salah paham.
- **Metode build:** full source build twrp-11 diset aside; jalur
  yang dikirim adalah **repack magiskboot** dari image asal UI2
  (kernel/dtb/`recovery_dtbo` byte-identical, hanya file config
  yang di-patch), diflash via `dd` + readback hash, dan dirilis
  dengan nama **timestamp build** (bukan v1/v2): final
  `TWRP-3.6.0_11-RMX2180-20261211-1005-magiskboot.img`
  (SHA256 `91a4dd77…a4e7`), terverifikasi FBE-decrypt, MTP dua arah,
  dan backup nyata.

Perbedaan RMX2180 vs RMX2185 yang harus terus dijaga di setiap
porting berikutnya: fingerprint belakang (tidak ada di RMX2185),
kamera quad vs dual, baterai 6000mAh/18W vs 5000mAh/10W.

## 5. Modul Magisk tumbuh dewasa (dan belajar dari crash-nya sendiri)

Magisk sendiri layak dipahami dulu: alih-alih menulis ulang partisi
sistem (yang akan langsung gagal dm-verity), Magisk hanya menambal
`boot` dan menyisipkan perubahan lewat *mount overlay* pada fase
`post-fs-data` — *systemless*. Tiga modul lahir dari kebutuhan
nyata, masing-masing dengan satu kecelakaan pembelajaran:

- **`keep_twrp`** — karena tiap boot, layanan
  `vendor_flash_recovery` menjalankan `install-recovery.sh` dan
  menimpa TWRP. Overlay berisi `exit 0` menang lomba timing karena
  `post-fs-data` berjalan lebih awal dari `class main`.
- **`debloat_rmx2180`** lahir dari daftar awal ±86 mask lalu
  diexpansi dari inventaris live pasca-reset (total 96 target +
  `service.sh` pencabut preload `/data/app`, WhatsApp sengaja
  tidak disentuh). Kecelakaan besarnya: mem-masking `GoogleRestore`
  dan `OobConfig` membuat Setup Wizard **crash-loop**
  (`ChooseRestoreTokenWrapper`, “Getting your phone ready…” macet).
  Sejak itu keduanya dijaga oleh *guardrail runtime* yang menolak
  mem-masking walau daftar diedit kelak — dan OOBE selalu diuji
  sampai tuntas, bukan diasumsikan.
- **`adblock_rmx2180`** — firewall per-UID (launcher/PhoneManager)
  + hosts blocklist. Kecelakaan keduanya: menghapus database
  Branch milik launcher yang sedang hidup membuat launcher crash
  (`SQLiteReadOnlyDatabaseException`); langkah hapus-DB dibuang,
  firewall+hosts terbukti cukup.
- **Bug packaging zip tanpa `-r`** sempat menghilangkan payload
  `keep_twrp` dari zip (overlay mati, terdeteksi dari perilaku
  device, bukan dari build log). Sejak itu zip dibangun hanya lewat
  builder deterministik (`make modules`, hash identik antar-build).
- **Reproduksi factory-reset dua siklus** menjadi ritual: baseline
  logcat stock murni diambil dulu, baru modul dipasang dengan
  urutan benar (OOBE → buka Magisk app sekali → pasang zip →
  reboot), lalu logcat dibandingkan. Dari situlah daftar
  *Known Harmless Log Noise* terverifikasi — noise yang sudah ada
  di stock murni dibuktikan ada di stock murni, tidak lagi dituduh
  sebagai efek modul.

## 6. Disiplin backup: dua jaring pengaman, dua titik waktu

- **9 Des (pra-mod):** BROM 48 file + nandroid stock lengkap —
  titik kembali “pabrik” (kecuali identitas unit).
- **11 Des (pasca-reset, debloat terverifikasi):** donor TWRP
  8,5GB (17/17 `.sha2` OK; transfer `super` sempat putus dua kali
  karena USB suspend layar recovery, diselesaikan dengan chunking
  512MB dan rakitan ulang yang hash-nya cocok persis) + BROM segar
  48 file 0 zero-byte, diverifikasi silang satu per satu terhadap
  dump 9 Des (yang berubah persis yang secara sah berubah: boot
  Magisk, vbmeta flags unlock, `seccfg`, `md_udc` hasil Format Data).
- Panduan restore selektif (`backup/twrp-donor-20261211/README_BACKUP.md`)
  menegaskan: partisi identitas (`persist`, `seccfg`, `nv*`,
  `protect*`, `proinfo`) **tidak pernah dipindah ke device lain**.

## 7. Firmware trim: “disunat bersih” di level partisi

Setelah jalur modul stabil, pertanyaan lanjutannya: bisa tidak
bloatware hilang *permanen* dari image, tanpa Magisk sama sekali?
Jawabannya diteliti sampai ke dasar dan dibangun offline penuh:

- **Geometri `super` dipetakan dari donor device sendiri** (bukan
  dari OFP — metadata pabrik `my_*` hanya placeholder yang
  diprovisioning saat first-boot). `lpmake/lpunpack/lpdump`
  dibangun dari source AOSP di WSL; trim dilakukan via `debugfs`
  (kernel WSL menolak mount RW image OEM).
- **Sumber preload `/data/app` ditemukan**: staging
  `/my_preload/del-app` + `/my_region/del-app` di dalam firmware
  (bukan `special_preload` yang kosong, bukan unduhan BootReg —
  APK BootReg hanya memuat HTML). Trim menghapus staging itu,
  **kecuali stub WhatsApp**, konsisten dengan kebijakan modul.
- **Rantai dm-verity dibedah**: hanya `system`+`product` yang
  ter-cover `vbmeta_system`; `vendor` oleh `vbmeta_vendor`;
  boot oleh chain top. Hashtree diregenerasi (salt stock, testkey,
  tanpa FEC), `vbmeta_system` dan top `vbmeta` di-resign testkey
  dengan chain vendor/boot tetap kunci stock, rollback index 0.
- **Deskriptor dtbo stock terbukti stale** (digest tidak cocok
  dengan OFP maupun dump BROM pada semua varian hashing yang
  diuji — OEM menandatangani tabel DT lalu blob signature MTK
  menimpanya). Keputusan: deskriptor disalin verbatim, partisi
  dtbo tidak disentuh — semantik pabrik dipertahankan.
- Hasil: `firmware/release-trim-20261212-0050/` terverifikasi
  offline end-to-end (termasuk unpack-ulang super hasil repack).
  **Belum di-flash** sampai artikel ini ditulis — test-flash
  adalah langkah berikutnya, dengan konsekuensi sadar: paket
  berisi boot stock, jadi root hilang by design; OTA stock dan
  Play Integrity memang tidak akan lulus di jalur ini.

## 8. Hari terakhir (12 Des): modul diuji di device bloated, dan misteri fastboot pecah

Dua hal terjadi pada hari yang sama:

**a) Tes modul terbaru di device stock bloated.** Zip debloat
perbaikan (path `SmartDrive`/`SystemClone` dari `app/` ke
`priv-app/` yang terbukti dari unpack firmware; entri hantu
`priv-app/OpenID` dihapus) diinstall langsung, logcat dibersihkan,
device di-reboot, lalu diaudit mendalam: `applied=96,
skipped_absent=0` (sebelumnya 94+3), `verify_modules.sh` 17 PASS,
crash buffer kosong, 0 FATAL — dan 754 baris level-E semuanya
terklasifikasi sebagai noise OEM/GMS yang sudah terbukti ada di
stock murni. Analisis mbanking menyertainya: dengan
`flash.locked=0`, vbmeta flags-disable, app Magisk terlihat, dan
denylist kosong, **device ini bukan tempat yang aman untuk
mbanking bagi pengguna awam** — modul kami memang bukan alat
penyembunyi root.

**b) Misteri fastboot “cuma muncul sekilas” akhirnya terpecah —
dan ternyata ada dua lapisan**, yang selama ini tertukar:

| Lapisan | Kapan | Gejala | Penyebab sebenarnya |
| :--- | :--- | :--- | :--- |
| 1. Pre-unlock (bagian 2) | Sebelum BROM unlock | `Vol Down` → `fastboot_unlock_verify fail`; `adb reboot bootloader` balik ke System | Bootloader **terkunci** dan jalur izin resmi (In-Depth Test) buntu di C.13 — LK menolak fastboot |
| 2. Pasca-unlock (12 Des) | Sesudah BROM unlock | Teks orange sesaat → restart → boot sistem; `fastboot devices` selalu kosong | **Driver fastboot Windows tidak terpasang** (Code 28, `CM_PROB_FAILED_INSTALL` pada `VID_18D1&PID_4EE0`) — handshake USB gagal, LK timeout balik ke sistem |

Lapisan kedua diperbaiki dengan memasang Google USB Driver r13
(arsip paketnya kini di `tools/google-usb-driver/`): device berubah
Status OK sebagai “Android Bootloader Interface”, `fastboot devices`
menampilkan serial, dan fastbootd TWRP menjawab getvar normal
(`is-userspace: yes`). Jadi keluhan “fastboot cuma muncul sekilas”
dari hari-hari awal itu *sebagian* adalah lapisan 1 (memang ditolak
firmware/lock state) — dan gejala serupa setelah unlock punya
sebab yang sama sekali berbeda di sisi host. **Moralnya: bedakan
lapisan kegagalan sebelum menyalahkan firmware.**

## 9. Doktrin lingkungan: Windows untuk tangan, WSL untuk otak

Perjalanan ini dikerjakan dengan pemetaan lingkungan yang disiplin,
dan itu bagian dari hasil yang bisa direplikasi:

- **Host Windows = tangan ke device.** `adb.exe` & `fastboot.exe`
  (platform-tools), `mtkclient` + venv-nya, dan driver USB
  (ADB, MediaTek BROM, Google fastboot) memang harus hidup di
  Windows karena mereka yang menyentuh hardware. Ini *instalasi
  tool*, bukan tempat menyimpan proyek.
- **WSL `~/realme-rmx2180` = laboratorium.** Semua inspeksi, R&D,
  unpack/repack, build tool dari source, script, dan artefak hidup
  di satu workdir kanonis dengan perkakas Linux yang lebih lengkap.
  Output operasi Windows (dump BROM, flash) diarahkan langsung ke
  workdir (UNC), tidak pernah mampir disimpan di profil Windows.
- **Satu rumah per hal** (peta lengkap di `STRUCTURE.md`): skrip di
  `scripts/`, modul di `magisk/modules/`, backup di `backup/`,
  firmware di `firmware/`, tool vendored di `tools/`. Payload besar
  gitignored — git hanya menyimpan sumber, dokumen, dan hash.
- **Restrukturisasi 12 Des** adalah penegakan doktrin itu pada
  kenyataan yang sempat berantakan: ±85GB → ±36GB, salinan Windows
  dihapus, scratch raksasa dibuang (semua regenerable), dan status
  device saat artikel ini selesai: stock bloated + modul rooted
  terverifikasi, firmware trim siap flash, device standby di
  fastbootd TWRP.

## 10. Peta eksplorasi berikutnya (brainstorm terbuka)

1. **Matriks In-Depth Test × firmware.** Versi APK mana (jika ada)
   yang bekerja di C.13? Ini butuh unit lain yang masih terkunci
   atau pengujian sangat hati-hati pasca-relock — jangan lakukan
   pada unit utama tanpa rencana pulang BROM.
2. **Firmware unified RMX2185 lain.** Build-build lain yang
   mendukung `RMX2185` bisa dicoba sebagai kandidat *direct-apply*
   ke `RMX2180` (satu platform MT6765), dengan matriks perbedaan
   HAL/kamera/fingerprint/baterai sebagai checklist wajib — atau
   diporting resmi bila langsung-apply terbukti menyakiti.
3. **Full source build TWRP (twrp-11)** yang dulu diset aside:
   bandingkan kejujuran rilisnya vs jalur repack magiskboot yang
   sudah terverifikasi byte-identical kernel/dtbo-nya.
4. **Test-flash firmware trim** (langkah fisik berikutnya yang
   sudah disiapkan): verifikasi boot dengan verity aktif, OOBE
   penuh, dan audit logcat banding baseline bagian 5 — lalu
   putuskan nasib varian ini dan varian “trim + Magisk” bila
   diinginkan (boot-chain testkey adalah pekerjaan terpisah).
5. **Perburuan bug/leak kecil yang tersisa:** asal-usul deskriptor
   dtbo stale pada build lain, timeout fastboot LK pada build
   lain, mekanisme installer staging `del-app` saat OOBE, dan
   perilaku `md_udc` vs `metadata` pada firmware lain.

## 11. Pelajaran yang dibawa pulang

1. **Bedakan lapisan kegagalan** — consent cloud, verifikasi
   bootloader, dan driver host adalah tiga sistem berbeda yang
   gejalanya bisa identik (“cuma muncul sekilas lalu restart”).
2. **Backup BROM sebelum menyentuh apa pun**, dan verifikasi
   hash-nya; skrip yang bisa membuang file 0-byte tanpa gagal
   adalah skrip yang berbohong.
3. **Baseline sebelum klaim** — logcat stock murni dulu, baru
   tuduh modul. Sebaliknya, bug path modul (`SmartDrive`) justru
   ketahuan dari unpack firmware, bukan dari log.
4. **Uji OOBE sampai tuntas** untuk setiap perubahan yang
   menyentuh paket di jalur boot pertama — `GoogleRestore` adalah
   pengingat permanennya.
5. **Deterministikkan yang bisa dideterministikkan** — zip modul,
   nama rilis timestamp, hash di semua perpindahan file.
6. **Satu rumah untuk semua artefak**, sisanya adalah sampah yang
   menunggu waktu untuk membingungkanmu sendiri.

---

*Artikel ini hidup bersama bukti-buktinya: kronologi mentah di
`logs/twrp-verify-2026-12-11/REPORT.md`, audit modul terbaru di
`logs/module-test-2026-12-12/AUDIT.md`, dan alur yang bisa
diikuti ulang di `docs/WORKFLOW.md`. Perjalanan berikutnya —
test-flash trim dan eksplorasi firmware unified — akan dicatat
dengan standar bukti yang sama. Bedah blindspot dan
troubleshooting per fase (apa yang terlewat, kenapa, dan
rekomendasi permanennya) ada di pendampingnya:
[`05-blindspots-and-troubleshooting.md`](05-blindspots-and-troubleshooting.md).*

---

### Postskrip 2026-12-12 malam — firmware trim di-flash dan lulus OOBE

Rencana di bagian 7 akhirnya dieksekusi di hari yang sama artikel
ini dibekukan: paket trim di-flash lewat fastbootd TWRP (driver
Code 28 di bagian 8 adalah prasyaratnya), boot dengan verity
*enforcing* di atas hashtree hasil regenerasi, lalu factory reset
dan OOBE penuh sampai deferred setup tuntas — tanpa satu pun
preload regional terpasang ulang dan tanpa crash wizard. Dua
catatan lapangan yang layak masuk jurnal: boot stock pertama
menimpa TWRP kembali ke recovery stock (konsekuensi langsung dari
arsitektur `install-recovery.sh`, bukan kegagalan trim), dan satu
staging ketiga (`/my_stock/del-app`) terlewat dari daftar pangkas
pertama — ketahuan justru karena OOBE dijalani sungguhan, lalu
diperbaiki dan dibangun ulang sebagai rilis trim berikutnya.
Audit lengkap: `logs/flash-trim-20261212/AUDIT.md`.

*(Postskrip lanjutan di hari yang sama: trim v3 kemudian
mematikan `install-recovery.sh` langsung di dalam partisi
vendor — TWRP kini persisten secara native tanpa Magisk,
dibuktikan dua siklus reboot recovery. Dan build-nya sendiri
kini berjalan tanpa root sama sekali sebagai perilaku least-
privilege yang bersih.)*
