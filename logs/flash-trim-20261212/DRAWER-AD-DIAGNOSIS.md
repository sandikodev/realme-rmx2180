# Diagnosis Iklan Drawer (kartu Grab) — 2026-12-12

Gejala (screenshot pengguna via ZenLink): di app drawer, di bawah
kolom pencarian, muncul kartu rekomendasi berbayar
(“Grab: Pengiriman Makanan, Transportasi, …”) pada firmware trim
yang seharusnya bersih. Di jalur modul Magisk gejala ini tidak
muncul (hosts + firewall REJECT per-UID aktif); di trim flashable
tidak ada lapisan itu.

## Rantai bukti

1. **Panggilan pemicu teramati live.** Setiap drawer dibuka,
   logcat menunjukkan dari proses launcher:
   `Launcher.NeuronSystem: call mGetRecommendedApps ok`
   (probe `drawer-ad-probe*.txt` sesi ini; probe7 menangkapnya
   bersamaan dengan pembukaan drawer manual pengguna).
2. **Athena BUKAN sumbernya.** `pm disable-user com.coloros.athena`
   + reboot → kartu tetap ada (konfirmasi visual pengguna).
   Athena (uid 1000, `/system/system_ext/app/Athena`) terikat ke
   system_server sebagai `ColorAppServicesManagerClient` +
   `RemoteGuardElfService` — lapisan manajemen aplikasi/keamanan,
   dan memang ter-enable kembali setelah uji.
3. **AppPlatform BUKAN (satu-satunya) sumbernya.** `pm suspend`
   AppPlatform persisten melewati reboot, dan pembukaan drawer
   manual saat suspend tetap menampilkan kartu dengan panggilan
   `mGetRecommendedApps ok` yang baru. (`pm disable-user` pada
   komponen platform ini bahkan direvert sistem saat boot —
   hanya `suspend` yang persisten.) String di AppPlatform.apk
   tidak menunjukkan domain promosi apa pun.
4. **Provider sebenarnya adalah service framework.**
   `service list` → `neuronsystem: com.oplus.neuron.INeuronSystemService`
   (system_server). Implementasinya ada di `oplus-services.jar`
   (`com.android.server.neuron.NeuronSystemService`), stub
   kliennya di `oplus-framework.jar` (string `/recapp`,
   `resolver_recommend`, `showRecommend`). Launcher memuat
   `NeuronSystem` + util rekomendasi (`RecommendUtil`,
   `FooterController`, `AdUtils.isRecommendAd`) di APK-nya
   sendiri (`/system/system_ext/priv-app/OppoLauncher/OppoLauncher.apk`),
   dan memanggil service framework itu — fetch data rekomendasi
   terjadi di sisi system_server, bukan di proses launcher.
   Endpoint persisnya tidak hardcoded terbaca (cloudconfig/
   epona), jadi domain-level dari strings jar = **UNKNOWN**;
   mekanisme provider = **VERIFIED** oleh kombinasi service
   registry + logcat live + uji eliminasi di atas.
5. **Cache tidak bisa dieksklusi penuh**: `pm clear com.oppo.launcher`
   ditolak `ColorClearDataProtectManager` (proteksi OEM), jadi uji
   bersih-cache tidak dapat dijalankan tanpa root/UI manual.
   Namun panggilan `mGetRecommendedApps ok` yang *baru* saat
   drawer dibuka manual setelah reboot (probe7) menunjukkan
   jalur service-nya hidup, bukan sekadar kartu basi.

## Perbaikan yang ditanam ke build trim (belum di-flash)

Di era modul, gejala ini mati karena dua lapis sekaligus
(hosts systemless + REJECT firewall untuk UID launcher). Untuk
trim flashable, lapis yang dapat ditanam native adalah hosts:

- `scripts/build_trimmed_firmware.sh` kini, sebelum hashtree
  system diregenerasi, menambahkan daftar kanonis
  `magisk/modules/adblock_rmx2180/hosts.block` (34 domain
  `0.0.0.0`, bermarker `BEGIN_ADBLOCK_RMX2180`) ke
  `/system/etc/hosts` di dalam image — memakai mekanisme
  debugfs yang sama dengan trim lain, mode 0644, terverifikasi
  marker-nya sesudah penulisan.
- Rilis hasil rebuild: `release-trim-20261212-0836`
  (super `09ef3cb7…`, vbmeta_system `2814a9ce…`,
  vbmeta_vendor `903e227b…`, vbmeta `e32c9508…` tidak berubah,
  boot `9afe3d28…`). Verifikasi offline penuh lolos di dalam
  script (termasuk hosts terkonfirmasi ada di image terbangun).
- **Status klaim: `HYPOTHESIS` terarah, belum `VERIFIED` di device.**
  Hipotesisnya: resolver sistem (netd/bionic) membaca
  `/etc/hosts` untuk semua UID termasuk system_server, sehingga
  fetch NeuronSystemManager ke endpoint CDO/HeyTap gagal dan
  kartu tidak pernah terisi — sama seperti efek hosts di era
  modul. Titik kritis yang bisa menggugurkan: bila service itu
  memakai HttpDNS dengan bootstrap IP hardcoded, hosts saja
  tidak cukup → eskalasi ke varian firewall-init di vendor
  (REJECT per-UID dari init) sebagai fallback. Pembuktian hanya
  bisa terjadi pada flash berikutnya (kartu absen setelah
  drawer dibuka online, termasuk pasca factory reset).

## Alternatif yang ditolak (dan alasannya)

- **Hapus Athena dari partisi** — salah sasaran terbukti
  (uji disable), plus Athena terikat AppServicesManager system.
- **Hapus AppPlatform dari partisi** — bukan sumber (uji suspend),
  komponen platform uid-1000 dengan master-provider untuk
  layanan cloud/akun; risiko regresi tanpa manfaat.
- **Patch APK launcher** — priv-app bertanda tangan platform;
  re-signing testkey memutus privileged permissions.
- **Vendor init iptables REJECT per-UID launcher** — efektif
  meniru firewall modul, tetapi menambah permukaan init/SELinux
  yang rapuh; simpan sebagai eskalasi bila hosts terbukti bolong.

Device ditinggalkan apa adanya pasca-diagnosis: Athena enabled,
AppPlatform unsuspended, data launcher utuh (clear ditolak OEM),
kartu drawer masih bisa tampil di build yang sedang berjalan —
memang begitu sampai flash berikutnya.

## Follow-up flash pertama 0836: label SELinux hosts hilang (diperbaiki di 1755)

Flash 0836 oleh pemilik (skrip `flash_trim.ps1` sendiri) berhasil
penuh, tetapi kartu Grab **tetap muncul** setelah boot. Audit
pasca-flash menemukan cacat implementasi bake hosts, bukan
kegagalan konsepnya:

- Di device: `cat /etc/hosts` dan bahkan `ls -lZ` ditolak
  (Permission denied dari shell), padahal di build stock file
  yang sama terbaca normal.
- Probe DNS: `card-id.heytapmobi.com` dan
  `api-id.cdo.heytapmobi.com` → unknown host (terblokir/tidak
  ada), tetapi `adx.ads.oppomobile.com` tetap ter-resolve ke
  106.3.18.105 dan ter-ping — resolver jatuh ke DNS biasa.
- Penyebab: penulisan ulang hosts via debugfs `rm`+`write`
  menciptakan inode baru **tanpa xattr `security.selinux`**;
  file tak berlabel ditolak dibaca domain resolver/shell.
  Di era modul, overlay Magisk menimpakan file di atas inode
  asli sehingga labelnya utuh — itu sebabnya modul bekerja.

Perbaikan (build 1755): label asli ditangkap dari inode donor
(`ea_list`) dan dipasang kembali ke inode baru via
`ea_set -f` (nilai 26 byte termasuk NUL terminator, persis
stock: `u:object_r:system_file:s0`), diverifikasi di dalam
script sebelum hashtree diregenerasi. Rilis kanonis kini
`release-trim-20261212-1755` (super `c193ad5a…`); 0836 dihapus
dari disk (tersupersede, hash-nya tetap tercatat di laporan
sebelumnya). **Belum di-flash ulang**: uji diskriminatifnya
adalah `ping adx.ads.oppomobile.com` pasca-flash — unknown
host = label+hosts berfungsi; tetap ter-resolve = netd
mengabaikan `/etc/hosts` dan eskalasi ke varian firewall-init
yang terdokumentasi di atas menjadi jalur berikutnya.
