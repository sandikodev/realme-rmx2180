# Engineering Methodology, Multi-Device Roadmap & Redox OS Vision

Dokumen ini merangkum pola kerja diagnostik yang dibangun selama rekayasa **Realme C15 (`RMX2180`)** agar dapat direplikasi ke berbagai perangkat lain, sekaligus mendokumentasikan arah riset jangka panjang yang sedang dijajaki oleh maintainer (`Sandikodev`).

---

## 1. Metodologi Standar Lintas-Perangkat (*Forensics-First Engineering*)

Pendekatan di repository ini dirancang tidak bergantung pada satu tipe HP saja, melainkan sebagai kerangka kerja baku setiap menangani perangkat baru:

1. **Read-Only Hardware & Partition Forensics:**
   - Pemetaan SoC, bootloader lock/unlock vector (BROM / EDL / Fastboot), skema partisi dinamis `super`, deskriptor AVB 2.0, serta cadangan partisi identitas/kalibrasi (`nvram`, `nvdata`, `persist`, `seccfg`) sebelum menyentuh satu byte pun.
2. **Reproducible Runtime Baseline:**
   - Pengambilan `logcat` penuh (termasuk radio/events/crash), `dumpsys` (`meminfo`, `procstats`, `dropbox`, `power`, `alarm`, `battery_stats`), status ZRAM, dan thermal baseline tanpa mengubah sistem terlebih dahulu.
3. **Surgical Root-Cause Fixing:**
   - Membedakan dengan tegas masalah yang berasal dari:
     - **Hardware / fisik** (mis. `CARD_IO_ERROR` akibat dudukan tray SIM yang memicu lonjakan CPU `mtkfusionrild` & `sim_hot_plug` wakelock),
     - **Bloatware / telemetri userspace** (dipangkas bersih dengan guardrail komponen inti OOBE/WhatsApp),
     - **Caller framework** ke layanan yang dipangkas (diperbaiki di level bytecode Dalvik / konfigurasi XML OEM tanpa mematikan SELinux atau dm-verity).
4. **Deterministic Offline Repack & Verification Gates:**
   - Memverifikasi integritas DEX (`code_item` & instruction walk), label `security.selinux`, `e2fsck` seluruh partisi, dan rantai `avbtool verify_image` **sebelum** menyentuh perangkat nyata.

---

## 2. Roadmap Lanjutan (`RMX2180` & Perangkat Lain)

- **Fase 1–7 Perf Engineering (`docs/research/rmx2180-perf-engineering/`):**
  - Benchmark discharge baterai non-charging (*screen-off idle drain* & *active navigation drain* untuk skenario harian seperti Maps, Gojek/Grab, dan WhatsApp).
  - Evaluasi A/B algoritma kompresi ZRAM (`lz4` vs `zstd` bila didukung kernel) dan profil governor `schedutil`.
- **Replikasi Lintas-Perangkat:**
  - Menerapkan pola *offline super trim + DEX root-cause patcher + native recovery persistence* untuk perangkat MediaTek MT6765/MT6768/Helio lain serta perangkat yang memiliki skema partisi dinamis Android 11+.
- **Kolaborasi Terbuka:**
  - Repo ini terbuka lebar bagi kontributor lain untuk mengusulkan perbaikan, membagikan hasil tes lapangan, atau bahkan mengadopsi & melanjutkan pemeliharaan apabila maintainer utama berhalangan.

---

## 3. Arah Riset Jangka Panjang: Redox OS & Android Runtime Ecosystem

Di luar pemeliharaan Android berbasis Linux, maintainer (`Sandikodev`) juga sedang meneliti **Redox OS** (sistem operasi microkernel berbasis Rust) untuk dua target eksplorasi:

1. **Porting Hardware Redox OS ke Perangkat Mobile (`ARM64` / termasuk eksplorasi awal `RMX2180`):**
   - Mempelajari arsitektur bootloader `MT6765G` (LK, device tree / FDT, memori map, UART/framebuffer bawaan, serta inisialisasi awal kernel ARM64) sebagai bahan riset bagaimana microkernel modern seperti Redox OS dapat dijalankan langsung di perangkat keras smartphone terjangkau.
2. **Dukungan Ekosistem Toolchain & Runtime Android (`JVM` / `ART`) di Atas Redox OS *(Target Jangka Pendek–Menengah)*:**
   - Riset kompatibilitas subsistem POSIX/syscall, memori shared/ashmem, binder IPC konseptual, serta lingkungan toolchain agar runtime Java/Android (`JVM` dan komponen `ART` / ekosistem developer Android) dapat diteliti dan dijalankan di lingkungan Redox OS.

> [!NOTE]
> **Status Bagian 3:** Jalur riset **Redox OS** dan dukungan runtime **JVM/ART** adalah **rencana eksplorasi & riset aktif** (belum menjadi image siap pakai untuk `RMX2180`). Seluruh rilis firmware stabil saat ini tetap berbasis **Linux 4.19.127+ / Android 11 (`RMX2180_11_C.13`)**. Kontributor dengan minat Rust, microkernel ARM64, maupun Android runtime sangat dipersilakan berdiskusi di tab **Discussions / Issues**.
