# Realme C15 (`RMX2180`) — Field-Verified Modding & Recovery Playbook

Dokumentasi teknis, modul Magisk, dan skrip verifikasi yang disusun langsung dari hasil inspeksi perangkat nyata (**Realme C15 MediaTek `RMX2180` / `RMX2180T2`**, build **`RMX2180_11_C.13`**, Android 11 / Realme UI 2.0).

Berbeda dari panduan komunitas `RMX2185` yang bersifat umum, repo ini mencatat detail perilaku spesifik `RMX2180` yang terverifikasi langsung di lapangan—mulai dari kegagalan `fastboot`, jalur BROM `mtkclient`, trik tombol recovery 2-tahap, proteksi TWRP permanen dari `vendor_flash_recovery`, hingga peta partisi dinamis `super`.

---

## Profil Perangkat Terinspeksi

| Parameter | Nilai Terobservasi |
| :--- | :--- |
| **Model / Codename** | `RMX2180` / `RMX2180T2` (unified tree: `RMX2185`) |
| **SoC** | MediaTek `MT6765` / Helio G35 (`HW code: 0x766`, `HW subcode: 0x8a00`) |
| **OS / Build** | Android 11 / Realme UI 2.0 (`RMX2180_11.C.13_1130_202207051337`) |
| **Arsitektur ABI** | `arm64-v8a` (`ro.product.cpu.abilist=arm64-v8a,armeabi-v7a,armeabi`) |
| **Treble & VNDK** | `ro.treble.enabled=true`, `ro.vndk.version=30` |
| **Skema Partisi** | A-only (`ro.boot.dynamic_partitions=true`), `super` berisi 13 partisi logis |
| **Enkripsi Data** | FBE (`fileencryption=aes-256-xts:aes-256-cts:v1`, `inlinecrypt`) |
| **TWRP Teruji** | `TWRP-3.6.0_11-RMX2185-UI2-20220104.img` (`102,760,448` bytes) |
| **Magisk Teruji** | `Magisk-v25.1` (installer via TWRP) + App `30.6` |

> **Peringatan Model:** Panduan ini khusus untuk **Realme C15 MediaTek (`RMX2180`)**. **Jangan** gunakan untuk Realme C15 varian Snapdragon (`RMX2195`).

---

## Struktur Repositori

- `docs/01-brom-backup-and-recovery.md` — Backup BROM & TWRP, bypass `fastboot_unlock_verify fail`, trik tombol recovery `RMX2180`, dan troubleshooting USB Code 43 / BROM.
- `docs/02-permanent-twrp-and-root-tradeoffs.md` — Mengapa TWRP tertimpa `vendor_flash_recovery`, cara kerja `keep_twrp`, sejarah & alasan Magisk (*systemless*), serta tradeoff Root vs Unroot bagi pengguna awam.
- `docs/03-systemless-debloat-and-custom-rom-roadmap.md` — Peta 13 partisi logis `super`, daftar paket debloat aman di `RMX2180_11_C.13`, serta daftar repo komunitas `RMX2185` + area kontribusi khusus `RMX2180`.
- `modules/keep_twrp/` — Modul Magisk pemblokir `/vendor/bin/install-recovery.sh`.
- `modules/debloat_rmx2180/` — Template modul Magisk *systemless debloat* berbasis `mount -o bind` untuk `/my_preload`, `/my_stock`, dan `/my_heytap`.
- `scripts/verify_twrp_backup.py` — Skrip verifikasi integritas SHA256 seluruh file `.sha2` pada backup TWRP.
- `scripts/install_keep_twrp_from_twrp.ps1` — Skrip otomatis memasang modul `keep_twrp` dari mode TWRP sebelum reboot pertama ke System.