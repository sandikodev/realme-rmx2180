Magisk app APK (v31.1, matching the patched boot daemon on RMX2180).

Source (official): https://github.com/topjohnwu/Magisk/releases/download/v31.1/Magisk-v31.1.apk
SHA256: 89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7
Size:   10679283 bytes

The APK binary is gitignored (*.apk) - re-download from the URL above and
verify against the SHA256 here before installing on a device. It is used to
initialize the Magisk environment after a factory reset (the patched boot
image alone does not create /data/adb/magisk until the app runs once).
