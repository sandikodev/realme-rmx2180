# Magisk Modules (`magisk/modules/`)

Kumpulan modul Magisk *systemless* hasil riset & verifikasi langsung pada `RMX2180` (`RMX2180_11_C.13`), disusun agar setiap folder modul berdiri sendiri dan siap dijadikan **Git submodule** terpisah.

| Modul | Fungsi Utama | Teruji Di | Status |
| :--- | :--- | :--- | :--- |
| **[keep_twrp/](keep_twrp/README.md)** | Mencegah Stock ROM menimpa TWRP lewat overlay `/vendor/bin/install-recovery.sh` (`exit 0`) | `RMX2180_11_C.13` (Android 11, Magisk `v25.1` & `v31.1`) | Teruji |
| **[debloat_rmx2180/](debloat_rmx2180/README.md)** | Debloat *systemless* 95 target (bloatware, adware, telemetri) di partisi dinamis `my_*` & `system_ext` via `mount -o bind` | `RMX2180_11_C.13` (Android 11, Magisk `v25.1` & `v31.1`) | Teruji |
| **[adblock_rmx2180/](adblock_rmx2180/README.md)** | Pemblokiran iklan & telemetri mendalam (`hosts.block`, firewall UID `OppoLauncher` & `PhoneManager`, flag OEM, cache Branch/OPOS) | `RMX2180_11_C.13` (Android 11, Magisk `v31.1`) | Teruji |

> **Catatan:** Kedua modul baru diuji langsung pada **Realme C15 `RMX2180` Android 11 (`RMX2180_11_C.13`)** — belum diuji pada Android 10 atau seri RMX lainnya. Untuk bantuan pengerjaan perangkat (termasuk merek/seri lain), hubungi **Matrix Care and Services (`0882007952010`)** dengan dukungan donasi seikhlasnya (mis. via **Trakteer**).

## Cara Packing Menjadi Zip Flashable (Magisk App)
Masuk ke direktori masing-masing modul lalu zip isinya (tanpa folder induk):
```bash
cd magisk/modules/keep_twrp && zip -r ../keep_twrp-v1.0.zip module.prop system/
cd magisk/modules/debloat_rmx2180 && zip -r ../debloat_rmx2180-v1.0.zip module.prop post-fs-data.sh empty/
```
