# Struktur Repo — Peta Kanonis (restrukturisasi 2026-12-12)

**Prinsip tunggal: semua artefak proyek tinggal di `~/realme-rmx2180`.**
Tidak ada backup, image, zip, atau log proyek yang disimpan di host
Windows (`C:\…`), di home WSL luar repo, atau di `/tmp`. Host Windows
hanya *menjalankan* tool yang sudah terpasang di sana (`adb.exe`
platform-tools dan venv `mtkclient`) — operasi BROM/adb lewat skrip
kanonis di `scripts/` membaca/menulis langsung ke workdir ini (output
BROM via UNC `\\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\…`).

## Pohon (kanonis)

```text
~/realme-rmx2180/
├── README.md                  # pintu masuk + profil device
├── STRUCTURE.md               # dokumen ini (peta struktur)
├── Makefile                   # make modules | verify-release | clean-scratch
├── docs/
│   ├── WORKFLOW.md            # runbook utama (alur A–…)
│   ├── INDEX.md               # indeks dokumen
│   ├── guides/                # panduan teknis per topik (+ riset firmware trim)
│   ├── hashes/                # SHA256 resmi stock & referensi
│   └── archive/               # arsip historis pra-unlock
├── scripts/                   # SATU-SATUNYA rumah skrip kanonis (.sh/.ps1/.py)
├── magisk/
│   ├── modules/<id>/          # sumber modul (keep_twrp, debloat, adblock) — kanonis
│   ├── *.zip, *.zip.sha256    # output builder (gitignored, dibangun ulang: make modules)
│   └── ZIPS.sha256            # hash kanonis zip modul (tertrack)
├── twrp/
│   ├── device-tree/           # source device tree (tracked, tanpa folder base raksasa)
│   ├── images/                # image donor asli UI2 untuk repack (input kanonis)
│   ├── tools/
│   └── release-20261211-1005/ # bundle rilis TWRP (folder staging zip distribusi)
│       └── modules/           # salinan zip modul di dalam bundle (disengaja, lihat bawah)
├── firmware/
│   ├── stock-c13/             # ZIP OFP stock C.13 — arsip sumber kanonis (6,5GB)
│   ├── extracted/c13/images/  # input yang benar-benar dipakai script (boot/dtbo/vbmeta*/recovery/scatter/…)
│   └── release-trim-2026…/    # output firmware trim terverifikasi (super/vbmeta*/boot + README + SHA256SUMS)
├── tools/
│   ├── android-lp/            # biner lpmake/lpunpack/lpdump/simg2img (gitignored) + README.txt provenance
│   │   └── src/               # cache tarball sumber (android-tools 37.0.1 + fmt 11.2.0) untuk rebuild offline
│   ├── avb/                   # clone platform/external/avb @ 8b471bd (tanpa .git, vendored)
│   ├── magisk/                # APK Magisk kanonis v31.1 (+ README hash)
│   ├── google-usb-driver/     # paket driver fastboot Windows (zip + extract; pasang 1x, lihat README di sana)
│   ├── mtkclient/             # vendored @ f591dcf (tanpa .git)
│   └── oppo_decrypt/
├── backup/                    # SEMUA payload backup (gitignored, privat per-device)
│   ├── brom-20261211/         # dump BROM 11 Des: partitions/ + SHA256SUMS.txt
│   ├── twrp-donor-20261211/2026-12-11--06-06-02/   # donor TWRP debloat-an (sumber build trim: super.emmc.win)
│   ├── device-backup-20261209/  # set 9 Des utuh: brom/, twrp-backup/, sdcard/, metadata/, SHA256SUMS.txt (+ .linux.txt ternormalisasi)
│   ├── private-device-images-20261211/
│   ├── private-sdcard-20261211/
│   └── nested-rmx2180-dotgit-20261211/
└── logs/
    ├── twrp-verify-2026-12-11/REPORT.md   # kronologi utama & bukti
    ├── module-test-2026-12-12/            # audit on-device modul terbaru + logcat boot
    └── SESSION_LOG_*.md                   # arsip transkrip sesi (kecil, historis)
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
- **Backup 9 Des vs 11 Des**: state berbeda (stock pra-mod vs
  debloat-an pasca-reset); keduanya jaring pengaman pada titik waktu
  berbeda, bukan duplikat.
- Payload besar (firmware, backup, image, zip) **gitignored** —
  git hanya menyimpan sumber, dokumen, skrip, dan file hash kecil.
  `.agent-bridge/` adalah state tooling agen (gitignored), bukan isi
  proyek.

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
