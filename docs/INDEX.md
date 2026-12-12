# RMX2180 / RMX2185 Unified (MT6765) — Repo Index

Indeks terpadu untuk seluruh dokumentasi, modul Magisk, skrip, hash referensi, dan log bukti kerja pada **Realme C15 `RMX2180` (`RMX2180_11_C.13`)**.

## Panduan Utama (`docs/`)
- `README.md`, `CONTRIBUTING.md`, `STRUCTURE.md` — Pintu masuk, kebijakan kontribusi/CoC privat, dan peta struktur kanonis repositori.
- `docs/WORKFLOW.md` — **Runbook lengkap**: peta repo, semua alur kerja terverifikasi (BROM, repack, flash, modul, offline DEX/XML trim, reproduksi factory reset) + tabel troubleshooting. Mulai dari sini untuk pekerjaan baru.
- `docs/ROADMAP_AND_VISION.md` — Metodologi lintas-perangkat dan rencana riset jangka panjang (Redox OS / runtime JVM & ART).
- `docs/research/rmx2180-perf-engineering/` — Laporan riset Performance Engineering (`DEVICE_PROFILE.md`, `MEMORY_ZRAM_ANALYSIS.md`, `CRASH_ANR_REGISTER.md`, `KERNEL_TUNING_MATRIX.md`, `OPTIMIZED_RELEASE_PLAN.md`, `CHANGELOG.md`, dll.).
- `docs/guides/TRIMMED_FIRMWARE_RESEARCH.md` — Riset firmware trim permanen (repack super + resign vbmeta/dm-verity) untuk varian clean tanpa Magisk: inventaris backup, struktur AVB device, dan rencana bedah offline.
- `docs/guides/01-brom-backup-and-recovery.md` — Alur BROM `mtkclient`, perilaku `fastboot_unlock_verify fail`, trik tombol recovery 2-tahap, struktur `para.bin`, dan troubleshooting.
- `docs/guides/02-permanent-twrp-and-root-tradeoffs.md` — Analisis `vendor_flash_recovery.rc`, modul `keep_twrp`, alasan Magisk (*systemless*), serta tradeoff Root vs Unroot vs Custom ROM.
- `docs/guides/03-systemless-debloat-and-custom-rom-roadmap.md` — Peta 13 partisi logis `super`, inventaris paket debloat aman `RMX2180_11_C.13`, dan roadmap Custom ROM `RMX2185` unified.
- `docs/guides/04-journey-c13-brom-to-modules.md` — Artikel perjalanan lengkap: In-Depth Test buntu di C.13 → BROM unlock → porting TWRP RMX2185→RMX2180 → modul Magisk → firmware trim → misteri fastboot dua lapisan (lock state vs Code 28 driver) → doktrin Windows-tangan/WSL-lab dan roadmap eksplorasi.
- `docs/guides/05-blindspots-and-troubleshooting.md` — Bedah blindspot per fase (unlock/fastboot, BROM, porting TWRP, modul, firmware trim, lingkungan Windows↔WSL, proses): gejala, kenapa terlewat, penyelesaian terbukti, alternatif, dan rekomendasi permanen — termasuk penanda klaim lama yang tersupersede (mis. mbanking guide 02).
- `docs/guides/06-realme-ui2-debloat-trim-community.md` — **Panduan komunitas 10 langkah**: “Realme UI 2.0 Stock Debloat Peformant Ngacir Stable untuk C15 RMX2180” — prasyarat (model/build persis, UBL wajib, backup BROM, driver), daftar unduhan + hash, tiga rute memasang TWRP (termasuk BROM), flash lima partisi via fastbootd TWRP, verifikasi akhir, troubleshooting, dan rollback. Salinannya ikut di folder rilis trim sebagai `COMMUNITY_INSTALL.md`.
- `docs/guides/BACKUP_INVENTORY_AND_RESTORE.md` — Inventaris backup terverifikasi (`sdcard` SHA256 341/341 OK, `brom` SHA256 48/48 OK) & panduan restore.
- `docs/guides/SOURCES.md` — Referensi sumber firmware, tool, dan repo komunitas.
- `docs/guides/TWRP_PORTING_CHECKLIST_RMX2185_TO_RMX2180.md` — Checklist porting TWRP dari basis `RMX2185` ke `RMX2180`.

## Modul Magisk (`magisk/modules/`)
- `magisk/*.zip` — Paket modul terverifikasi (`debloat_rmx2180-20261211.zip`, `adblock_rmx2180-20261211.zip`, `keep_twrp-20261211.zip` + `.sha256` per file, rekap di `magisk/ZIPS.sha256`).
- `magisk/modules/keep_twrp/` — Overlay `/vendor/bin/install-recovery.sh` dengan `exit 0` agar TWRP tidak tertimpa saat boot Stock ROM.
- `magisk/modules/debloat_rmx2180/` — Template *systemless debloat* berbasis `mount -o bind` di `post-fs-data.sh` untuk `/my_preload`, `/my_stock`, dan `/my_heytap`.
- `magisk/modules/adblock_rmx2180/` — Pemblokiran iklan/telemetri systemless (hosts blocklist + firewall per-UID launcher/PhoneManager).

## Skrip Utilitas (`scripts/`)
- `scripts/build_trimmed_firmware.sh` — Builder offline firmware trim C.13 (`lpunpack` → `debugfs` trim/hosts/vendor tuning → `patch_framework_dex.py` → hashtree/AVB resign → sparse `lpmake`).
- `scripts/patch_framework_dex.py` — Patcher bytecode DEX deterministik untuk 5 non-bootclasspath framework JAR (`CAR-01..05`, `CAR-13`, `OplusStatistics`).
- `scripts/flash_trim.ps1` — Skrip flash aman via TWRP `fastbootd` (verifikasi SHA256 + `product`/`is-userspace`/`unlocked` + abort-on-fail).
- `scripts/build_module_zips.py` — Builder zip deterministik untuk 3 modul Magisk + `ZIPS.sha256` (dipanggil lewat `make modules`).
- `scripts/extract_c13_boot_vbmeta.sh` — Ekstraksi offline aman `boot.img` & `vbmeta*.img` dari OFP `RMX2180_11_C.13`.
- `scripts/repack_twrp_magiskboot.sh` — Repack TWRP RMX2180 dari image orig RMX2185 UI2 via magiskboot (output bertimestamp, terverifikasi kernel/dtb/dtbo byte-identical).
- `scripts/verify_release.sh` — Verifikasi integritas rilis TWRP & sintaks skrip (`make verify-release`).
- `scripts/verify_modules.sh` — Cek on-device pasca-install modul Magisk.
- `scripts/verify_twrp_backup.py` — Verifikasi integritas SHA256 seluruh file `.sha2` pada backup TWRP.
- `scripts/install_keep_twrp_from_twrp.ps1` — Push/install modul `keep_twrp` via ADB saat berada di mode TWRP.
- `scripts/remove_wpd_node.ps1` — Hapus node cache PnP/WPD lama di Windows agar nama MTP diperbarui ke `RMX2180`.
- `scripts/backup_brom.ps1` — Skrip backup partisi BROM via `C:\Android\Tools\mtkclient`.

## Hash & Image Referensi (`docs/hashes/`, `firmware/`, `twrp/`, `magisk/`)
- `docs/hashes/C13_IMAGE_SHA256SUMS.txt` — Hash resmi image stock `RMX2180_11_C.13` (`boot`, `recovery`, `vbmeta`, `vbmeta_system`, `vbmeta_vendor`).
- `docs/hashes/TWRP_IMAGE_SHA256SUMS.txt` — Hash image TWRP referensi `RMX2185`.
- `firmware/extracted/c13/images/` — Hasil ekstraksi resmi `RMX2180_11_C.13`.
- `magisk/*.img` — Symlink ke `boot.img`, `recovery.img`, dan `vbmeta.img` stock C.13 (jangan pernah gunakan image A.85).
- `twrp/images/` — Image TWRP `RMX2185` (`UI2` yang teruji; `nocrypt` hanya dirujuk hash-nya di `docs/hashes/`, file-nya tidak tersedia di repo).
- `twrp/release-20261211-1005/` — **Rilis TWRP RMX2180 terverifikasi** (img + zip + SHA256SUMS + README_RELEASE + script repack).
- `logs/twrp-verify-2026-12-11/REPORT.md` — Laporan verifikasi dan kronologi build/flash TWRP + trim awal.
- `logs/flash-trim-20261212/` — Audit test-flash OOBE (`AUDIT.md`) & diagnosis iklan drawer (`DRAWER-AD-DIAGNOSIS.md`).
- `logs/deep-audit-trimmed-20261212/AUDIT.md` & `logs/post-flash-2340-audit/AUDIT.md` — Audit sistem mendalam & audit final `release-trim-20261212-2340`.

## Log & Arsip Historis (`logs/`, `docs/archive/`)
- `logs/SESSION_LOG_ses_daa80be83.md` — Log penuh tanpa skip sesi OpenCode `ses_daa80be83ffeA16mGItOZWnWyP` (560 messages / 813 parts).
- `logs/brom_backup.log` — Log lengkap proses dump BROM dari Windows.
- `docs/archive/` — Dokumen historis fase pra-unlock (`README_PRE_UNLOCK.md`, `PLAN_PRE_UNLOCK.md`, `NEXT_SAFE_STEPS_PRE_UNLOCK.md`, `PLAYBOOK_README.md`).

## Aturan Keamanan
- Jangan melakukan aksi destruktif di device tanpa konfirmasi eksplisit.
- Selalu simpan minimal 2 salinan backup BROM (`nvram`, `nvdata`, `proinfo`, `protect1`, `protect2`, `persist`, `seccfg`, dll.).
- Jangan pernah me-relock bootloader selama `boot`/`recovery`/`vbmeta` masih termodifikasi, dan jangan sentuh `preloader`.
