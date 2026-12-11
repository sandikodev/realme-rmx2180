# Keep TWRP Permanent (`keep_twrp`)

Modul Magisk *systemless* untuk mencegah Stock ROM menimpa partisi `recovery` (TWRP) setiap kali perangkat boot ke Android.

---

## Cara Kerja
Pada banyak Stock ROM Realme/OPPO (dan sejumlah ROM berbasis Android 9–13+), `init` menjalankan service `vendor_flash_recovery` (atau sejenisnya) pada fase `class main` yang mengeksekusi `/vendor/bin/install-recovery.sh` untuk memulihkan recovery bawaan pabrik.

Modul ini memanfaatkan **Magisk Magic Mount** untuk menimpa `/vendor/bin/install-recovery.sh` secara *systemless* dengan skrip kosong (`exit 0`), sehingga:
- Partisi `/vendor` asli tetap 100% utuh (*dm-verity* / AVB tidak tersentuh).
- TWRP tetap bertahan di partisi `recovery` setelah reboot ke System.

---

## Kompatibilitas & Kejujuran Pengujian

| Parameter | Status Terverifikasi |
| :--- | :--- |
| **Perangkat Teruji (100% Tested)** | **Realme C15 (`RMX2180` / `RMX2180T2`)**, SoC `MT6765` |
| **Versi Firmware / OS** | **`RMX2180_11.C.13_1130_202207051337`** — **Android 11 / Realme UI 2.0** |
| **Versi Magisk Teruji** | **Magisk `v25.1` dan `v31.1`** |

> **Catatan Jujur:** Modul ini baru teruji langsung di **Android 11 (`RMX2180_11_C.13`)**. Belum diuji di **Android 10** maupun seri **`RMX` lainnya** karena keterbatasan waktu dan perangkat fisik. Untuk perangkat lain yang memakai `/system/bin/install-recovery.sh` (bukan `/vendor/bin/`), salin `install-recovery.sh` ke `system/bin/install-recovery.sh`.

---

## Bantuan Pengerjaan & Layanan Komunitas
Butuh bantuan pengerjaan untuk **RMX2180 maupun smartphone merek/seri lainnya**? Silakan kirimkan perangkat ke **Matrix Care and Services (`0882007952010`)** dengan dukungan donasi seikhlasnya (misalnya via **Trakteer**).

---

## Struktur Modul (Siap Git Submodule)

```text
keep_twrp/
├── README.md
├── .gitignore
├── module.prop
└── system/
    └── vendor/
        └── bin/
            └── install-recovery.sh
```

---

## Instalasi & Verifikasi

1. **Via Magisk App:** Zip seluruh isi folder `keep_twrp/` lalu pasang lewat **Modules → Install from storage**.
2. **Via TWRP (ADB sebelum reboot pertama ke System):**
   Salin folder `keep_twrp/` ke `/data/adb/modules/keep_twrp/` dan pastikan permission `0755` pada `install-recovery.sh`.
3. **Verifikasi setelah boot ke Android:**
   ```bash
   adb shell "mount | grep install-recovery"
   ```
   Harus muncul mount aktif pada `/vendor/bin/install-recovery.sh`.

---

## Rollback / Uninstall
Nonaktifkan atau hapus modul lewat **Magisk App → Modules**, atau hapus `/data/adb/modules/keep_twrp/` melalui TWRP.

---

## Changelog
- **v1.0** — Rilis awal; terverifikasi di `RMX2180_11_C.13` (Magisk `25.1` & `31.1`).
