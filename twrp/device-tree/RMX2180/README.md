# TWRP Device Tree for Realme C15 MediaTek (`RMX2180`)

Device tree TWRP berbasis Android 11 untuk **Realme C15 (`RMX2180` / `RMX2180T2`)**, SoC MediaTek Helio G35 (`MT6765`), disesuaikan dari basis unified `HemanthJabalpuri/twrp_realme_RMX2185` menggunakan prebuilt `kernel`, `dtbo`, dan `dtb` asli dari stock firmware **`RMX2180_11.C.13_1130_202207051337`**.

> **Peringatan Model:** Khusus untuk **Realme C15 MediaTek (`RMX2180`)**. **Jangan** gunakan untuk varian Snapdragon (`RMX2195`).

---

## Spesifikasi Perangkat (`RMX2180`)

| Parameter | Nilai |
| :--- | :--- |
| **Model** | Realme C15 (`RMX2180` / `RMX2180T2`) |
| **SoC / GPU** | MediaTek Helio G35 (`MT6765`) / PowerVR GE8320 |
| **Layar** | 6.5" IPS LCD `720 x 1600` (`20:9`) |
| **Baterai & Charging** | `6000 mAh` Li-Po, `18W` *(berbeda dari `RMX2185` 5000 mAh / 10W)* |
| **Kamera & Biometrik** | Quad Rear Camera + Rear Fingerprint Sensor *(tidak ada di `RMX2185`)* |
| **Firmware Basis** | `RMX2180_11_C.13` (Android 11 / Realme UI 2.0, `VNDK 30`) |
| **Enkripsi Data** | FBE `v1` (`aes-256-xts:aes-256-cts:v1`, `inlinecrypt`), Trustonic Keymaster 4.0 |
| **Partisi Dinamis** | `super` (`7,327,449,088` bytes), 13 partisi logis (`system`, `vendor`, `product`, `odm`, `my_*`) |

---

## Catatan Khusus Flashing & Boot ke Recovery (`RMX2180_11_C.13`)
1. **Jalur Flash:** `fastboot` pada `RMX2180_11_C.13` sering gagal (`fastboot_unlock_verify fail`). Flash melalui **BROM (`mtkclient`)**:
   ```bash
   python3 mtk.py da vbmeta 3
   python3 mtk.py w recovery twrp.img
   python3 mtk.py reset
   ```
2. **Kombinasi Tombol 2-Tahap Masuk Recovery:** Tahan **Power + Vol Down** saat mati; begitu logo Realme muncul dengan teks *"RECOVERY MODE"* di pojok kiri bawah, **segera lepas keduanya** lalu tekan **Vol Up** saat layar gelap sebelum masuk logo kedua.
3. **Proteksi TWRP Permanen:** Stock ROM Realme UI 2.0 menjalankan `/vendor/bin/install-recovery.sh` saat boot untuk menimpa kembali TWRP. Gunakan modul Magisk `keep_twrp` sebelum reboot pertama ke System.

---

## Status & Catatan Konfigurasi Final (terverifikasi 2026-12-11)

- **Jalur rilis yang terverifikasi adalah repack magiskboot** (`scripts/repack_twrp_magiskboot.sh` di repo induk), bukan build source penuh dari tree ini. Workflow CI di `.github/` disiapkan untuk build source bila diperlukan; hasilnya akan memakai prebuilt kernel/DTB/DTBO stock C.13 dari folder `prebuilt/` tree ini (berbeda dari kernel base RMX2185 yang dipakai repack) sehingga wajib revalidasi penuh.
- **Persist:** `init.recovery.mt6765.rc` me-mount partisi persist di `/persist` lalu membuat symlink `/mnt/vendor/persist -> /persist` (layanan mobicore memakai path vendor). `twrp.flags` memakai mountpoint standar `/persist` — backup/CLI/host-side tooling semuanya kompatibel; mountpoint multi-level (`/mnt/vendor/persist`) terbukti ditolak matcher `adb backup --twrp`.
- **Metadata (quirk MTK):** filesystem `/metadata` yang asli (berisi `password_slots`, `vold`) berada di partisi **`md_udc`**; partisi bernama `metadata` bukan filesystem (superblock nol, mount selalu `Invalid argument`). Karena itu `twrp.flags` mengarahkan `/metadata -> by-name/md_udc` (tanpa flag backup) dan `recovery.fstab` sengaja **tidak** punya baris metadata. Jangan "memperbaiki" ini ke by-name/metadata.
- **Fstab:** memuat `product` dan seluruh keluarga `my_*` (`nofail`) agar terdaftar di GUI TWRP; token `avb=`/`first_stage_mount` dari fstab stock memang menghasilkan warning "Unhandled flag" di TWRP 3.6 — kosmetik, abaikan.
- **crypto:** baris `setprop crypto.ready 1` pada `on fs` di `init.recovery.mt6765.rc` wajib dipertahankan (ada di ramdisk acuan; kehilangannya dari copy tree lama sudah diperbaiki di sini).
