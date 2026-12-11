# 01 — BROM Backup, `fastboot_unlock_verify fail`, & Pemasangan TWRP

## 1. Perilaku Boot & Tombol Fisik `RMX2180` (Terverifikasi)
Pada firmware `RMX2180_11_C.13`:
- **`adb reboot bootloader`** → tidak masuk ke fastboot, melainkan langsung kembali ke System Launcher.
- **`Vol Up + Power`** → langsung masuk ke System Launcher.
- **`Vol Down + Power`** → memunculkan pesan **`"the serial is not match, fastboot_unlock_verify fail"`** (lalu restart berulang di layar fail jika ditahan, atau lanjut masuk System jika dilepas terlalu cepat).
- **Trik Tombol Masuk Recovery (2-Tahap):**
  1. Tahan **`Vol Down + Power`** pada layar `fastboot_unlock_verify fail` (jangan biarkan lolos masuk System).
  2. Saat layar restart di fase fail tersebut, tekan **`Vol Up + Vol Down + Power`** sampai restart ke logo Realme yang di bagian bawahnya muncul **isyarat teks `recovery`**.
  3. Jika tidak ada isyarat `recovery` di bawah logo Realme, berarti gagal dan akan masuk ke System.

> **Catatan:** Karena `fastboot` tidak dapat dipakai (`fastboot boot twrp.img` tidak tersedia), pemasangan TWRP dilakukan via **BROM (`mtkclient`)**.
>
> **Koreksi lapis kedua (2026-12-12, lihat guide 05 A2):** perilaku di
> atas adalah keadaan *pre-unlock*. Gejala serupa *pasca-unlock*
> (teks orange sesaat lalu boot sistem, `fastboot devices` kosong)
> terbukti disebabkan driver fastboot Windows yang belum terpasang
> (Code 28) — bukan firmware. Setelah driver dipasang, fastbootd
> TWRP (dan fastboot LK) ter-enumerasi normal.

---

## 2. Wajib: Backup Penuh Sebelum Write Apa Pun
1. **Backup BROM (`mtkclient`):** simpan seluruh partisi kritis (`boot.bin`, `recovery.bin`, `vbmeta.bin`, `vbmeta_system.bin`, `vbmeta_vendor.bin`, `para.bin`, `nvram.bin`, `nvdata.bin`, `proinfo.bin`, `protect1.bin`, `protect2.bin`, `seccfg.bin`, `dtbo.bin`, `lk.bin`, `lk2.bin`, `gpt.bin`, dll.) beserta verifikasi SHA256.
2. **Jangan pernah salah versi `boot.img`:** `RMX2180_11_A_85` (Android 10) **tidak kompatibel** dengan `RMX2180_11_C.13` (Android 11).

---

## 3. Memasang TWRP via BROM (`mtkclient`)
Gunakan image TWRP unified Android 11 / Realme UI 2.0 (teruji: `TWRP-3.6.0_11-RMX2185-UI2-20220104.img`, `102,760,448` byte, header `ANDROID!` v2, `buildvariant=eng`).

1. Jalankan perintah `mtk.py` **terlebih dahulu** di PC sebelum mencolok HP (karena port BROM MediaTek hanya aktif 1–3 detik menunggu handshake sebelum disconnect ulang):
   ```powershell
   cd "C:\Users\VIVOBOOK PRO\mtkclient"
   .\.venv\Scripts\python.exe mtk.py da vbmeta 3
   ```
2. Matikan HP total, tahan **Vol Up + Vol Down**, lalu colok USB ke PC.
   - `mtkclient` akan menjalankan Kamakiri payload (`mt6765_payload.bin`), upload DA stage 1 & stage 2, lalu mem-patch `vbmeta` (`verification + verity` off).
3. Masih di sesi yang sama (atau masuk BROM ulang), tulis `recovery` dan reset:
   ```powershell
   .\.venv\Scripts\python.exe mtk.py w recovery "<path>\TWRP-3.6.0_11-RMX2185-UI2-20220104.img"
   .\.venv\Scripts\python.exe mtk.py reset
   ```
4. **Penting:** Begitu `mtk.py reset` selesai, cabut kabel USB dan **langsung** masuk ke Recovery dengan trik tombol 2-tahap di atas (**jangan biarkan HP masuk ke System dulu**, karena `/vendor/bin/install-recovery.sh` bawaan akan menimpa ulang `recovery` kembali ke Realme UI Recovery).
5. Catatan pesan `fuse library not installed` di Windows `mtkclient`: **normal dan aman diabaikan** (FUSE hanya fitur Linux untuk mount partisi).

---

## 4. Alternatif Boot ke Recovery Tanpa Timing Tombol (`para` BCB)
Dari inspeksi `para.bin` (`524,288` byte) di `RMX2180`:
- Offset `0x0` adalah *Bootloader Control Block* (BCB) kosong.
- Offset `0xa00`, `0x1000`, `0x8000`, dan `0x20000` (`ENV_v1\x00\x00off-mode-charge=1...`) berisi data konfigurasi perangkat.
- Jika suatu saat tombol fisik bermasalah, menyalin `para.bin` lalu mengisi `boot-recovery\0` di offset `0x0` (tanpa menyentuh `0x20000`) akan memaksa `lk` langsung masuk ke `recovery` setelah `mtk.py reset`.

---

## 5. Troubleshooting BROM & USB
- **`Status: Handshake failed, retrying...` berulang:** Sesi BROM sebelumnya sudah drop atau perintah dijalankan setelah kabel dicolok. Cabut USB, paksa mati (tahan Power 15–20 detik), jalankan `mtk.py` dulu di PC, baru tahan **Vol Up + Vol Down** dan colok USB.
- **Layar hitam total & Windows Device Manager `Unknown USB Device (Device Descriptor Request Failed) (Code 43)`:**
  - Terjadi jika `mtkclient` sempat *Jump to DA* (`0x200000`) lalu hang/di-kill sehingga watchdog mati dan SoC nyangkut di SRAM DA (atau baterai drop).
  - Solusi: cabut USB → tahan **Power + Vol Down** (atau 3 tombol) 15–20 detik untuk reset PMIC → cas charger tembok 30–60 menit → uninstall device Code 43 di Device Manager & ganti port USB 2.0 langsung.
  - Jika tetap terkunci total di DA SRAM pada perangkat baterai tanam: lepas backdoor secara hati-hati (keluarkan SIM tray dulu, awas kabel fleksibel fingerprint di belakang), lepas konektor baterai dengan congkelan plastik 30–60 detik, lalu pasang kembali.
- **`ADB Sideload` di TWRP hang / `operation_end - status=1`:**
  - `minadbd` hanya menunggu kiriman `adb sideload <file.zip>` dari PC. Jika tidak ada file yang dikirim dari PC atau timeout, log mencatat `status=1`. Selama `adb` biasa terbaca di TWRP (`adb devices` → `recovery`), gunakan `adb push` + `twrp install` sebagai pengganti yang lebih andal.

---

## 6. Backup NANDroid & Verifikasi SHA256
Setelah masuk TWRP, buat backup partisi (`boot`, `dtbo`, `vbmeta`, `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect_f`, `protect_s`, `cache`, `data`, `super`) lalu tarik ke PC via `adb pull` dan verifikasi menggunakan `scripts/verify_twrp_backup.py` (hasil teruji: `13 OK, 0 FAIL`).