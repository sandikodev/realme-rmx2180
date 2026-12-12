# Realme UI 2.0 Stock Debloat Peformant Ngacir Stable untuk C15 RMX2180

> Firmware stock **C.13** yang dipangkas permanen di level partisi:
> ±108 target bloatware dihapus dari dalam `super`, dm-verity tetap
> *enforcing* dengan rantai AVB yang di-resign, **tanpa Magisk**,
> dan **TWRP kini persisten native** (skrip penimpa recovery bawaan
> dimatikan di dalam partisi vendor). Hasil akhirnya Realme UI 2.0
> yang terasa seperti AOSP vanilla: drawer hanya berisi aplikasi
> inti, tidak ada preload yang menyelinap balik saat OOBE.
>
> Artefak kanonis terbaru: `release-trim-20261212-2340/` di mirror SourceForge (`01-Firmware/Trimmed-Rootless/release-trim-20261212-2340/`) yang juga menyertakan 6 patch bytecode DEX framework (`patch_framework_dex.py`), peredaman XML OEM, dan baked `/system/etc/hosts`.
> Audit on-device pasca-flash terukur di `logs/post-flash-2340-audit/AUDIT.md` (melanjutkan uji awal `0415` pada `logs/flash-trim-20261212/AUDIT.md`).

**Baca peringatan ini dulu sebelum mengunduh apa pun:**

- **Khusus Realme C15 `RMX2180` firmware `RMX2180_11_C.13`.**
  Jangan dipakai di `RMX2185`/`RMX2195` atau build lain (A.85
  Android 10 apalagi) — partisi vendor/boot-nya berbeda.
- **Bootloader wajib unlocked (UBL).** Tanpa UBL, vbmeta testkey
  paket ini tidak akan pernah terverifikasi dan HP tidak akan boot.
- **Tidak ada root setelahnya.** Paket ini berisi boot stock
  agar rantai verifikasi-nya utuh. Kalau kamu butuh root, pakai
  jalur modul Magisk di repo ini — jangan campur keduanya.
- **OTA stock tidak akan berfungsi** di atas trim (partisi tidak
  lagi cocok dengan manifest OTA), dan **Play Integrity tidak
  akan lulus** (bootloader terbuka + vbmeta testkey). Aplikasi
  perbankan umumnya menolak device seperti ini — jangan jadikan
  perangkat mobile banking di HP yang sama.
- **Data tidak dihapus** oleh flash trim (userdata tidak disentuh),
  tetapi backup penuh **wajib** sebelum mulai (langkah 2).

---

## Yang perlu diunduh

Paket trim kanonis `release-trim-20261212-2340` (dari [SourceForge `01-Firmware/Trimmed-Rootless/`](https://sourceforge.net/projects/realme-rmx2180/files/01-Firmware/Trimmed-Rootless/) atau hasil `build_trimmed_firmware.sh`):

| File | Isi | SHA256 |
| :--- | :--- | :--- |
| `super.img` (~6,0 GB, sparse) | Seluruh 13 partisi dinamis yang sudah dipangkas & di-patch (`system`, `vendor`, `product`, `odm`, semua `my_*`) | `98a0f368…` |
| `vbmeta_system.img` | Rantai `system` + `product`, testkey | `e2f58234…` |
| `vbmeta_vendor.img` | Rantai `vendor`, testkey (di sinilah `install-recovery.sh` dimatikan + ZRAM/schedutil tuning) | `a1373d12…` |
| `vbmeta.img` | Top `vbmeta`, testkey; chain `system`+`vendor` ke testkey, `boot` ke kunci stock, deskriptor `dtbo` verbatim stock | `e32c9508…` |
| `boot.img` | Boot stock C.13 (chain-nya tetap kunci stock) | `9afe3d28…` |
| `SHA256SUMS.txt` + `README.txt` | Hash kelima file di atas + ringkasan + `lpdump_*.txt` | — |

Hash lengkap ada di `SHA256SUMS.txt`; verifikasi dengan
`sha256sum -c SHA256SUMS.txt` **sebelum** flash, di folder yang sama.

Pendamping (unduh resmi, sekali saja):

| Komponen | Sumber |
| :--- | :--- |
| Android platform-tools (`adb`+`fastboot`) | `https://developer.android.com/tools/releases/platform-tools` |
| Google USB Driver r13 (Windows) | `https://dl.google.com/android/repository/usb_driver_r13-windows.zip` |
| Image TWRP rilis repo ini (langkah 6) | `twrp/release-20261211-1005/` (SHA256 `91a4dd77…a4e7`) |
| mtkclient (hanya jalur BROM) | `https://github.com/bkerler/mtkclient` — lihat guide 01 |

Catatan driver: di Windows, mode **adb** dan mode **fastboot**
adalah dua antarmuka USB berbeda. Tanpa Google USB Driver,
fastboot akan selalu kosong dan HP terasa “balik ke sistem
terus” (Code 28) — ini jebakan paling umum, dan bukan salah HP.

## 10 Langkah

### Langkah 1 — Pastikan model & build
Settings → About phone: model harus **`RMX2180`** dan build
**`RMX2180_11_C.13`**. Jika masih di build lebih lama (mis. A.85),
upgrade resmi dulu ke C.13, atau berhenti — paket ini dibangun
persis dari C.13.

### Langkah 2 — Backup total (jangan dilewati)
1. Salin isi memori internal penting ke PC/cloud.
2. Dump BROM via mtkclient (urutan wajib: script menunggu dulu,
   *baru* colok USB sambil tahan **Vol Up + Vol Down**) — lihat
   [`01-brom-backup-and-recovery.md`](01-brom-backup-and-recovery.md).
   Verifikasi SHA256 dump-nya. Dump inilah jaring pengaman
   segala-galanya; tanpa dump yang terverifikasi, jangan lanjut.

### Langkah 3 — Unlock bootloader (UBL, wajib)
- Coba jalur resmi In-Depth Test dulu bila HP-mu masih terkunci. 
  (Di C.13 jalur ini sering buntu — lihat kisah lengkapnya di
  [guide 04](04-journey-c13-brom-to-modules.md) bagian 2.)
  **Di C.13 jalur ini sering buntu** (APK bermasalah/server menolak)
  — itu yang kami alami; bukan berarti HP-mu rusak.
- Alternatif yang terbukti di repo ini: unlock via BROM
  (`mtk.py da vbmeta 3` + patch `seccfg`, detail di guide 01).
- Setelah unlock, **jangan pernah relock** selama boot/recovery/
  vbmeta termodifikasi.

### Langkah 4 — Siapkan PC & driver
1. Install platform-tools, tambahkan ke PATH (atau jalankan dari
   foldernya langsung).
2. Windows: install Google USB Driver
   (`pnputil /add-driver android_winusb.inf /install` sebagai
   admin, lalu cabut-colok HP). Linux: tidak perlu driver, tetapi
   butuh `fastboot` dari platform-tools Linux.
3. Kabel data bagus, langsung ke port USB motherboard (hindari
   hub), baterai di atas 50%.

### Langkah 5 — Verifikasi paket
Di folder paket trim: `sha256sum -c SHA256SUMS.txt` — kelima file
harus `OK`. Jika satu pun tidak cocok, unduh ulang; jangan flash
file yang hash-nya tidak cocok.

### Langkah 6 — Pasang TWRP ke partisi recovery (sekali, langsung masuk)
Tiga rute, pilih yang sesuai keadaanmu:

- **Sudah TWRP:** lewati langkah ini.
- **Rute BROM (yang kami pakai & paling terbukti):** matikan HP,
  tahan Vol Up+Vol Down, colok USB saat mtkclient sudah menunggu,
  tulis recovery: `mtk.py w recovery <twrp.img>`, lalu reset dan
  **langsung** masuk recovery dengan trik tombol dua-tahap
  (Vol Down+Power di layar `fastboot_unlock_verify fail`, lalu
  tambah Vol Up saat restart — detail di guide 01).
- **Rute fastboot (bila fastboot LK HP-mu ter-enumerasi di PC):**
  `adb reboot bootloader` → `fastboot flash recovery <twrp.img>`
  → reboot dan langsung masuk TWRP dengan trik tombol yang sama.

**Penting:** setelah menulis TWRP, *jangan biarkan HP boot ke
sistem dulu*. Di atas firmware stock lama, skrip bawaan akan
menimpa TWRP kembali ke recovery stock pada boot pertama. Urutan
yang benar: tulis TWRP → langsung masuk TWRP → flash trim
(langkah 8) → baru boot sistem.

### Langkah 7 — (Opsional tapi disarankan) Snapshot TWRP sebelum flash
Di TWRP: Backup (super, boot, dtbo, vbmeta, vbmeta_system,
vbmeta_vendor) lalu tarik ke PC dan verifikasi hash-nya. Ini
snapshot “sebelum trim” versi TWRP-mu sendiri, pelengkap dump BROM.

### Langkah 8 — Masuk fastbootd TWRP dan verifikasi enumerasi
Di TWRP: **Advanced → Fastboot** (mode USB berubah ke fastboot).
Di PC:

```text
fastboot devices            # serial HP harus muncul
fastboot getvar is-userspace  →  yes
fastboot getvar product     →  RMX2180
```

Jika kosong: periksa driver (langkah 4), cabut-colok USB, dan
bangunkan layar HP dengan tap *layar* sekali — gadget fastboot
TWRP bisa tertidur oleh screen timeout.

### Langkah 9 — Flash lima partisi, berurutan, tanpa interupsi
Dari folder paket trim:

```text
fastboot flash super super.img
fastboot flash vbmeta_system vbmeta_system.img
fastboot flash vbmeta_vendor vbmeta_vendor.img
fastboot flash boot boot.img
fastboot flash vbmeta vbmeta.img
fastboot reboot
```

> **Otomasi (PowerShell, Windows):** repo ini juga menyediakan
> `scripts/flash_trim.ps1` yang menjalankan urutan yang sama
> dengan gerbang pengaman: verifikasi SHA256 semua file, cek
> `product`/`is-userspace`/`unlocked`, abort pada kegagalan
> pertama, lalu reboot + polling `boot_completed`. Jalankan
> mode pemeriksanya dulu:
> `powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\scripts\flash_trim.ps1 -CheckOnly`
> lalu ulangi tanpa `-CheckOnly` untuk flash sungguhan
> (parameter `-ReleaseDir`/`-Serial` tersedia untuk lokasi/
> perangkat lain).

- `super` butuh ±9 menit. **Jangan cabut kabel, jangan reboot di
  tengah.** Jika flash gagal di tengah chunk (pola khas:
  `usb_read failed` di sekitar chunk 20/25), itu gadget TWRP
  tertidur — bangunkan layar dengan tap *layar* (bukan tombol
  Power), periksa orientasi konektor USB-C, lalu ulangi flash
  `super` dari awal (aman, ia ditimpa penuh).
- Setiap perintah harus berakhir `Finished` tanpa `FAILED`.
- **Jangan** menambahkan `--disable-verity`/
  `--disable-verification`: verity ditegakkan terhadap hashtree
  yang sudah diregenerasi paket ini.

### Langkah 10 — Boot pertama, OOBE, dan verifikasi akhir
1. Boot pertama lebih lama dari biasanya (optimasi aplikasi) —
   wajar, jangan dimatikan.
2. Selesaikan OOBE seperti biasa (Skip sign-in Google lewat
   *Can't complete these steps* bila diarahkan; kunci layar
   boleh dilewati dulu), termasuk notifikasi deferred
   “finish initial setup” bila muncul.
3. Verifikasi mandiri via adb (opsional tapi disarankan):

   ```text
   adb shell getprop ro.boot.veritymode        → enforcing
   adb shell pm list packages -3               → hanya aplikasi pihak-ketiga punyamu
   adb shell ls /my_preload/del-app            → whatsapp (stub, memang dipertahankan)
   adb shell pm path com.google.android.apps.restore   → ada (guardrail OOBE)
   adb reboot recovery                         → TWRP, bukan stock recovery
   ```

   Ikon WhatsApp yang muncul dari stub `del-app` adalah
   pengunduh bawaan (±169KB) — pasang WhatsApp penuh dari Play
   Store bila mau memakainya; sengaja tidak ikut dihapus oleh trim.
4. Coba **satu kali lagi** `adb reboot recovery` setelah satu
   kali boot sistem: harus tetap TWRP. Itulah bukti skrip
   penimpa recovery bawaan sudah mati di dalam vendor.

## Jika ada yang salah (rollback)

- **Bootloop setelah flash:** masuk fastbootd TWRP lagi (langkah
  6–8) lalu flash ulang kelima file dari awal — atau kembalikan
  paket stock lengkap: flash `super`+`vbmeta_system`+
  `vbmeta_vendor`+`vbmeta`+`boot` stock C.13 (hash referensi di
  `docs/hashes/C13_IMAGE_SHA256SUMS.txt`). Hati-hati: stock super
  *saja* tanpa vbmeta_vendor stock tidak akan lolos rantai
  testkey paket trim — kembalikan satu set utuh.
- **Tidak bisa masuk recovery:** tulis ulang recovery via BROM
  (langkah 6) — dump BROM langkah 2 membuat jalur ini selalu ada.
- **Salah firmware/model:** jangan flash; satu-satunya jalan
  pulang adalah paket stock untuk build HP-mu sendiri + dump BROM-mu.

## FAQ singkat

- **Apakah ini root? Tidak.** Tidak ada `su`, tidak ada Magisk.
  Kalau butuh root, pakai jalur modul — itu produk berbeda.
- **Apakah TWRP saya hilang setelah update OTA?** OTA stock
  memang tidak akan berjalan di atas trim; pembaruan berarti
  flash image baru (build trim untuk build firmware baru harus
  dibangun ulang dari donor-nya, bukan dipakai ulang).
- **Apakah bisa di HP lain (unit C15 lain)?** Bisa, selama
  model+build persis sama dan backup BROM-nya sendiri dibuat —
  dump BROM tidak bisa dipindah antar-unit (berisi identitas).
- **Kenapa harus fastbootd, tidak bisa dari TWRP biasa / BROM
  untuk super-nya?** `super.img` trim adalah image sparse
  partisi dinamis — hanya fastbootd (atau updater OTA) yang
  menulis format itu dengan benar. TWRP dipakai sebagai
  *penyedia* fastbootd-nya; BROM tetap tersedia untuk
  `recovery`/`boot`/`vbmeta` dan keadaan darurat.

---

*Artikel komunitas ini adalah ringkasan yang dapat diikuti dari
bahan bukti penuhnya: riset & rencana bedah di
[`TRIMMED_FIRMWARE_RESEARCH.md`](TRIMMED_FIRMWARE_RESEARCH.md),
audit flash di `logs/flash-trim-20261212/AUDIT.md`, dan alur
kerja lengkap di [`../WORKFLOW.md`](../WORKFLOW.md).*
