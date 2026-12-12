# Struktur Repo — Peta Kanonis (diperbarui 2026-12-13)

**Prinsip tunggal: seluruh sumber, skrip, dokumentasi, dan log ringkas tinggal di `~/realme-rmx2180`, sedangkan biner besar publik di-mirror ke SourceForge dan backup sensitif per-unit dipindahkan ke arsip privat MediaFire.**
Host Windows (`C:\Android\Tools\mtkclient`, Google USB Driver, dan SDK `platform-tools`) hanya *menjalankan* tool host — skrip kanonis di `scripts/` membaca/menulis via UNC. Payload mentah di `backup/` dan raw dumps berukuran MB tidak disimpan di Git maupun workdir publik demi privasi IMEI/perangkat (lihat `CONTRIBUTING.md`).

## Pohon (kanonis)

```text
~/realme-rmx2180/
├── README.md                  # pintu masuk + profil device + tautan GitHub/SourceForge
├── CONTRIBUTING.md            # aturan kontribusi, standar root-cause & CoC backup privat
├── STRUCTURE.md               # dokumen ini (peta struktur)
├── Makefile                   # make modules | verify-release | clean-scratch
├── .github/ISSUE_TEMPLATE/    # template bug report & community feedback
├── assets/                    # logo, maskot PNG transparan, banner, diagram & showcase GIF
├── docs/
│   ├── WORKFLOW.md            # runbook utama (alur A–H)
│   ├── ROADMAP_AND_VISION.md  # metodologi lintas-perangkat & riset Redox OS (JVM/ART)
│   ├── INDEX.md               # indeks dokumen & artefak
│   ├── guides/                # panduan teknis per topik (01–06 + riset trim + inventaris backup)
│   ├── research/rmx2180-perf-engineering/  # 14 dokumen riset & matriks baseline perf engineering
│   ├── hashes/                # SHA256 resmi stock C.13 & TWRP referensi
│   └── archive/               # arsip historis pra-unlock
├── scripts/                   # SATU-SATUNYA rumah skrip kanonis (.sh/.ps1/.py, incl. patch_framework_dex.py)
├── magisk/
│   ├── modules/<id>/          # sumber modul (keep_twrp, debloat_rmx2180, adblock_rmx2180) — kanonis
│   ├── *.zip, *.zip.sha256    # output builder (gitignored, dibangun ulang: make modules)
│   └── ZIPS.sha256            # hash kanonis zip modul (tertrack)
├── twrp/
│   ├── device-tree/RMX2180/   # source device tree (tracked di root git; RMX2185-base gitignored)
│   ├── images/                # image donor asli UI2 untuk repack (input kanonis, gitignored *.img)
│   ├── tools/                 # biner magiskboot x86_64
│   └── release-20261211-1005/ # bundle rilis TWRP (folder staging zip distribusi)
│       └── modules/           # salinan zip modul di dalam bundle (disengaja, lihat bawah)
├── firmware/                  # [gitignored] staging biner lokal (stock-c13/, extracted/, release-trim-*/)
├── tools/
│   ├── android-lp/            # biner lpmake/lpunpack/lpdump/simg2img (gitignored) + README.txt provenance
│   │   └── src/               # cache tarball sumber (android-tools 37.0.1 + fmt 11.2.0) untuk rebuild offline
│   ├── avb/                   # clone platform/external/avb (gitignored)
│   ├── magisk/                # APK Magisk kanonis v31.1 (+ README hash)
│   ├── google-usb-driver/     # paket driver fastboot Windows (zip gitignored + README)
│   ├── mtkclient/             # clone mtkclient (gitignored)
│   └── oppo_decrypt/          # clone oppo_decrypt (gitignored)
├── backup/                    # [gitignored, kosong] mount opsional lokal; backup privat dipindah ke MediaFire CoC
└── logs/
    ├── twrp-verify-2026-12-11/REPORT.md    # kronologi utama & bukti verifikasi TWRP/trim awal
    ├── flash-trim-20261212/                # AUDIT.md + DRAWER-AD-DIAGNOSIS.md (raw probe/logcat gitignored)
    ├── deep-audit-trimmed-20261212/AUDIT.md
    ├── post-flash-2340-audit/AUDIT.md      # audit final live pasca-flash release-trim-20261212-2340
    └── SESSION_LOG_ses_daa80be83.md        # arsip transkrip sesi OpenCode awal (~1.2 MB, historis)
```

`firmware/build-trim/` sengaja **tidak ada** di keadaan bersih: itu
scratch sekali-jalan milik `scripts/build_trimmed_firmware.sh`, dibuat
script saat build dan bisa dihapus kapan pun (`make clean-scratch`).

## Yang sengaja "ganda" (bukan redundansi tak sengaja)

- **Salinan modul di dalam bundle TWRP** (`twrp/release-…/modules/`,
  `verify_modules.sh` di folder rilis): bundle harus bisa dipakai
  berdiri sendiri dari zip distribusi. Sumber kanonisnya tetap
  `magisk/modules/` + `scripts/`; bila sumber berubah, rebuild zip
  modul lalu salin ke folder rilis dan rebuild bundle zip
  (urutan lengkap di `docs/WORKFLOW.md`), verifikasi dengan
  `make verify-release`.
- **ZIP OFP vs hasil extract**: ZIP di `firmware/stock-c13/` adalah
  arsip sumber; `extracted/` hanya input kecil yang dipakai script
  (shard super/userdata/cache raksasa *tidak* disimpan lagi —
  extract ulang dari ZIP bila perlu).
- **Backup 9 Des vs 11 Des (eksternal / MediaFire CoC)**: state berbeda (stock pra-Magisk vs donor pasca-reset era Magisk); keduanya dipindahkan dari `backup/` ke brankas terkompresi `.7z` privat sesuai kebijakan CoC `CONTRIBUTING.md`.
- **Payload besar (firmware, backup, image, raw logcats/probes, zip)** bersifat **gitignored** — git hanya menyimpan sumber, dokumen ringkas, skrip, aset grafis, dan file hash kecil (catatan: `twrp/device-tree/RMX2180/` memuat blob prebuilt kernel & `mcRegistry` bawaan device tree). `.agent-bridge/` adalah state tooling agen (gitignored), bukan isi proyek.

## Dibersihkan pada restrukturisasi 2026-12-12

- Semua salinan di host Windows dihapus setelah versi repo
  terverifikasi hash: folder `Backup-RMX2180-20261209` & `-20261211`
  di `C:\Users\VIVOBOOK PRO\`, belasan skrip probe `.ps1` liar di home
  root Windows, dan salinan di `C:\Android\Sdk\platform-tools\`.
  Pengecualian yang disengaja: *instalasi tool* `mtkclient` (venv) dan
  platform-tools memang program host Windows — bukan penyimpanan artefak.
- Scratch dihapus: `firmware/build-trim/` (±34GB: salinan super,
  unpack ganda, super_sparse/super_raw manual), `twrp/out/` (img
  final duplikat + arsip build lama), shard `super.*` + `userdata` +
  `cache` + `oppo_custom_*` di extracted (±11GB, regenerable dari ZIP),
  `scripts/__pycache__/`, folder kosong `tools/platform-tools/`, repo
  `.git` di dalam vendored `tools/mtkclient` & `tools/avb` (±32MB),
  direktori build luar-repo `~/android-tools-build` (270MB;
  tarball sumbernya kini di `tools/android-lp/src/`, hash terverifikasi),
  dan seluruh isi scratch `/tmp/opencode`.
  Hasilnya workdir turun dari ±85GB menjadi ±35GB, semuanya regenerable
  dari sumber kanonis di pohon yang sama.
- Folder `twrp-test/` pada set 9 Des tidak ikut dipindah: isinya
  terbukti identik byte-hash dengan `twrp/images/` UI2 kanonis.
- Duplikat UI2 di Windows (`twrp-test`) dan salinan donor/trim Windows
  hanya hidup sesaat sebagai salinan pemeriksa, lalu dihapus.

## Aturan untuk kerja berikutnya

1. Artefak baru selalu lahir di dalam repo ini; bila sebuah tool harus
   berjalan dari Windows, arahkan output-nya ke workdir (UNC) dan
   jangan tinggalkan salinan di sisi Windows setelah selesai.
2. Scratch build selalu di `firmware/build-trim/` (trim) atau `/tmp/opencode`
   lalu dibersihkan (`make clean-scratch`); tidak pernah di home WSL/Windows.
   Build dijalankan sebagai user biasa — script trim tidak butuh root
   (sejak 2026-12-12); output root-owned hanya menyulitkan langkah
   verifikasi user biasa dan dilarang sebagai cara kerja normal.
3. Satu sumber kanonis per hal: skrip di `scripts/`, modul di
   `magisk/modules/`, backup di `backup/`, firmware di `firmware/`,
   tool vendored di `tools/`. Salinan di folder rilis hanya staging distribusi.
4. Sebelum commit: `make verify-release` dan pastikan `git status`
   hanya menampilkan perubahan yang disengaja (payload besar gitignored).
