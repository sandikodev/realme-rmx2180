# Backup Inventory & Restore Readiness (RMX2180 / RMX2180_11_C.13)

> [!IMPORTANT]
> **Pembaruan Lokasi & Privasi (2026-12-13):** Sesuai [kebijakan Code of Conduct privat](../../CONTRIBUTING.md#kebijakan-akses-artefak-sensitif--privat-coc-ketat), payload mentah `backup/` (`nvram`, `nvdata`, `seccfg`, `persist`, `proinfo`, donor TWRP) telah dipindahkan keluar dari workspace lokal (`~/realme-rmx2180/backup/` dibersihkan kosong) ke arsip terkompresi **MediaFire privat** yang tidak dibagikan ke publik. File personal pemilik (`/sdcard/`, kontak, SMS, `data.ext4` CP1) sudah dikembalikan ke perangkat dan dipisahkan dari arsip distribusi.

Generated: 2026-12-09 (updated 2026-12-13 for private vault CoC)

## 1) Integrity verification (DONE)

Recomputed SHA256 against the backup manifests:

| Manifest | Entries | OK | Mismatch | Missing |
|---|---:|---:|---:|---:|
| `SHA256SUMS.txt` (sdcard + metadata) | 341 | 341 | 0 | 0 |
| `brom/SHA256SUMS.txt` (BROM dump) | 48 | 48 | 0 | 0 |

Result: **all backed-up files match their recorded checksums** (no corruption detected after hashing).

Additional cross-check (strong evidence):
- `brom/partitions/boot.bin` SHA256 = `9afe3d28...` = stock C.13 `boot.img` (match).
- `brom/partitions/recovery.bin` SHA256 = `fffbdb9...` = stock C.13 `recovery.img` (match).
- This means the critical boot/recovery backup images are the correct C.13 stock images for this device.

> Important: checksum verification proves backup file integrity, not a full end-to-end restore. A real restore test is still required for confidence (see section 4).

## 2) What IS backed up (and how restorable)

### A. BROM raw partition backup (low-level / rollback anchor) — GOOD
Location: `brom/partitions/` (47 partition files) + `brom/SHA256SUMS.txt` (+ `.state`)

Present critical partitions (YES):
- Boot/chain: `boot.bin`, `recovery.bin`, `dtbo.bin`, `lk.bin`, `lk2.bin`, `tee1.bin`, `tee2.bin`, `vbmeta.bin`, `vbmeta_system.bin`, `vbmeta_vendor.bin`, `md1img.bin`, `spmfw/scp/sspm/gz` etc.
- Identity/security/calibration (DO NOT ERASE): `nvram.bin`, `nvdata.bin`, `nvcfg.bin`, `proinfo.bin`, `protect1.bin`, `protect2.bin`, `persist.bin`, `seccfg.bin`, `otp.bin`.
- Others: `logo`, `frp`, `para`, `opporeserve*`, `gpt/gpt_backup`, etc.

Restorability: **High for device/partition recovery** (via mtkclient/BROM write of specific partitions) IF you restore the correct partition to the correct slot/name and do not touch preloader/critical identity partitions unnecessarily. This is the best rollback for bootloops caused by boot/recovery/vbmeta/lk/seccfg changes.

NOT present in BROM dump (expected/skipped):
- `super.bin` (skipped), `userdata.bin` (skipped), `cache.bin` (skipped). Also `metadata` was not kept as a user-data backup (and metadata/userdata/cache were later erased during unlock recovery).

### B. User sdcard backup (file-level) — GOOD for files, incomplete for app internals
Location: `sdcard/` (~140 MB on disk, 329 files found; 341 manifest entries total incl. metadata) + `SHA256SUMS.txt`

Backed up/restorable by copy:
- `Download/` (53 MB; includes Magisk APKs and images)
- `Android/media/com.whatsapp/` (3.3 MB; WhatsApp media folder exists)
- `Android/data/` (52 app folders present, incl. Google apps, ColorOS, etc.)
- `Android/obb/` (backed up per earlier log)
- `DCIM/` (present but effectively empty/only small cfg files), `Pictures/Movies/Music/Documents/Notifications` etc. (as present)
- Top-level files like `boot.img` (copy in sdcard), misc files.

Restorability: **High for visible files/media** (copy back to internal storage). Verify by sample restore test.

### C. Metadata exports — PARTIAL (useful reference, not full restore)
Location: `metadata/` (12 files)
- `contacts_*.txt`, `sms.txt`, `calendar_events.txt`
- `settings_global/secure/system.txt`, `packages_all.txt`, `packages_3rdparty.txt`
- `getprop.txt`, `df.txt`, `diskstats.txt`

Restorability: **Partial/manual**. Contacts/SMS/settings are text exports (not directly imported by Android as-is). Useful as evidence/reference; for real restore use proper export formats (VCF) or app-based restore.

## 3) What is NOT backed up / cannot be guaranteed restorable

- **`/data/data` app-private data (NO, no root):** not backed up. This includes app logins/sessions, internal databases, tokens, 2FA secrets, banking/Gojek/GoPay private data, most app settings.
- **WhatsApp chat history DB (NOT PROVEN):** no `msgstore*.crypt*` found in sdcard backup. `sdcard/WhatsApp` appears empty; only `Android/media/com.whatsapp` exists. Chat restore depends on WhatsApp's own Google Drive/local encrypted backup (not in this backup). Media may be partially present.
- **Google account / 2FA / banking / Gojek / GoPay:** cannot be guaranteed from this backup; requires re-login / official cloud restore / re-enrollment.
- **Call log:** not backed up (blocked without root/permission as noted earlier).
- **Full userdata/super/cache images:** not dumped; userdata/metadata/cache were erased during unlock/bootloop recovery. Old on-device userdata is gone.
- **TWRP NANDroid backup:** not created yet (planned after safe TWRP boot).
- **EFS/NVRAM-equivalent beyond dumped partitions:** nvram/nvdata/protect/persist/proinfo ARE dumped (good) — but any restore must be done carefully.

## 4) How to confirm restore is really possible (safe tests)

### 4.1 Integrity re-check (already passed; repeat anytime in WSL)
```bash
cd backup/device-backup-20261209 && sha256sum -c SHA256SUMS.linux.txt   # 341/341 (normalized copy; original Windows-format SHA256SUMS.txt kept alongside)
cd backup/brom-20261211/partitions && sha256sum -c ../SHA256SUMS.txt   # Dec-11 BROM set, all OK
```

### 4.2 Sample restore test (recommended, non-destructive)
1. Connect phone with ADB enabled.
2. Create a test folder on phone: `adb shell mkdir -p /sdcard/Download/restore-test`
3. Push one small file from backup:
   `adb push backup/device-backup-20261209/sdcard/Download/Magisk-v25.1.apk /sdcard/Download/restore-test/`
4. Open/verify the file on phone, then delete the test folder.
5. Repeat for a photo/doc/WhatsApp media file. This proves the backup copy is readable and restorable.

### 4.3 Full sdcard restore (when ready)
- Restore folders selectively (DCIM, Pictures, Download, Documents, Android/media/com.whatsapp, etc.) instead of blindly overwriting everything.
- Watch free space on `/data` (it was ~99% full before; keep headroom).

### 4.4 BROM restore drill (only if needed, with confirmation)
- Use `mtk.py w <partition> <file>` / mtkclient GUI write for the specific broken partition only (e.g. `boot`, `recovery`, `vbmeta`, `lk`, `seccfg`).
- Never write `preloader`. Never erase identity partitions.
- After restoring `seccfg` lock-state changes, also erase `metadata,userdata,md_udc,cache`.

## 5) Restore priority before/after any risky mod
1. Confirm WA chat backup exists in Google Drive / WA local backup (separately) — this backup does NOT prove chat DB is present.
2. Re-login critical apps (Google, Gojek/GoPay, banking, 2FA) only after device is stable.
3. Keep BROM backup untouched on 2 locations.
4. After TWRP is safely booted, make a TWRP NANDroid backup (separate from this BROM backup).
