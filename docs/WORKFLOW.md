# RMX2180 — Runbook Workflow Lengkap

Satu pintu masuk untuk semua alur kerja yang sudah terverifikasi di device
nyata (diperbarui 2026-12-13). Setiap prosedur di bawah pernah dijalankan end-to-end
di host ini; bila sebuah langkah gagal, bagian *Troubleshooting* di bawah
biasanya sudah memuat penyebab persisnya.

## Peta repo (semua sudah terpusat di sini)

| Lokasi | Isi | Sifat |
| :--- | :--- | :--- |
| `twrp/release-20261211-1005/` | **Artefak distribusi komunitas**: image TWRP + zip bundle + `modules/` (3 zip Magisk) + README rilis | Dibagikan |
| `twrp/device-tree/RMX2180/` | Source device tree RMX2180 (tracked langsung di root git) | Sumber |
| `magisk/modules/{debloat,adblock,keep_twrp}_rmx2180/` | Source modul; zip final di `magisk/*.zip` + `ZIPS.sha256` | Sumber + artefak |
| `scripts/` | Semua entry point otomasi (lihat tabel di bawah) | Sumber |
| `docs/guides/` | Panduan tematik (BROM, root tradeoffs, debloat roadmap, checklist porting) | Dokumentasi |
| `logs/twrp-verify-2026-12-11/` | Laporan verifikasi + analisis pipeline + bukti (`device-test/`) | Bukti (gitignored sebagian) |
| `backup/` | Mount lokal opsional (kosong di repo; backup privat BROM/TWRP dipindah ke arsip MediaFire CoC) | Privat (gitignored) |
| `firmware/stock-c13/` | ZIP firmware C.13 resmi (unduh ulang via SourceForge atau URL di `extract_c13_boot_vbmeta.sh`) | Lokal (gitignored) |
| `tools/` | `mtkclient`, `oppo_decrypt`, `avb`, `android-lp`, `google-usb-driver`, APK Magisk (tergitignore) | Lokal |

Di luar repo ini hanya ada dependensi platform Windows yang memang tidak
bisa dipindah: `C:\Android\Sdk\platform-tools\adb.exe` (+ `fastboot.exe`),
serta instalasi kerja `C:\Android\Tools\mtkclient` (venv Python + UsbDk) untuk backup BROM. Build tree penuh opsional
di `/home/dev/twrp-11` **belum** dipakai untuk device ini (tidak ada device
tree terpasang di sana; jalur build resmi adalah workflow CI di device tree).

## Entry point otomasi

| Script | Untuk apa | Kapan dijalankan |
| :--- | :--- | :--- |
| `scripts/backup_brom.ps1` (Windows) | Dump BROM read-only semua partisi (skip super/userdata/cache) + SHA256SUMS | Sebelum flash pertama / penyegaran backup darurat |
| `scripts/extract_c13_boot_vbmeta.sh` | Ekstraksi offline `boot`/`vbmeta` C.13 dari ZIP resmi | Mengambil image stock untuk patching |
| `scripts/repack_twrp_magiskboot.sh` | Repack TWRP dari image orig UI2 dengan konfigurasi final + gerbang verifikasi | Membuat image TWRP baru (output bertimestamp) |
| `scripts/build_module_zips.py` | Zip ketiga modul secara deterministik (+ `.sha256`, `ZIPS.sha256`) | Setelah mengubah file modul apa pun |
| `scripts/verify_release.sh` | Verifikasi integritas folder rilis (checksum, isi zip, sintaks) | Sebelum membagikan rilis |
| `scripts/verify_modules.sh` (device) | Cek pasca-install per modul di device yang sudah boot (root) | Setelah reboot aktivasi modul |
| `scripts/verify_twrp_backup.py` | Uji semua `.sha2` pada folder backup TWRP | Setelah membuat/menarikk backup TWRP |
| `scripts/install_keep_twrp_from_twrp.ps1` (Windows) | Pasang modul keep_twrp via push file dari TWRP | Di TWRP, sebelum boot pertama pasca-flash |
| `scripts/remove_wpd_node.ps1` (Windows, admin) | Hapus node WPD lama agar nama Explorer menggenerasi ulang dari device | Nama MTP di Windows masih nama lama setelah ganti ROM/recovery |
| `make modules` / `make verify-release` / `make clean-scratch` | Jalan pintas Makefile untuk tiga hal di atas | Kapan pun |

## Alur A — Backup BROM (jalur darurat, privat per-device)

Prasyarat: driver MediaTek + `mtkclient` di Windows (venv python di
foldernya), device bisa masuk mode BROM (lihat `docs/guides/01-...`).

```powershell
# PowerShell (Windows), device terhubung & terdeteksi mtkclient:
.\scripts\backup_brom.ps1   # output langsung ke ~/realme-rmx2180/backup/brom-<yyyyMMdd>/partitions\ + SHA256SUMS.txt (via UNC; tidak ada artefak disimpan di host Windows)
```

Hasil dump adalah data unik per-device (kalibrasi `nvram/persist/seccfg`
dsb.) — **jangan dibagikan ke komunitas**; fungsinya pemulihan brick device ini.

## Alur B — Repack TWRP (dengan gerbang verifikasi bawaan)

```bash
bash scripts/repack_twrp_magiskboot.sh   # dari root repo
```

Script memverifikasi hash image dasar, mem-patch hanya 5 file config,
merepack dengan kernel/DTB/DTBO yang tidak berubah, dan gagal keras bila
hasilnya melebihi partisi recovery (102.760.448 byte) atau ruang disk
workdir kurang dari 1,5GB. Output: `twrp/out/TWRP-...-<timestamp>-magiskboot.img`
(folder dibuat script bila belum ada; salinan final kanonis selalu di
folder rilis `twrp/release-<timestamp>/`, dan `twrp/out/` boleh
dihapus kapan pun karena bisa dibuat ulang).

## Alur C — Flash TWRP (metode terverifikasi)

Syarat: bootloader unlocked, backup BROM ada, hash image cocok dengan `SHA256SUMS.txt`.

```text
adb push <image>.img /tmp/twrp_final.img
adb shell sha256sum /tmp/twrp_final.img        # cocokkan dengan SHA256SUMS.txt
adb shell "dd if=/tmp/twrp_final.img of=/dev/block/platform/bootdevice/by-name/recovery bs=4096 && sync"
adb shell "dd if=/dev/block/platform/bootdevice/by-name/recovery bs=4096 count=25088 2>/dev/null | sha256sum"  # readback harus cocok
adb reboot recovery
```

Alternatif fastboot tersedia (`fastboot flash recovery`), tetapi metode
dd di atas adalah yang teruji berulang di sini dan menghindari jebakan
`fastboot_unlock_verify fail` di C.13. Masuk recovery via tombol:
Power+VolDown lalu lepas dan tekan VolUp (detail di guide 01).
**Jangan pernah me-lock bootloader** selama boot/recovery/vbmeta termodifikasi.

## Alur D — Modul Magisk: build, pasang, verifikasi

Konvensi yang benar (urutan tidak bisa dibalik — diverifikasi dua kali):

1. Selesaikan OOBE awal. Modul **tidak bisa aktif** sebelum aplikasi
   Magisk dibuka sekali di sistem yang berjalan (environment-nya belum
   ada pasca-reset; zip yang dipasang dari TWRP sebelum itu ditolak
   installer standar dengan "Please install Magisk v18.0+!").
2. Buka aplikasi Magisk sekali; bila muncul dialog penyiapan tambahan, OK (akan reboot).
3. Pasang modul — salah satu jalur yang sah:
   - Magisk app → Modules → Install from storage → pilih zip;
   - `twrp install <zip>` dari TWRP (setelah langkah 2);
   - `magisk --install-module <zip>` dari shell root Android.
4. Reboot. Baru sekarang `post-fs-data`/`service` berjalan.
5. Verifikasi: push `scripts/verify_modules.sh` ke device, jalankan
   sebagai root, semua baris harus `PASS`.

Build zip-nya selalu lewat `make modules` (deterministik) — jangan zip manual.

## Alur E — Reproduksi factory reset (uji penerimaan)

1. `twrp wipe data` dari TWRP (atau Factory Reset dari Settings — keduanya
   mendarat di TWRP karena partisi recovery kita TWRP; lihat Troubleshooting).
2. Boot stock, tangkap baseline logcat ±2 menit di halaman bahasa OOBE.
3. Selesaikan OOBE (langkah Google boleh di-Skip), buka Magisk app sekali.
4. Pasang ketiga zip (Alur D), reboot.
5. Verifikasi penuh: log debloat `/data/adb/debloat_rmx2180.log`, masking
   filesystem + PM, rule firewall adblock, overlay keep_twrp,
   crash buffer kosong. Jalani *Finish setup* (notifikasi) sampai tuntas
   sebagai uji wizard dengan debloat aktif.

## Alur F — Backup TWRP untuk dibagikan

1. Bersihkan donor: pull file pribadi sdcard ke PC, kosongkan DCIM/Download.
2. Di TWRP: Backup dengan seleksi partisi pada `README_RELEASE.md` rilis
   terkait (termasuk `Data` untuk snapshot turnkey, kecuali `Cache`).
3. Tarik folder backup ke PC dengan `adb pull`, verifikasi:
   `python3 scripts/verify_twrp_backup.py <folder-backup>`.
4. Sertakan panduan restore selektif: partisi identitas device
   (`persist`, `seccfg`, `nv*`, `protect*`, `proinfo`) **tidak** boleh
   di-restore ke device lain — hanya untuk device yang sama.

## Alur G — Flash firmware trim (super dinamis, via fastbootd)

Prasyarat: driver fastboot Windows terpasang (lihat Troubleshooting
baris Code 28) — tanpa itu `fastboot devices` selalu kosong dan LK
timeout balik ke sistem. Jalur terverifikasi 2026-12-12: **fastbootd
milik TWRP** (Advanced → Fastboot; `is-userspace: yes`), yang
mem-bypass jalur LK→fastboot yang bandel. Dari folder rilis trim
(`firmware/release-trim-<timestamp>/`, dibaca dari workdir via UNC —
tidak ada salinan di host Windows):

```text
fastboot devices                                   # serial harus muncul
fastboot flash super super.img                     # beberapa menit, jangan cabut USB
fastboot flash vbmeta_system vbmeta_system.img
fastboot flash boot boot.img                       # stock; root Magisk hilang by design
fastboot flash vbmeta vbmeta.img
fastboot reboot
```

Boot pertama lebih lama (optimasi aplikasi). Rollback: restore
selektif donor dari TWRP (`backup/twrp-donor-20261211/`, lihat
`README_BACKUP.md` di sana) atau flash ulang super/vbmeta/boot stock;
BROM hanya untuk darurat. Detail peringatan: README di folder rilis trim.

## Troubleshooting (gejala → penyebab → perbaikan, semua terverifikasi)

| Gejala | Penyebab | Perbaikan |
| :--- | :--- | :--- |
| Nama MTP di Explorer masih model lama (`RMX2185`) | Cache node PnP/WPD Windows per VID/PID/serial | Jalankan `scripts/remove_wpd_node.ps1` (admin), cabut-colok; nama digenerasi ulang dari device |
| Device tampil Code 10 (WPD gagal start) | Driver WPD macet setelah siklus remove/scan atau sesi MTP macet | Cabut-colok, toggle MTP di menu Mount TWRP, atau reboot recovery |
| `fastboot devices` kosong; `adb reboot bootloader` cuma muncul teks orange sesaat lalu boot sistem lagi | Driver antarmuka fastboot belum terpasang di Windows (Device Manager: **Code 28**, `CM_PROB_FAILED_INSTALL`, `VID_18D1&PID_4EE0`) — LK/fastbootd timeout karena handshake USB gagal; mode ADB tetap bisa karena driver ADB-nya terpasang | Pasang Google USB Driver dari `tools/google-usb-driver/` (README di sana): `pnputil /add-driver` (elevated) + `Update-PnpDevice`; staging instalasi di `%TEMP%` lalu dihapus, artefak proyek tetap hanya di workdir |
| Wizard macet di *Getting your phone ready…* | Aplikasi restore (`GoogleRestore`) ter-masking → SetupWizard crash-loop `ChooseRestoreTokenWrapper` | Cabut `GoogleRestore`+`OobConfig` dari masking (sudah menjadi guardrail permanen modul) |
| Layar *Verify your device / Find this name…* | Pairing D2D Google menunggu device sumber yang memang tidak ada | *Having trouble?* → *Can't complete these steps* → Skip sign-in |
| `twrp install <zip>` ERROR: 1 "Please install Magisk v18.0+!" | `/data/adb/magisk/util_functions.sh` belum ada (Magisk app belum pernah dibuka pasca-wipe) | Buka aplikasi Magisk sekali lalu ulangi (Alur D) |
| `adb.exe: no devices` / `unauthorized` mendadak | Kabel USB kendor/putus, atau kunci RSA adb terwipe oleh factory reset | Dudukkan ulang kabel (port langsung, tanpa hub); tap Allow pada dialog RSA di device |
| Interop WSL→PowerShell gagal `UtilAcceptVsock ... 110` | Kanal interop WSL macet sesaat (sering saat prompt UAC secure-desktop) | Retry (biasanya pulih sendiri); bila menetap: tutup shell WSL, dari Windows `wsl --shutdown`, buka lagi terminalnya |
| Perintah shell kompleks rusak dari PowerShell inline | Layer quoting zsh→PowerShell→sh (variabel `$x`, pipe `\|`, kutip) | Selalu lewat file `.ps1` / script device yang di-push, jangan inline berlapis |
| `Failed to mount '/metadata'` di log TWRP | `by-name/metadata` memang bukan filesystem di platform ini | Normal — metadata asli ada di `md_udc` (sudah benar di konfigurasi final); abaikan |
| Log penuh "not found" nearme/romupdate/OpenID | Komponen sistem mencari paket telemetri yang di-masking debloat | Jinak dan disengaja; jangan mengaktifkan lagi paketnya hanya demi log (detail: README modul debloat, Known Harmless Log Noise) |

## Alur H — Build offline firmware trim & patch DEX/XML (`release-trim-*`)

```bash
# Pastikan SRC_SUPER menunjuk ke super.emmc.win TWRP donor (jika berada di luar backup/)
SRC_SUPER=/path/ke/super.emmc.win bash scripts/build_trimmed_firmware.sh
```

Pipeline rootless (`dev`) melakukan `lpunpack`, trim 108 target via `debugfs`, patch bytecode 5 framework JAR via `scripts/patch_framework_dex.py`, salin XML OEM & `/system/etc/hosts` dengan label `security.selinux` utuh (`ea_get`/`ea_set`), netralisasi `/vendor/bin/install-recovery.sh` + tuning ZRAM/`schedutil`/DuraSpeed, regenerasi hashtree & resign `vbmeta*` dengan testkey, `img2simg` + `lpmake`, lalu verifikasi offline (`e2fsck -fn`, `avbtool`, `sha256sum`).

## Tentang git di repo ini

Root workspace adalah repo git tunggal (`twrp/device-tree/RMX2180` ter-track langsung tanpa gitlink nested). Artefak biner besar, raw log dumps, dan backup privat sudah diatur `.gitignore` (`*.img`, `*.zip`, `*.ab`, `firmware/`, `backup/`, `tools/magisk/*.apk`, `logs/**/raw/`, `logs/**/device-test/`): yang ter-commit adalah **sumber + dokumen + hash**, sedangkan file biner rilisnya didistribusikan via GitHub Releases / SourceForge. Verifikasi integritasnya tetap lewat `SHA256SUMS.txt`/`ZIPS.sha256` di folder rilis.
