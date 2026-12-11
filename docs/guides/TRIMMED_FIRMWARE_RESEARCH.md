# Firmware Trim Permanen (super) — Riset & Rencana (2026-12-11)

Tujuan: varian firmware stock C.13 yang **benar-benar bersih di level partisi**
(uma pemangkasan permanen), sebagai pelengkap — bukan pengganti — modul
Magisk debloat yang sudah rilis. Dokumen ini adalah hasil riset; belum ada
image yang dibangun/diflash pada tahap ini.

## 1. Backup yang sudah kita miliki (inventaris jujur)

| Aset | Lokasi | Isi & kegunaan |
| :--- | :--- | :--- |
| Backup BROM 2026-12-09 | `backup/device-backup-20261209/brom/partitions\` (47 file, 2,0GB) | Dump mentah per-partisi (boot, vbmeta*, dtbo, persist, seccfg, nv*, protect1/2, proinfo, md_udc, metadata, frp, preloader lk/lk2, tee/gz/scp, special_preload, recovery, gpt...). **Tanpa** super/userdata/cache (dilewati skrip). Ini jaring pengaman brick utama; hash terverifikasi 48/48 saat dibuat dan 341/341 file set-rootnya saat restrukturisasi 2026-12-12. |
| Backup TWRP 2026-12-09 | `backup/device-backup-20261209/twrp-backup\` (9,6GB) | Nandroid **keadaan stock sebelum debloat** (super 6,9GB, boot, dtbo, vbmeta, nv*, protect*, proinfo, cache, data split). Titik restore stock yang lengkap. |
| Salinan sdcard 2026-12-09 | `backup/device-backup-20261209/sdcard\` (140MB) | Isi sdcard saat itu. |
| Backup BROM+TWRP 2026-12-11 | `backup/brom-20261211/partitions\` + `backup/twrp-donor-20261211/` | State debloat terverifikasi pasca-reset (lihat addendum; semua di repo sejak restrukturisasi 2026-12-12, tidak ada di host Windows). |
| Firmware stock C.13 | `firmware/stock-c13/*.zip` (arsip OFP kanonis) + `firmware/extracted/c13/images/` (input yang dipakai script) | Sumber build trim: `boot.img`, `recovery.img`, `dtbo.img`, `vbmeta*.img`, scatter. Shard super per-region dulu ada di extracted; diprune 2026-12-12 (bisa di-extract ulang dari ZIP OFP; peta region di `super_map.csv`). |
| Artefak privat sesi ini | `backup/private-device-images-20261211/` (gitignored) | Image uji seccfg/vbmeta_system + stream backup `.ab` — bahan bukti, bukan paket rilis. |
| Log & bukti audit | `logs/twrp-verify-2026-12-11/` | Laporan verifikasi, analisis pipeline, logcat baseline/audit. |

Kesenjangan yang harus ditutup sebelum eksperimen firmware trim:
backup BROM **belum** mencakup keadaan pasca-reset (terutama `md_udc`
baru hasil Format Data), dan belum ada backup TWRP keadaan debloat saat
ini. Keduanya masuk fase backup yang direncanakan.

## 2. Struktur AVB/dm-verity device ini (dari `avbtool info_image` pada vbmeta stock)

Kunci penandatangan stock: `SHA256_RSA2048`, public key sha1
`e40bc18c5b7909b0d23f2615221a3540a3152bb9`. **Semua rollback index = 0**
(menurunkan risiko anti-rollback saat resign ulang).

- `vbmeta` (top): chain `vbmeta_system` (rollback loc 2), chain
  `vbmeta_vendor` (loc 4), chain `boot` (loc 3), hash `dtbo`. Props build C.13.
- `vbmeta_system`: hashtree **hanya untuk `system` dan `product`**
  (masing-masing dengan salt stock; product hanya 2.015.232 byte).
  Partition `my_*`, `odm` **tidak tercakup** — tidak ter-verity.
- `vbmeta_vendor`: hashtree **hanya untuk `vendor`**.

Konsekuensi praktis pemangkasan:

| Partisi logis | Isi target trim | Kena verity? | Yang wajib dilakukan |
| :--- | :--- | :--- | :--- |
| `system` | `system_ext/app/*`, `system/app/GnssDebugReport`, `system/priv-app/Voice*` | Ya (vbmeta_system) | Regenerasi hashtree (avbtool `add_hashtree_footer`) + resign `vbmeta_system` + rebuild top `vbmeta` |
| `product` | `app/com.google.mainline.telemetry` | Ya (vbmeta_system) | Sama seperti system (kecil) |
| `my_preload`, `my_stock`, `my_heytap`, `my_region` | Sebagian besar target debloat | **Tidak** | Cukup repack super; tidak ada tanda tangan yang berubah |
| `my_product`, `odm`, `vendor` | — (tidak di-trim) | vendor ya, lainnya tidak | Tidak disentuh |

## 3. Cara repack super yang benar (diringkas dari dokumentasi resmi AOSP + praktik MTK)

Sumber utama: `source.android.com/docs/core/ota/dynamic_partitions`,
`platform/external/avb` (avbtool), `platform/system/extras/partition_tools`,
dan panduan komunitas MTK (Hovatek chained-vbmeta) / JTech super repacking.

1. **Rakit super mentah**: gabungkan shard region yang benar
   (`super.0` + `super.1` + `super.2.<ID>`) lalu konversi sparse→raw
   (`simg2img`, atau konverter Python untuk header sparse).
2. **Dump geometri asli** dengan `lpdump` (dari TWRP/root di device atau
   dari image): ukuran device/group, slot metadata, nama+ukuran tiap
   partisi logis. Geometri **dipertahankan persis**; penghapusan file
   cukup menyisakan free-space di dalam filesystem, bukan menyusutkan
   partisi — jauh lebih aman.
3. **Unpack** dengan `lpunpack` → image per partisi logis.
4. **Pangkas offline**: hapus direktori target di tiap image ext4
   (mount loop sebagai root di WSL, atau `debugfs -w` untuk menghindari
   mount). Daftar target = daftar modul debloat (satu sumber kebenaran:
   parse `post-fs-data.sh`), dipetakan ke partisinya:
   `/my_*` → partisi `my_*` yang bersangkutan; `/system/...` → `system`;
   `/product/...` → `product`. **Jangan** memangkas:
   `GoogleRestore`, `OobConfig`, `SetupWizard`, `PartnerSetup`, GSF/GMS,
   dan seluruh daftar "didpertahankan" di README modul.
   Jalankan `e2fsck -f` per image sesudahnya.
5. **Sumber preload `/data/app`** (Facebook, Lazada, Drive, dst. yang
   dipasang bootreg saat OOBE): lokasinya di dalam firmware harus
   ditemukan dulu (kandidat: direktori aplikasi di `my_region`/`my_preload`
   pada level dm langsung, bukan path ter-masking; partisi
   `special_preload` (768MB, ext4) ternyata **kosong** — bukan sumbernya).
   Bila sumbernya tidak ditemukan, trim firmware tetap menyisakan
   instalasi-ulang preload itu saat OOBE — sama seperti modul, dan
   harus didokumentasikan apa adanya.
6. **Regenerasi verity (hanya system + product)**:
   - `avbtool add_hashtree_footer --partition_name system --do_not_generate_fec ...`
     (salt: samakan dengan descriptor stock agar root digest stabil untuk
     bagian yang tidak berubah; FEC boleh dilewati).
   - `avbtool make_vbmeta_image --output vbmeta_system.img` berisi
     descriptor hashtree system+product (hasil langkah di atas),
     ditandatangani **testkey** (`external/avb/test/data/testkey_rsa2048.pem`),
     rollback index 0 (samakan stock), props build dipertahankan.
   - `avbtool make_vbmeta_image --output vbmeta.img` (top) berisi:
     chain `vbmeta_system` → public key testkey (loc 2),
     chain `vbmeta_vendor` → public key **stock** (loc 4, image tidak berubah),
     chain `boot` → public key stock (loc 3, boot tidak berubah),
     hash `dtbo` (salin descriptor stock), ditandatangani testkey.
     Verifikasi rantai dengan `avbtool verify_image` untuk ketiga image
     sebelum flash.
   - Alternatif darurat yang lebih sederhana (dengan trade-off keamanan
     lebih rendah): pertahankan vbmeta stock dan flash dengan
     `fastboot flash vbmeta --disable-verity --disable-verification`.
     Jalur ini menjadi fallback bila resign rantai gagal boot, bukan rencana utama.
7. **Rakit ulang super** dengan `lpmake` memakai geometri persis dari
   langkah 2 (metadata-size/slots, nama group, ukuran partisi) → `super.img` sparse.
8. **Verifikasi offline sebelum flash**: `lpdump` super hasil vs stock
   (geometri sama), `avbtool verify_image` ketiga vbmeta,
   `e2fsck` tiap partisi, dan daftar isi image hasil trim (debugfs ls)
   untuk memastikan tidak ada target yang tertinggal/berlebihan.

### Flashing (setelah backup BROM segar tersedia)

Urutan aman: `fastbootd` → flash `super` → flash `vbmeta_system` →
flash `boot` (stock OFP dari paket rilis — **wajib**, chain loc 3
menunjuk kunci stock dan boot Magisk akan gagal verifikasi) →
flash `vbmeta` → reboot, tanpa `--disable-verity`/`--disable-verification`.
Jangan wipe userdata khusus untuk trim ini
(pkg yang hilang dari system akan hilang dari PM saat boot; data user
tetap). Siapkan jalur pulang: flash ulang super+vbmeta+boot stock dari
`firmware/extracted/c13/images/` atau restore BROM/TWRP (Dec 9/11).

## 4. Tooling: yang sudah ada vs yang harus diambil

| Butuh | Status | Sumber resmi |
| :--- | :--- | :--- |
| `avbtool.py` + testkey | ✅ Sudah di-clone ke `tools/avb/` (tergitignore bersama `tools/`) | `android.googlesource.com/platform/external/avb` |
| `lpmake` / `lpunpack` / `lpdump` | ❌ Belum ada (SDK platform-tools & build-tools resmi **tidak** membawanya) | Build dari AOSP (`system/core/liblp` + `system/extras/partition_tools`) dengan g++/protobuf/ext2fs di WSL, atau paket host-tools CI AOSP; verifikasi hasil build dengan membandingkan output `lpdump` terhadap `lpdump` asli dari device/TWRP |
| `simg2img` | Belum ada | Konverter sparse Python kecil (ditulis sendiri, terverifikasi terhadap header) atau paket android-tools |
| `debugfs`/`e2fsck`/`resize2fs` | ✅ Sudah di host (`e2fsprogs`) | — |
| Java + sdkmanager | ✅ Ada (`/usr/bin/java`, `cmdline-tools`) | Cadangan bila perlu build-tools |

## 5. Konsekuensi yang harus dipahami sebelum memilih jalur ini

- **OTA stock tidak akan berfungsi** pada firmware trim (partisi tidak
  cocok dengan manifest OTA); pembaruan harus lewat reflash manual.
- **Play Integrity** tidak akan lulus (bootloader unlocked + vbmeta
  resign testkey) — sama seperti keadaan Magisk saat ini.
- **Tidak ada tombol undo**: pemulihan = reflash super/vbmeta stock.
- Penghapusan bersifat permanen dalam image — kesalahan daftar trim
  (pelajaran GoogleRestore) harus dicegah dengan daftar yang identik
  dengan modul terverifikasi + guardrail yang sama.
- Keuntungannya dibanding modul: tanpa Magisk sama sekali untuk urusan
  debloat (tidak ada bind-mount, tidak ada jejak runtime), bersih juga
  untuk pengguna non-root, dan preload `/data/app` bisa ikut diberantas
  dari sumbernya.

## 6. Rencana implementasi yang diusulkan (setelah backup fase selesai)

1. Penyegaran backup BROM + pembuatan backup TWRP donor (jaring pengaman).
2. Ambil/build tooling LP di WSL (`tools/android-lp/`), tulis
   `scripts/build_trimmed_firmware.sh` mengikuti langkah 1–8 di atas
   dengan gerbang verifikasi yang sama seperti repack TWRP
   (hash komponen, geometri, sisipan daftar trim dari modul).
3. Build offline di scratch disk-backed (bukan `/tmp` tmpfs!) →
   verifikasi offline penuh → uji flash super+vbmeta →
   OOBE penuh + audit logcat banding baseline/debloat →
   paket rilis terpisah `firmware/release-<timestamp>/` dengan
   peringatan OTA/Integrity yang eksplisit.

## Addendum 2026-12-11 malam — build tooling & geometri device terkonfirmasi

- Tool LP berhasil dibangun dari source AOSP (`nmeum/android-tools` 37.0.1,
  butuh `libfmt-dev` modern — fmt 11 dibangun lokal ke `/usr/local` — plus
  cmake/protobuf/zstd/brotli/lz4). Biner `lpmake/lpunpack/lpdump/simg2img/img2simg`
  kini di `tools/android-lp/` (gitignored, provenance di README folder itu).
- `avbtool.py` + testkey tersedia di `tools/avb/` (clone platform/external/avb).
- Geometri super dari backup TWRP device (lpdump host atas `super.emmc.win`):
  metadata v10.0, slot count 2, satu group `main` (max 7.325.351.936),
  device `super` 7.327.449.088 byte. Ukuran per partisi (byte):
  system 2.269.560.832, vendor 551.698.432, product 2.138.112,
  odm 129.810.432, my_product 25.530.368, my_engineering 335.872,
  my_heytap 1.215.139.840, my_stock 1.150.574.592, my_region 405.958.656,
  my_carrier 348.160, my_preload 664.403.968, my_company 348.160,
  my_manifest 880.640.
  Super hasil rakitan OFP (shard region-ID) berkorespondensi untuk
  system/vendor/product/odm/my_product, tetapi `my_*` di metadata pabrik
  hanya placeholder kecil — kontennya diprovisioning saat first-boot
  (device yang ter-backup adalah sumber trim yang otoritatif).
- Sumber preload `/data/app`: partisi `special_preload` (768MB ext4) kosong;
  APK BootReg (40MB) tidak memuat APK preload (hanya HTML overlay).
  Kesimpulan sementara: aplikasi preload regional diunduh bootreg saat
  OOBE — trim firmware harus menonaktifkan/menghapus jalur unduh itu atau
  menerima instalasi ulang saat OOBE lalu dicabut manual/service.
  Pengecekan direktori staging di image ter-unpack dilanjutkan saat build.
- Koreksi daftar target: `SmartDrive` dan `SystemClone` yang selama ini
  di daftar modul menunjuk `app/` yang tidak ada — lokasi sebenarnya
  `my_stock/priv-app/SmartDrive` & `priv-app/SystemClone` (entry modul
  lama tidak pernah ter-masking; trim firmware memakai path yang benar).

## Addendum 2026-12-11 malam — build offline SELESAI, keputusan dtbo

Script: `scripts/build_trimmed_firmware.sh` (satu alur, semua gate gagal-keras).
Hasil: `firmware/release-trim-20261211-2351/` (gitignored, artefak lokal):

| File | SHA256 |
| :--- | :--- |
| `super.img` | `36618acf454c5af758c0cd2a956e217b1e3d43a220f76ff52476161d25e303eb` |
| `vbmeta_system.img` | `2a5340c38b70f73d9e93c133e3f8c8c4b90ec534ed5783514ba5e49ae2a6c77a` |
| `vbmeta.img` | `453c1b51c8c0b1e8d8ec5a55f2d1a68e960ddf3659ea0004549a2c3300cfb262` |
| `boot.img` (stock OFP) | `9afe3d28eabdbc7c2f6f1be61c742c91982a970a46d4aae50970f0bc7379bf58` |

- Trim: 98 target terkonfirmasi hilang dari image (semua kecuali
  `/my_stock/priv-app/OpenID` yang memang absen di sumber — duplikatnya
  di `app/OpenID` yang terhapus), termasuk staging preload
  `/my_preload/del-app` + `/my_region/del-app`. Guardrail lolos:
  `GoogleRestore` + `OobConfig` masih di `my_heytap/priv-app`.
- Geometri super identik stock (lpdump raw hasil sparse→raw dibanding
  lpdump sumber: 13 partisi, ukuran sama persis). Verifikasi offline
  penuh lolos: hashtree system+product (root digest baru, FEC roots 0),
  vbmeta_vendor, footer boot stock, tanda tangan top vbmeta testkey +
  chain loc 2/3/4 + props identik stock, e2fsck bersih, DAN unpack-ulang
  super hasil repack lalu verifikasi ulang terhadap vbmeta yang dikirim
  (gate end-to-end atas artefak rilis, bukan hanya image sebelum repack).
- **dtbo tidak disentuh sama sekali** (tidak ada `dtbo.img` di rilis):
  deskriptor hash dtbo stock disalin verbatim ke top vbmeta baru.
  Investigasi 2026-12-11: digest stock `053dffa9...` (salt `c78db6a7...`,
  image_size 206416) tidak cocok dengan `SHA256(salt||data)` — bukan
  untuk OFP `dtbo.img`, bukan untuk dump BROM device, bukan untuk
  prefix berapa pun (di-brute-force per byte) maupun varian
  salt terbalik/hex/no-salt. OFP vs BROM hanya berbeda 255 byte di
  blob tanda-tangan MTK setelah tabel DT (offset 206157+). Kesimpulan:
  deskriptor OEM stale terhadap blob MTK; device stock boot dengan
  deskriptor itu apa adanya, jadi mempertahankannya verbatim adalah
  semantik pabrik yang paling aman. Menghitung ulang atas OFP +
  mem-flash dtbo ber-footer AVB ditolak karena mengubah partisi dtbo
  tanpa manfaat yang terbukti.
- `boot.img` stock OFP ikut di rilis dan **wajib di-flash** bersama
  paket ini: chain `boot` (loc 3) menunjuk kunci stock, sedangkan boot
  Magisk di device (dump BROM) membawa deskriptor hash stock yang sama
  atas data kernel/ramdisk yang berbeda — dengan top vbmeta flags=0
  verifikasi chain boot akan gagal bila boot Magisk dipertahankan.
  Firmware trim memang varian tanpa Magisk; pengguna yang ingin tetap
  Magisk silakan pakai jalur modul debloat yang sudah rilis.
- Flashing belum dilakukan (build offline saja, sesuai rencana):
  `fastbootd` → `super` → `vbmeta_system` → `boot` → `vbmeta` →
  reboot, tanpa `--disable-verity/--disable-verification`.

## Addendum 2026-12-12 — semua sisa dikerjakan; rilis 2351 digantikan 0050

Follow-up atas pertanyaan "apa yang ditolak / apa yang harus diperbaiki":

- **Modul debloat diperbaiki** (`post-fs-data.sh`): `SmartDrive` &
  `SystemClone` dipindah ke path nyata `/my_stock/priv-app/...`
  (sebelumnya `/app/...` yang absen → tidak pernah ter-masking), entri
  hantu `/my_stock/priv-app/OpenID` dihapus (hanya `app/OpenID` yang
  ada di C.13). Daftar kini 96 target, semuanya terkonfirmasi ada di
  sumber firmware. `verify_modules.sh` kini juga memeriksa masking
  SmartDrive/SystemClone/OpenID. Zip deterministik direbuild:
  debloat `8ec3e519cafbfebff275fd2201a647b92bc02ad8cbbcfd97c676b98d05857120`
  (adblock/keep_twrp tidak berubah — builder terbukti reproduksibel),
  salinan di bundle TWRP diperbarui dan bundle zip direbuild
  (`06022c24ac45bf7a17bce9d291cd73ea2733fadbb4b04f6c642952785e52bd36`);
  `verify_release.sh` ALL PASS.
- **WhatsApp stub dipertahankan di firmware trim**: `/my_preload/del-app`
  kini diekspansi per-child dan semua anak kecuali `whatsapp`
  dihapus; ada gate yang gagal-keras bila stub WhatsApp ikut terhapus.
  Konsisten dengan kebijakan modul "jangan pernah sentuh WhatsApp".
- **Rilis baru** `firmware/release-trim-20261212-0050/` menggantikan
  `...-20261211-2351` (dihapus dari disk agar tidak ada yang ter-flash
  keliru). 107 target terkonfirmasi hilang (96 modul + 10 anak
  del-app my_preload + del-app my_region). Hash:
  `super.img` `911a028b7d1b17c8d92840c9e708564911b57d452b71cb43b3be3bd9d3e1f49f`,
  `vbmeta_system.img` `7af344db7b7f5691f1981957c0ca6c208ef0c46f9fe2e5aab6bbed3d5862945f`,
  `vbmeta.img` `453c1b51...cfb262` (tidak berubah), `boot.img` `9afe3d28...7379bf58`.
  Catatan reproduktibilitas: root digest system/product berbeda antar-run
  (metadata timestamps ext4 yang disentuh debugfs/e2fsck) — setiap run
  tetap terverifikasi self-consistent penuh termasuk unpack-ulang hasil
  repack; top vbmeta dan boot deterministik.
- Verifikasi independen rilis 0050: super di-unpack ulang,
  vbmeta_system/vendor/boot terverifikasi terhadap partisi hasil repack,
  `del-app` hanya menyisakan `whatsapp/whatsapp.apk`, GoogleRestore+
  OobConfig utuh.
- **Yang tersisa hanya yang memang butuh device & manusia**: test-flash
  firmware trim (dengan rollback siap), menyalakan toggle Systemless
  Hosts di app Magisk + reboot, dan verifikasi on-device modul yang
  diperbaiki (angka `applied=` kini harus naik 2 untuk SmartDrive+
  SystemClone). Tidak ada pekerjaan offline yang tertunda.

## Addendum 2026-12-12 (lanjutan) — trim SUDAH di-flash & OOBE teruji

- Test-flash `release-trim-20261212-0050` via fastbootd TWRP lolos:
  boot_completed, `ro.boot.veritymode=enforcing`, filesystem &
  paket sesuai desain, logcat tanpa crash/error verity. Detail:
  `logs/flash-trim-20261212/AUDIT.md`.
- Factory reset (via stock recovery — TWRP tertimpa install-recovery.sh
  pada boot stock pertama, sesuai tradeoff guide 02) + OOBE penuh
  tuntas termasuk deferred setup, tanpa satu pun preload regional
  terpasang ulang.
- **Koreksi cakupan:** staging `/my_stock/del-app`
  (BackupAndRestore, GameSpaceUI, OneKeyLockScreen, OppoVideoEditor)
  terlewat dari daftar trim 0050 dan terpasang ulang saat
  provisioning. Script kini memangkasnya juga; rilis kanonis terbaru
  adalah `release-trim-20261212-0327` (0050 dihapus/tersupersede).
  Device yang teruji memakai super 0050 dengan keempat aplikasi
  itu sudah dicabut dari `/data/app`.

## Addendum 2026-12-12 (v3) — TWRP persisten native tanpa Magisk

- Varian trim kanonis kini `release-trim-20261212-0415`: selain
  seluruh daftar trim 0327, `/vendor/bin/install-recovery.sh`
  di dalam partisi vendor diganti no-op (`exit 0`) dan
  `vbmeta_vendor` di-resign testkey (chain loc 4 testkey, boot
  tetap stock). Akibatnya TWRP yang di-flash sekali ke partisi
  recovery **persisten melewati boot sistem berulang tanpa
  Magisk/keep_twrp** — dibuktikan live dua siklus reboot
  recovery pasca-flash v3 (audit: `logs/flash-trim-20261212/AUDIT.md`).
- Build script kini berjalan tanpa root sebagai user biasa
  (kewajiban root adalah warisan era loop-mount; output
  root-owned adalah akar insiden `Permission denied` saat
  verifikasi). Rilis root-built 0327/0401 dihapus; yang
  dipertahankan hanya build rootless 0415 di disk.
