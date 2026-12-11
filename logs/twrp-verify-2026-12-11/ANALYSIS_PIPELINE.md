# Analisis pipeline TWRP eksisting (WSL + Windows) — 2026-12-11

Sumber: inspeksi langsung workspace `/home/dev/realme-rmx2180`, build tree
`/home/dev/twrp-11`, device-tree `RMX2180` & `RMX2185-base`, image asli
`twrp/images/TWRP-3.6.0_11-RMX2185-UI2-20220104.img`, image ter-flash
`twrp/out/TWRP-3.6.0_11-RMX2180-v3-magiskboot.img` (di-unpack dengan
`twrp/tools/magiskboot`), dan inventory Windows host via `/mnt/c`.
Analisis ini ditulis **sebelum** patch v4 dibuat. Tidak ada image/device yang diubah.

## 1. Rekonstruksi persis cara v3 dibuat (sebelumnya tidak terdokumentasi)

Hash terverifikasi: orig UI2 `f3410308…a396a6bd` (cocok `docs/hashes/TWRP_IMAGE_SHA256SUMS.txt`),
v3 `b684cf9b…aa273e8`.

Unpack dengan `twrp/tools/magiskboot` (Linux ELF x86-64 statis, 1.1M, 10 Des 06:08):

- Header v2 identik selain ukuran/checksum: cmdline `bootopt=64S3,32N2,64N2 buildvariant=eng`,
  pagesize 2048, OS 11.0.0 / patch 2099-12.
- **kernel, dtb, recovery_dtbo byte-identical** orig vs v3
  (kernel `bc31e42b…`, dtb `9fa57a12…`, recovery_dtbo `5e9df383…`).
  Selisih `KERNEL_SZ/RAMDISK_SZ` di header hanya recompression gzip saat repack.
- Diff isi ramdisk (3324 file di kedua sisi): **hanya 3 file berubah**:

  1. `default.prop` + `prop.default`: sed `RMX2185→RMX2180` /
     `twrp_RMX2185→twrp_RMX2180` (termasuk fingerprint, display.id, flavor).
     Anomali `16.1.0` (`version.release_or_codename=16.1.0`, sdk 30) sudah ada di orig eng build.
  2. `system/etc/twrp.flags`: tambah `/vbmeta_system`, `/vbmeta_vendor` (`backup;flashimg`),
     tambah `/seccfg` (`emmc … flags=backup`), dan `/persist` diberi `flags=backup`
     (di orig persist tidak punya flag backup). Baris salah
     `/metadata … by-name/md_udc` dari orig **dipertahankan**.
  3. Tidak ada perubahan lain: init rc, fstab, binary, tema, file_contexts utuh dari orig.

Kesimpulan: v3 = orig UI2 + sed props + patch 3 baris twrp.flags, via magiskboot
unpack→cpio→repack (timestamps: magiskboot & v3 img 10 Des 06:08–06:09).
Proses ini **tidak tercatat** di `logs/SESSION_LOG_ses_daa80be83.md` maupun docs —
tidak ada script repack di repo. Backup TWRP Windows 9 Des 22:20
(`Backup-RMX2180-20261209\twrp-backup\…`, 9.6G incl. `super.emmc.win`) adalah
motivasi patch: tanpa patch itu persist/seccfg/vbmeta_system/vendor tidak ter-backup.

Sisa string `2185` di ramdisk v3 hanya false-positive: substring hex pada
`ramdisk-files.sha256sum` dan direktif `#line …/RMX2185/…` di `file_contexts`.

## 2. Device-tree lokal `twrp/device-tree/RMX2180` (belum pernah di-build)

Clone `RMX2185-base` (HemanthJabalpuri, android-11) dengan edit terarah
(diff di luar `.git` hanya): `AndroidProducts.mk`, `twrp_RMX2180.mk` (rename),
`BoardConfig.mk` (DEVICE_PATH; `TARGET_OTA_ASSERT_DEVICE=RMX2180,rmx2180,RMX2180T2,RMX2185,rmx2185`;
`BOARD_MAIN_PARTITION_LIST=system vendor product odm`), `system.prop`
(`ro.product.product.device=RMX2180`), prebuilt kernel/dtb/dtbo, `recovery.fstab`,
`twrp.flags`, README, + `.github/workflows/build-twrp.yml`.

- **Prebuilt tree RMX2180 = stock C.13, terbukti byte-identical**: kernel
  `2e068c6b…` (gunzip dari prebuilt = kernel `firmware/extracted/c13/images/boot.img`),
  dtb `57641801…`, dtbo `4d08b319…` (= `recovery_dtbo` stock `recovery.img`).
  Kebalikannya, prebuilt base RMX2185 gunzip = `bc31e42b…` = kernel v3/orig.
- **Update config 10 Des 03:14** (fstab + twrp.flags tree) tidak ikut ke v3 (06:09):
  - `recovery.fstab` tree: tambah `product` + `my_odm/my_product/my_heytap/my_stock/my_region/my_preload`
    (logical, `nofail`) + `/metadata … by-name/metadata … formattable,first_stage_mount`.
  - `twrp.flags` tree: **tanpa entri `/metadata` sama sekali** (keputusan desain M1),
    persist/seccfg dikelompokkan di seksi IMEI; set backup sama dengan v3 selain itu.
  - `init.recovery.mt6765.rc` tree vs ramdisk: identik kecuali ramdisk punya baris ekstra
    `setprop crypto.ready 1` (on fs). Baris mount persist
    `mount ext4 /dev/block/by-name/persist /mnt/vendor/persist rw` **sama di keduanya** —
    defect persist ada di source tree juga, bukan hanya di ramdisk hasil repack.
- Overlay tree = 53 file, semuanya ada di ramdisk; hanya 3 file berbeda dari ramdisk v3
  (init rc, recovery.fstab, twrp.flags) — persis file-file di atas.
- CI build yang dimaksudkan tree ini ada di `.github/workflows/build-twrp.yml`:
  minimal-manifest-twrp `twrp-11` → copy tree ke `device/realme/RMX2180` →
  `lunch twrp_RMX2180-eng` → `mka recoveryimage` → upload artifact.

## 3. Build tree lokal `/home/dev/twrp-11` (36G) — sinkronisasi, belum bisa build device ini

- Isi: repo sync manifest TWRP AOSP `twrp-11` (ada `vendor/twrp`, `device/qcom/{common,twrp-common}`).
- **Tidak ada** `device/realme/*`, tidak ada `.repo/local_manifests/`, tidak ada `out/` —
  device tree RMX2180/RMX2185 tidak pernah dipasang ke build tree ini dan tidak pernah ada
  build lokal yang selesai. Jadi jalur build yang realistis saat ini adalah CI workflow di §2,
  atau memasang tree secara manual ke `twrp-11` lalu `lunch`+`mka` (belum pernah dilakukan).
- `/home/dev/twrp-swap` adalah file 17G (bukan direktori; diduga swapfile WSL), bukan artefak TWRP.

## 4. Inventory tooling Windows host (`C:\Users\VIVOBOOK PRO\`)

Yang benar-benar dipakai sejauh ini:

- `C:\Android\Sdk\platform-tools\adb.exe` + `fastboot.exe` — semua adb push/dd/pull,
  termasuk flash v3 dan verifikasi sesi ini.
- `C:\Users\VIVOBOOK PRO\mtkclient\` (.venv python, `mtk.py`) — dipakai
  `scripts/backup_brom.ps1` (`mtk.py rl --skip super,userdata,cache`) →
  `Backup-RMX2180-20261209\brom\partitions` + `SHA256SUMS.txt` (48 partisi).
  Salinan Linux-nya di workspace `tools/mtkclient`.
- `Backup-RMX2180-20261209\` — `brom/`, `sdcard/` (341 file), `metadata/`,
  `twrp-backup\2010-01-01--07-30-58\` (backup TWRP 9 Des dengan TWRP orig:
  boot/cache/data-split/dtbo/nv*/protect*/proinfo/recovery.log/super 6.9G/vbmeta),
  `twrp-test\TWRP-3.6.0_11-RMX2185-UI2-20220104.img`.
- `Downloads\RMX2180-Tools\` — `Magisk-v25.1.apk`, `platform-tools-gamingHKR-upload.rar`,
  `zadig-2.9.exe`, `UsbDk_1.0.22_x64.msi`, `uad-ng-windows.exe`,
  `twrp_install.txt` (instruksi fastboot generik — berisi `fastboot -w`/`erase userdata`;
  **jangan** dipakai sebagai prosedur untuk device ini, metode terbukti kita adalah adb dd).
- `C:\Android\rootAVD\Magisk.zip` — sumber magiskboot alternatif (untuk emulator x86),
  tidak dipakai untuk repack ARM ini; magiskboot yang dipakai adalah ELF Linux di
  workspace `twrp/tools/magiskboot`.
- `usb_driver\`, `.android\` — driver MTK/ADB. Sesi ini menambah
  `twrp_verify\` (log hasil pull, `remove_wpd.ps1`, hasil uji MTP, 2 image uji dd).

Script repo terkait: `scripts/backup_brom.ps1` (di atas),
`scripts/install_keep_twrp_from_twrp.ps1` (push modul keep_twrp saat di TWRP),
`scripts/verify_twrp_backup.py` (verifikasi `*.sha2` backup TWRP di folder Windows),
`scripts/extract_c13_boot_vbmeta.sh` (ekstraksi OFP C.13 offline via `tools/oppo_decrypt`).

Kondisi saat analisis: **PowerShell interop WSL→Windows gagal berulang**
(`UtilAcceptVsock accept4 failed 110`, 3 percobaan) — fungsi `adb.exe` Windows
tidak bisa dipanggil sampai interop pulih (restart WSL sesi / dicoba lagi nanti).
Akses file Windows via `/mnt/c` normal. Ini gate operasional untuk tahap flash.

## 5. Koreksi atas rencana v4 sebelumnya

Dengan pipeline asli di tangan, rencana direvisi:

1. **v4 harus dibuat dengan pipeline yang sama dengan v3, tetapi terdokumentasi
   sebagai script** (`scripts/repack_twrp_v4.sh`): verifikasi hash orig
   (`f3410308…`) → magiskboot unpack → terapkan patch props (sama seperti v3) →
   terapkan config final (di bawah) → magiskboot cpio + repack → verifikasi
   (kernel/dtb/dtbo hash tetap, ukuran ≤ 102.760.448 byte = kapasitas p2, header).
   Mulai dari orig (bukan dari v3) agar hasil bersih dan dapat direproduksi.
2. **Persist**: defect ada di semua lapisan — di v4 cukup ubah mountpoint di
   `twrp.flags` yang memang sedang di-patch menjadi `/mnt/vendor/persist`
   (opsi P1; tanpa menyentuh urutan boot init/mobiCore). Init rc tidak diubah
   selain… lihat butir 4. Tree lokal `twrp.flags` diperbarui sejalan agar build
   dari source nanti tidak meregresi. Gate: tar backup persist berisi 7 file asli.
3. **Metadata**: ikuti desain tree (M1) — hapus baris `/metadata …md_udc` dari
   `twrp.flags` v4, dan pakai `recovery.fstab` versi tree (metadata by-name benar
   ada di fstab). Gate pasca-boot: periksa Flags objek `/metadata` di recovery.log;
   bila ternyata `Can_Be_Backed_Up`, jatuh ke varian tanpa baris fstab metadata.
   Isi `md_udc` (mount ro saat verifikasi) dicatat untuk memastikan ia bukan metadata FBE.
4. **Init rc**: patch bedah saja bila perlu — **jangan** menyalin rc versi tree mentah-mentah,
   karena ramdisk punya baris ekstra `setprop crypto.ready 1` yang tidak ada di tree.
   Sebaliknya tree diperbarui dengan baris itu agar source = niat ramdisk.
5. **Fstab**: pakai versi tree apa adanya (product + my_* + metadata), menggantikan
   fstab orig yang terpotong. Ini juga menutup akar warning SDK/apex sebagian
   (product/system bisa di-mount dari GUI; warning `avb=` tetap kosmetik).
6. Tetap tidak disentuh: kernel/dtb/dtbo (hash v3), binary TWRP, init USB configfs,
   props selain sed 2185→2180 yang sama seperti v3 (`16.1.0` adalah warisan build orig).
7. Sebelum flash: backup partisi recovery ter-flash saat ini via dd+pull+hash
   (pengaman rollback), lalu flash v4 via adb Windows dengan metode v3,
   verifikasi penuh Fase 2–3 + gate persist/metadata/product di atas.

## 6. Ringkasan satu kalimat per artefak

- `twrp/images/…UI2…img` — sumber kebenaran v3; `twrp/out/…v3…img` — hasil repack 3-file.
- `twrp/tools/magiskboot` — satu-satunya tool repack yang dipakai (Linux ELF).
- `twrp/device-tree/RMX2180` — overlay porting yang benar niatnya, belum pernah di-build,
  dan update config 10 Des 03:14-nya belum pernah masuk ke image mana pun.
- `twrp/device-tree/RMX2185-base` — induk tree; pembeda utamanya dari RMX2180 hanya
  prebuilt (kernel/dtb/dtbo), assert, partition list, system.prop, fstab/flags.
- `/home/dev/twrp-11` — sync source mentah 36G tanpa device terpasang; belum berfungsi untuk build.
- Windows: platform-tools + mtkclient + folder Backup-RMX2180-20261209 adalah rantai
  backup/flash yang sesungguhnya; `RMX2180-Tools` hanya berisi installer utilitas + teks generik.

## Errata 2026-12-11 (setelah probe live + dump BROM)

- Bagian 5 butir 3 (metadata M1) **terbalik**: filesystem /metadata yang asli
  di platform ini berada di `md_udc` (p14), bukan `by-name/metadata` (p15,
  bukan filesystem — superblock nol pada dump BROM stock, mount live EINVAL).
  Keputusan final: twrp.flags memuat `/metadata -> by-name/md_udc` (jalur
  terbukti dari image orig), fstab tanpa baris metadata. Tree diperbarui demikian.
- Bagian 5 butir 2 (persist P1) **digantikan P2**: matcher host-side
  `adb backup --twrp` menolak mountpoint multi-level `/mnt/vendor/persist`
  (`not found in partititon list`), sedangkan mountpoint standar `/persist`
  (init mount + symlink vendor) lolos dan backup persist-nya terverifikasi
  isi tar-nya byte-level. Build final 2026-12-11 10:05 memakai P2.
- Penamaan: artefak rilis memakai timestamp build, bukan label seri.
  Lihat `twrp/release-20261211-1005/` dan addendum final di REPORT.md.
