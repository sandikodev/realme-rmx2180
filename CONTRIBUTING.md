# Contributing & Community Stewardship

Terima kasih sudah tertarik mempelajari, menguji, atau ikut mengembangkan proyek **RMX2180 Firmware & Performance Lab**!

Proyek ini dibangun agar terbuka bagi siapa saja — baik pengguna yang mencari panduan aman, pengembang yang ingin mengaudit skrip/patch bytecode DEX, maupun kontributor lintas-perangkat yang menerapkan metode rekayasa serupa di perangkat MediaTek/Android lainnya.

---

## Prinsip Inti Kontribusi

Semua perubahan kode, skrip, dokumentasi, maupun patch firmware mengikuti standar engineering berikut:

1. **Root-Cause Only (No Error Suppression):**
   - Jangan membungkam log error (`Log.wtf`, ANR, `SecurityException`, Binder miss) hanya dengan memfilter logcat. Telusuri akar masalah di bytecode DEX, konfigurasi XML OEM, SELinux policy, atau init vendor.
2. **Keamanan & Integritas Sistem Tetap Terjaga:**
   - Pertahankan **SELinux Enforcing** dan **dm-verity enforcing** sebagai target default.
   - Jangan memodifikasi `BOOTCLASSPATH` JAR yang terikat prebuilt ART boot image (`boot-*.art/*.oat`) atau membongkar ulang APK platform tanpa tanda tangan yang cocok.
   - Jangan pernah menonaktifkan proteksi thermal hardware.
3. **Verifikasi Deterministik & Bukti Nyata:**
   - Setiap klaim optimasi wajib menyertakan cara reproduksi, baseline sebelum/sesudah, langkah verifikasi (`make verify-release`, `dex-verify`, `avbtool verify_image`, `e2fsck`), dan rencana *rollback*.
4. **Privasi Mutlak:**
   - Jangan pernah meng-commit dump pribadi (`nvram`, `nvdata`, `seccfg`, `persist`, IMEI, serial, SSID/BSSID, email, atau isi `/sdcard/`).

---

## Alur Kontribusi

1. **Diskusi & Masukan:** Gunakan **GitHub Discussions** atau **Issues** untuk bertanya, membagikan log hasil uji di perangkat Anda, atau mendiskusikan kandidat optimasi baru.
2. **Pull Request:**
   - Fork repository ini dan buat branch per topik (`fix/...`, `docs/...`, `device/...`).
   - Pastikan seluruh cek lokal lolos (`make verify-release`, `bash -n`, `python3 -m py_compile`).
   - Sertakan deskripsi singkat: masalah yang diselesaikan, komponen terkait, metode uji, dan potensi regresi.
3. **Pengelolaan Berkelanjutan (Community Continuity):**
   - Proyek ini didesain terbuka agar tetap dapat dipelihara, di-fork, dan dilanjutkan bersama komunitas kapan pun — termasuk bila kontributor awal berhalangan atau sedang menangani proyek lain. Seluruh skrip build (`build_trimmed_firmware.sh`, `patch_framework_dex.py`, `repack_twrp_magiskboot.sh`, `build_module_zips.py`) dan manifest hash terdokumentasi mandiri di repo ini tanpa *black-box binary*.

---

## Struktur Direktori Mirror (SourceForge)

Untuk artefak biner berukuran besar (`> 100 MB` / GB) yang tidak disimpan di Git, struktur SourceForge diselaraskan 1:1 sebagai berikut:

- `01-Firmware/Trimmed-Rootless/` — Paket firmware trim siap flash (`super.img`, `vbmeta*.img`, `boot.img`, `SHA256SUMS.txt`)
- `01-Firmware/Stock-C13-OFP/` — Arsip OFP C.13 utuh + paket image stock rollback (`boot`, `recovery`, `vbmeta*`, `dtbo`)
- `02-Recovery/` — Image & zip TWRP terverifikasi (`TWRP-3.6.0_11-RMX2180`)
- `03-Magisk-Modules/` — Jalur opsional systemless (`Magisk APK` + `debloat`, `adblock`, `keep_twrp`)
- `04-Tools-Windows/` — Driver USB fastboot Google r13 & tautan tool pendukung

Lihat [README.md](README.md) dan [docs/ROADMAP_AND_VISION.md](docs/ROADMAP_AND_VISION.md) untuk arah pengembangan jangka panjang.
