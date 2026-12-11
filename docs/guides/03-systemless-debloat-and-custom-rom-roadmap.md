# 03 — Peta Partisi `super`, Debloat Bersih, & Roadmap Custom ROM `RMX2180`

## 1. Peta 13 Partisi Logis dalam `super` (`RMX2180_11_C.13`)
Dari inspeksi `/dev/block/mapper/` di TWRP:
- Partisi inti Android/MTK: `system` (`dm-0`), `vendor` (`dm-1`), `product` (`dm-2`), `odm` (`dm-3`).
- Partisi khusus Oppo/Realme: `my_product` (`dm-4`), `my_engineering` (`dm-5`), `my_heytap` (`dm-6`), `my_stock` (`dm-7`), `my_region` (`dm-8`), `my_carrier` (`dm-9`), `my_preload` (`dm-10`), `my_company` (`dm-11`), `my_manifest` (`dm-12`).

Catatan penting untuk skrip Magisk:
- `/my_preload`, `/my_stock`, dan `/my_heytap` adalah **mountpoint terpisah** (juga ter-mount di `/mnt/vendor/my_*`).
- Karena itu, debloat *systemless* pada partisi `my_*` dilakukan menggunakan **`post-fs-data.sh`** dengan **`mount -o bind <empty_dir> <target_app_dir>`** sebelum Zygote/PackageManager memindai APK (lihat `modules/debloat_rmx2180/`).

---

## 2. Inventaris Paket `RMX2180_11_C.13` (Hasil Inspeksi Langsung)

### A. Kandidat Aman Dibersihkan (`/my_preload`)
- `Baca_app`, `JNT`, `facebook-appmanager`, `facebook-installer`, `facebook-services`, `AssistantShell`, `GooglePay`, `Google_Lens_app`
- Opsional (pertahankan jika dipakai): `GoogleFiles`, `Photos_app`

### B. Kandidat Aman Dibersihkan (`/my_stock`)
- `AfterSalesService`, `AssistantScreen`, `ChildrenSpace`, `FocusMode`, `GameSpace`, `HealthCheck`, `Karaoke`, `KeKePay`, `KeKeUserCenter`, `Music`, `OppoCompass2`, `OppoOperationManualExp`, `OppoQualityProtect`, `Pictorial`, `RomUpdate` (mencegah OTA menimpa TWRP/root), `SceneMode`, `SceneService`, `SmartDrive`, `SmartSideBar`, `SystemClone`, `WellbeingAssistant`, `realmeMovieShot`, `HeyCast`, `OShare`, `OppoDCS` (telemetri), `PlayAutoInstallConfig`, `OpenID`, `MDSService`, `VideoGallery`
- **JANGAN DIHAPUS (Kritis Sistem/Telepon/UI):** `Contacts`, `InCallUI`, `Mms`, `BlackListApp`, `FileManager`, `Calculator2`, `Clock`, `ColorScreenshot`, `ColorScreenRecorder`, `ColorfulEngine`, `ColorUIEngine`, `ColorLocationProxy`, `FileEncryption`, `OpenCapabilityService`, `MCS`, `LockAssistant`, `SOSHelper`, `OppoSecurityKeyboard`, `OppoGallery2`, serta `OppoCamera` di `/system/app`.

### C. Kandidat di `/my_heytap`
- **Stub aman dibersihkan:** `ARCore_stub`, `AndroidAutoStub`, `GooglePrintRecommendationService`, `GoogleLocationHistory`, `Wellbeing`, `talkback`, `SoundAmplifier`
- **Aplikasi Google opsional:** `Keep`, `CalendarGoogle`, `Gmail2`, `Maps`, `YouTube`, `Chrome`
- **JANGAN DIHAPUS:** `GmsCore`, `GoogleServicesFramework`, `Phonesky` (Play Store), `WebViewGoogle`, `TrichromeLibrary`, `LatinImeGoogle` (Gboard), `GoogleContactsSyncAdapter`, `ConfigUpdater`, `SetupWizard`.

---

## 3. Ekosistem Custom ROM & Kontribusi untuk `RMX2180`
Karena **Realme C11 (`RMX2185`)**, **C12 (`RMX2189`)**, dan **C15 MediaTek (`RMX2180`)** berbagi platform `MT6765` / Helio G35, komunitas menyatukannya di bawah tree `RMX2185`:

- **Device Trees:**
  - `https://github.com/realme-mediatek-dev/android_device_realme_RMX2185`
  - `https://github.com/techyminati/android_device_realme_RMX2185`
  - `https://github.com/Irawans-Android-Lab/device_realme_RMX2185`
- **Vendor Tree:**
  - `https://github.com/techyminati/proprietary_vendor_realme_RMX2185`
- **Kernel Sources (`MT6765`):**
  - `https://github.com/picasso09/android_kernel_RMX2185`
  - `https://github.com/Irawans-Android-Lab/android_kernel_realme_mt6765`
- **Recovery Trees (TWRP / OrangeFox):**
  - `https://github.com/HemanthJabalpuri/twrp_realme_RMX2185`
  - `https://github.com/realme-G35/android_recovery_realme_RMX2185`
- **Prebuilt ROMs:**
  - `https://sourceforge.net/projects/realmec11/files/ROMs/` (LineageOS, PixelExperience, dll.)

### Area Kontribusi Khusus `RMX2180` (vs `RMX2185`)
1. **Fingerprint HAL:** `RMX2180` memiliki sensor sidik jari belakang (tidak ada di `RMX2185`).
2. **Konfigurasi Kamera:** Modul quad-camera `RMX2180` vs dual-camera `RMX2185`.
3. **Profil Baterai & Charging:** `6000 mAh / 18W` (`RMX2180`) vs `5000 mAh / 10W` (`RMX2185`).
4. **Deteksi Model & Overlay:** Pemanfaatan dump asli `RMX2180_11_C.13` (`build.prop`, `dtbo`, `vendor` blobs) untuk PR perbaikan kompatibilitas `RMX2180`.