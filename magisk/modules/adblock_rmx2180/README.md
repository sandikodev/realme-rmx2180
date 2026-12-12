# RMX2180 Systemless Ad & Telemetry Blocker (`adblock_rmx2180`)

Modul Magisk *systemless* yang berfokus khusus pada **pemblokiran iklan & telemetri tingkat sistem** pada Stock ROM Realme UI / ColorOS — terpisah dari `debloat_rmx2180` (penghapusan APK) dan `keep_twrp` (proteksi recovery).

---

## Masalah yang Diselesaikan
Pada Stock ROM Realme, bahkan setelah bloatware dihapus, aplikasi inti seperti **`OppoLauncher`** dan **`PhoneManager`** masih menanamkan SDK iklan secara internal (*Branch.io / Disco SDK*, *OPPO Overseas Ad SDK*, `Dynamic_Ad_Excl_EU_US`) yang menampilkan iklan di folder launcher, pencarian, maupun pengelola telepon.

---

## Cara Kerja (`service.sh` + `hosts.block`)
1. **Flag Iklan OEM:** Menyetel `oplus_customize_personalized_search_switch_status=0`, `phone_manager_market_enable=0`, dan `oppo_harass_intercept_mark_number_advertising=0`.
2. **Firewall Per-UID (`iptables` & `ip6tables`):** Membaca UID `com.oppo.launcher` dan `com.coloros.phonemanager` secara dinamis dari `/data/system/packages.list`, lalu memblokir akses keluar IPv4/IPv6 (`-m owner --uid-owner $uid -j REJECT`) agar keduanya tidak dapat mengunduh iklan baru maupun mengirim telemetri, sementara fungsi launcher lokal tetap normal.
3. **Systemless Hosts (`hosts.block`):** Menyisipkan daftar blokir domain iklan OPPO/Realme/HeyTap/Branch.io/Facebook Ads/AdMob ke `/data/adb/modules/hosts/system/etc/hosts` (jika fitur *Systemless hosts* di Magisk App diaktifkan).
4. **Cache iklan lokal tidak dihapus dari service:** menghapus file database Branch milik launcher yang sedang berjalan terbukti menyebabkan crash launcher (race dengan pembukaan DB oleh Branch SDK). Pemblokiran jaringan (butir 2–3) sudah cukup untuk memutus pengiriman telemetri/iklan; file cache lokalnya sendiri jinak.

---

## Kompatibilitas & Kejujuran Pengujian

| Parameter | Status Terverifikasi |
| :--- | :--- |
| **Perangkat Teruji (100% Tested)** | **Realme C15 (`RMX2180` / `RMX2180T2`)**, SoC `MT6765` |
| **Versi Firmware / OS** | **`RMX2180_11.C.13_1130_202207051337`** — **Android 11 / Realme UI 2.0** |
| **Versi Magisk Teruji** | **Magisk `v31.1`** (membutuhkan kernel dengan dukungan `iptables -m owner`) |

> **Catatan Jujur untuk Komunitas:**
> Modul ini **baru benar-benar diuji langsung** pada **1 perangkat dan 1 versi build** di atas (**Android 11 / `RMX2180_11_C.13`**). Kami mohon maaf belum cukup waktu untuk menguji di **Android 10** maupun seri **`RMX` lainnya** (`RMX2185`, `RMX2189`, dll.) karena keterbatasan perangkat fisik.

---

## Komunitas & Masukan
Masukan, bug report, atau pengujian pada varian ROM lain sangat terbuka melalui **GitHub Discussions / Issues** di [`sandikodev/realme-rmx2180`](https://github.com/sandikodev/realme-rmx2180). Untuk diskusi teknis langsung dengan maintainer: `androxoss@hotmail.com`.

---

## Struktur Modul (Siap Git Submodule)

```text
adblock_rmx2180/
├── README.md
├── .gitignore
├── module.prop
├── service.sh
└── hosts.block
```

---

## Changelog
- **2026-12-11 (versionCode 2)** — Loop tunggu `sys.boot_completed` dibatasi ±2 menit agar service tidak bisa menggantung selamanya; sumber modul kini terarsip penuh di repo (sebelumnya hanya di device) dan terpaket sebagai zip terverifikasi. Langkah penghapusan database Branch launcher **dihapus**: menghapus file DB milik proses launcher yang hidup menyebabkan crash `SQLiteReadOnlyDatabaseException` saat Branch SDK membuka databasenya (terverifikasi 2026-12-11); firewall + hosts sudah cukup memutus eksfiltrasinya.
- **v1.0** — Rilis awal: blokir flag OEM, firewall UID `OppoLauncher` & `PhoneManager`, sinkronisasi `hosts.block`, dan pembersihan cache Branch.io/OPOS; terverifikasi di `RMX2180_11_C.13`.
