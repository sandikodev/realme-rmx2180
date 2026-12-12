# Magisk Modules (`magisk/modules/`)

Kumpulan modul Magisk *systemless* hasil riset & verifikasi langsung pada `RMX2180` (`RMX2180_11_C.13`), disusun agar setiap folder modul berdiri sendiri dan siap dijadikan **Git submodule** terpisah.

| Modul | Fungsi Utama | Teruji Di | Status |
| :--- | :--- | :--- | :--- |
| **[keep_twrp/](keep_twrp/README.md)** | Mencegah Stock ROM menimpa TWRP lewat overlay `/vendor/bin/install-recovery.sh` (`exit 0`) | `RMX2180_11_C.13` (Android 11, Magisk `v25.1` & `v31.1`) | Teruji |
| **[debloat_rmx2180/](debloat_rmx2180/README.md)** | Debloat *systemless* 95 target (bloatware, adware, telemetri) di partisi dinamis `my_*` & `system_ext` via `mount -o bind` | `RMX2180_11_C.13` (Android 11, Magisk `v25.1` & `v31.1`) | Teruji |
| **[adblock_rmx2180/](adblock_rmx2180/README.md)** | Pemblokiran iklan & telemetri mendalam (`hosts.block`, firewall UID `OppoLauncher` & `PhoneManager`, flag OEM, cache Branch/OPOS) | `RMX2180_11_C.13` (Android 11, Magisk `v31.1`) | Teruji |

> **Catatan:** Ketiga modul baru diuji langsung pada **Realme C15 `RMX2180` Android 11 (`RMX2180_11_C.13`)** — belum diuji pada Android 10 atau seri RMX lainnya. Untuk diskusi, laporan uji, atau masukan komunitas, gunakan tab **Discussions / Issues** di repositori GitHub ([`sandikodev/realme-rmx2180`](https://github.com/sandikodev/realme-rmx2180)).

## Cara Packing Menjadi Zip Flashable (Magisk App)
Gunakan builder deterministik dari root repositori (`make modules` atau `python3 scripts/build_module_zips.py`) agar seluruh zip (`debloat_rmx2180-20261211.zip`, `adblock_rmx2180-20261211.zip`, `keep_twrp-20261211.zip`) beserta checksum `magisk/ZIPS.sha256` cocok 1:1:
```bash
make modules
```
