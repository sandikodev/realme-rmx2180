# 05 — Blindspot & Troubleshooting Lengkap: Yang Terlewat, Kenapa, dan Cara Permanennya

Pendamping [`04-journey-c13-brom-to-modules.md`](04-journey-c13-brom-to-modules.md).
Dokumen ini **aditif**: tidak menghapus klaim lama di guide 01–03,
melainkan menandai mana yang sudah tersupersede bukti baru dan
memetakan setiap blindspot yang pernah membuat kami berputar —
gejala, penyebab yang terlewat, penyelesaian yang akhirnya terbukti,
alternatif yang tidak diambil, dan rekomendasi permanennya.

Format tiap butir: **Gejala → Blindspot (kenapa terlewat) →
Penyelesaian terbukti → Alternatif → Rekomendasi permanen.**

---

## A. Unlock & Fastboot: dua kegagalan yang tertukar selama berhari-hari

### A1. In-Depth Test buntu di C.13, matriks versi tidak pernah dipetakan
- **Gejala:** APK In-Depth Test bermasalah di `RMX2180_11_C.13`
  bahkan versi terbaru yang diunduh; jalur resmi A.85 (XDA) normal.
- **Blindspot:** yang diuji hanya "versi terbaru"; tidak ada matriks
  versi APK × build firmware, tidak dibedakan kegagalan di lapisan
  APK / server persetujuan / fingerprint build yang ditolak server.
- **Penyelesaian terbukti:** jalur BROM (bagian B) — tidak menunggu
  jawaban matriks itu.
- **Alternatif yang belum diambil:** riset desk-review laporan
  komunitas per versi APK; pengujian terkendali hanya di unit
  cadangan yang masih terkunci (jangan pernah relock unit utama
  untuk riset versi).
- **Permanen:** setiap klaim "fitur OEM tidak bekerja di firmware X"
  wajib dicatat sebagai *hipotesis tak teruji* bila matriks
  versinya belum dipetakan — jangan ditulis sebagai vonis firmware.

### A2. "Fastboot cuma muncul sekilas" ternyata DUA penyakit berbeda
- **Gejala:** (pre-unlock) `Vol Down + Power` → `fastboot_unlock_verify
  fail` serial mismatch, `adb reboot bootloader` balik ke System;
  (pasca-unlock, 12 Des) teks orange sesaat → restart → logo realme →
  System, `fastboot devices` selalu kosong.
- **Blindspot:** keduanya dianggap satu masalah ("fastboot rusak").
  Padahal lapisan 1 = LK menolak masuk fastboot saat bootloader
  terkunci + izin resmi buntu. Lapisan 2 = driver antarmuka fastboot
  Windows **tidak terpasang (Code 28)** sehingga handshake USB gagal
  dan LK timeout balik ke sistem — device sehat, firmware sehat,
  host yang belum siap.
- **Penyelesaian terbukti:** Google USB Driver r13 dari repo
  (`tools/google-usb-driver/`) → status OK "Android Bootloader
  Interface" → `fastboot devices` + getvar fastbootd TWRP normal.
- **Alternatif:** Zadig/WinUSB bind manual (lebih rapuh tanda
  tangannya); fastboot dari Linux via usbipd (melanggar doktrin
  host-Windows); fastbootd TWRP tetap butuh driver yang sama —
  bukan jalan pintas masalah driver.
- **Permanen:** checklist host 5 menit sebelum sesi fastboot pertama
  di mesin baru: driver store (Google/MediaTek/ADB), status PnP di
  tiga mode (Android, Recovery, Fastboot), `bootreason` setelah
  percobaan. Lihat baris Code 28 di `docs/WORKFLOW.md`.

### A3. Perilaku tombol & mode masuk yang tidak dipetakan di awal
- **Blindspot:** kombinasi tombol adalah antarmuka resmi satu-satunya
  saat adb/fastboot belum hidup; trik recovery dua-tahap dan jangkar
  `para` BCB (offset `0x0` = `boot-recovery`) baru terdokumentasi
  setelah dicoba-coba.
- **Permanen:** untuk setiap firmware baru, petakan dulu tabel
  tombol (VolUp+Power, VolDown+Power, VolUp+VolDown+Power, varian
  saat layar fail) *sebelum* unlock — semua itu read-only dan aman.
  (`adb reboot bootloader` ≠ `adb reboot fastboot`: yang kedua
  adalah fastbootd userspace; di LK MT6765 keduanya bermuara ke
  gadget fastboot yang sama, jadi keduanya mati oleh sebab yang sama.)

## B. BROM & unlock darurat

### B1. Urutan colok menentukan sukses, bukan hardware
- **Gejala:** `Handshake failed, retrying…` berulang; terasa seperti
  port/kabel rusak.
- **Blindspot:** port BROM hidup 1–3 detik menunggu handshake; script
  yang dijalankan *setelah* kabel dicolok selalu kalah balapan.
- **Penyelesaian:** script menunggu dulu di PC, baru colok sambil
  Vol Up+Vol Down. **Permanen:** urutan ini tertulis di guide 01 —
  jangan improvisasi urutan pada sesi BROM mana pun.

### B2. Code 43 / SoC nyangkut di SRAM DA
- **Gejala:** layar hitam total, Windows: `Unknown USB Device (Device
  Descriptor Request Failed) Code 43`.
- **Penyebab:** sesi DA yang di-kill di tengah (jump ke `0x200000`
  lalu hang) membuat watchdog SoC macet.
- **Penyelesaian terbukti:** cabut USB → PMIC reset (Power 15–20 dtk)
  → charge tembok 30–60 mnt → port USB 2.0 langsung. Jalan terakhir
  (backdoor + lepas konektor baterai) tercatat di guide 01 sebagai
  upaya paling akhir, bukan langkah rutin.
- **Permanen:** jangan kill proses mtkclient di tengah sesi DA;
  anggap sesi yang menggantung sebagai prosedur PMIC-reset, bukan
  "coba lagi lebih keras".

### B3. `seccfg` + vbmeta + lk adalah satu set, bukan tiga berkas bebas
- **Blindspot:** unlock menyentuh ketiganya; menulis salah satu
  tanpa mencatat dua lainnya mengundang `fastboot_unlock_verify
  fail` berulang yang tampak misterius.
- **Permanen:** backup ketiganya sebagai set atomik sebelum unlock;
  setelah tiap perubahan tunggal, boot-test dulu sebelum lanjut.
  Jangan pernah relock selama ada di antara ketiganya yang termodifikasi.

### B4. Manifest backup format Windows tidak portabel
- **Gejala:** `SHA256SUMS.txt` Dec-09 memakai BOM + backslash —
  `sha256sum -c` di Linux langsung gagal parse.
- **Penyelesaian:** salinan ternormalisasi `SHA256SUMS.linux.txt`
  (341/341 OK) berdampingan dengan manifest asli (dijaga sebagai
  provenance).
- **Permanen:** dump baru selalu ditulis dari workdir dengan
  manifest LF lowercase sejak awal (script BROM kini begitu).

## C. Porting TWRP RMX2185 → RMX2180

### C1. "Unified bisa nyala" ≠ "porting benar"
- **Blindspot:** tree RMX2185 diasumsikan cukup karena image-nya
  boot. Tiga delta nyata baru ketahuan dari inspeksi live:
  fingerprint HAL, konfigurasi kamera, profil baterai/charging —
  plus tiga cacat config di bawah ini.
- **Permanen:** checklist porting
  (`TWRP_PORTING_CHECKLIST_RMX2185_TO_RMX2180.md`) wajib sebelum
  flash pertama: props, gadget strings, fstab, twrp.flags, mount
  persist/metadata diuji satu per satu dari dump device sendiri.

### C2. Persist: ukuran MB menipu, isi folder adalah bukti
- Backup `/persist` tampil `0MB` yang tampak rusak; ternyata
  mountpoint salah (P1 `/mnt/vendor/persist` ditolak matcher
  host-side `adb backup --twrp`). Solusi P2 (mount `/persist` +
  symlink) memulihkan 7 file asli (kalibrasi kamera, serial
  sensor, mcRegistry).
- **Permanen:** gerbang verifikasi backup = daftar isi tar, bukan
  angka Size.

### C3. Metadata: kesimpulan pertama terbalik oleh bukti
- Dugaan awal: entri `md_udc` salah alamat. Probe live + hexdump
  BROM membuktikan sebaliknya: metadata asli di `md_udc` (p14),
  `by-name/metadata` (p15) superblock nol. Build yang "memperbaiki"
  ke p15 adalah regresi.
- **Permanen:** jangan mengoreksi flag partisi tanpa (a) mount
  read-only live dan (b) inspeksi superblock dari dump. Dan jangan
  pernah centang wipe metadata di platform ini tanpa paham `md_udc`.

### C4. Nama MTP `RMX2185` adalah cache Windows, bukan isi ramdisk
- VID/PID/serial yang sama membuat Windows memakai ulang node WPD
  lama. Device melaporkan `RMX2180` sejak awal; hapus node
  (`scripts/remove_wpd_node.ps1`) → nama benar tanpa reflash.
- **Permanen:** nama perangkat yang salah di Explorer selalu
  diperiksa dari PnP registry host sebelum menyalahkan device.

### C5. Repack magiskboot vs full source build — tradeoff yang sadar
- Repack mewarisi kernel/ramdisk UI2 (hanya config yang di-patch):
  cepat dan byte-identical pada komponen kunci, tapi mewarisi
  quirk bawaan image asal (mis. kebutuhan `crypto.ready`).
- **Alternatif yang ditunda:** full build twrp-11 dari source tree
  lokal (dikerjakan sebagian lalu diset aside). Roadmap: build
  source sebagai jalur rilis berikutnya, dibandingkan gerbang
  verifikasi yang sama persis dengan repack.
- **Permanen:** setiap rilis recovery wajib melewati gerbang yang
  sama (hash komponen, dekripsi FBE, backup persist isi-cek, MTP
  dua arah) jalur apa pun cara membuatnya.

### C6. Transfer backup raksasa putus di tengah (USB suspend)
- Pull `super` putus 2× karena layar recovery tidur/USB suspend
  setelah ±2 menit. **Penyelesaian:** chunking 512MB di device +
  rakit ulang + cocokkan `.sha2` (hasilnya identik).
- **Permanen:** layar recovery dijaga bangun saat transfer >2 menit;
  chunking adalah prosedur standar, bukan darurat.

## D. Magisk & modul

### D1. `su` shell denied berminggu: dua setelan Magisk yang berinteraksi
- Toggle Shell ON saja tidak cukup; **Superuser Access = "Apps and
  ADB"** adalah gerbang terpisah. Akibatnya berhari-hari log root
  hanya bisa disimpulkan dari bukti filesystem/PM.
- **Permanen:** checklist pasang modul selalu mencakup kedua
  setelan itu; setelah sesi selesai kembalikan ke *Apps only* +
  Automatic Response = Deny (least privilege).

### D2. Target modul tidak pernah divalidasi terhadap isi partisi
- `SmartDrive`/`SystemClone` salah path (`app/` vs `priv-app/`)
  dan entri hantu `priv-app/OpenID` lolos berbulan-bulan karena
  daftar target ditulis dari nama paket, bukan dari listing image.
- **Penyelesaian:** dibuktikan dari unpack firmware (trim build),
  diperbaiki, terverifikasi on-device `applied=96 skipped_absent=0`.
- **Permanen (disarankan):** gerbang CI/source-check — parse daftar
  `post-fs-data.sh` lalu cocokkan setiap entri ke listing partisi
  donor (`debugfs ls`) sebelum zip dibangun; target absen = gagal
  build, bukan sekadar `skipped_absent` di log device.

### D3. Masking paket OOBE-kritis tidak terlihat dari namanya
- `GoogleRestore`/`OobConfig` tampak seperti paket Google opsional;
  akibat mem-masking-nya baru muncul di *deferred setup*
  (`ChooseRestoreTokenWrapper` crash-loop). Ditemukan hanya karena
  wizard benar-benar dijalani sampai tuntas.
- **Permanen:** target baru apa pun wajib lolos uji: OOBE awal +
  Finish-setup deferred + reboot. Guardrail runtime di modul
  adalah lapis kedua, bukan pengganti uji.

### D4. Jangan menyentuh file privat proses yang hidup
- Adblock menghapus DB Branch milik launcher yang sedang berjalan
  → `SQLiteReadOnlyDatabaseException` crash. Dihapus permanen dari
  service; blokir jaringan adalah satu-satunya permukaan aman.
- **Permanen:** service scripts hanya mengubah *jaringan & mount*,
  tidak pernah data privat aplikasi yang sedang hidup.

### D5. Toggle Systemless Hosts: modul sehat ≠ fitur aktif
- Firewall adblock aktif sejak awal, tetapi lapisan DNS mati diam
  karena toggle app Magisk OFF pasca-reset; verifier lama hanya
  `SKIP`, sehingga tampak "tidak apa-apa".
- **Permanen:** gate pasca-install memeriksa state toggle secara
  eksplisit dan memperlakukannya sebagai FAIL sampai dinyalakan;
  log service sudah menulis alasannya — baca log, jangan hanya
  membaca status modul "aktif".

### D6. Zip sukses terinstall ≠ payload ada
- Build zip tanpa `-r` menghilangkan `META-INF` dan payload
  subfolder; instalasi CLI tetap "berhasil", overlay mati.
- **Permanen:** builder deterministik + verifier isi zip +
  cek konten overlay pasca-reboot (semua sudah jadi standar repo).

### D7. Urutan inisialisasi Magisk pasca-wipe tidak intuitif
- Zip modul dari TWRP gagal (`Please install Magisk v18.0+!`)
  sampai app Magisk dibuka sekali (`util_functions.sh` belum ada).
- **Permanen:** Alur D di WORKFLOW adalah urutan wajib; jangan
  improvisasi dari TWRP pada data yang baru di-wipe.

### D8. Klaim mbanking guide lama kedaluwarsa
- Guide 02 lama menyatakan app bank "umumnya lolos via Zygisk +
  DenyList + Hide Magisk App". Audit device 12 Des membuktikan
  konfigurasi *kita*: denylist kosong, tanpa modul penyembunyi,
  `flash.locked=0`, vbmeta disable-verification — kombinasi yang
  untuk pengguna awam **tidak aman untuk mbanking di device yang
  sama**. Baris guide 02 itu kini ditandai tersupersede di tempatnya.
- **Permanen:** verdict sensitive-app wajib menyebut konfigurasi
  aktual (bukan kemampuan teoretis Magisk) dan alternatif teraman
  (device kedua / web resmi) selalu didahulukan.

## E. Firmware trim (sunat permanen)

### E1. Sumber trim yang otoritatif adalah device, bukan OFP
- Metadata pabrik `my_*` pada OFP hanya placeholder kecil;
  provisioning terjadi saat first-boot. Trim dari OFP akan
  menghasilkan `my_*` yang salah total.
- **Permanen:** sumber super untuk trim selalu dump device
  (donor TWRP/BROM), OFP hanya referensi build awal Android.

### E2. Mekanisme instalasi preload tidak ditebak, dibaca dari partisi
- Hipotesis awal (unduhan BootReg / `special_preload`) salah dua-duanya:
  `special_preload` kosong, APK BootReg hanya HTML. Staging
  `del-app` ditemukan dengan membaca root tiap partisi logis.
- **Permanen:** sebelum berhipotesis tentang mekanisme instalasi,
  listing root semua partisi dulu — murah, dan di kasus ini menjawab
  dalam satu perintah.

### E3. Deskriptor stock tidak otomatis bisa diverifikasi
- Digest dtbo stock tidak cocok dengan OFP maupun BROM pada semua
  varian hashing yang diuji (termasuk brute-force per-prefix).
  Asumsi "stock selalu konsisten" runtuh; perilaku LK yang
  mentoleransi descriptor stale adalah kesimpulan empirisnya.
- **Permanen:** audit deskriptor stock (vbmeta/dtbо/boot) terhadap
  image stock *sebelum* merancang resign apa pun; mismatch dicatat
  sebagai quirk OEM, bukan "dibetulkan" diam-diam.

### E4. Rantai verifikasi harus diaudit dari keadaan device *sekarang*
- Urutan flash awal tidak mencantumkan `boot.img`; baru analisis
  chain menunjukkan boot Magisk di device membawa deskriptor stock
  atas data berbeda, sehingga top vbmeta flags=0 akan menolaknya.
- **Permanen:** tabel chain per-link (partition → kunci → isi
  device saat ini → lulus/gagal) adalah artefak wajib sebelum
  flash plan ditulis.

### E5. Batasan lingkungan build (kernel WSL, tmpfs, RAM)
- Mount RW image OEM ditolak kernel WSL (`csum_seed`), `/tmp`
  tmpfs 2GB pernah mengkorupsi image (ENOSPC), RAM ±3,9GB membatasi
  paralelisme. **Penyelesaian:** trim via `debugfs` userspace,
  scratch selalu disk-backed di workdir, preflight ruang disk.
- **Permanen:** cek kemampuan lingkungan (mount test kecil, df
  scratch) adalah langkah nol dari setiap build besar.

### E6. Produk build tidak bit-reproducible untuk system/product
- Root digest hashtree berubah antar-run (timestamp metadata ext4
  yang disentuh debugfs/e2fsck). Bukan cacat, tetapi harus
  dinyatakan: verifikasi bersifat self-consistent per-run, dan
  hash rilis dicatat per build dari `SHA256SUMS.txt` rilis itu
  sendiri — jangan pernah mengharapkan hash super yang sama.

### E7. FEC yang dilewati adalah keputusan, bukan kelupaan
- Stock membawa FEC roots 2; build trim memilih tanpa FEC
  (verity tetap ditegakkan, koreksi error hilang). Ini
  diferensiasi yang harus dibaca pengguna sebelum flash.
- **Alternatif tersedia:** rebuild dengan FEC bila test-flash
  menunjukkan kebutuhan — gerbangnya, `verify_image` akan membaca
  `FEC num roots: 2` dan ukuran partisi harus tetap muat
  (data-trimmed memang menyisakan ruang dari stock).
  *(Catatan: test-flash pertama lolos tanpa FEC — veritymode
  enforcing terverifikasi live, lihat AUDIT flash trim.)*

### E8. Inventaris staging harus per-partisi, bukan per-asumsi
- Trim pertama memangkas `del-app` di my_preload + my_region,
  tetapi provisioning OOBE tetap memasang BackupAndRestore,
  GameSpaceUI, OneKeyLockScreen, OppoVideoEditor dari staging
  ketiga: **`/my_stock/del-app`** (ditemukan saat OOBE dijalani
  sungguhan pasca-flash; keempatnya dicabut dari `/data/app` dan
  daftar trim diperbaiki untuk rilis berikutnya).
- **Permanen:** enumerasi staging dilakukan dengan listing root
  *semua* partisi logis `my_*` (termasuk yang "kecil"), bukan dari
  daftar yang diasumsikan lengkap dari satu partisi.

### E9. Iklan drawer dikira dari APK yang bisa dicabut, ternyata service framework
- Kartu Grab di drawer bertahan setelah Athena di-disable dan
  AppPlatform di-suspend persisten; panggilan
  `mGetRecommendedApps` tetap `ok`. Providernya service
  system_server `neuronsystem` (`oplus-services.jar`), bukan
  kedua paket yang tampak mencurigakan.
- Uji eliminasi per-paket bisa menipu dua kali: cache launcher
  menyamarkan hasil, dan komponen platform uid-1000
  diaktifkan-ulang sistem saat boot (disable-user tidak
  persisten, suspend persisten).
- **Permanen:** identifikasi fetcher dari logcat + service
  registry sebelum menjustifikasi penghapusan paket apa pun;
  untuk kanal fetch framework, perbaikan native-nya adalah
  lapisan resolusi (hosts yang dibake ke image), bukan
  amputasi paket platform.

- **Update pasca-flash 0836:** bake hosts pertama terbukti
  gagal di device karena inode hasil tulis-ulang debugfs
  kehilangan label `security.selinux` — resolver/shell ditolak
  membaca file itu dan jatuh ke DNS biasa (adx.* tetap
  ter-resolve). Diperbaiki dengan menangkap label asli inode
  donor dan memasangnya via `ea_set` pada inode baru
  (build 1755); verifikasi ulangnya dijadwalkan pada flash
  berikutnya (probe ping adalah diskriminatornya).

## F. Lingkungan Windows↔WSL & proses

### F1. Host adalah sumber kebenaran yang harus diinventaris juga
- Driver store kosong untuk fastboot (A2), node WPD basi (C4),
  kunci RSA adb terwipe tiap reset, interop WSL→PowerShell putus
  oleh UAC secure-desktop (`accept4 failed 110`), quoting
  berlapis zsh→PowerShell→sh merusak perintah kompleks.
- **Permanen:** skrip `.ps1`/encoded-command, retry loop, dan
  checklist inventaris host (driver, PnP 3 mode, versi
  platform-tools) di awal sesi — bukan setelah dua hari listrik.

### F2. Duplikasi liar di kedua sisi (sekarang sudah ditertibkan)
- Folder backup dan skrip probe berserakan di profil Windows;
  scratch raksasa menumpuk di workdir (±85GB). Restrukturisasi
  12 Des memusatkannya (±36GB, semua terverifikasi hash sebelum
  salinan dihapus) — detail di `STRUCTURE.md`.
- **Permanen:** doktrin satu-rumah di `STRUCTURE.md` adalah aturan
  review untuk setiapfile baru: "di mana rumah kanonisnya, dan
  salinan apa yang boleh ada di tempat lain?"

### F3. Jam & timezone log mengecoh kronologi
- Log recovery GMT, log modul EST/WIB campur, timestamp file
  pull berbeda dari timestamp backup. Audit memakai konversi
  eksplisit; **permanen:** selalu catat timezone dalam laporan
  audit dan jangan urutkan peristiwa lintas-sumber tanpa konversi.

### F4. Kriteria "tidak ada error" harus didefinisikan sebelum diaudit
- ColorOS stock murni pun menulis ratusan warning; target harfiah
  "nol warning" tidak bisa dicapai dan tidak bisa diuji.
- **Standar yang terbukti (12 Des):** nol anomali *yang disebabkan*
  modul/Magisk, dengan setiap kategori residual terklasifikasi
  penyebabnya (termasuk pembuktian baseline stock). Template ini
  dipakai untuk semua audit berikutnya — termasuk test-flash trim.

### F5. Keputusan yang hanya hidup di chat akan hilang
- Hampir semua pelajaran di atas awalnya adalah pesan chat.
  Yang menyelamatkannya adalah append laporan *di hari yang sama*.
- **Permanen:** tidak ada pekerjaan sesi yang dianggap selesai
  sebelum masuk `REPORT.md`/guide terkait dan ter-commit.

---

## Penutup: peta jalan perbaikan yang masih terbuka

Ditutup tanpa mengurangi apa pun, berikut yang tersisa sebagai
pekerjaan sadar (bukan blindspot baru):

1. **Test-flash trim** + audit pasca-boot standar F4
   (device siap di fastbootd; driver sudah benar).
   *(Selesai 2026-12-12 malam — lihat addendum di
   `logs/flash-trim-20261212/AUDIT.md`, termasuk penemuan E8.)*
2. **Toggle Systemless Hosts** dinyalakan pengguna + verifikasi
   DNS adblock (satu-satunya gate modul yang masih SKIP).
3. **Gerbang source-check target modul** (D2) sebagai otomasi
   permanen di `make` — melengkapi builder deterministik.
4. **Matriks In-Depth Test** (A1) dan **survei firmware unified
   RMX2185** (guide 03/04 bagian roadmap) sebagai riset desk,
   dieksekusi di unit/hw yang tepat.
5. **Full source build TWRP** sebagai pembanding rilis berikutnya
   (C5), dengan gerbang verifikasi yang sama.
