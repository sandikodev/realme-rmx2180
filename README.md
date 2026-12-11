# Realme C15 (`RMX2180`) — Field-Verified Modding, Recovery & ROM Workspace

Dokumentasi teknis, modul Magisk, skrip verifikasi, dan artefak inspeksi perangkat nyata **Realme C15 MediaTek (`RMX2180` / `RMX2180T2`)**, build **`RMX2180_11_C.13`** (Android 11 / Realme UI 2.0).

> **Peringatan Model:** Khusus untuk **Realme C15 MediaTek (`RMX2180`)**. **Jangan** gunakan untuk varian Snapdragon (`RMX2195`), dan **jangan** flash image hasil patch `A.85` ke build `C.13`.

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
| **Bootloader** | Unlocked (`flash.locked=0`, orange state) via BROM `mtkclient` |
| **TWRP Teruji** | Rilis timestamp `TWRP-3.6.0_11-RMX2180-20261211-1005-magiskboot.img` (SHA256 `91a4dd77…a4e7`, folder `twrp/release-20261211-1005/`); repack magiskboot terverifikasi dari image UI2 di bawah, bukan build source penuh |
| **Magisk Teruji** | `Magisk-v25.1` (installer via TWRP) + App `30.6` |

---

## Struktur Workspace

```text
/home/dev/realme-rmx2180/     # SATU rumah untuk semua artefak proyek (tidak ada di host Windows)
├── README.md                  # Pintu masuk utama (dokumen ini)
├── STRUCTURE.md               # Peta struktur kanonis & aturan kebersihan workspace
├── docs/
│   ├── INDEX.md               # Indeks lengkap seluruh dokumen & artefak
│   ├── WORKFLOW.md            # Runbook utama
│   ├── guides/                # Panduan teknis field-verified & inventaris backup
│   ├── hashes/                # SHA256 resmi stock C.13 & TWRP referensi
│   └── archive/               # Dokumen historis fase pra-unlock (untuk arsip)
├── logs/                      # Laporan audit, logcat bukti, kronologi sesi
├── magisk/
│   ├── modules/               # Sumber modul kanonis: keep_twrp, debloat, adblock
│   └── ZIPS.sha256            # Hash zip modul hasil builder deterministik
├── scripts/                   # Satu-satunya rumah skrip kanonis (build, verifikasi, BROM)
├── tools/                     # Tool vendored (avb, mtkclient, android-lp + cache sumbernya, APK Magisk)
├── twrp/                      # Device tree, image donor repack, dan folder rilis komunitas
├── firmware/                  # ZIP OFP sumber, extract secukupnya untuk script, rilis firmware trim
└── backup/                    # Semua payload backup privat (BROM + TWRP donor, gitignored)
```

Peta lengkap, aturan anti-zombie-file, dan daftar yang sengaja
ganda demi bundle distribusi: **[STRUCTURE.md](STRUCTURE.md)**.

---

## Mulai Cepat (Baca Berurutan)

1. **[docs/guides/01-brom-backup-and-recovery.md](docs/guides/01-brom-backup-and-recovery.md)** — Backup BROM & TWRP, bypass `fastboot_unlock_verify fail`, trik tombol recovery 2-tahap `RMX2180`, dan troubleshooting USB Code 43.
2. **[docs/guides/02-permanent-twrp-and-root-tradeoffs.md](docs/guides/02-permanent-twrp-and-root-tradeoffs.md)** — Proteksi TWRP permanen (`keep_twrp`), konsep *systemless* Magisk, serta tradeoff Root vs Unroot vs Custom ROM bagi pengguna awam.
3. **[docs/guides/03-systemless-debloat-and-custom-rom-roadmap.md](docs/guides/03-systemless-debloat-and-custom-rom-roadmap.md)** — Peta 13 partisi logis `super`, daftar paket debloat aman `RMX2180_11_C.13`, dan roadmap Custom ROM/GSI.
4. **[docs/guides/BACKUP_INVENTORY_AND_RESTORE.md](docs/guides/BACKUP_INVENTORY_AND_RESTORE.md)** — Inventaris & verifikasi SHA256 backup BROM (`48/48 OK`) dan sdcard (`341/341 OK`).
5. **[docs/INDEX.md](docs/INDEX.md)** — Daftar lengkap seluruh file, hash, skrip, dan arsip log sesi.
6. **[docs/guides/04-journey-c13-brom-to-modules.md](docs/guides/04-journey-c13-brom-to-modules.md)** — Kisah lengkap perjalanan ini sebagai artikel: dari In-Depth Test yang buntu di C.13, penyelamatan via BROM, porting TWRP, kelahiran modul, firmware trim, sampai misteri fastboot dua lapisan yang akhirnya pecah.
7. **[docs/guides/06-realme-ui2-debloat-trim-community.md](docs/guides/06-realme-ui2-debloat-trim-community.md)** — Panduan komunitas 10 langkah memakai firmware trim (prasyarat, unduhan, rute TWRP/BROM, flash, verifikasi, rollback): “Realme UI 2.0 Stock Debloat Peformant Ngacir Stable untuk C15 RMX2180”.
