#!/system/bin/sh
MODDIR=${0%/*}
LOG="/data/adb/adblock_rmx2180.log"
echo "[adblock] service start $(date)" > "$LOG" 2>/dev/null || LOG=/dev/null

# Wait until Android finishes booting (capped at ~2 minutes so a
# stuck boot property can never hang the service forever)
WAITED=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$WAITED" -lt 60 ]; do
  sleep 2
  WAITED=$((WAITED + 1))
done

# 1. Disable OEM ad/personalized search flags
settings put system oplus_customize_personalized_search_switch_status 0
settings put system phone_manager_market_enable 0
settings put secure oppo_harass_intercept_mark_number_advertising 0

# 2. Firewall OppoLauncher & PhoneManager from internet (IPv4 + IPv6)
for pkg in com.oppo.launcher com.coloros.phonemanager; do
  uid=$(awk -v p="$pkg" '$1==p {print $2; exit}' /data/system/packages.list 2>/dev/null)
  if [ -n "$uid" ]; then
    iptables -C OUTPUT -m owner --uid-owner "$uid" -j REJECT 2>/dev/null || \
      iptables -I OUTPUT -m owner --uid-owner "$uid" -j REJECT 2>/dev/null
    ip6tables -C OUTPUT -m owner --uid-owner "$uid" -j REJECT 2>/dev/null || \
      ip6tables -I OUTPUT -m owner --uid-owner "$uid" -j REJECT 2>/dev/null
  fi
done

echo "[adblock] firewall rules ensured for launcher/phonemanager" >> "$LOG"

# 3. Sync hosts.block into Magisk Systemless Hosts if enabled
MAGISK_HOSTS="/data/adb/modules/hosts/system/etc/hosts"
if [ -f "$MAGISK_HOSTS" ] && [ -f "$MODDIR/hosts.block" ]; then
  if ! grep -q "BEGIN_ADBLOCK_RMX2180" "$MAGISK_HOSTS" 2>/dev/null; then
    cat "$MODDIR/hosts.block" >> "$MAGISK_HOSTS"
    echo "[adblock] hosts block appended" >> "$LOG"
  else
    echo "[adblock] hosts block already present" >> "$LOG"
  fi
else
  echo "[adblock] hosts sync skipped (systemless hosts not enabled)" >> "$LOG"
fi
echo "[adblock] service done $(date)" >> "$LOG"

# 4. NOTE: deliberately do NOT delete OppoLauncher's Branch databases
# here. They belong to the live launcher process; unlinking them at
# late_start races with the launcher's own DB opens and crashes it
# (SQLiteReadOnlyDatabaseException in BranchInit, observed 2026-12-11).
# The hosts block + per-UID firewall above already cut exfiltration;
# the local cache files themselves are harmless.
