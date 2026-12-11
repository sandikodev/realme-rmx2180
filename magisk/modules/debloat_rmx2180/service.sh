#!/system/bin/sh
# late_start: remove preload apps that first boot / OOBE installs into
# /data/app (they cannot be bind-masked at post-fs-data because they are
# installed after that phase). Only the explicit packages below are
# touched, and only when their installed path is actually under /data/app:
# OEM preloads plus the regional/Google preload set the OOBE installer
# pushes (Facebook, Lazada, Drive, Videos, YT Music, News, Podcasts,
# Duo, Google One) — all reinstallable from Play Store at any time.
# Personal messengers and other user-chosen apps (e.g. WhatsApp) are
# deliberately NOT in this list; add/remove packages here to taste.
MODDIR=${0%/*}
LOG="/data/adb/debloat_rmx2180.log"

WAITED=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$WAITED" -lt 60 ]; do
  sleep 2
  WAITED=$((WAITED + 1))
done

for pkg in \
  com.coloros.backuprestore \
  com.coloros.gamespaceui \
  com.coloros.onekeylockscreen \
  com.coloros.videoeditor \
  com.heytap.quickgame \
  com.realme.link \
  com.realmestore.app \
  com.realmecomm.app \
  com.facebook.katana \
  com.lazada.android \
  com.google.android.apps.docs \
  com.google.android.videos \
  com.google.android.apps.youtube.music \
  com.google.android.apps.magazines \
  com.google.android.apps.podcasts \
  com.google.android.apps.tachyon \
  com.google.android.apps.subscriptions.red
do
  path=$(pm path "$pkg" 2>/dev/null | head -n 1 | cut -d: -f2)
  case "$path" in
    /data/app/*)
      pm uninstall --user 0 "$pkg" >/dev/null 2>&1 \
        && echo "[debloat] uninstalled data-app OEM junk: $pkg" >> "$LOG" \
        || echo "[debloat] FAILED uninstall: $pkg ($path)" >> "$LOG"
      ;;
    "")
      echo "[debloat] already absent: $pkg" >> "$LOG"
      ;;
    *)
      echo "[debloat] skip non-data-app copy: $pkg ($path)" >> "$LOG"
      ;;
  esac
done
echo "[debloat] service.sh done $(date)" >> "$LOG"
