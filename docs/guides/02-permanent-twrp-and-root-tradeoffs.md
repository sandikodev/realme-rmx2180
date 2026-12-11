# 02 — TWRP Permanen, Alasan Arsitektur Magisk, & Tradeoff Root vs Unroot

## 1. Mengapa TWRP Tertimpa Stock Recovery Saat Boot ke System?
Dari inspeksi langsung pada `RMX2180_11_C.13`:
- Di dalam `/vendor/etc/init/vendor_flash_recovery.rc` terdapat layanan:
  ```rc
  service vendor_flash_recovery /vendor/bin/install-recovery.sh
      class main
      oneshot
  ```
- Setiap kali Android menyala normal ke System, layanan ini menjalankan `/vendor/bin/install-recovery.sh` (bersama `/vendor/recovery-from-boot.p`) dan menimpa partisi `recovery` kembali menjadi **Realme UI Recovery**.
- Di `fstab.mt6765`, `/vendor` di-mount sebagai partisi dinamis read-only dengan `avb`:
  ```text
  vendor /vendor ext4 ro wait,avb,logical,first_stage_mount,
  ```
  `blockdev --getro /dev/block/dm-1` bernilai `1` (read-only di level blok, sisa ruang hanya ~1.5 MB). Artinya, dari TWRP **tidak bisa langsung `mount -o rw,remount /vendor`** untuk menghapus `install-recovery.sh` secara fisik tanpa membongkar `super` dan mem-patch `vbmeta_vendor`.

---

## 2. Solusi Bersih & Permanen di Stock ROM (`keep_twrp`)
1. Flash `Magisk` via TWRP (`adb push Magisk-v25.1.apk /tmp/Magisk-v25.1.zip` → `twrp install /tmp/Magisk-v25.1.zip`). Magisk hanya mem-patch `boot` (`/dev/block/mmcblk0p37`), sehingga `super`, `vbmeta_system`, dan `vbmeta_vendor` tetap utuh.
2. **Sebelum reboot ke System**, pasang modul `modules/keep_twrp/` di `/data/adb/modules/keep_twrp/` yang berisi `system/vendor/bin/install-recovery.sh` (`exit 0`, mode `0755`).
3. **Mengapa ini pasti berhasil?**
   - Magisk me-mount overlay modul pada fase **`post-fs-data`**, sedangkan `vendor_flash_recovery` baru berjalan pada fase **`class main`** (setelah `post-fs-data`).
   - Hasil verifikasi di System (`su -c 'cat /vendor/bin/install-recovery.sh'`): menampilkan `exit 0` (`24` byte), dan `adb reboot recovery` **terbukti tetap masuk ke TWRP** setelah reboot berulang kali.
4. **Catatan Stub App:** Jika aplikasi Magisk awal meminta update/setup, install `Magisk.apk` lengkap via `adb install -r`, lalu jika muncul *"Requires Additional Setup"*, tekan **OK** (modul `keep_twrp` tetap melindungi TWRP selama reboot).

---

## 3. Mengapa Komunitas Membangun Magisk (*Systemless*)?
Pada Android versi lama (≤ Android 6), root dilakukan dengan menulis `su` langsung ke `/system/xbin/su`. Mulai Android 7–11+:
- **dm-verity / AVB** memverifikasi hash kriptografis seluruh partisi `/system` & `/vendor`—mengubah 1 byte langsung memicu gagal boot / *dm-verity corruption*.
- **Dynamic Partitions (`super`)** mengemas `/system`, `/vendor`, `/product`, dan partisi OEM dalam blok read-only yang rapat.

**Magisk** menyelesaikan masalah ini secara ***systemless***:
- Hanya `ramdisk` di partisi `boot` yang diubah.
- Partisi sistem asli tetap 100% utuh, sedangkan modifikasi (`keep_twrp`, debloat, modul) disisipkan lewat *mount overlay* di memori saat fase `post-fs-data`.
- Jika sebuah modul menyebabkan masalah atau bootloop, cukup hapus/nonaktifkan folder modulnya di `/data/adb/modules/` lewat TWRP tanpa perlu flash ulang seluruh firmware.

---

## 4. Tradeoff Root vs Unroot (Panduan untuk Pengguna Awam)

| Skenario | Kelebihan | Tradeoff / Risiko | Rekomendasi untuk Pengguna Awam |
| :--- | :--- | :--- | :--- |
| **1. Stock ROM + Magisk Aktif (`keep_twrp` + `debloat`)** | TWRP permanen; bloatware hilang bersih di runtime; mudah di-undo lewat TWRP; aplikasi bank umumnya lolos via **Zygisk + DenyList** & **Hide the Magisk App**. | Jika user sembarangan menekan **Grant** saat APK asing/trojan meminta akses root, malware mendapat kendali penuh (`uid=0`). | Setel **Magisk → Settings → Superuser → Automatic Response = Deny**. Jangan pernah Grant root untuk aplikasi tak dikenal. |
| **2. Stock ROM + Unroot Penuh (Restore `boot.bin` stock)** | Tidak ada binary `su` sama sekali; aman dari penyalahgunaan root oleh malware. | Di Stock ROM Realme, modul `keep_twrp` dan `debloat` ikut mati → Realme UI otomatis menimpa TWRP lagi saat boot. *(Bootloader unlocked tetap bisa terdeteksi Play Integrity).* | Tidak cocok jika ingin mempertahankan TWRP & debloat systemless di Stock ROM. |
| **3. Custom ROM Bersih (Tanpa Root / Unrooted)** | TWRP otomatis permanen (tidak ada `install-recovery.sh` OEM); bebas bloatware/adware bawaan pabrik **tanpa perlu Magisk**. | Membutuhkan migrasi dari Realme UI ke Custom ROM (AOSP / LineageOS) dan format data saat awal pindah. | **Paling ideal jangka panjang** bagi pengguna awam yang menginginkan HP bersih, ringan, dan bebas `su`. |

> **Koreksi 2026-12-12 (lihat guide 05 D8):** baris mbanking pada tabel
> di atas adalah klaim generik lama. Pada konfigurasi aktual proyek
> ini (denylist kosong, tanpa modul penyembunyi, `flash.locked=0`,
> vbmeta flags-disable) audit on-device menyimpulkan sebaliknya:
> tidak aman untuk mbanking bagi pengguna awam di device yang sama.
> Teks tabel asli dipertahankan sebagai catatan historis.

### Konvensi Aman (*Least Privilege*)
1. **Selalu backup BROM + TWRP** sebelum menyentuh partisi apa pun.
2. **Root adalah alat setup, bukan izin bebas:** gunakan `su` untuk konfigurasi awal (`keep_twrp`, debloat, backup), lalu kunci `Automatic Response = Deny`.
3. **Hindari `Fix Contexts` di TWRP** pada Android 10/11+ dengan enkripsi FBE kecuali benar-benar diperlukan untuk perbaikan spesifik.