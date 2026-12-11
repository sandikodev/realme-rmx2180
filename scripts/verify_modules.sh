#!/system/bin/sh
# Post-install verification for the RMX2180 Magisk modules.
# Run in booted Android as root, e.g.:
#   adb shell "su -c 'sh /data/local/tmp/verify_modules.sh'"
# (or from TWRP root shell after mounting /data; checks that need a
# booted system -- iptables, pm -- are skipped gracefully there via
# the pm/iptables availability guards below.)
PASS=0; FAIL=0
ok()   { echo "PASS: $1"; PASS=$((PASS + 1)); }
bad()  { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }
have() { command -v "$1" >/dev/null 2>&1; }

echo "== debloat_rmx2180 =="
LOG=/data/adb/debloat_rmx2180.log
if [ -f "$LOG" ]; then
  echo "log: $(cat "$LOG")"
  if grep -q "applied=" "$LOG"; then ok "debloat log present with applied count"; else bad "debloat log has no applied count"; fi
else
  bad "debloat log missing ($LOG) - module not yet run (reboot first)"
fi
for d in /my_stock/app/GameSpace /system/system_ext/app/OTA /my_stock/app/MCS /my_stock/priv-app/OppoDCS /my_stock/priv-app/SmartDrive /my_stock/priv-app/SystemClone /my_stock/app/OpenID; do
  if [ -d "$d" ] && [ -z "$(ls -A "$d" 2>/dev/null)" ]; then ok "masked: $d"; else bad "not masked: $d"; fi
done
if [ -f /my_heytap/priv-app/GoogleRestore/GoogleRestore.apk ]; then ok "GoogleRestore present (OOBE-critical)"; else bad "GoogleRestore MISSING (Setup Wizard will crash)"; fi
if have pm; then
  if pm path com.google.android.apps.restore >/dev/null 2>&1; then ok "pm: com.google.android.apps.restore installed"; else bad "pm: restore app missing"; fi
  if pm path com.nearme.statistics.rom >/dev/null 2>&1; then bad "pm: com.nearme.statistics.rom still installed (debloat inactive?)"; else ok "pm: statistics package absent (masked)"; fi
fi
for p in com.facebook.katana com.lazada.android com.coloros.backuprestore; do
  have pm || break
  if pm path "$p" >/dev/null 2>&1; then bad "pm: preload still installed: $p"; else ok "preload gone: $p"; fi
done

echo "== adblock_rmx2180 =="
if have iptables; then
  for pkg in com.oppo.launcher com.coloros.phonemanager; do
    uid=$(awk -v p="$pkg" '$1==p {print $2; exit}' /data/system/packages.list 2>/dev/null)
    if [ -n "$uid" ] && iptables -L OUTPUT -n 2>/dev/null | grep -q "UID match $uid"; then
      ok "firewall REJECT present for $pkg (uid $uid)"
    else
      bad "firewall rule missing for $pkg (uid=${uid:-unknown})"
    fi
  done
fi
if grep -q "BEGIN_ADBLOCK_RMX2180" /data/adb/modules/hosts/system/etc/hosts 2>/dev/null; then
  ok "systemless hosts contains adblock block"
elif [ -d /data/adb/modules/hosts ]; then
  bad "hosts module present but adblock block not synced (service.sh appends at boot; check its log)"
else
  echo "SKIP: hosts module not installed (enable Systemless hosts in Magisk app)"
fi

echo "== keep_twrp =="
if grep -q "^exit 0" /vendor/bin/install-recovery.sh 2>/dev/null; then
  ok "install-recovery.sh overlay (exit 0) effective"
else
  bad "/vendor/bin/install-recovery.sh is NOT the keep_twrp overlay"
fi

echo "== summary: $PASS PASS, $FAIL FAIL =="
[ "$FAIL" = "0" ]
