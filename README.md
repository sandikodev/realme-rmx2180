<p align="center">
  <img src="assets/banner.png" alt="RMX2180 Firmware & Performance Lab" width="100%"/>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Device-Realme%20C15%20(RMX2180)-FFD000?style=for-the-badge&logo=android&logoColor=000000" alt="Device"/>
  <img src="https://img.shields.io/badge/SoC-MediaTek%20MT6765G-00D4FF?style=for-the-badge&logo=mediatek&logoColor=000000" alt="SoC"/>
  <img src="https://img.shields.io/badge/Firmware-RMX2180__11__C.13%20(Android%2011)-161B22?style=for-the-badge&labelColor=1F6FEB" alt="Firmware"/>
  <img src="https://img.shields.io/badge/dm--verity-Enforcing-3FB950?style=for-the-badge" alt="dm-verity"/>
  <img src="https://img.shields.io/badge/SELinux-Enforcing-3FB950?style=for-the-badge" alt="SELinux"/>
  <img src="https://img.shields.io/badge/Root-Zero%20Root%20Option-A371F7?style=for-the-badge" alt="Zero Root"/>
</p>

<h1 align="center">Realme C15 (<code>RMX2180</code>) — Stock-Derived Firmware &amp; Performance Lab</h1>

<p align="center">
  Dokumentasi teknik lapangan, skrip rekayasa partisi offline, patching bytecode DEX root-cause, image TWRP teruji, dan modul Magisk untuk <strong>Realme C15 MediaTek (<code>RMX2180</code> / <code>RMX2180T2</code>)</strong> build <strong><code>RMX2180_11_C.13</code></strong> (Android 11 / Realme UI 2.0).
</p>

> [!CAUTION]
> **Khusus untuk Realme C15 MediaTek (`RMX2180`) build `RMX2180_11_C.13`.**
> **Jangan** digunakan pada varian Snapdragon (`RMX2195`), jangan dipakai di firmware `A.85` (Android 10), dan **jangan pernah me-relock bootloader** selama `boot` / `recovery` / `vbmeta` dalam keadaan termodifikasi.

---

<p align="center">
  <img src="assets/rmx2180-showcase.gif" alt="RMX2180 Stock-Derived Pipeline Showcase" width="88%"/>
</p>

---

## Ringkasan Proyek & Maskot Lab

<table>
  <tr>
    <td width="160" align="center">
      <img src="assets/logo.png" alt="RMX2180 Lab Logo" width="128"/><br/><br/>
      <img src="assets/mascot.png" alt="RMX2180 Cyber-Gecko Mascot" width="140"/>
    </td>
    <td valign="top">
      <p>
        Proyek ini memfokuskan <strong>Stock-Derived Performance Engineering</strong> — bukan sekadar menghapus APK membabi buta dan bukan menekan error log, melainkan membedah langsung interaksi framework ColorOS/Realme UI, rantai AVB 2.0, memori ZRAM 4 GB, dan perilaku kernel MT6765G secara terukur.
      </p>
      <ul>
        <li><strong>Dua Jalur Bersih:</strong> Pilih <em>Rootless Permanent Trim</em> (tanpa Magisk, <code>dm-verity enforcing</code>, <code>SELinux enforcing</code>, TWRP persisten native) atau jalur <em>Systemless Magisk Modules</em>.</li>
        <li><strong>Perbaikan Akar Masalah (Root-Cause, Bukan Suppress):</strong> Patch bytecode Dalvik pada 6 framework JAR sistem (ANR boot <code>CalendarProvider</code>, <code>WindowManager</code> null-window WTF, <code>OplusWifiAssistantStateTraker</code> WTF, <code>DeepThinker</code> &amp; <code>OplusStatistics</code> loop/binder miss) + konfigurasi XML OEM.</li>
        <li><strong>Perlindungan Kritis Tetap Utuh:</strong> Telepon/RIL, kamera, sensor, biometrik, GMS/Play Store, WhatsApp OOBE stub, notifikasi push, serta rantai rollback BROM + stock C.13 terdokumentasi penuh.</li>
      </ul>
    </td>
  </tr>
</table>

---

## Arsitektur Sistem & Alur Kerja

<p align="center">
  <img src="assets/architecture-diagram.png" alt="RMX2180 Stock-Derived Firmware & AVB Architecture" width="100%"/>
</p>

```mermaid
flowchart LR
    A["Stock OFP / Donor super<br/>(RMX2180_11_C.13)"] --> B{"Pilih Jalur Mod"}
    B -->|"Jalur 1: Rootless Trim (Utama)"| C["Offline Super Builder<br/>108 Trim + 6 JAR DEX Patch + XML + hosts"]
    C --> D["AVB Testkey Resign<br/>vbmeta + vbmeta_system + vbmeta_vendor"]
    D --> E["Flash via TWRP fastbootd<br/>Zero Root • dm-verity Enforcing • TWRP Native"]

    B -->|"Jalur 2: Systemless Root"| F["Flash Stock C.13 + Magisk<br/>+ 3 Modul (debloat / adblock / keep_twrp)"]
    E --> G["Audit Logcat, Tombstone & Perf<br/>docs/research/rmx2180-perf-engineering/"]
    F --> G
    G -->|"Rollback Kapan Pun"| H["BROM mtkclient / Stock C.13 Full Set"]
```

---

## Profil Perangkat Terinspeksi

| Parameter | Nilai Terobservasi |
| :--- | :--- |
| **Model / Codename** | `RMX2180` / `RMX2180T2` (unified tree: `RMX2185`) |
| **SoC / CPU** | MediaTek `MT6765G` / Helio G35 (`8x Cortex-A53`, `HW code: 0x766`) |
| **GPU / Display** | PowerVR Rogue `GE8320` • `720 × 1600` (`320 dpi`) |
| **RAM & ZRAM** | `3.71 GiB` RAM fisik (`4 GB` class) • `2.50 GiB` ZRAM swap aktif |
| **OS / Build** | Android 11 / Realme UI 2.0 (`RMX2180_11.C.13_1130_202207051337`) |
| **Kernel & ABI** | Linux `4.19.127+` • `arm64-v8a` (`ro.treble.enabled=true`, VNDK `30`) |
| **Skema Partisi** | A-only Dynamic Partitions (`super` `7.32 GB` berisi `13` partisi logis) |
| **Enkripsi & Keamanan** | FBE (`aes-256-xts:v1`, `inlinecrypt`), `SELinux Enforcing`, `dm-verity Enforcing` |
| **Bootloader & TWRP** | Unlocked (`orange`, `flash.locked=0`) • `TWRP-3.6.0_11-RMX2180-20261211-1005` |

---

## Peta Rekayasa Firmware Trim (`release-trim-20261212-2340`)

1. **Userspace Trim Terkontrol (`108 target`)** — Memangkas bloatware & layanan telemetri/log OEM di `system`, `product`, `my_preload`, `my_stock`, `my_region`, `my_heytap`, dan `my_product` dengan guardrail eksplisit menjaga stub WhatsApp (`/my_preload/del-app/whatsapp`) & Google Restore OOBE.
2. **Patching Bytecode DEX Offline ([patch_framework_dex.py](scripts/patch_framework_dex.py))** — Memperbaiki akar masalah pada `oplus-services.jar`, `services.jar`, `oppo-wifi-service.jar`, `coloros-internal-services.jar`, `oplus-service-jobscheduler.jar`, dan `oplus-telephony-common.jar` (tanpa menyentuh `BOOTCLASSPATH` maupun APK bertanda tangan platform OEM), disertai pembersihan stale `.odex`/`.vdex`/`.art` dan verifikasi struktur 100% (`7/7 DEX OK`).
3. **Konfigurasi XML OEM & Adblock Native** — Membekali `/system/etc/hosts` (`34` domain iklan/telemetri dengan label `security.selinux` identik donor), menghentikan fallback bug `OplusAtlasFeedbackManager` melalui `/my_product/etc/Multimedia_Feedback_List.xml` (`83` event nonaktif), menghapus flag iklan/Branch launcher region `ID`, dan menonaktifkan default `AssistantScreen`.
4. **Tuning Vendor & TWRP Persisten Native** — Menonaktifkan penimpa recovery bawaan (`/vendor/bin/install-recovery.sh -> exit 0`), menyetel `swappiness=80` / `direct_swappiness=40`, mengganti governor invalid `schedplus` ke `schedutil`, memperluas `read_ahead_kb=128` (`dm-6..25`), dan mematikan MTK DuraSpeed redundan agar manajemen memori mengikuti HANS + PSI LMKD.

---

## Distribusi File: Git Repo vs Hosting Eksternal

Repository Git **sengaja menjaga ukuran tetap ringan (`~37 MB`)** hanya untuk skrip, dokumentasi, riset teknis, device tree, sumber modul, dan aset visual. Image biner raksasa & backup unit privat **tidak** di-push ke Git:

| Komponen | Lokasi | Hosting / Status | Keterangan |
| :--- | :--- | :--- | :--- |
| **Source, Skrip, Riset, Aset** | `scripts/`, `docs/`, `magisk/modules/`, `assets/` | **[GitHub (`sandikodev/realme-rmx2180`)](https://github.com/sandikodev/realme-rmx2180)** | Seluruh dokumentasi, patcher DEX, panduan, & aset grafis |
| **Paket Rilis Firmware Trim** (`~6.0 GB` sparse) | `firmware/release-trim-20261212-2340/` | **[SourceForge (`realme-rmx2180`)](https://sourceforge.net/projects/realme-rmx2180/files/01-Firmware/Trimmed-Rootless/)** | `super.img`, `vbmeta*.img`, `boot.img`, `SHA256SUMS.txt` |
| **Bundel TWRP Rilis** (`~137 MB`) | `twrp/release-20261211-1005/` | **[GitHub Releases](https://github.com/sandikodev/realme-rmx2180/releases) / [SourceForge `02-Recovery/`](https://sourceforge.net/projects/realme-rmx2180/files/02-Recovery/)** | `TWRP-3.6.0_11-RMX2180-20261211-1005-magiskboot.{img,zip}` |
| **OFP Stock C.13** (`6.5 GB`) | `firmware/stock-c13/` | **[SourceForge `01-Firmware/Stock-C13-OFP/`](https://sourceforge.net/projects/realme-rmx2180/files/01-Firmware/Stock-C13-OFP/)** | Arsip stock resmi + folder `images-rollback/` (hash: `docs/hashes/`) |
| **Mirror MediaFire** | — (cermin hosting eksternal) | **[MediaFire `RMX2180-SourceForge-Assets`](https://www.mediafire.com/folder/z1l3d1d6xvami/RMX2180-SourceForge-Assets)** | Cerminan arsip SourceForge di atas sebagai jalur unduhan alternatif; isi mengikuti struktur `01-Firmware`–`04-Tools-Windows` yang sama |
| **Backup Privat Per-Device** (`~22 GiB` mentah) | `backup/` *(eksternal / MediaFire CoC)* | **PRIVAT ([Kebijakan CoC](CONTRIBUTING.md#kebijakan-akses-artefak-sensitif--privat-coc-ketat))** | Dipindahkan ke arsip MediaFire privat (`nvram`/`seccfg`/IMEI); akses terbatas via email `androxoss@hotmail.com` |

### Struktur Mirror SourceForge ([`sourceforge.net/projects/realme-rmx2180`](https://sourceforge.net/projects/realme-rmx2180/files/))

Unduhan biner berukuran besar di SourceForge ditata **1:1** agar mudah dinavigasi pengguna maupun kontributor komunitas:

```text
SourceForge Files (akun sandikodev)
├── 01-Firmware/
│   ├── Trimmed-Rootless/release-trim-20261212-2340/   # super.img, vbmeta*.img, boot.img, SHA256SUMS.txt
│   └── Stock-C13-OFP/                                  # OFP Stock C.13 + folder images-rollback/
├── 02-Recovery/TWRP-3.6.0_11-RMX2180-20261211-1005/    # TWRP .img + .zip + SHA256SUMS.txt
├── 03-Magisk-Modules/                                  # Jalur systemless opsional (debloat, adblock, keep_twrp)
└── 04-Tools-Windows/                                   # Google USB Driver r13 (fix fastboot Code 28)
```

> **Jalur unduhan alternatif:** arsip biner yang sama juga dicerminkan ke MediaFire di folder **[`RMX2180-SourceForge-Assets`](https://www.mediafire.com/folder/z1l3d1d6xvami/RMX2180-SourceForge-Assets)** (akun “Sandiko dev”) bagi pengguna yang lebih mudah mengakses MediaFire daripada SourceForge. **Backup privat per-device** (partisi sensitif `nvram`/`seccfg`/IMEI) **tidak** ditautkan secara publik — aksesnya mengikuti Kebijakan CoC di [CONTRIBUTING.md](CONTRIBUTING.md#kebijakan-akses-artefak-sensitif--privat-coc-ketat) (permintaan via email).

*(Tersedia juga arsip komunitas `RMX2180` lain di SourceForge seperti [projects/rmx2180](https://sourceforge.net/projects/rmx2180/files/) oleh `zakelyk` sebagai referensi ekosistem komunitas Realme C15.)*

---

## Struktur Workspace

```text
realme-rmx2180/
├── README.md                  # Pintu masuk utama, profil perangkat, arsitektur & panduan
├── CONTRIBUTING.md            # Aturan kontribusi, standar root-cause & kelangsungan komunitas
├── STRUCTURE.md               # Peta struktur kanonis & aturan kebersihan workdir
├── Makefile                   # make modules | verify-release | clean-scratch
├── assets/                    # Logo, maskot PNG transparan, banner, diagram & GIF showcase
├── docs/
│   ├── WORKFLOW.md            # Runbook utama semua alur (BROM, TWRP, modul, flash trim)
│   ├── ROADMAP_AND_VISION.md  # Metodologi lintas-perangkat & riset Redox OS (JVM/ART)
│   ├── INDEX.md               # Indeks dokumen & artefak
│   ├── guides/                # Panduan teknis field-verified 01–06 + riset trim
│   ├── research/              # Laporan Performance Engineering (rmx2180-perf-engineering/)
│   ├── hashes/                # SHA256 resmi stock C.13 & TWRP referensi
│   └── archive/               # Arsip historis pra-unlock
├── magisk/
│   ├── modules/               # Sumber modul kanonis: keep_twrp, debloat_rmx2180, adblock_rmx2180
│   └── ZIPS.sha256            # Hash zip modul hasil builder deterministik
├── scripts/                   # builder trim, patch_framework_dex.py, flash_trim.ps1, verifikasi
├── twrp/                      # Device tree RMX2180, tools, & staging rilis TWRP
├── firmware/                  # [gitignored] OFP stock, ekstrak images, & output release-trim-*
└── backup/                    # [gitignored] mount lokal opsional; backup privat disimpan di MediaFire CoC
```

---

## Komunitas, Kolaborasi & Visi Jangka Panjang

- **Terbuka untuk Masukan & Pemeliharaan Bersama:** Proyek ini sangat terbuka terhadap saran, laporan uji, maupun kontributor yang ingin ikut merawat dan meneruskan pengembangannya kapan pun. Baca [CONTRIBUTING.md](CONTRIBUTING.md) atau buka diskusi di tab **Discussions / Issues**.
- **Metodologi Lintas-Perangkat:** Pola *forensics-first → reproducible baseline → bytecode/XML root-cause patch → AVB/SELinux preservation* dirancang sebagai template yang terus diterapkan oleh maintainer (`Sandikodev`) di berbagai perangkat Android lainnya.
- **Riset Jangka Panjang — Redox OS & Runtime Android (`JVM` / `ART`):** Selain rekayasa firmware berbasis Linux, maintainer juga sedang aktif meneliti porting **Redox OS** (microkernel berbasis Rust) ke berbagai perangkat keras termasuk eksplorasi `RMX2180` (`MT6765G`), serta dukungan jangka pendek–menengah untuk ekosistem toolchain dan runtime Android (`JVM` / `ART`) di atas Redox OS. Detail arsitektur dan status riset tercantum di **[docs/ROADMAP_AND_VISION.md](docs/ROADMAP_AND_VISION.md)**.

---

## Mulai Cepat (Baca Berurutan)

### Jalur Pengguna (Pemasangan & Troubleshooting)
1. **[docs/guides/06-realme-ui2-debloat-trim-community.md](docs/guides/06-realme-ui2-debloat-trim-community.md)** — **Panduan 10 langkah komunitas** memasang firmware trim permanen (`release-trim-20261212-2340`) via TWRP `fastbootd` (`flash_trim.ps1`).
2. **[docs/guides/01-brom-backup-and-recovery.md](docs/guides/01-brom-backup-and-recovery.md)** — Backup BROM `mtkclient`, bypass `fastboot_unlock_verify fail`, trik tombol recovery 2-tahap `RMX2180`, dan troubleshooting USB Code 43.
3. **[docs/guides/02-permanent-twrp-and-root-tradeoffs.md](docs/guides/02-permanent-twrp-and-root-tradeoffs.md)** — Proteksi TWRP permanen (`keep_twrp`), konsep *systemless* Magisk, serta tradeoff Root vs Unroot vs Custom ROM.
4. **[docs/guides/03-systemless-debloat-and-custom-rom-roadmap.md](docs/guides/03-systemless-debloat-and-custom-rom-roadmap.md)** — Peta 13 partisi logis `super`, daftar paket debloat aman `RMX2180_11_C.13`, dan roadmap Custom ROM/GSI.
5. **[docs/guides/05-blindspots-and-troubleshooting.md](docs/guides/05-blindspots-and-troubleshooting.md)** — Audit *blindspot* teknis dan akar penyelesaiannya per fase.

### Jalur Kontributor, Runbook & Riset Engineering
6. **[docs/WORKFLOW.md](docs/WORKFLOW.md)** — **Runbook operator utama** (BROM, repack TWRP, modul Magisk, build & flash trim).
7. **[docs/guides/04-journey-c13-brom-to-modules.md](docs/guides/04-journey-c13-brom-to-modules.md)** — Kronologi lengkap: In-Depth Test buntu di C.13 → BROM unlock → porting TWRP → modul → firmware trim → doktrin WSL-lab / Windows-tangan.
8. **[docs/guides/BACKUP_INVENTORY_AND_RESTORE.md](docs/guides/BACKUP_INVENTORY_AND_RESTORE.md)** — Inventaris, hash (`48/48` BROM, `341/341`), & panduan restore backup privat (MediaFire CoC).
9. **[docs/research/rmx2180-perf-engineering/](docs/research/rmx2180-perf-engineering/)** — Laporan riset engineering terstruktur (Device Profile, ZRAM/Memory, Crash/ANR Register, Kernel Tuning Matrix).
10. **[logs/post-flash-2340-audit/AUDIT.md](logs/post-flash-2340-audit/AUDIT.md)** — Audit logcat/dropbox live pasca-flash `release-trim-20261212-2340` (`0 FATAL`, `0 ANR`, `0 WTF`).
11. **[docs/INDEX.md](docs/INDEX.md)** — Indeks lengkap seluruh file, skrip, hash referensi, dan log sesi.

---

<p align="center">
  <img src="assets/mascot.png" alt="RMX2180 Mascot Footer" width="92"/><br/>
  <sub>Maintained openly with reproducible verification by <a href="https://github.com/sandikodev">Sandikodev</a> • Community PRs &amp; Discussions Welcome</sub>
</p>
