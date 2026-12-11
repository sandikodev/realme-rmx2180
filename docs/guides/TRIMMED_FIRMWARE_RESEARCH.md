# Firmware Trim Permanen (super) — Riset & Rencana (2026-12-11)

Tujuan: varian firmware stock C.13 yang **benar-benar bersih di level partisi**
(uma pemangkasan permanen), sebagai pelengkap — bukan pengganti — modul
Magisk debloat yang sudah rilis. Dokumen ini adalah hasil riset; belum ada
image yang dibangun/diflash pada tahap ini.

## 1. Backup yang sudah kita miliki (inventaris jujur)

| Aset | Lokasi | Isi & kegunaan |
| :--- | :--- | :--- |
| Backup BROM 2026-12-09 | `C:\Users\VIVOBOOK PRO\Backup-RMX2180-20261209\brom\partitions\` (47 file, 2,0GB) | Dump mentah per-partisi (boot, vbmeta*, dtbo, persist, seccfg, nv*, protect1/2, proinfo, md_udc, metadata, frp, preloader lk/lk2, tee/gz/scp, special_preload, recovery, gpt...). **Tanpa** super/userdata/cache (dilewati skrip). Ini jaring pengaman brick utama; hash terverifikasi 48/48 saat dibuat. |
| Backup TWRP 2026-12-09 | `...\Backup-RMX2180-20261209\twrp-backup\` (9,6GB) | Nandroid **keadaan stock sebelum debloat** (super 6,9GB, boot, dtbo, vbmeta, nv*, protect*, proinfo, cache, data split). Titik restore stock yang lengkap. |
| Salinan sdcard 2026-12-09 | `...\Backup-RMX2180-20261209\sdcard\` (140MB) | Isi sdcard saat itu. |
| Firmware stock C.13 | `firmware/extracted/c13/images/` | Sumber build trim: `boot.img`, `recovery.img`, `dtbo.img`, `vbmeta*.img`, scatter, dan **shard super per-region** (`super.0.*`, `super.1.*`, `super.2.<region>.img`, peta di `super_map.csv`; region ID memakai `super.2.ba52044c.img`). |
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
flash `vbmeta` → reboot. Jangan wipe userdata khusus untuk trim ini
(pkg yang hilang dari system akan hilang dari PM saat boot; data user
tetap). Siapkan jalur pulang: flash ulang super+vbmeta stock dari
`firmware/extracted/c13/images/` atau restore BROM (twi backup Dec 9).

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
