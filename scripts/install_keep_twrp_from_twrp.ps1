# Jalankan saat HP berada di mode TWRP (adb devices -> recovery)
# dan setelah Magisk di-flash, SEBELUM reboot pertama ke System.
$adb = "adb"
if (Test-Path "C:\Android\Sdk\platform-tools\adb.exe") {
    $adb = "C:\Android\Sdk\platform-tools\adb.exe"
}
& $adb wait-for-device
& $adb shell "mkdir -p /data/adb/modules/keep_twrp/system/vendor/bin"
& $adb push "$PSScriptRoot\..\magisk\modules\keep_twrp\module.prop" /data/adb/modules/keep_twrp/module.prop
& $adb push "$PSScriptRoot\..\magisk\modules\keep_twrp\system\vendor\bin\install-recovery.sh" /data/adb/modules/keep_twrp/system/vendor/bin/install-recovery.sh
& $adb shell "chmod 0644 /data/adb/modules/keep_twrp/module.prop && chmod 0755 /data/adb/modules/keep_twrp/system/vendor/bin/install-recovery.sh && ls -la /data/adb/modules/keep_twrp/ /data/adb/modules/keep_twrp/system/vendor/bin/"
