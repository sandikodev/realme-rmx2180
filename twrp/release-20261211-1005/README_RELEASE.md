# TWRP 3.6.0_11 untuk Realme C15 (RMX2180) — rilis 2026-12-11 10:05 WIB

Recovery TWRP untuk **Realme C15 MediaTek `RMX2180`/`RMX2180T2`** (MT6765/Helio G35),
Android 11 / Realme UI, skema A-only dengan partisi logis di `super`.
Bukan untuk varian Snapdragon `RMX2195`.

Artefak dirilis dengan nama bertanda waktu (bukan nomor versi) agar setiap
build dapat dilacak ke tanggal/jam pembuatannya dari hash-nya.

## Isi rilis

- `TWRP-3.6.0_11-RMX2180-20261211-1005-magiskboot.img`
  SHA256 `91a4dd77167ae98074453ff694bbe6a0b99007fa1aaee6b7a6a2a305ca24e4e7`
  (102.760.448 byte, pas satu partisi recovery; header boot v2, pagesize 2048)
- `SHA256SUMS.txt`, `repack_twrp_magiskboot.sh` (script reproduksi persis image ini)

## Provenance (transparan, dapat diaudit)

- Image dasar: `TWRP-3.6.0_11-RMX2185-UI2-20220104.img`
  (SHA256 `f3410308…a396a6bd`), TWRP tidak resmi keluarga RMX2185
  (C11/C12/C15 MTK) oleh HemanthJabalpuri, via proyek SourceForge `rmx2180`.
- Kernel, DTB, recovery_dtbo **byte-identical** dengan image dasar
  (kernel hasil gunzip SHA256 `bc31e42b…`, dtb `9fa57a12…`, recovery_dtbo `5e9df383…`).
  Yang berubah hanya 5 file config di ramdisk:
  1. `default.prop` + `prop.default`: `RMX2185 → RMX2180`.
  2. `system/etc/recovery.fstab`: versi device-tree RMX2180 — menambah
     `product`, `my_odm` (`/odm`), `my_product`, `my_heytap`, `my_stock`,
     `my_region`, `my_preload`. Sengaja **tanpa** baris metadata (lihat di bawah).
  3. `system/etc/twrp.flags`: versi device-tree RMX2180, dengan backup untuk
     `persist, seccfg, vbmeta, vbmeta_system, vbmeta_vendor, dtbo,
     protect_f/s, nvdata, nvcfg, nvram, proinfo`.
  4. `init.recovery.mt6765.rc`: mount persist di `/persist` + symlink
     `/mnt/vendor/persist → /persist` (path vendor untuk mobicore tetap valid).
- Reproduksi: `scripts/repack_twrp_magiskboot.sh` di repo sumber
  (memverifikasi hash image dasar, kernel/DTB/DTBO tetap, diff tepat 5 file).

## Catatan penting soal partisi `metadata` di platform ini

Di MT6765 realme ini, filesystem `/metadata` yang asli (berisi
`password_slots`, `vold`, dsb.) berada di partisi **`md_udc`**, bukan di
partisi bernama `metadata` — yang terakhir bukan filesystem (bukti: dump BROM
stock, superblock nol; mount gagal `Invalid argument`). Karena itu build ini
mengarahkannya lewat twrp.flags: `/metadata → by-name/md_udc` (tanpa flag
backup). **Jangan wipe partisi `metadata` secara manual di Advanced Wipe;**
biarkan penanganan metadata oleh TWRP saat *Format Data* saja.

## Modul Magisk pendamping (folder `modules/`)

Rilis ini disertai tiga zip modul terverifikasi (`debloat`, `adblock`,
`keep_twrp`, hash di `modules/ZIPS.sha256`) dan script verifikasi
`verify_modules.sh`. Urutan pasang yang benar (berlaku umum pasca-reset;
jangan dibalik):

1. Selesaikan OOBE awal sampai launcher (Magisk app harus dibuka sekali
   agar environment-nya terinisialisasi; modul yang dipasang dari TWRP
   sebelum langkah ini akan ditolak installer zip standar).
2. Pasang ketiga zip via Magisk app (*Modules → Install from storage*)
   atau dari TWRP (`twrp install <zip>`) setelah langkah 1.
3. Reboot, lalu verifikasi: `su -c 'sh /data/local/tmp/verify_modules.sh'`
   (setelah push script-nya) — semua baris harus `PASS`.

## Syarat sebelum flash — WAJIB

1. Bootloader **sudah terbuka (unlocked)**. Jangan pernah me-lock bootloader
   selama `boot`/`recovery`/`vbmeta` masih termodifikasi.
2. **Backup BROM lengkap** (terutama `nvram, nvdata, proinfo, protect1/2,
   persist, seccfg`) disimpan minimal di dua tempat sebelum flash pertama.
3. Jangan sentuh `preloader`. Jangan flash image dari varian/build lain.
4. Verifikasi SHA256 file yang akan di-flash sama dengan di atas.

## Cara flash (metode terverifikasi)

```text
adb push TWRP-3.6.0_11-RMX2180-20261211-1005-magiskboot.img /tmp/twrp_final.img
adb shell sha256sum /tmp/twrp_final.img          # harus sama dengan SHA256SUMS.txt
adb shell "dd if=/tmp/twrp_final.img of=/dev/block/platform/bootdevice/by-name/recovery bs=4096 && sync"
adb shell "dd if=/dev/block/platform/bootdevice/by-name/recovery bs=4096 count=25088 2>/dev/null | sha256sum"   # readback harus sama
adb reboot recovery
```

Alternatif fastboot (bootloader terbuka): `fastboot flash recovery <file>.img`.
Jangan ikuti instruksi fastboot generik berisi `fastboot -w` / `erase userdata`.

## Pemakaian & hal yang sudah terverifikasi di device nyata (2026-12-11)

- Boot recovery, dekripsi FBE Android 11 (perangkat tanpa PIN), keymaster/gatekeeper jalan.
- `persist` di-backup sebagai file dari `/persist` (isi terverifikasi: serial
  sensor kamera, kalibrasi stereo, mcRegistry, direktori fingerprint/engineermode),
  dengan SELinux context yang benar. Backup host-side
  `adb backup --twrp persist seccfg vbmeta_system` juga terverifikasi isinya.
- Partisi logis `product` dan `my_*` terdaftar dan bisa di-mount (dump terverifikasi).
- MTP + ADB dua arah jalan; nama perangkat di Windows: `RMX2180`.
  (Catatan: bila Windows masih menampilkan nama lama `RMX2185`, itu cache
  device-node Windows untuk VID/PID/serial yang sama — hapus node WPD lama
  lewat Device Manager/`pnputil /remove-device` sebagai admin, lalu scan ulang.)
- Charging dan sentuhan GUI berfungsi.

## Known issues / batasan

- Berbasis TWRP `3.6.0_11-0` (eng build). String build bawaan `16.1.0` adalah
  warisan build eng aslinya, kosmetik semata.
- Log recovery masih memuat warning tidak berbahaya: token fstab `avb=`/
  `first_stage_mount`/`nofail` yang diabaikan parser TWRP 3.6, pesan
  `Failed to start usb driver` (jalur sysfs legacy; transport configfs yang
  dipakai terbukti jalan), serta spam kernel driver charger/sensor
  (sensor tidak dipakai di recovery).
- Zona waktu recovery default GMT; atur di Settings → Time Zone bila perlu.
- Kernel adalah prebuilt keluarga RMX2185 dari image dasar. Image ini dengan
  sadar adalah **repack teruji**, bukan build TWRP dari source penuh.

## Kredit

- TWRP (TeamWin) dan maintainer tree RMX2185: HemanthJabalpuri — device tree
  dan image dasar yang dipakai ulang di sini.
- MagiskBoot oleh topjohnwu — tool unpack/repack.
- Tidak ada afiliasi dengan realme/OPPO.

## Backup TWRP donor (folder repo `backup/twrp-donor-20261211/`)

Snapshot lengkap keadaan terverifikasi ini (8,5GB, semua checksum
terverifikasi 17/17) disimpan di folder repo tersebut (di luar zip
rilis ini) dengan panduan restore selektifnya di `README_BACKUP.md` —
termasuk peringatan partisi identitas device yang tidak boleh
dipindah ke device lain.
