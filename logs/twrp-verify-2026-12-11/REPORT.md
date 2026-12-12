# Verifikasi TWRP v3-magiskboot (RMX2180) — 2026-12-11

Dilaksanakan dari **Windows host** (`DESKTOP-SMNHH0V`, user `VIVOBOOK PRO`,
`C:\Android\Sdk\platform-tools\adb.exe`) via PowerShell interop dari WSL.
Device: `SWYHEY99CQTS95N7`, recovery, `product:twrp_RMX2180 model:RMX2180 device:RMX2180`.
Bukti mentah di Windows: `C:\Users\VIVOBOOK PRO\twrp_verify\`
(`recovery.log`, `dmesg.txt`, `logcat.txt`, hasil uji MTP, 2 image uji).
Build `twrp-11` penuh **dikesampingkan** sesuai instruksi; tidak ada reflash.

## 1. Nama MTP masih RMX2185 — cache Windows, device sudah benar (TERBUKTI)

Sisi device (live):

| Sumber | Nilai |
|---|---|
| `ro.product.model` / `device` | `RMX2180` |
| `ro.product.name` | `twrp_RMX2180` |
| `ro.product.manufacturer` | `realme` |
| `/config/usb_gadget/g1/strings/0x409/product` | `RMX2180` |
| `/config/usb_gadget/g1/strings/0x409/manufacturer` | `realme` |
| `idVendor:idProduct` (mtp,adb) | `0x22d9:0x2765` |
| `sys.usb.state` | `mtp,adb`, `ffs.mtp.ready=1` |

Sisi Windows (live, `Get-PnpDevice` + `pnputil` + registry):

| Sumber Windows | Nilai |
|---|---|
| WPD `USB\VID_22D9&PID_2765&MI_00\7&359FC678&0&0000` FriendlyName | `RMX2185` |
| `DeviceDesc` / `Manufacturer` (PnP property) | `RMX2185` / `RMX2185` |
| Registry `…\VID_22D9&PID_2765&MI_00\7&359FC678&0&0000` | `DeviceDesc=RMX2185`, `Mfg=RMX2185`, `Device Parameters\Label=RMX2185` |
| Driver | `wpdmtp.inf` (standar) |

VID/PID/serial identik dengan build RMX2185 lama → Windows memakai ulang
device node lama beserta nama cache-nya. **Fungsi MTP sendiri sehat** (Fase 3).
Ini kosmetik Windows, bukan string sisa di ramdisk, dan **bukan alasan reflash**.
Mengganti PID tidak disarankan (PID `2765` yang membuat Windows match driver MTP).

### Pembersihan node lama — SUDAH dieksekusi 2026-12-11 07:47 (lihat Addendum di akhir)

Non-elevated `pnputil /remove-device` → `Access is denied`.
Peluncuran elevated dari jalur interop WSL gagal (UAC secure-desktop memutus
interop; percobaan dicatat, tidak ada perubahan). Script siap di
`C:\Users\VIVOBOOK PRO\twrp_verify\remove_wpd.ps1` — jalankan dari
**PowerShell (Run as administrator)** di Windows:

```powershell
powershell -ExecutionPolicy Bypass -File "C:\Users\VIVOBOOK PRO\twrp_verify\remove_wpd.ps1"
# isi script: pnputil /remove-device "USB\VID_22D9&PID_2765&MI_00\7&359FC678&0&0000"
#            lalu pnputil /scan-devices
```

Alternatif manual: Device Manager → View → Show hidden devices → uninstall
perangkat WPD `RMX2185` → cabut-colok USB. Setelah itu node dibuat ulang dari
DeviceInfo responder saat ini (prop device sudah `realme/RMX2180`) → nama
diharapkan `RMX2180`. **Sisa ketidakpastian:** regenerasi nama belum teramati
karena removal belum jalan; bila setelah removal muncul `RMX2185` lagi,
berarti responder MTP TWRP masih melaporkan model lama di level protokol dan
itu baru menjadi target patch berikutnya. (Jalur query live WPD non-admin via
`PortableDeviceApi` mentok: DLL di System32 adalah native COM, bukan interop
managed — dicoba, gagal, tidak diteruskan.)

## 2. Log lengkap (recovery.log 1191 baris, dmesg, logcat)

### Sehat

- FBE: `User 0 Decrypted Successfully` → `Data successfully decrypted` →
  `Successfully decrypted with default password`. `/data`+`/sdcard` di
  `mmcblk0p45` (ext4, `inlinecrypt`), 48G, 3.3G terpakai.
- Keykeeper/keymaster+gatekeeper HAL `running`; vbmeta `device_state=unlocked`.
- Mapping `by-name` terverifikasi cocok: `persist=p19, seccfg=p18,
  vbmeta=p43, vbmeta_system=p9, vbmeta_vendor=p10, metadata=p15,
  userdata=p45, cache=p44, recovery=p2`.
- Kernel: protokol MTP aktif (`mtp_open` oleh recovery, opcode
  `1001/1002/1014/1009/9801…` dari host). Tidak ada `panic/oops/avc: denied`
  dan tidak ada error fscrypt/keymaster di buffer dmesg/logcat yang tersedia.
  Batasan: ring buffer dmesg sudah terotasi oleh spam (lihat bawah), log boot
  awal hilang — untuk troubleshooting boot, capture dmesg **segera** setelah boot.

### Defect A — backup `/persist` akan kosong (perlu patch ramdisk v4)

- `/init.recovery.mt6765.rc:2-3` (di device) mount lebih dulu:
  `mount ext4 /dev/block/by-name/persist /mnt/vendor/persist rw`
  (untuk mobicore/fingerprint).
- TWRP membaca `twrp.flags` (flashed): `/persist ext4 …by-name/persist flags=backup`,
  lalu `Created '/persist' folder` — folder rootfs **kosong** (ls: hanya `.`/`..`),
  dan `mount` penuh menunjukkan p19 hanya ada di `/mnt/vendor/persist`.
- Isi asli persist: 7 file, 188K — `SN_Main/Sub/Macro_Sensor`,
  `camera/dual_calibration/stereoParams.bin`, `camera/dual_cam_cal.bin`,
  `mcRegistry/Store_1.tf`, `failure_records.dat`.
- Akibat: backup `persist` berbasis file di TWRP akan mengarsip folder kosong;
  log TWRP `Used: 0MB Backup Size: 0MB` konsisten. (Catatan: bahkan mount yang
  benar pun tampil `0MB` karena isinya <1MB — jadi angka MB bukan bukti,
  **isi folder**-lah buktinya.)
- Opsi perbaikan untuk repack v4-magiskboot (bukan build twrp-11):
  1. ubah mountpoint di `twrp.flags` menjadi `/mnt/vendor/persist`, atau
  2. ubah rc agar mount di `/persist` + symlink `/mnt/vendor/persist -> /persist`
     (path mobicore tetap valid).
  Verifikasi wajib pasca-patch: `ls /persist` terisi, tar backup berisi 7 file.

### Defect B — entri `/metadata` TWRP menunjuk partisi yang salah

- `twrp.flags` hasil flash: `/metadata ext4 /dev/block/platform/bootdevice/by-name/md_udc`
  → `mmcblk0p14` (p14 = `md_udc`, 23144K), padahal metadata asli
  `by-name/metadata` = `mmcblk0p15` (32768K). Warisan base RMX2185.
- Entri ini **tidak** punya flag backup (Flags: `Can_Be_Mounted Can_Be_Wiped
  IsPresent`) jadi tidak akan ter-backup — aman dari backup, tapi *Wipe* di
  Advanced Wipe akan mengenai `md_udc`, bukan metadata. Dan wipe metadata asli
  pun tidak boleh dilakukan sembarangan (kunci FBE di situ).
- Tree lokal `twrp/device-tree/RMX2180` sebenarnya sudah benar (tidak ada
  entri metadata di twrp.flags; `recovery.fstab:12` memakai by-name/metadata),
  tetapi image v3 adalah hasil patch magiskboot dari ramdisk RMX2185, bukan
  hasil build tree lokal — jadi file flashed yang berlaku adalah versi salah ini.
- Perbaikan v4: hapus entri `/metadata` dari `twrp.flags` flashed (paling aman,
  sejajar tree lokal), atau arahkan ke `by-name/metadata` tanpa flag backup.
  **Sampai diperbaiki: jangan centang `metadata` pada Advanced Wipe.**

### Benign / kosmetik (tidak urgent)

- `gatekeeper.pattern.key` tidak ditemukan (×3) → wajar tanpa PIN; dekripsi sukses.
- `unable to open zip archive /system_root/system/apex/{tzdata,media.swcodec}.apex`
  → system belum ter-mount; loop apex tetap termount via `/apex/…`.
  Dampak teramati: jam recovery GMT (UTC), bukan WIB.
- `Unable to read sdk version from build prop`; `indeterminate013` theme image;
  `Unable to mount '/external_sd'`,`/usb-otg` (tidak ada kartu/OTG terpasang);
  `//TWRP/BACKUPS/…` unable open pra-dekripsi (`/sdcard/TWRP/BACKUPS` memang
  belum dibuat sampai backup pertama dijalankan).
- `Unhandled flag: 'avb=vbmeta_system'`, `'avb'`, `latemount` dll → token
  fstab stock yang diabaikan parser TWRP 3.6; partisi tetap diproses.
- `E:[MTP] Failed to start usb driver!` + `Cannot find /sys/class/android_usb/android0/idVendor`
  → jalur sysfs legacy tidak ada (init memakai configfs). Transport tetap jalan
  karena gadget configfs sudah ter-bind oleh init dan server membaca pipe MTP.
  `request read returned -1, errno: 5` berulang = sesi ditutup host; bukan kegagalan transfer.
- Spam kernel periodik (ringkas): `MTP do_monitor_work IN/OUT` 812×,
  `oplus_chg_* open …/oplus_chg_debug_monitor.txt failed[-2]` 70×,
  `sensorHub scp_* fail` 41×, `MUSB SUSPEND/RESET` siklus layar.
  Charging tetap jalan: baterai **81% Charging, 4169mV**.

## 3. Uji fungsi (Fase 3)

| Uji | Hasil |
|---|---|
| MTP baca (copy device→Windows) | ✅ `twrp_mtp_test.txt` 19 byte, isi `twrp-mtp-test-2180` persis |
| MTP tulis (copy Windows→device) | ✅ `twrp_mtp_upload.txt` tiba di `/sdcard/Download`, isi benar |
| `adb pull/push`, hash | ✅ SHA256 di Windows = di device (`c23b05d6…9241` seccfg, `160d7616…img` vbmeta_system) |
| Baca raw `seccfg`, `vbmeta_system` | ✅ masing-masing tepat 8.388.608 byte = ukuran partisi |
| Touch/GUI | ✅ log menunjukkan navigasi antar-page (main→settings/timezone→wipe→advanced→fixcontexts) & slider brightness merespons sentuhan |
| Backup GUI aktual | ⏸ tidak dijalankan: Defect A membuat backup `persist` menyesatkan, dan menghindari perebutan GUI; jalur dd untuk seccfg/vbmeta_system sudah terverifikasi setara |
| Restore | ❌ sengaja tidak dilakukan (destruktif; butuh persetujuan terpisah setelah backup terbukti) |

File uji di device (`twrp_mtp_test.txt`, `twrp_mtp_upload.txt`, `test_*.img`
di `/sdcard/Download`) sudah dihapus. Salinan bukti ada di `twrp_verify\`
(folder Windows) — khusus `test_seccfg.img`/`test_vbmeta_system.img` **hanya**
disimpan di folder Windows itu, tidak diduplikasi ke workspace project.

## 4. Kesimpulan & tindak lanjut berurutan

1. **Nama MTP**: penyebab = cache PnP/WPD Windows (`VID_22D9&PID_2765`, serial sama).
   Device & transfer sehat. Jalankan `remove_wpd.ps1` sebagai admin (atau uninstall
   via Device Manager) lalu cabut-colok; verifikasi nama menjadi `RMX2180`.
2. **Jangan wipe `metadata` di TWRP** sampai Defect B diperbaiki.
3. **Backup `persist` jangan dipercaya** sampai Defect A diperbaiki.
4. Iterasi berikutnya: repack **v4-magiskboot** (patch file ramdisk yang sama,
   bukan build twrp-11) untuk Defect A+B, flash, lalu ulangi Fase 2–3:
   mountpoint persist benar, isi backup persist = 7 file, MTP tetap jalan.
5. Tanpa perubahan: sisanya kosmetik/benign seperti di atas.

## Addendum 2026-12-11 07:47 — node lama dihapus, nama kini RMX2180 (SELESAI)

- `remove_wpd.ps1` dijalankan elevated (UAC disetujui user; launcher
  `launch_admin.ps1` menghindari quoting bersarang yang menggagalkan
  percobaan pertama). Transcript: `twrp_verify\elevated_remove.log`.
- `pnputil /remove-device …MI_00…` → `Device removed successfully.`
- `pnputil /scan-devices` → `Scan complete.` Node terdeteksi ulang dengan
  InstanceId yang sama (`7&359FC678&0&0000`) tetapi nama baru:
  `Device Description: RMX2180`, `Manufacturer Name: RMX2180`, driver `wpdmtp.inf`.
- Verifikasi: `Get-PnpDevice` FriendlyName = `RMX2180`; Shell (This PC) item = `RMX2180`;
  registry `DeviceDesc` dan `Device Parameters\Label` = `RMX2180`; adb reconnected.
- Ini membuktikan responder MTP TWRP melaporkan model yang benar secara live —
  cache PnP lama adalah satu-satunya penyebab nama `RMX2185`. Tidak ada perubahan
  pada device/ramdisk untuk hal ini. Explorer yang masih terbuka
  (tab `rmx2185-e913c5`) cukup di-refresh/ditutup-buka ulang.

## Addendum v4 — build, flash, verifikasi (2026-12-11)

Pipeline terdokumentasi: `scripts/repack_twrp_v4.sh` (mulai dari image orig
UI2 terverifikasi `f3410308…`, patch props + fstab tree + twrp.flags tree
dengan mountpoint persist `/mnt/vendor/persist`, magiskboot cpio add +
repack). Diperbarui juga source tree: twrp.flags persist -> `/mnt/vendor/persist`,
init rc tree ditambah `setprop crypto.ready 1` (menyelaraskan tree dengan ramdisk).

Image v4: `twrp/out/TWRP-3.6.0_11-RMX2180-v4-magiskboot.img`
SHA256 `ab5358dbc0ea53dcdcbeed976351a094f45d6b433254fe9916c03c6fa5f215ee`,
ukuran 102.760.448 byte; kernel/dtb/recovery_dtbo identik dengan orig;
diff ramdisk vs orig tepat 4 file; diff vs v3 tepat 2 file config.

Pengaman sebelum flash: partisi recovery ter-flash (v3) di-dd via adb,
hash device = file workspace = salinan Windows `recovery_v3_flashed_backup.img`
(`b684cf9b…aa273e8`).

Flash v4 via adb Windows (push + sha256 cocok + dd + readback hash cocok),
reboot recovery ~39 dtk, boot normal. Verifikasi pasca-flash TERBUKTI:
dekripsi FBE sukses; getprop tanpa `2185`; gadget `realme/RMX2180`;
persist hanya di `/mnt/vendor/persist` (7 file utuh, `/persist` sudah tidak
dibuat TWRP); objek partisi `/product` (dm-2), `/odm` (dm-3), `/my_product`,
`/my_heytap`, `/my_stock`, `/my_region`, `/my_preload` IsPresent;
`/metadata` kini p15 (bukan p14/md_udc) dan **tanpa** `Can_Be_Backed_Up`;
WPD Windows `OK / RMX2180` (Code 10 hilang setelah reboot); baterai 86% Charging.
Catatan: log memuat `Failed to mount '/metadata' (Invalid argument)` x3 saat
dekripsi — dekripsi tetap sukses (di v3 metadata juga tidak termount);
penyelidikan mount manual ro + isi md_udc masih menunggu device tersambung lagi.

**MENUNGGU:** device terputus dari USB di tengah verifikasi lanjutan
(PnP kosong). Gate tersisa setelah kabel dicolokkan lagi:
probe mount ro (metadata/md_udc/product), backup uji nyata
persist+seccfg+vbmeta_system via TWRP + verifikasi isi tar persist,
uji MTP v4 dua arah. Paket rilis disiapkan di `twrp/release-v4/`
(img + zip `5dca6973…eeb2a` + SHA256SUMS + README_RELEASE + script)
dan salinannya di `C:\Users\VIVOBOOK PRO\twrp_verify\release-v4\` —
status rilis final menunggu gate backup/MTP di atas.

## Final 2026-12-11 — koreksi metadata, keputusan P2, rilis timestamp (SELESAI)

Penamaan rilis diubah dari label seri ke timestamp build (atas permintaan
pemilik proyek; label tersebut hanya untuk pendekatan resmi yang stabil):
- `...-20261210-0609-magiskboot.img` = image yang sebelumnya disebut v3 (murid repack 10 Des, SHA256 `b684cf9b…aa273e8`).
- `...-20261211-0949-magiskboot.img` = image antara sebelumnya disebut v4 (SHA256 `ab5358db…15ee`) — **digantikan**, lihat di bawah.
- `...-20261211-1005-magiskboot.img` = **build final rilis** (SHA256 `91a4dd77…a4e7`), ter-flash dan terverifikasi penuh.

Koreksi metadata (membalikkan keputusan build 0949):
- Probe live: `md_udc` (p14) ter-mount ro dan berisi `password_slots/`,
  `vold/`, `gsi/` (isi /metadata asli); `by-name/metadata` (p15) gagal mount
  `Invalid argument`. Dump BROM stock (`Backup-RMX2180-20261209/brom/partitions`)
  mengonfirmasi: `md_udc.bin` extfs (magic 53ef, berisi data),
  `metadata.bin` superblock nol / 1MiB pertama seluruhnya nol.
- Maka baris orig `/metadata -> by-name/md_udc` pada twrp.flags adalah BENAR
  untuk platform MTK ini; entri fstab `by-name/metadata` pada build 0949
  adalah regresi (objek metadata menunjuk p15 tak-terfilesystem).
- Build final: twrp.flags memuat baris md_udc tersebut (tanpa flag backup),
  recovery.fstab tree **tanpa** baris metadata. Log final: objek `/metadata`
  = p14, Size 17MB, tanpa flag backup, tanpa baris `Failed to mount`.
  Source tree diperbarui sejalan (fstab + twrp.flags berkomentar soal quirk ini).

Keputusan persist P2 (membalikkan P1 pada build 0949), bukti empiris:
- Host-side `adb backup --twrp "mnt/vendor/persist"` dan `"persist"` (pada
  build bermountpoint /mnt/vendor/persist) sama-sama ditolak device:
  `path: /mnt/vendor/persist not found in partititon list` /
  `path: /persist not found in partititon list`.
- Build final me-mount persist di `/persist` (init rc: mkdir+mount+symlink
  `/mnt/vendor/persist -> /persist`; layanan mobicore tetap jalan via symlink).
  Host-side `adb backup --twrp persist seccfg vbmeta_system` pada build final
  **berhasil** dan stream-nya terverifikasi byte-level:
  tar persist berisi mcRegistry/Store_1.tf (22528),
  mcRegistry/failure_records.dat (372), camera/dual_calibration/stereoParams.bin (2048),
  camera/dual_cam_cal.bin (2048), SN_Main/Sub/Macro_Sensor (masing-masing 17),
  plus direktori fingerprint/engineermode/rpmb_status/media;
  data raw seccfg dan vbmeta_system di stream cocok dengan hasil dd sesi
  sebelumnya (`c23b05d6…9241`, `160d7616…1822`).

Verifikasi final lain: boot + dekripsi sukses; `getprop | grep 2185` kosong;
gadget `realme/RMX2180`; WPD Windows `OK RMX2180`; MTP copy-out terverifikasi
isi (`rmx2180-final-mtp-ok`); baterai 87% Charging; folder/file uji di device
dibersihkan. Backup GUI tak-sengaja System+Cache (sintaks CLI huruf) sempat
dibuat saat probing, sha2 terverifikasi OK, lalu dihapus dari device.

Konsolidasi workspace (semua artefak kini di `realme-rmx2180`):
- Rilis final: `twrp/release-20261211-1005/` (.img + .zip SHA256 `8a6d46d1…a99ea`
  + SHA256SUMS.txt + README_RELEASE.md + repack_twrp_magiskboot.sh).
- Script repack kanonis: `scripts/repack_twrp_magiskboot.sh` (output timestamp dinamis).
- Bukti sesi: `logs/twrp-verify-2026-12-11/device-test/` (stream backup final,
  image uji seccfg/vbmeta_system -- gitignored via `*.img`, log recovery
  0949/final/early, dmesg/logcat, elevated_remove.log, mtp-final-test.txt,
  log build repack).
- Folder scratch Windows `C:\Users\VIVOBOOK PRO\twrp_verify` **dihapus**
  setelah pemindahan (duplikat image terverifikasi hash-nya sama dengan
  salinan workspace; .ps1 sesi dibuang, isinya tersalin di laporan ini).
- Scratch `/tmp/opencode` (hasil unpack inspeksi) dibersihkan.
- Image-file di `twrp/out/` plane dipertahankan sebagai riwayat build
  bertimestamp (0609 = fallback terverifikasi, 0949 = antara, 1005 = final);
  hanya folder `release-*` yang menjadi artefak distribusi komunitas.

## Penyempurnaan lanjutan 2026-12-11 — wizard hang, audit kebersihan, hardening modul

### Akar masalah "Getting your phone ready…" macet (bukan WiFi)

- Jaringan terbukti sehat (WLAN VALIDATED, DNS/ping Google OK, jam benar).
- Logcat: SetupWizard crash-loop di `restore.ChooseRestoreTokenWrapper`
  (`NullPointerException putExtra on null`), diawali WTF
  `[bbb] No restore app to handle cloud restore, should never happen.`
  pada 10:21:32, 10:21:42, 10:22:34.
- Penyebab: modul debloat mem-binding-kosongkan `GoogleRestore`
  (`com.google.android.apps.restore`) dan `OobConfig` sejak post-fs-data,
  sehingga paket restore tidak ada saat PackageManager memindai.
- Perbaikan terverifikasi: kedua baris dicabut dari modul (device + repo),
  reboot — `com.google.android.apps.restore` terpasang lagi.
  User melanjutkan Finish Setup: melewati pairing D2D Google
  ("Verify your device RMX2180 (842)" = nama pairing acak per sesi GMS
  SmartDevice; keluar lewat "Having trouble?" -> "Can't complete these
  steps"), lalu Skip sign-in. Wizard selesai ke launcher.
  Logcat pasca-fix: 0 crash ChooseRestoreTokenWrapper, 0 WTF restore,
  buffer crash kosong. Kelompok masking OTA tidak menghambat wizard
  (tetap di-masking sesuai desain).

### Audit kebersihan mendalam (boot 10:52, logcat 10:52:49-10:55:18)

- 0 FATAL, crash buffer kosong, 0 baris setupwizard. Magisk log bersih
  (semua modul exec OK). Mounts: 86 bind aktif sesuai daftar; GoogleRestore/
  OobConfig benar tidak ter-masking. Paket disabled hanya `com.android.nfc`
  (tanpa hardware NFC di varian ini).
- Tak ada busy-loop: loadavg MTK tampak tinggi (16) namun CPU sesaat
  662% idle dari 800%, tidak ada proses terpegat (top).
- Sisa anomali jinak terdokumentasi di README modul (bagian Known Harmless
  Log Noise): referensi "not found" ke paket telemetri/RomUpdate/OpenID yang
  memang di-masking; bug Parcel Gboard/launcher; appComponentFactory
  UXDesign; HAL kompas akm_err; libEGL colorx; baidu.input_oppo; sysfs
  baterai EACCES; Phenotype/netd/FirebaseCrashlytics (efek adblock).

### Hardening modul & packaging (semua terverifikasi terpasang)

- debloat `post-fs-data.sh`: guardrail runtime menolak mem-masking
  `GoogleRestore`/`OobConfig` walau daftar diedit kelak, plus log hasil
  (`/data/adb/debloat_rmx2180.log`: applied=86 skipped_absent=3
  skipped_critical=0) dan kegagalan mount kini tercatat.
- adblock `service.sh`: tunggu boot_completed dibatasi ~2 menit (anti-hang).
- Ketiga modul kini terzip dengan benar (META-INF update-binary + payload
  lengkap; **ditemukan dan diperbaiki bug build zip tanpa `-r`** yang sempat
  membuat zip keep_twrp kehilangan payload `system/vendor/bin/install-recovery.sh`
  — terdeteksi karena overlay mati pasca-reboot; instalasi ulang terverifikasi
  staged payload utuh, overlay `exit 0` aktif, dan hash partisi recovery
  tetap `91a4dd77…` selama insiden).
- Zip final (2026-12-11): debloat `267a0915…72dde`, adblock `340c8205…ff742`,
  keep_twrp `40ddb13a…eaa788` (+ sidecar .sha256 di `magisk/`).
  Ketiganya ter-install via `magisk --install-module` dan terverifikasi
  aktif pasca-reboot (log debloat, rule REJECT iptables launcher/phonemanager,
  overlay keep_twrp, crash count 0).
- `scripts/verify_twrp_backup.py`: toleran .sha2 kosong/rusak + mode folder
  induk BACKUPS. `scripts/repack_twrp_magiskboot.sh`: preflight ruang disk
  >=1.5GB (pelajaran ENOSPC tmpfs 2GB) + cleanup workdir. Script PowerShell:
  resolusi path adb dengan fallback ke PATH.
- Sumber modul adblock yang sebelumnya hanya ada di device kini terarsip di
  repo (`magisk/modules/adblock_rmx2180/` + zip) — zero drift device vs repo.
- Sisa artefak sesi di Windows profile dan /sdcard/Download dibersihkan;
  bukti audit dipindah ke `device-test/` (logcat crash wizard, audit,
  after-fix, magisk log, mounts, daftar disabled, screenshot verify).

Status: perbaikan wizard selesai dan terverifikasi. Tes factory reset
dengan baseline tanpa modul belum dijalankan — menunggu pilihan pemilik
perangkat soal backup data ke PC dan cakupan wipe (lihat percakapan).

## Audit mendalam pasca-factory-reset (2026-12-11)

Kronologi: Factory Reset dari Settings -> BCB MasterClear diteruskan ke
TWRP (bukan stock recovery); TWRP build ini tidak mengeksekusi BCB otomatis
(`--format_data_backup --reason=MasterClearConfirm` tercatat di log),
wipe dilakukan manual dari menu Wipe (Format Data, status 0).
Internal storage (DCIM dsb.) dipertahankan TWRP; /data bersih termasuk
modul Magisk. Boot pertama tanpa modul = BASELINE stock (capture logcat
`logcat_baseline_stock.txt`, layar LanguagePage bootreg, user_setup_complete=0;
adb sempat unauthorized karena kunci RSA terwipe, lalu terotorisasi ulang).
Ketiga zip modul sempat gagal dipasang via `twrp install` karena
`/data/adb/magisk/util_functions.sh` belum ada pasca-wipe (Magisk app belum
pernah dibuka; update-binary standar memang mensyaratkannya) — dipasang via
file-push dari TWRP sebagai gantinya, terverifikasi isi direktori modul.
Reboot berikutnya: debloat aktif (mask audit filesystem: 86 MASKED,
3 ABSENT-by-design, GoogleRestore/OobConfig/SetupWizard PRESENT).

Perbandingan logcat baseline-stock vs debloat (jendela boot+idle):
- Hanya muncul saat debloat (efek masking disengaja): nearme.statistics
  ReceiverService not found, romupdate provider not found, IDHelper/OpenID.
- Sudah ada di stock murni: Parcel NULL (49x), LightsService (13x),
  libEGL colorx (19x), baidu.input_oppo (2=2), am_wtf (8=8), avc: denied (82=82).
- Terpicu aktivitas (tidak muncul di baseline idle, bukan bukti efek debloat):
  sensors akm_err, Phenotype, FirebaseCrashlytics (adblock hosts),
  appComponentFactory UXDesign (APK stock terbukti tidak memuat kelasnya:
  grep = 0 kemunculan di UXDesign.apk).
- Boot debloat-aktif: 0 FATAL, crash buffer kosong, setupwizard 0 error;
  satu am_anr transien CalendarProvider pada BOOT_COMPLETED boot pertama
  pasca-reset (beban provisioning), bukan crash-loop.
- Sistem: fingerprint stock C.13 utuh, SELinux Enforcing, vbmeta orange
  (unlocked), kernel 4.19.127+, RAM 3.9GB (swap nyaris tak terpakai),
  baterai 88% sehat 37C, jaringan WiFi VALIDATED + LTE Smartfren,
  /data 2.6GB terpakai, paket disabled hanya com.android.nfc.
- BUG PACKAGING ditemukan saat hardening: build zip kedua tanpa flag `-r`
  menghilangkan META-INF dan payload system/ (install CLI tetap jalan,
  tetapi zip akan gagal via Magisk app/TWRP GUI). Diperbaiki; insiden
  payload keep_twrp hilang terdeteksi via cek overlay, di-install ulang
  dari zip yang benar, dan hash partisi recovery tetap `91a4dd77…`
  sebelum/sesudahnya. Hash zip final: debloat `267a0915…`, adblock
  `340c8205…`, keep_twrp `40ddb13a…`.
- Deferred wizard pasca-reset belum di-tap ulang pada audit ini (notifikasi
  "Menyelesaikan penyiapan realme C15" masih ada) — gate terakhir sebelum
  pembuatan backup komunitas.

## Ekspansi debloat dari inventaris live + perbaikan crash adblock (2026-12-11)

Inventaris pasca-reset (pm -f 240 paket, ps, services, /data/app, sdcard)
menemukan OEM yang masih hidup di luar daftar lama. Ekspansi terverifikasi:
- 7 target baru di-masking: MCS, BlackListApp, ColorfulEngine,
  OpenCapabilityService, OppoEngineerMode/Camera/Network
  (total daftar 96, terpasang-aktif 93 + 3 absent-by-design).
- `service.sh` baru di modul debloat mencabut 8 preload OEM di /data/app
  (BackupAndRestore, GameSpaceUI, OneKeyLockScreen, OppoVideoEditor,
  HeyFun/quickgame, realme Link, RMStoreExp, RMCommEXP) — hanya bila
  path-nya di /data/app; aplikasi user tidak disentuh.
- Sisa data sdcard/Android/data milik aplikasi ter-masking/dicabut dibersihkan.
- Crash ditemukan saat audit: launcher FATAL SQLiteReadOnlyDatabaseException
  di BranchInit (12:39:21) karena service adblock menghapus file database
  Branch milik proses launcher yang hidup. Perbaikan: langkah penghapusan
  DB dihapus dari adblock service.sh (firewall+hosts tetap). Zip adblock
  dibangun ulang (`b60ec251…`) dan terverifikasi boot berikutnya bebas FATAL.
- Bug packaging zip tanpa `-r` (kehilangan META-INF/payload subfolder)
  ditemukan via kegagalan payload keep_twrp dan diperbaiki untuk ketiga zip;
  hash partisi recovery tidak berubah selama insiden (`91a4dd77…`).

Verifikasi akhir pasca-ekspansi: boot_completed=1, log debloat
applied=93 (setelah reboot aktivasi), 7 direktori baru kosong ter-bind,
8 paket /data/app tidak ada di PM, iptables REJECT adblock aktif,
overlay keep_twrp `exit 0` efektif, crash setupwizard = 0.
Catatan: `su` dari adb shell masih denied (belum di-grant di Magisk
Superuser untuk uid shell) sehingga pembacaan log debloat/iptables/hash
dilakukan via pembuktian filesystem+PM; verifikasi root penuh bisa
diulang dari TWRP atau setelah grant diberikan.

Tersisa sebelum backup komunitas: (1) ketuk ulang notifikasi Finish setup
bila muncul lagi (deferred wizard dengan debloat aktif), (2) pembuatan
backup TWRP donor bersih + penyegaran backup BROM.

## Siklus factory-reset kedua — reproduksi dengan konvensi standar (2026-12-11)

Reset kedua via `twrp wipe data` (CLI, mempertahankan media), boot stock
OOBE (LanguagePage bootreg; adb unauthorized sampai user tap Allow),
baseline logcat stock diambil (`logcat-baseline-stock-20261211.txt`):
Parcel NULL, LightsService, libEGL colorx, baidu, am_wtf dan avc: denied
(82=82) terbukti ada di stock murni; nearme.statistics/romupdate/OpenID
hanya muncul saat debloat aktif. UXDesign appComponentFactory terbukti
cacat APK stock (grep di APK = 0).

Pelajaran konvensi yang divalidasi ulang:
- Zip modul yang di-install dari TWRP **gagal** (`Please install Magisk
  v18.0+!`) selama `/data/adb/magisk/util_functions.sh` belum dibuat —
  yaitu sampai aplikasi Magisk dibuka sekali pasca-wipe. Urutan benar:
  selesaikan OOBE awal -> buka Magisk app (tap OK pada dialog penyiapan
  tambahan) -> pasang zip modul (Magisk app / TWRP) -> reboot.
- Bug packaging zip tanpa `-r` (kehilangan META-INF + payload subfolder)
  ditemukan saat verifikasi overlay keep_twrp; diperbaiki dengan builder
  deterministik `scripts/build_module_zips.py` (hash identik antar-build).
  Hash final: debloat `5cd4d31f…`, adblock `965c5816…`, keep_twrp `26baa070…`.
- Crash launcher sekali saat boot aktivasi pertama ditelusuri ke
  penghapusan DB Branch oleh adblock service.sh; langkah itu dihapus,
  boot berikutnya bebas FATAL.

Hasil akhir siklus kedua (terverifikasi): ketiga zip terpasang via jalur
zip asli TWRP, reboot berikutnya debloat aktif penuh (94 applicable:
86 lama + 7 ekspansi + FM radio), 17 preload /data/app dicabut service.sh
(WhatsApp sengaja tidak disentuh), firewall adblock aktif, overlay
keep_twrp efektif, crash setupwizard = 0, OOBE stock tuntas sebelum
aktivasi modul dan deferred wizard terverifikasi pada siklus pertama.
`su` shell masih denied (belum di-grant) sehingga log debloat/iptables
dibaca via bukti filesystem+PM; pembacaan root dapat diulang dari TWRP.

## Audit mendalam kondisi device (2026-12-11 14:38, pasca semua perbaikan)

Metode: inventaris PM lengkap (-f/-3/launcher), ps, service list,
filesystem sdcard/data, settings, dumpsys baterai/memori/network,
logcat penuh 14:31:59-14:38:32 (boot aktivasi final) + crash buffer.

Keadaan bersih terverifikasi:
- 0 FATAL EXCEPTION sejak boot aktivasi; crash buffer kosong dari
  setupwizard/launcher (crash Branch 12:39 adalah boot sebelum fix adblock).
- Drawer: 18 paket launcher, semuanya inti (Settings, Phone, Messages,
  Contacts, Camera, Gallery/Foto, Clock, Calculator, SoundRecorder,
  Chrome, Gmail, Maps, YouTube, Files, Play Store, Magisk, WhatsApp).
  Facebook/Lazada/Drive/Videos/YTMusic/News/Podcasts/Duo/GoogleOne/FM
  sudah tidak ada. /data/app pihak ketiga tersisa hanya WhatsApp + Magisk.
- Masking: 86 target lama + 7 ekspansi + MTKFM tidak terdaftar di PM;
  kontrol GoogleRestore/OobConfig/SetupWizard hadir.
- Satu am_anr CalendarProvider pada BOOT_COMPLETED (terjadi juga di boot
  baseline) — transien provisioning, bukan crash-loop.
- Burst "Package com.google.android.gms is currently frozen!" (88x,
  14:38:31) adalah jendela instalasi update GMS oleh Play Store
  (Finsky checksum errors di menit yang sama); sesudahnya GMS terpasang
  versi baru di /data/app dan berjalan normal, tanpa kegagalan berulang.

Sisa yang memang masih ada (karakterisasi, bukan cacat tersembunyi):
- 36 paket OEM framework/fitur masih terpasang tanpa ikon drawer
  (Athena, ExSystemService, CustCoreApp, AppPlatform, UXDesign, Atlas,
  Dirac, EidService, BootReg, dsb.) dan 35 Binder service OEM di
  system_server — ketiganya lapisan framework yang tidak bisa
  di-bind-mask per-aplikasi tanpa merusak fitur/boot; hanya trafik
  keluarnya yang disuppress (firewall per-UID + hosts).
- Temuan jaringan: resolusi DNS untuk domain iklan (api.branch.io)
  masih berhasil di audit ini karena toggle **Systemless Hosts** belum
  dinyalakan pasca-reset (modul hosts belum terbentuk); firewall
  per-UID untuk launcher/PhoneManager tetap aktif dari service.sh.
  Mengaktifkan toggle di Magisk app + reboot akan mengaktifkan
  pemblokiran DNS (service.sh menyuntikkan hosts.block otomatis).
- Direktori sisa di /sdcard/Android/data milik aplikasi yang sudah
  di-masking/dicabut masih ada (total Android ~25MB) — dibersihkan
  dari TWRP pada fase backup agar tidak ikut ter-backup.
- Noise log bawaan OEM (Parcel NULL Gboard/launcher, akm_err sensor
  saat klien sensor aktif, Phenotype, libEGL colorx, avc denied boot)
  tetap ada sesuai pembuktian baseline; tidak ada yang membentuk
  crash atau kegagalan fungsi.

Batasan audit ini: akses su untuk shell masih denied, sehingga
pembacaan log debloat/adblock, rule iptables, dan hash partisi recovery
pasca-reset belum bisa diulang dari Android; ketiganya terverifikasi
pada boot sebelumnya dengan mekanisme yang sama persis (file modul
identik dari zip terverifikasi hash), dan dapat dibaca dari TWRP
pada fase backup.

## Penyempurnaan repo & workdir (2026-12-11, pasca audit)

- Builder zip deterministik `scripts/build_module_zips.py` (timestamp tetap
  1980, urutan terurut, mode unix dipertahankan, deflate). Ditemukan dan
  diperbaiki bug compress_type per-entry (zip awal builder tersimpan tanpa
  kompresi). Hash kanonis FINAL: debloat `441c3bd2…0422`,
  adblock `92dad54b…874a2`, keep_twrp `98365e0c…7545bd`
  (menggantikan hash-hash antara sebelumnya di laporan ini).
  Zip rilis TWRP dibangun ulang memuat `modules/` + verifier:
  SHA256 `07b76aa8…a88e6e5a` (menggantikan `8a6d46d1…` dan `44f06e4e…`).
- `scripts/verify_modules.sh`: verifikasi pasca-install per modul
  (log debloat, masking sampel, firewall owner-UID, hosts marker, overlay).
- Adblock: logging ke `/data/adb/adblock_rmx2180.log`, tunggu boot dibatasi.
  Debloat: guardrail runtime + log hasil terstruktur.
- Arsip superseded: image 0609 dan 0949 dipindah ke `twrp/out/archive/`;
  hanya image final 1005 di root `twrp/out/` dan salinan rilisnya.
- Artefak privat per-device (image uji seccfg/vbmeta_system + stream backup
  .ab) dipindah dari logs ke `backup/private-device-images-20261211/`
  (gitignored); `.gitignore` ditambah `*.ab` dan `tools/magisk/*.apk`.
  Provenance APK Magisk dicatat di `tools/magisk/README.txt` (URL + SHA256).
- Dokumentasi diselaraskan: README root (TWRP teruji = rilis timestamp),
  INDEX (entri adblock + zip), checklist porting (status selesai),
  device-tree README (quirk md_udc/metadata, persist symlink, crypto.ready,
  divergensi kernel repack vs full-build), README rilis (seksi modul).
- Script: `extract_c13_boot_vbmeta.sh` memakai path relatif terhadap
  lokasinya (bukan hardcode); `backup_brom.ps1` memakai folder output
  bertanggal `Backup-RMX2180-<yyyyMMdd>`; `install_keep_twrp_from_twrp.ps1`
  menyelesaikan path adb dengan fallback ke SDK.
- Folder scratch Windows sesi ini dibersihkan setelah bukti dipindah;
  `/tmp/opencode` scratch inspeksi dihapus.

## Backup donor komunitas + BROM (2026-12-11, lanjutan)

Backup TWRP kondisi sekarang dibuat dari TWRP (GUI, 324 detik, status 0):
folder `2026-12-11--06-06-02` berisi super utuh (6,8GB), data bersih
pasca-reset (1,4GB terkompresi, inkl. modul Magisk terpasang), boot/dtbo/
vbmeta*, persist sebagai tar /persist yang benar (2,6KB — bukti perbaikan
mountpoint), seccfg, nv*, protect*, proinfo, cache. Transfer ke PC sempat
putus 2x di tengah super (timeout layar TWRP/USB suspend) — diselesaikan
dengan memecah super menjadi chunk 512MB di device lalu merakit ulang;
SHA256 hasil rakitan cocok persis dengan .sha2 dari TWRP, dan verifikasi
penuh `verify_twrp_backup.py` = 17 OK / 0 FAIL. Paketnya di
`twrp/release-20261211-1005/backup-twrp-20261211/` + README_BACKUP.md
(panduan restore selektif, partisi identitas tidak untuk dipindah device).
Penyegaran backup BROM menyusul pada fase yang sama (butuh device off).

## Backup BROM segar terverifikasi (2026-12-11 malam)

Dump manual via mtkclient (urutan benar: script menunggu dulu, lalu kabel
dicolok sambil tahan Vol Up+Vol Down) berhasil penuh setelah dua kegagalan
handshake (folder output belum ada; sesi DA menggantung pasca-crash host).
Hasil di `C:\Users\VIVOBOOK PRO\Backup-RMX2180-20261211\brom\partitions\`:
48 file, 0 zero-byte, total 1.951MiB. Verifikasi silang vs Dec9:
33 partisi identik; yang berubah dapat dijelaskan (boot=Magisk patched,
vbmeta top=flag unlock, seccfg=state unlock, recovery=TWRP final
`91a4dd77…`, md_udc=metadata segar pasca Format Data, persist/nvdata/
protect/expdb/frp=state hidup; vbmeta_system tidak berubah dan hash-nya
cocok dengan pembacaan dd dari TWRP sesi sebelumnya).
SHA256SUMS.txt disalin ke `backup/brom-20261211/` (gitignored);
dump mentahnya tetap kanonis di folder Windows di atas, pola yang sama
dengan backup 9 Desember.

## Backup TWRP donor + BROM segar selesai (2026-12-11 malam)

- TWRP backup `2026-12-11--06-06-02` (8,4GB) ditarik ke workspace
  `twrp/release-20261211-1005/backup-twrp-20261211/`; transfer Super sempat
  putus 2x (USB suspend saat layar recovery tidur) diselesaikan via
  chunking 512MB; SHA256 rakitan ulang cocok dengan .sha2 TWRP dan
  verifikasi penuh 17 OK / 0 FAIL.
- BROM dump segar via mtkclient urutan benar (script menunggu dulu, lalu
  kabel dicolok sambil tahan VolUp+VolDown): 48 file, 0 zero-byte, 1.951MiB
  di `Backup-RMX2180-20261211\brom\` (Windows). Verifikasi silang cocok
  (recovery=hash TWRP final, seccfg=hash dd TWRP, vbmeta_system tidak berubah).
  Script `backup_brom.ps1` diperkeras: dump parsial (file 0-byte) kini
  gagal dengan peringatan keras, bukan terlihat sukses.
- Tooling trim firmware: lpmake/lpunpack/lpdump/simg2img dibangun dari
  source AOSP (nmeum/android-tools 37.0.1 + fmt 11 lokal) ke `tools/android-lp/`;
  avbtool+testkey dari clone platform/external/avb ke `tools/avb/`.
  Riset lengkap + rencana bedah di `docs/guides/TRIMMED_FIRMWARE_RESEARCH.md`.

## Firmware trim offline SELESAI dibangun — belum di-flash (2026-12-11 malam)

- `scripts/build_trimmed_firmware.sh` menjalankan seluruh pipeline secara
  bersih (exit 0): verifikasi hash super sumber TWRP, capture geometri,
  lpunpack, trim via debugfs (bukan loop-mount — kernel WSL menolak
  RDWR mount image OEM `csum_seed`), gate pasca-trim (98 target hilang,
  GoogleRestore/OobConfig utuh), regenerasi hashtree system+product
  (salt stock, testkey, tanpa FEC), vbmeta_system testkey, top vbmeta
  testkey dengan chain vbmeta_system=testkey / vbmeta_vendor+boot=stock
  dan deskriptor dtbo stock disalin verbatim, lpmake sparse geometri
  identik, lalu verifikasi offline penuh.
- Rilis: `firmware/release-trim-20261211-2351/` — super.img
  `36618acf...`, vbmeta_system.img `2a5340c3...`, vbmeta.img
  `453c1b51...`, boot.img stock `9afe3d28...` (+ README flash dan
  SHA256SUMS; `sha256sum -c` OK). dtbo sengaja tidak ada di paket:
  digest dtbo stock terbukti stale terhadap OFP maupun dump BROM
  device di semua varian hashing yang diuji, dan dipertahankan apa
  adanya (semantik pabrik).
- Verifikasi independen ekstra di luar script: super rilis di-unpack
  ulang (sparse→raw→lpunpack) dan vbmeta_system/vbmeta_vendor/boot
  yang dikirim terverifikasi terhadap partisi hasil repack; spot-check
  debugfs (del-app hilang di my_preload+my_region, Velvet/GnssDebugReport/
  OTA/SmartDrive/SystemClone hilang, GoogleRestore+OobConfig ada);
  e2fsck bersih di 7 partisi yang disentuh. Scratch verifikasi dihapus.
- Flashing BELUM dilakukan dan menunggu keputusan/perintah eksplisit;
  urutan di README rilis (fastbootd, super, vbmeta_system, boot stock,
  vbmeta, reboot — tanpa flag disable apa pun).

## Follow-up 2026-12-12 — modul diperbaiki, firmware WhatsApp carve-out, rebuild total

- Debloat: SmartDrive/SystemClone `app/`→`priv-app/` (sebelumnya tidak
  pernah ter-masking), entri priv-app/OpenID dihapus; `verify_modules.sh`
  diperluas; zip debloat baru `8ec3e519...57120`, adblock/keep_twrp sama
  persis (deterministik). Bundle TWRP diperbarui (zip `06022c24...bd36`);
  `verify_release.sh` ALL PASS.
- Firmware trim: staging `/my_preload/del-app` diekspansi per-child,
  hanya stub WhatsApp yang dipertahankan (kebijakan modul), sisanya
  dihapus; gate baru gagal bila stub ikut terhapus. Rilis baru
  `release-trim-20261212-0050` (super `911a028b...`, vbmeta_system
  `7af344db...`, vbmeta+boot tidak berubah); rilis 2351 dihapus.
  Unpack-ulang hasil repack terverifikasi (hashtree cocok, whatsapp
  tersisa sendiri di del-app, guardrail utuh).
- Tersisa murni on-device: test-flash trim, toggle Systemless Hosts,
  verifikasi applied-count modul baru. Tidak ada sisa offline.

## Backup donor diamankan ke folder Windows + paket trim siap flash (2026-12-12)

- Backup TWRP donor 2026-12-11--06-06-02 sebelumnya hanya di workspace
  WSL; kini disalin ke folder Windows laptop
  `C:\Users\VIVOBOOK PRO\Backup-RMX2180-20261211\twrp-donor-20261211\`
  (8,5GB) dan paket `release-trim-20261212-0050` (6,0GB) disalin ke
  folder Windows yang sama untuk keperluan flash via fastboot Windows.
- Verifikasi pasca-salin di sisi Windows: `super.emmc.win` sha256
  `db89ac9c...ecded25` cocok dengan hash sumber terverifikasi;
  `sha256sum -c SHA256SUMS.txt` paket trim: semua OK.
- Jalur flash trim ditetapkan: fastbootd (resmi, untuk super dinamis);
  TWRP hanya untuk backup/restore donor & flash boot/vbmeta per-image
  (tidak untuk super.img sparse trim); BROM/mtkclient hanya jalur
  darurat/unbrick. Test-flash belum dijalankan, menunggu pengguna siap
  fisik dengan device (flash boot stock = root hilang by design).

## Restrukturisasi kebersihan workspace (2026-12-12)

Atas instruksi pengguna: tidak ada artefak proyek di host Windows lagi;
satu-satunya rumah adalah `~/realme-rmx2180` (peta lengkap: `STRUCTURE.md`).
- Salinan Windows kemarin (donor TWRP + paket trim) dihapus setelah
  versi repo terverifikasi; dump BROM 11 Des & set 9 Des dipindah ke
  `backup/` repo dan diverifikasi ulang di lokasi baru (11 Des semua
  OK; 9 Des 341/341 OK via manifest ternormalisasi), lalu folder
  Windows-nya dihapus beserta belasan skrip `.ps1` probe liar di home
  root Windows dan salinan di platform-tools. Script `backup_brom.ps1`
  kini menulis langsung ke workdir via UNC.
- Donor TWRP dipindah dari dalam folder rilis ke
  `backup/twrp-donor-20261211/` (hash super dari lokasi baru cocok
  `db89ac9c...`); semua referensi live diperbarui.
- Dipangkas: `firmware/build-trim` (±34GB scratch), `twrp/out/`,
  shard super/userdata/cache/oppo_custom di extracted (±11GB,
  regenerable dari ZIP OFP), `.git` vendored mtkclient+avb,
  `~/android-tools-build` (tarball sumber kini di
  `tools/android-lp/src/`, hash android-tools cocok `bf9647dd...`),
  seluruh `/tmp/opencode`. Total repo ±85GB → ±36GB.
- Bundle TWRP direbuild mengikuti edit README_RELEASE (hash baru
  `9c90e828...`, menggantikan `06022c24...`); `verify_release.sh`
  ALL PASS pasca-restrukturisasi.

## Fastboot Windows Code 28 diperbaiki — fastbootd TWRP terverifikasi (2026-12-12)

- Gejala: `adb reboot bootloader` hanya menampilkan teks orange state
  sesaat lalu restart dan boot sistem (logo realme); `reboot fastboot`
  pun tak pernah ter-enumerasi (60 detik terpantau kosong);
  bootreason terakhir polos `reboot`. Di TWRP fastbootd pun
  `fastboot devices` kosong.
- Akar masalah terverifikasi via Device Manager/PnP: device hadir
  sebagai `USB\VID_18D1&PID_4EE0\SWYHEY99CQTS95N7` dengan Status Error,
  **ProblemCode 28 (CM_PROB_FAILED_INSTALL)** — driver antarmuka
  fastboot tidak pernah terpasang di host ini (tidak ada paket Google
  USB Driver di SDK maupun driver store). Mode ADB bisa karena driver
  ADB-nya terpasang; LK dan fastbootd TWRP sama-sama timeout handshake
  USB lalu fallback boot sistem.
- Perbaikan: Google USB Driver r13 diunduh ke repo
  (`tools/google-usb-driver/`, INF memuat entri persis
  `SingleBootLoaderInterface = VID_18D1&PID_4EE0`), diinstall ke
  driver store via pnputil elevated (staging %TEMP% dihapus lagi;
  tidak ada artefak proyek tertinggal di Windows). Hasil: Status OK,
  Class AndroidUsbDeviceClass, "Android Bootloader Interface",
  `fastboot devices` menampilkan serial; getvar dari fastbootd TWRP:
  product RMX2180, is-userspace yes, unlocked yes.
- Device ditinggalkan standby di fastbootd TWRP, siap flash trim atas
  perintah pengguna; belum ada flashing dilakukan pada sesi ini.

## Test-flash firmware trim LOLOS + OOBE teruji (2026-12-12)

Detail penuh: `logs/flash-trim-20261212/AUDIT.md`.
- Flash via fastbootd TWRP (super 25/25 chunk 511s detached-log
  karena interop WSL putus di peluncuran pertama; vbmeta_system/
  boot/vbmeta OKAY). Boot sistem ±60s, veritymode=enforcing di atas
  hashtree regenerasi, semua target trim absen fisik, GoogleRestore+
  OobConfig utuh, WhatsApp+data utuh, logcat: crash/FATAL 0, error
  verity/AVB/EXT4 nol (1 ANR kalender transien pola lama).
- `adb reboot recovery` pasca-flash mendarat di stock recovery:
  boot stock pertama menjalankan install-recovery.sh sehingga
  TWRP tertimpa (keep_twrp mati tanpa Magisk — tradeoff guide 02
  teramati langsung). Atas persetujuan pengguna, wipe dilakukan
  dari stock recovery; boot pasca-wipe stabil (adb unauthorized
  stabil, bukan bootloop), OOBE+deferred setup tuntas
  (user_setup_complete=1, oppo=1; ChooseRestoreTokenWrapper 0 hit).
- Temuan: staging ketiga `/my_stock/del-app` (BackupAndRestore,
  GameSpaceUI, OneKeyLockScreen, OppoVideoEditor) terpasang ulang
  saat provisioning OOBE. Keempatnya di-uninstall dari device
  (pm -3 final hanya WhatsApp). Script trim diperbaiki,
  firmware dibangun ulang `release-trim-20261212-0327`
  (super `53373404...`, vbmeta_system `77b8de76...`, vbmeta/boot
  tetap) dan rilis 0050 dihapus (tersupersede). Device berjalan
  tetap memakai super 0050 yang setara fungsional pasca-uninstall;
  flash ulang 0327 hanya untuk staging permanen yang absen.

## Build trim rootless (user dev) + vendor native TWRP (2026-12-12)

- Blindspot proses diperbaiki atas arahan pemilik: script build
  trim tidak lagi mewajibkan root (kewajiban itu warisan era
  loop-mount; semua langkah kini debugfs/userspace). Build ulang
  penuh sebagai user `dev` exit 0, output dev-owned; verifikasi
  unpack-ulang juga mulus sebagai dev (mkdir/file errors akibat
  kepemilikan root hilang). Sudo sejak itu hanya untuk membersihkan
  artefak root-owned warisan transisi.
- Trim v3 (`release-trim-20261212-0415`): di samping seluruh daftar
  bulan lalu + `/my_stock/del-app`, kini `/vendor/bin/
  install-recovery.sh` di dalam image vendor diganti `exit 0`
  (0755) dan `vbmeta_vendor` di-resign testkey (chain loc 4 =
  testkey; boot tetap stock). Tujuan: TWRP persisten native tanpa
  Magisk/keep_twrp. Terverifikasi offline + unpack-ulang repack
  (skrip exit-0 terbaca di vendor hasil repack). Hash:
  super `56449710...`, vbmeta_system `bdd5a141...`,
  vbmeta_vendor `39e78002...`, vbmeta `e32c9508...`, boot tetap.
  Rilis root-built 0327/0401 dihapus (tersupersede).
- Belum di-flash: device masih menjalankan super 0050 yang lulus
  uji (dengan 4 preload del-app my_stock sudah dicabut dari
  /data). Flash v3 + bukti persistensi TWRP menunggu keputusan
  pemilik pada pertanyaan sesi ini.

## Trim v3 live: TWRP persisten native terbukti (2026-12-12)

- Build trim kini rootless (script tidak lagi mewajibkan root;
  rebuild penuh sebagai `dev` exit 0 — racun kepemilikan root
  pada artefak build hilang). Rilis kanonis
  `release-trim-20261212-0415`.
- Perubahan v3: `install-recovery.sh` vendor diganti exit 0 di
  dalam image + vbmeta_vendor resign testkey (chain loc4 testkey).
  Flash via BROM-recovery + fastbootd TWRP: super gagal 2x di
  chunk ±20 (gadget TWRP/USB suspend; pola sama dengan transfer
  TWRP lama) lalu lolos pada percobaan ke-3 (527s) setelah
  orientasi kabel dikembalikan ke posisi awal dan layar dijaga
  bangun via tap layar. vbmeta*4 OKAY.
- Boot sistem v3 normal (verity enforcing, digest baru
  `29562902...`, data utuh). Persistensi recovery dibuktikan
  dua siklus: reboot recovery → TWRP (adb version terkonfirmasi)
  setelah boot sistem #1, dan sekali lagi setelah boot sistem #2.
  Device ditinggalkan di sistem normal.

## Iklan drawer Grab: sumber ditemukan (framework NeuronSystem), hosts dibake (2026-12-12)

- Kartu rekomendasi Grab di drawer dilacak live: logcat
  `Launcher.NeuronSystem: mGetRecommendedApps ok` tiap drawer
  dibuka. Uji eliminasi: disable Athena → kartu tetap;
  suspend AppPlatform (persisten) → kartu tetap + panggilan
  baru tetap ok. Provider sebenarnya service system_server
  `neuronsystem` (`oplus-services.jar`), bukan keduanya.
- Fix native untuk trim: daftar hosts adblock kanonis (34 domain)
  kini di-bake ke `/system/etc/hosts` dalam build sebelum
  hashtree system diregenerasi. Rebuild selesai sebagai
  `release-trim-20261212-0836` (super `09ef3cb7...`), semua gate
  offline lolos; dua kali server restart memotong run build
  (run ke-2 mati persis saat SHA256SUMS ditulis — kemasan
  diselesaikan manual + checksum diverifikasi ulang).
  BELUM di-flash: efektivitas hosts terhadap fetcher ini
  (potensi bypass HttpDNS) adalah HYPOTHESIS terarah yang hanya
  bisa dibuktikan pada flash berikutnya. Detail:
  `logs/flash-trim-20261212/DRAWER-AD-DIAGNOSIS.md`.

## Drawer-ad: label SELinux hosts hilang pada bake pertama, diperbaiki (2026-12-12)

- Flash 0836 oleh pemilik via flash_trim.ps1 sukses penuh, tetapi
  kartu Grab tetap muncul. Audit pasca-flash: /etc/hosts di device
  Permission denied (stat sekalipun), ping adx.ads.oppomobile.com
  tetap ter-resolve ke IP asli — inode hosts hasil debugfs write
  kehilangan xattr security.selinux sehingga resolver jatuh ke
  DNS biasa. Di era modul overlay mempertahankan inode asli.
- Fix: build script kini menangkap label asli dari inode donor
  dan memasangnya kembali via ea_set -f (26 byte + NUL, terverifikasi
  identik stock di image hasil build). Rilis baru
  `release-trim-20261212-1755` (super `c193ad5a...`), semua gate
  offline lolos; 0836 dihapus. BELUM di-flash ulang — diskriminator
  pasca-flash: ping adx harus unknown-host. Detail:
  `logs/flash-trim-20261212/DRAWER-AD-DIAGNOSIS.md`.
