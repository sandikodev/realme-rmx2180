#!/usr/bin/env bash
# Build a permanently trimmed C.13 super image (no Magisk suppression):
# unpack the device super backup, delete the debloat target dirs inside
# each logical partition, regenerate dm-verity hashtrees for system,
# product and vendor, re-sign the vbmeta chain with the AVB testkey,
# and repack super with byte-identical geometry.
#
# Vendor change (native TWRP persistence, no Magisk needed):
# /vendor/bin/install-recovery.sh is replaced with a no-op (exit 0) —
# the same payload the keep_twrp Magisk module overlays. Stock ROM's
# vendor_flash_recovery service runs it every boot and would otherwise
# overwrite a custom recovery partition back to stock; with the script
# neutered inside the verity-protected vendor image itself, a flashed
# TWRP persists across boots natively. vbmeta_vendor is therefore
# re-signed with the testkey and chained to the testkey in top vbmeta.
#
# Inputs (inside repo or via env):
#   SRC_SUPER: path to donor TWRP super.emmc.win (if moved to private archive,
#              pass SRC_SUPER=/path/to/super.emmc.win; stock fallback is backup/).
#   tools/android-lp/{lpmake,lpunpack,lpdump,simg2img}
#   tools/avb/avbtool.py + test/data/testkey_rsa2048.pem
#   firmware/extracted/c13/images/{vbmeta.img,dtbo.img}  (stock, for descriptors)
#   magisk/modules/debloat_rmx2180/post-fs-data.sh       (trim list source)
#
# Run as a regular user - NO root needed (debugfs offline edits, no
# loop mounts; root-owned outputs caused permission friction for every
# follow-up step, so least-privilege is now the design):
#   bash scripts/build_trimmed_firmware.sh
# Output: firmware/release-trim-<stamp>/
#   (super.img, vbmeta.img, vbmeta_system.img, vbmeta_vendor.img,
#    stock boot.img, SHA256SUMS.txt, README.txt, lpdump before/after)
# dtbo is deliberately NOT touched: its stock AVB hash descriptor is
# copied verbatim into the new top vbmeta (see verification notes below).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_SUPER="${SRC_SUPER:-$ROOT/backup/twrp-donor-20261211/2026-12-11--06-06-02/super.emmc.win}"
EXPECT_SUPER_SHA256="db89ac9ca5bf4e09a902d59fe8ffabb287fd4809d5195b18d4a79d7c8ecded25"
LP="$ROOT/tools/android-lp"
AVB="python3 $ROOT/tools/avb/avbtool.py"
TESTKEY="$ROOT/tools/avb/test/data/testkey_rsa2048.pem"
STOCK_VBMETA="$ROOT/firmware/extracted/c13/images/vbmeta.img"
STOCK_VBMETA_SYS="$ROOT/firmware/extracted/c13/images/vbmeta_system.img"
STOCK_VBMETA_VENDOR="$ROOT/firmware/extracted/c13/images/vbmeta_vendor.img"
STOCK_DTBO="$ROOT/firmware/extracted/c13/images/dtbo.img"
STOCK_BOOT="$ROOT/firmware/extracted/c13/images/boot.img"
WORK="$ROOT/firmware/build-trim/work"
STAMP="$(date +%Y%m%d-%H%M)"
OUTDIR="$ROOT/firmware/release-trim-$STAMP"
export PATH="$LP:$PATH"

if [ "$(id -u)" = "0" ]; then
  echo "WARNING: running as root — outputs will be root-owned and block later user-level steps. Re-run as your regular user instead." >&2
fi
echo "== verify source super =="
actual="$(sha256sum "$SRC_SUPER" | awk '{print $1}')"
[ "$actual" = "$EXPECT_SUPER_SHA256" ] || { echo "FATAL: SRC_SUPER sha256 mismatch: $actual" >&2; exit 1; }
echo "src super ok: $actual"
rm -rf "$WORK"
mkdir -p "$WORK/unpacked" "$WORK/verify" "$WORK/tmp"
export TMPDIR="$WORK/tmp"
cp "$SRC_SUPER" "$WORK/super_stock.img"

echo "== capture stock geometry =="
lpdump "$WORK/super_stock.img" > "$WORK/lpdump_stock.txt"
python3 - "$WORK/lpdump_stock.txt" > "$WORK/geometry.env" <<'PYEOF'
import re, sys
txt = open(sys.argv[1]).read()
parts = re.findall(r"Name: (\S+)\n  Group: (\S+)\n  Attributes: (\S+)\n  Extents:\n((?:    .*\n)+)", txt)
total = 0
for name, grp, attr, ext in parts:
    secs = sum(int(b)-int(a)+1 for a, b in re.findall(r"(\d+) \.\. (\d+) linear", ext))
    print(f"SIZE_{name}={secs*512}")
    total += secs*512
m = re.search(r"Partition name: super\n  First sector: \d+\n  Size: (\d+) bytes", txt)
assert m, "super device size not found in lpdump"
print(f"SUPER_DEVICE_SIZE={m.group(1)}")
g = re.search(r"Name: main\n  Maximum size: (\d+) bytes", txt)
print(f"GROUP_MAIN_SIZE={g.group(1)}")
print('PARTITION_NAMES="' + ' '.join(p[0] for p in parts) + '"')
PYEOF
# shellcheck disable=SC1090
source "$WORK/geometry.env"
echo "super device size: $SUPER_DEVICE_SIZE, group: $GROUP_MAIN_SIZE"

echo "== unpack logical partitions =="
lpunpack "$WORK/super_stock.img" "$WORK/unpacked" >/dev/null
rm -f "$WORK/super_stock.img"
ls -lh "$WORK/unpacked" | head -n 20

echo "== erase old AVB footers (system/product/vendor) =="
for p in system product vendor; do
  $AVB erase_footer --image "$WORK/unpacked/$p.img"
done

echo "== trim targets inside partition images =="
python3 - "$ROOT" "$WORK/unpacked" <<'PYEOF'
import os, re, subprocess, sys, pathlib
root = pathlib.Path(sys.argv[1]); unpacked = pathlib.Path(sys.argv[2]); mnt_root = pathlib.Path(sys.argv[3]) if len(sys.argv) > 3 else None
script = (root / "magisk/modules/debloat_rmx2180/post-fs-data.sh").read_text()
targets = []
inloop = False
for line in script.splitlines():
    if line.strip().startswith("for target in"): inloop = True; continue
    if inloop:
        if line.strip() == "do": break
        t = line.strip().rstrip("\\").strip()
        if t and not t.startswith("#"): targets.append(t)
# Corrected paths (verified absent at app/, present at priv-app/ on C.13):
targets = [t.replace("/my_stock/app/SmartDrive", "/my_stock/priv-app/SmartDrive")
              .replace("/my_stock/app/SystemClone", "/my_stock/priv-app/SystemClone") for t in targets]
# Guardrail: never trim OOBE-critical packages.
targets = [t for t in targets if "GoogleRestore" not in t and "OobConfig" not in t]
# Preload staging dirs installed to /data/app during OOBE. The
# WhatsApp stub inside /my_preload/del-app/whatsapp is PRESERVED
# (expanded per-child in the trim loop below): established module
# policy is to never touch WhatsApp, a user-chosen messenger.
extra = ["/my_preload/del-app", "/my_region/del-app", "/my_stock/del-app"]
all_targets = targets + extra

def partition_for(t):
    for prefix, part in [("/my_preload/", "my_preload"), ("/my_stock/", "my_stock"),
                         ("/my_heytap/", "my_heytap"), ("/my_region/", "my_region"),
                         ("/my_product/", "my_product"), ("/product/", "product")]:
        if t.startswith(prefix):
            return part, t[len(prefix):]
    if t.startswith("/system/"):
        # In-image layout: /system/... paths live under the system/
        #subdir of the image (root /system_ext is a symlink into it).
        return "system", t[1:]
    return None, None

by_part = {}
for t in all_targets:
    part, rel = partition_for(t)
    if part: by_part.setdefault(part, []).append((t, rel))

# Trim via debugfs (userspace ext2fs), deliberately NOT via loop mount:
# the WSL2 kernel refuses RDWR mounts of these OEM images
# ("unsupported optional features (4000)" / csum_seed), while debugfs
# edits them fine offline and preserves all other metadata.
def dbg_ls(img, path):
    out = subprocess.run(["debugfs", "-R", f"ls -p {path}", str(img)],
                         capture_output=True, text=True).stdout
    entries = []
    for line in out.splitlines():
        f = line.split("/")
        if len(f) >= 6 and f[5]:
            entries.append((f[5], f[2]))
    return entries

def collect(img, path, files, dirs):
    for name, mode in dbg_ls(img, path):
        if name in (".", ".."):
            continue
        child = path.rstrip("/") + "/" + name
        if mode.startswith("04"):
            collect(img, child, files, dirs)
            dirs.append(child)
        else:
            files.append(child)

present_targets = []
for part, items in sorted(by_part.items()):
    img = unpacked / f"{part}.img"
    cmds = []
    removed = absent = 0
    expanded = []
    for full, rel in items:
        if full == "/my_preload/del-app":
            kept = []
            for name, _mode in dbg_ls(img, "/del-app"):
                if name in (".", ".."):
                    continue
                if name == "whatsapp":
                    kept.append(name)
                    continue
                expanded.append((f"/my_preload/del-app/{name}", f"del-app/{name}"))
            print(f"PRESERVE {part} <- /my_preload/del-app/{kept} (WhatsApp stub, module policy)")
            if not kept:
                raise SystemExit("expected whatsapp stub inside /my_preload/del-app not found - refusing to guess")
        else:
            expanded.append((full, rel))
    for full, rel in expanded:
        vpath = "/" + rel
        parent = os.path.dirname(vpath) or "/"
        listing = dbg_ls(img, parent)
        names = [n for n, m in listing]
        base = os.path.basename(vpath)
        if base not in names:
            absent += 1
            print(f"ABSENT  {part} <- {full}")
            continue
        mode = [m for n, m in listing if n == base][0]
        files_list, dirs_list = [], []
        if mode.startswith("04"):
            collect(img, vpath, files_list, dirs_list)
            dirs_list.append(vpath)
        else:
            files_list.append(vpath)
        for fp in sorted(files_list, key=lambda s: s.count("/"), reverse=True):
            cmds.append(f"rm {fp}")
        for dp in sorted(dirs_list, key=lambda s: s.count("/"), reverse=True):
            cmds.append(f"rmdir {dp}")
        removed += 1
        present_targets.append((part, full, rel))
        print(f"TRIMMED {part} <- {full} ({len(files_list)} files, {len(dirs_list)} dirs)")
    if cmds:
        cmdfile = unpacked / f".trim-{part}.cmds"
        cmdfile.write_text("\n".join(cmds) + "\n")
        r = subprocess.run(["debugfs", "-w", "-f", str(cmdfile), str(img)],
                           capture_output=True, text=True)
        if r.returncode != 0:
            print(r.stdout[-2000:], r.stderr[-2000:])
            raise SystemExit(f"debugfs trim failed on {part}")
        cmdfile.unlink(missing_ok=True)
    subprocess.run(["e2fsck", "-f", "-y", str(img)], check=False,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(f"{part}: removed={removed} absent={absent}")

# Post-trim gate: every originally-present target must now be gone, and
# the OOBE-critical packages must still be present (guardrail).
still_present = []
for part, full, rel in present_targets:
    img = unpacked / f"{part}.img"
    vpath = "/" + rel
    parent = os.path.dirname(vpath) or "/"
    names = [n for n, m in dbg_ls(img, parent)]
    if os.path.basename(vpath) in names:
        still_present.append(f"{part} <- {full}")
if still_present:
    raise SystemExit(f"TRIM INCOMPLETE, still present: {still_present}")
print(f"post-trim gate: all {len(present_targets)} present targets confirmed gone")
heytap_names = [n for n, m in dbg_ls(unpacked / "my_heytap.img", "/priv-app")]
for critical in ("GoogleRestore", "OobConfig"):
    if critical not in heytap_names:
        raise SystemExit(f"GUARDRAIL VIOLATION: {critical} missing from my_heytap/priv-app")
print("guardrail: GoogleRestore + OobConfig still present in my_heytap/priv-app")
wa_names = [n for n, m in dbg_ls(unpacked / "my_preload.img", "/del-app")]
if "whatsapp" not in wa_names:
    raise SystemExit("GUARDRAIL VIOLATION: WhatsApp stub /my_preload/del-app/whatsapp was trimmed")
wa_files = [n for n, m in dbg_ls(unpacked / "my_preload.img", "/del-app/whatsapp")]
if "whatsapp.apk" not in wa_files:
    raise SystemExit(f"GUARDRAIL VIOLATION: whatsapp.apk missing, found {wa_files}")
print(f"guardrail: WhatsApp stub preserved in /my_preload/del-app (remaining: {wa_names})")
PYEOF

echo "== bake adblock hosts into /system/etc/hosts (native drawer-ads fix) =="
# Diagnosed 2026-12-12: the launcher drawer Grab/recommendation card is
# fed by the framework NeuronSystemManager service (oplus-services.jar),
# NOT by Athena/AppPlatform (disabling either left the card intact).
# The Magisk module era suppressed it via hosts+firewall; for the
# flashable trim we bake the same canonical domain list (single source:
# magisk/modules/adblock_rmx2180/hosts.block) into the system image's
# /etc/hosts before the system hashtree is regenerated — the resolver
# honors it system-wide, no runtime module needed. Pending on-device
# verification at flash time (hosts efficacy vs HttpDNS paths).
HOSTS_SRC="$ROOT/magisk/modules/adblock_rmx2180/hosts.block"
SYSIMG="$WORK/unpacked/system.img"
HOSTS_PATH=""
for cand in /system/etc/hosts /etc/hosts; do
  if debugfs -R "stat $cand" "$SYSIMG" >/dev/null 2>&1; then HOSTS_PATH="$cand"; break; fi
done
[ -n "$HOSTS_PATH" ] || { echo "FATAL: hosts file not found in system image" >&2; exit 1; }
debugfs -R "dump $HOSTS_PATH $WORK/hosts.current" "$SYSIMG" >/dev/null 2>&1
# Preserve the original SELinux label: rm+write creates a NEW inode
# without security.selinux xattr, and the resolver then cannot read
# the file (observed live 2026-12-12: cat/ stat on /etc/hosts denied,
# adx.ads.oppomobile.com still resolved despite the baked entry,
# while card-id/api-id.cdo were blocked). Capture the stock label
# bytes and re-apply them to the replacement inode below.
debugfs -R "ea_get $HOSTS_PATH security.selinux" "$SYSIMG" > "$WORK/hosts-ea.txt" 2>/dev/null || true
python3 - "$WORK/hosts-ea.txt" "$WORK/hosts-selinux.value" <<'PYEOF'
import re, sys
txt = open(sys.argv[1]).read()
m = re.search(r'security\.selinux \(\d+\) = "(.*)"', txt)
assert m, f"FATAL: failed to parse security.selinux from ea_get: {txt!r}"
raw = m.group(1).encode().decode("unicode_escape").encode("latin1")
open(sys.argv[2], "wb").write(raw)
print(f"hosts SELinux label preserved: {raw!r}")
PYEOF
if grep -q "BEGIN_ADBLOCK_RMX2180" "$WORK/hosts.current"; then
  echo "hosts already contain adblock block, skipping"
else
  { cat "$WORK/hosts.current"; [ -n "$(tail -c 1 "$WORK/hosts.current")" ] && echo; cat "$HOSTS_SRC"; } > "$WORK/hosts.new"
  debugfs -w -R "rm $HOSTS_PATH" "$SYSIMG" >/dev/null 2>&1
  debugfs -w -R "write $WORK/hosts.new $HOSTS_PATH" "$SYSIMG" >/dev/null 2>&1
  debugfs -w -R "sif $HOSTS_PATH mode 0100644" "$SYSIMG" >/dev/null 2>&1
  debugfs -w -R "sif $HOSTS_PATH uid 0" "$SYSIMG" >/dev/null 2>&1
  debugfs -w -R "sif $HOSTS_PATH gid 0" "$SYSIMG" >/dev/null 2>&1
  debugfs -w -R "ea_set -f $WORK/hosts-selinux.value $HOSTS_PATH security.selinux" "$SYSIMG" >/dev/null 2>&1
  e2fsck -f -y "$SYSIMG" >/dev/null 2>&1 || [ $? -le 1 ]
fi
debugfs -R "cat $HOSTS_PATH" "$SYSIMG" 2>/dev/null | grep -q "BEGIN_ADBLOCK_RMX2180" \
  || { echo "FATAL: baked hosts verification failed" >&2; exit 1; }
debugfs -R "ea_get $HOSTS_PATH security.selinux" "$SYSIMG" 2>/dev/null | grep -q "u:object_r:system_file:s0" \
  || { echo "FATAL: baked hosts lost its SELinux label (resolver would ignore it)" >&2; exit 1; }
echo "hosts baked into system image ($HOSTS_PATH): $(debugfs -R "cat $HOSTS_PATH" "$SYSIMG" 2>/dev/null | grep -c '^0\.0\.0\.0') blocked domains"

echo "== patch framework JARs (CalendarProvider ANR, system_server WTFs, DeepThinker & OplusStatistics) =="
mkdir -p "$WORK/fw_jars" "$WORK/fw_verify" "$WORK/fw_selinux"
declare -A FW_JARS=(
  [oplus-services.jar]="/system/framework/oplus-services.jar"
  [services.jar]="/system/framework/services.jar"
  [coloros-internal-services.jar]="/system/framework/coloros-internal-services.jar"
  [oplus-service-jobscheduler.jar]="/system/framework/oplus-service-jobscheduler.jar"
  [oppo-wifi-service.jar]="/system/system_ext/framework/oppo-wifi-service.jar"
  [oplus-telephony-common.jar]="/system/system_ext/framework/oplus-telephony-common.jar"
)
STALE_OATS=(
  "/system/framework/oat/arm64/oplus-services.odex"
  "/system/framework/oat/arm64/oplus-services.vdex"
  "/system/framework/oat/arm64/services.art"
  "/system/framework/oat/arm64/services.odex"
  "/system/framework/oat/arm64/services.vdex"
  "/system/framework/oat/arm64/coloros-internal-services.odex"
  "/system/framework/oat/arm64/coloros-internal-services.vdex"
  "/system/framework/oat/arm64/oplus-service-jobscheduler.odex"
  "/system/framework/oat/arm64/oplus-service-jobscheduler.vdex"
  "/system/system_ext/framework/oat/arm64/oppo-wifi-service.odex"
  "/system/system_ext/framework/oat/arm64/oppo-wifi-service.vdex"
  "/system/system_ext/framework/oat/arm64/oplus-telephony-common.odex"
  "/system/system_ext/framework/oat/arm64/oplus-telephony-common.vdex"
)

for jname in "${!FW_JARS[@]}"; do
  jpath="${FW_JARS[$jname]}"
  debugfs -R "stat $jpath" "$SYSIMG" 2>/dev/null | grep -q "Inode:" || { echo "FATAL: missing $jpath in system image" >&2; exit 1; }
  debugfs -R "dump $jpath $WORK/fw_jars/$jname" "$SYSIMG" >/dev/null 2>&1
  debugfs -R "ea_get $jpath security.selinux" "$SYSIMG" > "$WORK/fw_selinux/$jname.ea" 2>/dev/null || true
  python3 - "$WORK/fw_selinux/$jname.ea" "$WORK/fw_selinux/$jname.val" <<'PYEOF'
import re, sys
txt = open(sys.argv[1]).read()
m = re.search(r'security\.selinux \(\d+\) = "(.*)"', txt)
assert m, f"FATAL: failed to parse security.selinux for {sys.argv[1]}: {txt!r}"
raw = m.group(1).encode().decode("unicode_escape").encode("latin1")
open(sys.argv[2], "wb").write(raw)
PYEOF
done

python3 "$ROOT/scripts/patch_framework_dex.py" "$WORK/fw_jars"

{
  for oat in "${STALE_OATS[@]}"; do
    echo "rm $oat"
  done
  for jname in "${!FW_JARS[@]}"; do
    jpath="${FW_JARS[$jname]}"
    echo "rm $jpath"
    echo "write $WORK/fw_jars/$jname $jpath"
    echo "sif $jpath mode 0100644"
    echo "sif $jpath uid 0"
    echo "sif $jpath gid 0"
    echo "ea_set -f $WORK/fw_selinux/$jname.val $jpath security.selinux"
  done
} > "$WORK/fw_patch.cmds"
debugfs -w -f "$WORK/fw_patch.cmds" "$SYSIMG" >/dev/null 2>&1
e2fsck -f -y "$SYSIMG" >/dev/null 2>&1 || [ $? -le 1 ]

for oat in "${STALE_OATS[@]}"; do
  if debugfs -R "stat $oat" "$SYSIMG" 2>/dev/null | grep -q "Inode:"; then
    echo "FATAL: stale oat still present: $oat" >&2; exit 1
  fi
done
for jname in "${!FW_JARS[@]}"; do
  jpath="${FW_JARS[$jname]}"
  debugfs -R "stat $jpath" "$SYSIMG" 2>/dev/null | grep -q "Mode:  0644" \
    || { echo "FATAL: $jpath mode is not 0644" >&2; exit 1; }
  debugfs -R "ea_get $jpath security.selinux" "$SYSIMG" 2>/dev/null | grep -q "u:object_r:system_file:s0" \
    || { echo "FATAL: $jpath lost security.selinux label" >&2; exit 1; }
  debugfs -R "dump $jpath $WORK/fw_verify/$jname" "$SYSIMG" >/dev/null 2>&1
done
python3 "$ROOT/scripts/patch_framework_dex.py" --verify "$WORK/fw_verify"
echo "framework JARs patched, labeled, stale oats removed, and verified inside system.img"

echo "== apply OEM XML config fixes (Atlas MM feedback disable, Launcher ID ads/Branch removal, AssistantScreen default off) =="
python3 - "$WORK" <<'PYEOF'
import pathlib, re, subprocess, sys

work = pathlib.Path(sys.argv[1])
unpacked = work / "unpacked"

def extract_se_label(img: pathlib.Path, path: str, out_file: pathlib.Path) -> None:
    txt = subprocess.check_output(["debugfs", "-R", f"ea_get {path} security.selinux", str(img)],
                                  text=True, stderr=subprocess.DEVNULL)
    m = re.search(r'security\.selinux \(\d+\) = "(.*)"', txt)
    assert m, f"FATAL: failed to parse security.selinux on {img.name}:{path}: {txt!r}"
    raw = m.group(1).encode().decode("unicode_escape").encode("latin1")
    assert b"system_file" in raw, f"Unexpected SELinux label {raw!r} on {img.name}:{path}"
    out_file.write_bytes(raw)

# 1. my_product:/etc/Multimedia_Feedback_List.xml
#    Fixes OplusAtlasFeedbackManager.isReportCommData fallback bug (which defaults to true when an
#    event ID is missing from Multimedia_Feedback_List.xml, causing OppoAtlasService to spam
#    OplusStatistics.onCommon -> deleted com.nearme.statistics.rom.service.ReceiverService).
myprod = unpacked / "my_product.img"
extract_se_label(myprod, "/etc/extension/appfeature_liteos.xml", work / "myprod_etc.seval")
events = list(range(10000, 10051)) + list(range(20000, 20021)) + list(range(22000, 22011))
ev_lines = "\n".join(
    f'    <event id="{eid}" diagid="0" ison="0" region="all" buildType="all" reportFreq="86400" logInterval="86400" logType="0" desc="disabled"/>'
    for eid in events
)
atlas_xml = (
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<filter-conf>\n'
    '    <version>20991231</version>\n'
    '    <filter-name>Multimedia_Feedback_List</filter-name>\n'
    '    <isOpen>false</isOpen>\n'
    '    <totalAudioLogs>0</totalAudioLogs>\n'
    '    <totalVideoLogs>0</totalVideoLogs>\n'
    '    <totalDisplayLogs>0</totalDisplayLogs>\n'
    '    <totalDefaultLogs>0</totalDefaultLogs>\n'
    f'{ev_lines}\n'
    '</filter-conf>\n'
)
(work / "Multimedia_Feedback_List.xml").write_text(atlas_xml)
subprocess.run(["debugfs", "-w", "-f", "-", str(myprod)], check=True, input=(
    "rm /etc/Multimedia_Feedback_List.xml\n"
    f"write {work}/Multimedia_Feedback_List.xml /etc/Multimedia_Feedback_List.xml\n"
    "sif /etc/Multimedia_Feedback_List.xml mode 0100644\n"
    "sif /etc/Multimedia_Feedback_List.xml uid 0\n"
    "sif /etc/Multimedia_Feedback_List.xml gid 0\n"
    f"ea_set -f {work}/myprod_etc.seval /etc/Multimedia_Feedback_List.xml security.selinux\n"
), text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.run(["e2fsck", "-f", "-y", str(myprod)], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
assert "<isOpen>false</isOpen>" in subprocess.check_output(
    ["debugfs", "-R", "cat /etc/Multimedia_Feedback_List.xml", str(myprod)], text=True, stderr=subprocess.DEVNULL
)
assert "system_file" in subprocess.check_output(
    ["debugfs", "-R", "ea_get /etc/Multimedia_Feedback_List.xml security.selinux", str(myprod)],
    text=True, stderr=subprocess.DEVNULL
)

# 2. my_region:/etc/extension/feature_realme_region_ID_com.oppo.launcher.xml
#    Remove launcher tools/more ad_support and Branch discovery URL on ID region cleanly.
myreg = unpacked / "my_region.img"
reg_xml_path = "/etc/extension/feature_realme_region_ID_com.oppo.launcher.xml"
extract_se_label(myreg, reg_xml_path, work / "myreg_launcher.seval")
clean_reg_xml = '<?xml version="1.0" encoding="utf-8"?>\n\n<extend_features>\n</extend_features>\n'
(work / "feature_realme_region_ID_com.oppo.launcher.xml").write_text(clean_reg_xml)
subprocess.run(["debugfs", "-w", "-f", "-", str(myreg)], check=True, input=(
    f"rm {reg_xml_path}\n"
    f"write {work}/feature_realme_region_ID_com.oppo.launcher.xml {reg_xml_path}\n"
    f"sif {reg_xml_path} mode 0100644\n"
    f"sif {reg_xml_path} uid 0\n"
    f"sif {reg_xml_path} gid 0\n"
    f"ea_set -f {work}/myreg_launcher.seval {reg_xml_path} security.selinux\n"
), text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.run(["e2fsck", "-f", "-y", str(myreg)], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
reg_cat = subprocess.check_output(["debugfs", "-R", f"cat {reg_xml_path}", str(myreg)], text=True, stderr=subprocess.DEVNULL)
assert "ad_support" not in reg_cat and "BRANCH_DISCOVERY_NAVIGATOR" not in reg_cat
assert "system_file" in subprocess.check_output(
    ["debugfs", "-R", f"ea_get {reg_xml_path} security.selinux", str(myreg)], text=True, stderr=subprocess.DEVNULL
)

# 3. my_stock:/etc/extension/config_carrier_com.android.providers.settings.xml
#    Set default secure setting disable_assistant_screen=1 for new setups/upgrades so
#    OppoLauncher LauncherClient skips binding trimmed com.coloros.assistantscreen.
mystock = unpacked / "my_stock.img"
sp_xml_path = "/etc/extension/config_carrier_com.android.providers.settings.xml"
extract_se_label(mystock, sp_xml_path, work / "mystock_sp.seval")
sp_orig = subprocess.check_output(["debugfs", "-R", f"cat {sp_xml_path}", str(mystock)], text=True, stderr=subprocess.DEVNULL)
assert "</settings_provider_config>" in sp_orig
sp_item = '    <settings_item name="disable_assistant_screen" value="1" category="secure"/>\n'
sp_new = sp_orig if "disable_assistant_screen" in sp_orig else sp_orig.replace(
    "</settings_provider_config>", sp_item + "\n</settings_provider_config>", 1
)
(work / "config_carrier_com.android.providers.settings.xml").write_text(sp_new)
subprocess.run(["debugfs", "-w", "-f", "-", str(mystock)], check=True, input=(
    f"rm {sp_xml_path}\n"
    f"write {work}/config_carrier_com.android.providers.settings.xml {sp_xml_path}\n"
    f"sif {sp_xml_path} mode 0100644\n"
    f"sif {sp_xml_path} uid 0\n"
    f"sif {sp_xml_path} gid 0\n"
    f"ea_set -f {work}/mystock_sp.seval {sp_xml_path} security.selinux\n"
), text=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
subprocess.run(["e2fsck", "-f", "-y", str(mystock)], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
sp_cat = subprocess.check_output(["debugfs", "-R", f"cat {sp_xml_path}", str(mystock)], text=True, stderr=subprocess.DEVNULL)
assert 'name="disable_assistant_screen" value="1" category="secure"' in sp_cat
assert "system_file" in subprocess.check_output(
    ["debugfs", "-R", f"ea_get {sp_xml_path} security.selinux", str(mystock)], text=True, stderr=subprocess.DEVNULL
)
print(f"OEM XMLs verified cleanly: Multimedia_Feedback_List ({len(events)} events), ID launcher ads cleared, disable_assistant_screen=1 defaulted")
PYEOF

echo "== add hashtree footers (system/product/vendor, stock salts/props, testkey) =="
SYS_FP="alps/sys_oplus_mssi_64_cn/oplus_mssi_64_cn:11/RP1A.200720.011/1609743540423:user/release-keys"
SALT="4f20cedcdcd35ce55d6fa2922102f58bd55ce05eed18d81078234a1bab294164"
$AVB add_hashtree_footer \
  --image "$WORK/unpacked/system.img" \
  --partition_name system \
  --partition_size "$SIZE_system" \
  --salt "$SALT" \
  --algorithm SHA256_RSA2048 --key "$TESTKEY" \
  --hash_algorithm sha256 --rollback_index 0 \
  --do_not_generate_fec \
  --prop "com.android.build.system.fingerprint:$SYS_FP" \
  --prop "com.android.build.product.fingerprint:$SYS_FP" \
  --prop "com.android.build.system.os_version:11" \
  --prop "com.android.build.product.os_version:11" \
  --prop "com.android.build.system.security_patch:2022-07-05" \
  --prop "com.android.build.product.security_patch:2022-07-05"
$AVB add_hashtree_footer \
  --image "$WORK/unpacked/product.img" \
  --partition_name product \
  --partition_size "$SIZE_product" \
  --salt "$SALT" \
  --algorithm SHA256_RSA2048 --key "$TESTKEY" \
  --hash_algorithm sha256 --rollback_index 0 \
  --do_not_generate_fec \
  --prop "com.android.build.product.fingerprint:$SYS_FP" \
  --prop "com.android.build.product.os_version:11" \
  --prop "com.android.build.product.security_patch:2022-07-05"

echo "== neuter vendor install-recovery.sh (native TWRP persistence) =="
VIMG="$WORK/unpacked/vendor.img"
debugfs -R "stat /bin/install-recovery.sh" "$VIMG" 2>/dev/null | grep -q "Inode:" \
  || { echo "FATAL: missing /bin/install-recovery.sh in vendor.img" >&2; exit 1; }
debugfs -R "ea_get /bin/install-recovery.sh security.selinux" "$VIMG" > "$WORK/install-recovery.sh.ea" 2>/dev/null || true
python3 - "$WORK/install-recovery.sh.ea" "$WORK/install-recovery.sh.seval" <<'PYEOF'
import re, sys
txt = open(sys.argv[1]).read()
m = re.search(r'security\.selinux \(\d+\) = "(.*)"', txt)
assert m, f"FATAL: failed to parse security.selinux for install-recovery.sh: {txt!r}"
raw = m.group(1).encode().decode("unicode_escape").encode("latin1")
open(sys.argv[2], "wb").write(raw)
print(f"install-recovery.sh SELinux label preserved: {raw!r}")
PYEOF
printf '#!/system/bin/sh\nexit 0\n' > "$WORK/install-recovery.sh"
chmod 0750 "$WORK/install-recovery.sh"
{
  echo "rm /bin/install-recovery.sh"
  echo "write $WORK/install-recovery.sh /bin/install-recovery.sh"
  echo "sif /bin/install-recovery.sh mode 0100750"
  echo "sif /bin/install-recovery.sh uid 0"
  echo "sif /bin/install-recovery.sh gid 0"
  echo "ea_set -f $WORK/install-recovery.sh.seval /bin/install-recovery.sh security.selinux"
} > "$WORK/install_recovery.cmds"
debugfs -w -f "$WORK/install_recovery.cmds" "$VIMG" >/dev/null 2>&1
e2fsck -f -y "$VIMG" >/dev/null 2>&1 || [ $? -le 1 ]
debugfs -R "cat /bin/install-recovery.sh" "$VIMG" 2>/dev/null | grep -qx "exit 0" \
  || { echo "FATAL: vendor install-recovery.sh neuter failed" >&2; exit 1; }
debugfs -R "stat /bin/install-recovery.sh" "$VIMG" 2>/dev/null | grep -q "Mode:  0750" \
  || { echo "FATAL: vendor install-recovery.sh mode is not 0750" >&2; exit 1; }
debugfs -R "ea_get /bin/install-recovery.sh security.selinux" "$VIMG" 2>/dev/null | grep -q "vendor_install_recovery_exec" \
  || { echo "FATAL: vendor install-recovery.sh lost vendor_install_recovery_exec SELinux label" >&2; exit 1; }
echo "vendor install-recovery.sh neutered (exit 0, mode 0750, SELinux preserved)"

echo "== apply deterministic vendor fixes (swappiness=80/40, duraspeed=0, schedutil gov, dm-6..25 read_ahead_kb) =="
for vf in /bin/swap_enable.sh /etc/init/hw/init.mt6765.rc /build.prop; do
  vbase="$(basename "$vf")"
  debugfs -R "stat $vf" "$VIMG" 2>/dev/null | grep -q "Inode:" || { echo "FATAL: missing $vf in vendor.img" >&2; exit 1; }
  debugfs -R "dump $vf $WORK/$vbase.orig" "$VIMG" >/dev/null 2>&1
  debugfs -R "ea_get $vf security.selinux" "$VIMG" > "$WORK/$vbase.ea" 2>/dev/null || true
done
python3 - "$WORK" <<'PYEOF'
import pathlib, re, sys

work = pathlib.Path(sys.argv[1])

def save_selinux(ea_file: pathlib.Path, out_file: pathlib.Path, expected_substr: str) -> None:
    txt = ea_file.read_text(errors="replace")
    m = re.search(r'security\.selinux \(\d+\) = "(.*)"', txt)
    assert m, f"FATAL: ea_get failed for {ea_file.name}: {txt!r}"
    raw = m.group(1).encode().decode("unicode_escape").encode("latin1")
    assert expected_substr.encode() in raw, f"Unexpected label for {ea_file.name}: {raw!r}"
    out_file.write_bytes(raw)
    print(f"  {ea_file.stem} SELinux label preserved: {raw!r}")

save_selinux(work / "swap_enable.sh.ea", work / "swap_enable.sh.seval", "vendor_swap_enable_shell_exec")
save_selinux(work / "init.mt6765.rc.ea", work / "init.mt6765.rc.seval", "vendor_configs_file")
save_selinux(work / "build.prop.ea", work / "build.prop.seval", "vendor_file")

# 1. swap_enable.sh: balanced ZRAM reclaim (swappiness=80, direct_swappiness=40) aligned with init.mt6765.rc
sw = (work / "swap_enable.sh.orig").read_text()
assert "echo 160 > /proc/sys/vm/swappiness" in sw, "unexpected swap_enable.sh swappiness line"
assert "echo 60 > /proc/sys/vm/direct_swappiness" in sw, "unexpected swap_enable.sh direct_swappiness line"
sw_new = (
    sw.replace("echo 160 > /proc/sys/vm/swappiness", "echo 80 > /proc/sys/vm/swappiness", 1)
      .replace("echo 60 > /proc/sys/vm/direct_swappiness", "echo 40 > /proc/sys/vm/direct_swappiness", 1)
)
(work / "swap_enable.sh.new").write_text(sw_new)

# 2. init.mt6765.rc: align swappiness=80, fix schedplus -> schedutil, extend post-boot read_ahead_kb=128 to dm-6..25
rc = (work / "init.mt6765.rc.orig").read_text()
assert "    write /proc/sys/vm/swappiness 100\n" in rc, "missing swappiness anchor in init.mt6765.rc"
for gov_line in (
    'write /sys/devices/system/cpu/cpufreq/policy0/scaling_governor "schedplus"',
    'write /sys/devices/system/cpu/cpufreq/policy4/scaling_governor "schedplus"',
):
    assert gov_line in rc, f"missing expected line: {gov_line}"
rc_new = rc.replace(
    "    write /proc/sys/vm/swappiness 100\n",
    "    write /proc/sys/vm/swappiness 80\n",
    1,
).replace(
    'write /sys/devices/system/cpu/cpufreq/policy0/scaling_governor "schedplus"',
    'write /sys/devices/system/cpu/cpufreq/policy0/scaling_governor "schedutil"',
).replace(
    'write /sys/devices/system/cpu/cpufreq/policy4/scaling_governor "schedplus"',
    'write /sys/devices/system/cpu/cpufreq/policy4/scaling_governor "schedutil"',
)
dm5_line = "    write /sys/block/dm-5/queue/read_ahead_kb 128\n"
assert dm5_line in rc_new, "missing dm-5 read_ahead_kb anchor"
dm_ext = "".join(f"    write /sys/block/dm-{i}/queue/read_ahead_kb 128\n" for i in range(6, 26))
rc_new = rc_new.replace(dm5_line, dm5_line + dm_ext, 1)
(work / "init.mt6765.rc.new").write_text(rc_new)

# 3. vendor/build.prop: disable redundant MTK DuraSpeed killer cleanly (AmsExtImpl skips loading duraspeed.jar; HANS + PSI LMKD handle lifecycle)
bp = (work / "build.prop.orig").read_text()
assert "persist.vendor.duraspeed.support=1" in bp and "persist.vendor.duraspeed.app.on=1" in bp, "missing duraspeed props"
bp_new = (
    bp.replace("persist.vendor.duraspeed.support=1", "persist.vendor.duraspeed.support=0", 1)
      .replace("persist.vendor.duraspeed.app.on=1", "persist.vendor.duraspeed.app.on=0", 1)
)
(work / "build.prop.new").write_text(bp_new)
print("vendor patch staging files generated cleanly")
PYEOF

{
  echo "rm /bin/swap_enable.sh"
  echo "write $WORK/swap_enable.sh.new /bin/swap_enable.sh"
  echo "sif /bin/swap_enable.sh mode 0100755"
  echo "sif /bin/swap_enable.sh uid 0"
  echo "sif /bin/swap_enable.sh gid 2000"
  echo "ea_set -f $WORK/swap_enable.sh.seval /bin/swap_enable.sh security.selinux"
  echo "rm /etc/init/hw/init.mt6765.rc"
  echo "write $WORK/init.mt6765.rc.new /etc/init/hw/init.mt6765.rc"
  echo "sif /etc/init/hw/init.mt6765.rc mode 0100644"
  echo "sif /etc/init/hw/init.mt6765.rc uid 0"
  echo "sif /etc/init/hw/init.mt6765.rc gid 0"
  echo "ea_set -f $WORK/init.mt6765.rc.seval /etc/init/hw/init.mt6765.rc security.selinux"
  echo "rm /build.prop"
  echo "write $WORK/build.prop.new /build.prop"
  echo "sif /build.prop mode 0100600"
  echo "sif /build.prop uid 0"
  echo "sif /build.prop gid 0"
  echo "ea_set -f $WORK/build.prop.seval /build.prop security.selinux"
} > "$WORK/vendor_tune.cmds"
debugfs -w -f "$WORK/vendor_tune.cmds" "$VIMG" >/dev/null 2>&1
e2fsck -f -y "$VIMG" >/dev/null 2>&1 || [ $? -le 1 ]

debugfs -R "cat /bin/swap_enable.sh" "$VIMG" 2>/dev/null | grep -q "echo 80 > /proc/sys/vm/swappiness" \
  || { echo "FATAL: swap_enable.sh swappiness verification failed" >&2; exit 1; }
debugfs -R "cat /bin/swap_enable.sh" "$VIMG" 2>/dev/null | grep -q "echo 40 > /proc/sys/vm/direct_swappiness" \
  || { echo "FATAL: swap_enable.sh direct_swappiness verification failed" >&2; exit 1; }
debugfs -R "ea_get /bin/swap_enable.sh security.selinux" "$VIMG" 2>/dev/null | grep -q "vendor_swap_enable_shell_exec" \
  || { echo "FATAL: swap_enable.sh lost vendor_swap_enable_shell_exec SELinux label" >&2; exit 1; }
debugfs -R "cat /etc/init/hw/init.mt6765.rc" "$VIMG" 2>/dev/null | grep -q "swappiness 80" \
  || { echo "FATAL: init.mt6765.rc swappiness=80 verification failed" >&2; exit 1; }
debugfs -R "cat /etc/init/hw/init.mt6765.rc" "$VIMG" 2>/dev/null | grep -q 'scaling_governor "schedutil"' \
  || { echo "FATAL: init.mt6765.rc schedutil verification failed" >&2; exit 1; }
debugfs -R "cat /etc/init/hw/init.mt6765.rc" "$VIMG" 2>/dev/null | grep -q "dm-25/queue/read_ahead_kb 128" \
  || { echo "FATAL: init.mt6765.rc dm-25 verification failed" >&2; exit 1; }
debugfs -R "ea_get /etc/init/hw/init.mt6765.rc security.selinux" "$VIMG" 2>/dev/null | grep -q "vendor_configs_file" \
  || { echo "FATAL: init.mt6765.rc lost vendor_configs_file SELinux label" >&2; exit 1; }
debugfs -R "cat /build.prop" "$VIMG" 2>/dev/null | grep -q "persist.vendor.duraspeed.support=0" \
  || { echo "FATAL: vendor/build.prop duraspeed.support=0 verification failed" >&2; exit 1; }
debugfs -R "ea_get /build.prop security.selinux" "$VIMG" 2>/dev/null | grep -q "u:object_r:vendor_file:s0" \
  || { echo "FATAL: vendor/build.prop lost vendor_file SELinux label" >&2; exit 1; }
echo "vendor tuning verified inside vendor.img (labels, modes, swappiness=80/40, duraspeed=0, schedutil, dm-6..25 read_ahead_kb=128)"

echo "== vendor salt/props from stock vbmeta_vendor =="
python3 - "$ROOT" "$STOCK_VBMETA_VENDOR" "$WORK/vendor-env.sh" <<'PYEOF'
import sys, shlex
root, stock_path, out_path = sys.argv[1:4]
sys.path.insert(0, root + "/tools/avb")
import avbtool
avb = avbtool.Avb()
_, hdr, descs, _ = avb._parse_image(avbtool.ImageHandler(stock_path, read_only=True))
hts = [d for d in descs if isinstance(d, avbtool.AvbHashtreeDescriptor) and d.partition_name == "vendor"]
assert len(hts) == 1, f"expected 1 vendor hashtree descriptor, got {len(hts)}"
props = [f"{p.key}:{p.value.decode('utf-8')}" for p in descs if isinstance(p, avbtool.AvbPropertyDescriptor)]
assert props, "no vendor props in stock vbmeta_vendor"
with open(out_path, "w") as f:
    f.write(f"SALT_VENDOR={shlex.quote(hts[0].salt.hex())}\n")
    f.write("VENDOR_PROPS=(" + " ".join(shlex.quote(p) for p in props) + ")\n")
print(f"vendor salt {hts[0].salt.hex()} props={props}")
PYEOF
# shellcheck disable=SC1090
source "$WORK/vendor-env.sh"

echo "== add hashtree footer (vendor, stock salt/props, testkey) =="
VENDOR_PROP_ARGS=()
for p in "${VENDOR_PROPS[@]}"; do VENDOR_PROP_ARGS+=(--prop "$p"); done
$AVB add_hashtree_footer \
  --image "$WORK/unpacked/vendor.img" \
  --partition_name vendor \
  --partition_size "$SIZE_vendor" \
  --salt "$SALT_VENDOR" \
  --algorithm SHA256_RSA2048 --key "$TESTKEY" \
  --hash_algorithm sha256 --rollback_index 0 \
  --do_not_generate_fec \
  "${VENDOR_PROP_ARGS[@]}"

echo "== build vbmeta_vendor (testkey) =="
$AVB make_vbmeta_image \
  --output "$WORK/vbmeta_vendor.img" \
  --key "$TESTKEY" --algorithm SHA256_RSA2048 --rollback_index 0 \
  --include_descriptors_from_image "$WORK/unpacked/vendor.img"

echo "== extract stock public key blob (for boot chain; vendor chain now testkey) =="
python3 - "$STOCK_VBMETA_VENDOR" "$WORK/stock_pubkey.bin" <<'PYEOF'
import struct, sys
data = open(sys.argv[1], "rb").read()
# AVB vbmeta header: public_key_offset at 0x50 (qword), public_key_length at 0x58
auth_sz, = struct.unpack_from(">Q", data, 12)
pk_off, pk_len = struct.unpack_from(">QQ", data, 64)
start = 256 + auth_sz + pk_off
open(sys.argv[2], "wb").write(data[start:start+pk_len])
print(f"stock pubkey: {pk_len} bytes @ aux+{pk_off}")
PYEOF
python3 "$ROOT/tools/avb/avbtool.py" extract_public_key --key "$TESTKEY" --output "$WORK/testkey_pub.bin"

echo "== build vbmeta_system (testkey) =="
$AVB make_vbmeta_image \
  --output "$WORK/vbmeta_system.img" \
  --key "$TESTKEY" --algorithm SHA256_RSA2048 --rollback_index 0 \
  --include_descriptors_from_image "$WORK/unpacked/system.img" \
  --include_descriptors_from_image "$WORK/unpacked/product.img"

echo "== build top vbmeta (testkey; system+vendor chains testkey, boot chain stock) =="
# The stock dtbo hash descriptor is copied VERBATIM from the stock top
# vbmeta and the dtbo partition itself is not flashed at all. Rationale
# (verified 2026-12-11): the stock dtbo digest (salt c78db6a7...,
# digest 053dff...) matches neither the OFP dtbo.img nor the device
# BROM dtbo dump under SHA256(salt || data) for any prefix length - the
# OEM descriptor is stale w.r.t. the MTK-signed dtbo blob appended
# after the DT table, and stock C.13 devices boot with it, so the
# bootloader evidently does not enforce this descriptor. Recomputing
# it over the OFP bytes and flashing a footer'd dtbo would change
# factory semantics for no benefit; preserving the descriptor exactly
# keeps dtbo behaviour identical to stock.
python3 - "$ROOT" "$STOCK_VBMETA" "$TESTKEY" "$WORK/testkey_pub.bin" \
  "$WORK/stock_pubkey.bin" "$WORK/vbmeta.img" <<'PYEOF'
import sys, hashlib
root, stock_vbmeta, testkey, testkey_pub_path, stock_pub_path, out_path = sys.argv[1:7]
sys.path.insert(0, root + "/tools/avb")
import avbtool

EXPECTED_DTBO = {
    "image_size": 206416,
    "salt": "c78db6a7c017f144f1a20e57281f29c5650cb065a6921d688d9cd201c0205713",
    "digest": "053dffa97da1e4e0ab0d556f228f6e875a7331bab6e75eb13c878c937a511af3",
}
avb = avbtool.Avb()
handler = avbtool.ImageHandler(stock_vbmeta, read_only=True)
_, hdr, descs, _ = avb._parse_image(handler)
assert hdr.flags == 0 and hdr.rollback_index == 0, (hdr.flags, hdr.rollback_index)

dtbo = [d for d in descs if isinstance(d, avbtool.AvbHashDescriptor)
        and d.partition_name == "dtbo"]
assert len(dtbo) == 1, f"expected exactly 1 dtbo hash descriptor, got {len(dtbo)}"
d = dtbo[0]
assert d.image_size == EXPECTED_DTBO["image_size"], d.image_size
assert d.salt.hex() == EXPECTED_DTBO["salt"], d.salt.hex()
assert d.digest.hex() == EXPECTED_DTBO["digest"], d.digest.hex()

stock_pub = open(stock_pub_path, "rb").read()
stock_chains = {c.partition_name: c for c in descs
                if isinstance(c, avbtool.AvbChainPartitionDescriptor)}
for name, loc in (("vbmeta_vendor", 4), ("boot", 3)):
    c = stock_chains[name]
    assert c.rollback_index_location == loc, (name, c.rollback_index_location)
    assert c.public_key == stock_pub, name
assert stock_chains["vbmeta_system"].rollback_index_location == 2

props = []
for p in descs:
    if isinstance(p, avbtool.AvbPropertyDescriptor):
        props.append(f"{p.key}:{p.value.decode('utf-8')}")
assert props, "no stock props found"

chains = [
    f"vbmeta_system:2:{testkey_pub_path}",
    f"vbmeta_vendor:4:{testkey_pub_path}",
    f"boot:3:{stock_pub_path}",
]
blob = avb._generate_vbmeta_blob(
    algorithm_name="SHA256_RSA2048", key_path=testkey,
    public_key_metadata_path=None, descriptors=dtbo,
    chain_partitions_use_ab=chains, chain_partitions_do_not_use_ab=None,
    rollback_index=0, flags=0, rollback_index_location=0,
    props=props, props_from_file=None, kernel_cmdlines=None,
    setup_rootfs_from_kernel=None, ht_desc_to_setup=None,
    include_descriptors_from_image=None, signing_helper=None,
    signing_helper_with_files=None, release_string="avbtool 1.1.0",
    append_to_release_string=None,
    required_libavb_version_minor=hdr.required_libavb_version_minor)
open(out_path, "wb").write(blob)
print(f"top vbmeta written: {len(blob)} bytes, dtbo descriptor copied verbatim, "
      f"props={len(props)}, chains loc2=testkey loc4=testkey loc3=stock")
PYEOF

echo "== repack super (sparse inputs -> zero invalid-sparse warnings, geometry identical to stock) =="
mkdir -p "$WORK/sparse"
LPM_ARGS=(--metadata-size 65536 --metadata-slots 2 --super-name super
  --device "super:$SUPER_DEVICE_SIZE" --group "main:$GROUP_MAIN_SIZE" --sparse)
for name in $PARTITION_NAMES; do
  var="SIZE_$name"
  img2simg "$WORK/unpacked/$name.img" "$WORK/sparse/$name.img"
  LPM_ARGS+=(--partition "$name:readonly:${!var}:main" --image "$name=$WORK/sparse/$name.img")
done
lpmake "${LPM_ARGS[@]}" --output "$WORK/super.img"
rm -rf "$WORK/sparse"

echo "== offline verification =="
# lpmake output above is sparse; this lpdump build only reads raw LP
# images, so expand sparse->raw first (disk-backed scratch, never /tmp).
simg2img "$WORK/super.img" "$WORK/super_raw.img"
lpdump "$WORK/super_raw.img" > "$WORK/lpdump_trimmed.txt"
rm -f "$WORK/super_raw.img"
python3 - "$WORK/lpdump_stock.txt" "$WORK/lpdump_trimmed.txt" <<'PYEOF'
import re, sys
def sizes(path):
    txt = open(path).read()
    out = {}
    for name, grp, attr, ext in re.findall(r"Name: (\S+)\n  Group: (\S+)\n  Attributes: (\S+)\n  Extents:\n((?:    .*\n)+)", txt):
        out[name] = sum((int(b)-int(a)+1) for a, b in re.findall(r"(\d+) \.\. (\d+) linear", ext)) * 512
    return out
a, b = sizes(sys.argv[1]), sizes(sys.argv[2])
assert a == b, f"GEOMETRY MISMATCH: { {k: (a.get(k), b.get(k)) for k in set(a)|set(b) if a.get(k) != b.get(k)} }"
print("geometry identical:", a)
PYEOF
cp "$STOCK_BOOT" "$WORK/boot.img"

echo "== verify chained images in staging dir =="
# avbtool verify_image resolves chained/hashtree partitions next to the
# vbmeta file, so stage symlinks/copies of everything it needs. The top
# vbmeta itself is verified separately below (its stock dtbo hash
# descriptor intentionally does not match any dtbo file - see top
# vbmeta build notes - so a plain `verify_image --follow_chains` on it
# can never pass; instead its signature, embedded key and every
# descriptor field are asserted against stock/testkey expectations).
ln -sf "$WORK/unpacked/system.img" "$WORK/verify/system.img"
ln -sf "$WORK/unpacked/product.img" "$WORK/verify/product.img"
ln -sf "$WORK/unpacked/vendor.img" "$WORK/verify/vendor.img"
cp "$WORK/vbmeta_system.img" "$WORK/verify/vbmeta_system.img"
cp "$WORK/vbmeta_vendor.img" "$WORK/verify/vbmeta_vendor.img"
cp "$WORK/boot.img" "$WORK/verify/boot.img"
$AVB verify_image --image "$WORK/verify/vbmeta_system.img" --key "$TESTKEY"
$AVB verify_image --image "$WORK/verify/vbmeta_vendor.img" --key "$TESTKEY"
$AVB verify_image --image "$WORK/verify/boot.img"

echo "== verify top vbmeta structure (signature + descriptors vs stock/testkey) =="
python3 - "$ROOT" "$STOCK_VBMETA" "$WORK/vbmeta.img" \
  "$WORK/testkey_pub.bin" "$WORK/stock_pubkey.bin" <<'PYEOF'
import sys
root, stock_path, top_path, testkey_pub_path, stock_pub_path = sys.argv[1:6]
sys.path.insert(0, root + "/tools/avb")
import avbtool
from avbtool import Avb, ImageHandler, AvbHashDescriptor, AvbChainPartitionDescriptor, AvbPropertyDescriptor

avb = Avb()
def parse(path):
    _, hdr, descs, _ = avb._parse_image(ImageHandler(path, read_only=True))
    return hdr, descs

def embedded_pubkey(path, hdr):
    img = ImageHandler(path, read_only=True)
    img.seek(0)
    blob = img.read(hdr.SIZE + hdr.authentication_data_block_size + hdr.auxiliary_data_block_size)
    off = hdr.SIZE + hdr.authentication_data_block_size + hdr.public_key_offset
    return blob[off:off + hdr.public_key_size]

def signed_ok(path, hdr):
    img = ImageHandler(path, read_only=True)
    img.seek(0)
    blob = img.read(hdr.SIZE + hdr.authentication_data_block_size + hdr.auxiliary_data_block_size)
    return avbtool.verify_vbmeta_signature(hdr, blob)

stock_hdr, stock_descs = parse(stock_path)
hdr, descs = parse(top_path)
assert signed_ok(top_path, hdr), "top vbmeta signature does not verify"
assert hdr.flags == 0 and hdr.rollback_index == 0 and hdr.rollback_index_location == 0, (hdr.flags, hdr.rollback_index, hdr.rollback_index_location)
assert embedded_pubkey(top_path, hdr) == open(testkey_pub_path, "rb").read(), "embedded pubkey != testkey"

chains = {c.partition_name: c for c in descs if isinstance(c, AvbChainPartitionDescriptor)}
testkey_pub = open(testkey_pub_path, "rb").read()
stock_pub = open(stock_pub_path, "rb").read()
assert chains["vbmeta_system"].rollback_index_location == 2 and chains["vbmeta_system"].public_key == testkey_pub
assert chains["vbmeta_vendor"].rollback_index_location == 4 and chains["vbmeta_vendor"].public_key == testkey_pub
assert chains["boot"].rollback_index_location == 3 and chains["boot"].public_key == stock_pub

def dtbo_of(ds):
    return [d for d in ds if isinstance(d, AvbHashDescriptor) and d.partition_name == "dtbo"][0]
a, b = dtbo_of(stock_descs), dtbo_of(descs)
assert (a.image_size, a.salt, a.digest, a.flags, a.hash_algorithm) == (b.image_size, b.salt, b.digest, b.flags, b.hash_algorithm), "dtbo descriptor differs from stock"

def props_of(ds):
    return sorted((p.key, p.value) for p in ds if isinstance(p, AvbPropertyDescriptor))
assert props_of(stock_descs) == props_of(descs), "top vbmeta props differ from stock"
print("top vbmeta OK: signature valid (testkey), chains vbmeta_system=2/testkey "
      "vbmeta_vendor=4/testkey boot=3/stock, dtbo descriptor verbatim stock, props identical to stock")
PYEOF

for p in $PARTITION_NAMES; do
  e2fsck -fn "$WORK/unpacked/$p.img" >/dev/null || { echo "FATAL: e2fsck failed on $p" >&2; exit 1; }
done
echo "fsck clean on all 13 super partitions"

echo "== package outputs =="
mkdir -p "$OUTDIR"
cp "$WORK/super.img" "$OUTDIR/super.img"
cp "$WORK/vbmeta_system.img" "$WORK/vbmeta_vendor.img" "$WORK/vbmeta.img" "$OUTDIR/"
cp "$WORK/boot.img" "$OUTDIR/boot.img"
cp "$WORK/lpdump_stock.txt" "$WORK/lpdump_trimmed.txt" "$OUTDIR/"
cat > "$OUTDIR/README.txt" <<'EOF'
Trimmed C.13 firmware for Realme C15 RMX2180 (MT6765) - build stamp is
the folder name. This is OPTIONAL beside the Magisk modules: choose one
debloat mechanism, not both effects are needed.

Contents:
  super.img         trimmed super (same geometry as stock; sparse)
  vbmeta_system.img re-signed with AVB testkey (system+product hashtrees
                    regenerated, no FEC)
  vbmeta_vendor.img re-signed with AVB testkey (vendor hashtree
                    regenerated, no FEC)
  vbmeta.img        top vbmeta re-signed with testkey; chains:
                    vbmeta_system -> testkey (loc 2),
                    vbmeta_vendor -> testkey (loc 4),
                    boot          -> stock key (loc 3);
                    dtbo hash descriptor copied verbatim from stock
  boot.img          stock C.13 boot (footer signed with stock key, so the
                    boot chain above verifies; flash it unless your boot
                    is already stock-signed)

The WhatsApp OOBE stub (/my_preload/del-app/whatsapp/whatsapp.apk) is
preserved - module policy is to never touch WhatsApp; all other
del-app preload staging is removed.

Ad domains are blocked natively: the adblock domain list
(magisk/modules/adblock_rmx2180/hosts.block) is baked into
/system/etc/hosts inside this image, so launcher recommendation
cards and OEM ad/telemetry endpoints have nowhere to resolve -
no Magisk systemless-hosts module needed.

Custom recovery persistence (native, no Magisk needed):
/vendor/bin/install-recovery.sh inside this super is replaced with a
no-op (exit 0), so the stock vendor_flash_recovery service no longer
overwrites the recovery partition on boot. Flash your TWRP image to
recovery once (fastboot flash recovery <twrp>.img, or via TWRP
installer) and it persists across system boots - no keep_twrp module
or root required. This is why vbmeta_vendor is re-signed here.

Framework & vendor deterministic fixes (no log suppression, AVB/SELinux preserved):
- CalendarProvider BOOT_COMPLETED ANR fixed (ColorActivityManagerTransactionHelper
  allows com.android.providers.calendar past the signature-only
  OPPO_COMPONENT_SAFE check; ColorListManagerImpl UID checks stay active).
- UserspaceRebootLogger, OpenID missing-config, OppoStorageManagerFeature f2fs,
  ColorInputMethodManagerServiceEx keyguard, OplusWifiAssistantStateTraker &
  OplusWifiAssistantStateTraker2 connectivity, and WindowManager
  Session.setWallpaperZoomOut null-window WTF/errors fixed at root cause.
- OplusStatistics.onCommon & DCS install broadcast calls inside system_server
  (services, oplus-services, oppo-wifi-service, coloros-internal-services,
  oplus-service-jobscheduler, oplus-telephony-common) disabled cleanly at source,
  and DeepThinker (com.coloros.deepthinker) framework/telephony/wifi bindings
  skipped cleanly with stale .odex/.vdex/.art removed.
- OEM XMLs (non-AVB my_product/my_region/my_stock): disabled Atlas MM feedback
  common-stats reporting via /my_product/etc/Multimedia_Feedback_List.xml, cleared
  ID-region launcher ad/Branch feature flags, and defaulted
  disable_assistant_screen=1 in SettingsProvider carrier config.
- Vendor swap_enable.sh + init.mt6765.rc + build.prop: eliminated swappiness boot race
  (balanced swappiness=80, direct_swappiness=40 for 4GB multitasking + battery),
  changed bogus "schedplus" governor write to "schedutil", extended post-boot
  read_ahead_kb=128 across dm-6..dm-25, and disabled redundant MTK DuraSpeed killer
  (persist.vendor.duraspeed.support=0, app.on=0; HANS + PSI LMKD handle lifecycle).

dtbo is NOT included and must NOT be modified: the stock dtbo AVB
descriptor is stale w.r.t. the MTK-signed dtbo blob (verified: its
digest matches neither the OFP dtbo nor a device BROM dump), stock
devices boot with it as-is, and this image preserves it exactly.

Flashing (bootloader unlocked, backups verified first):
  fastboot reboot fastboot        (into fastbootd)
  fastboot flash super super.img
  fastboot flash vbmeta_system vbmeta_system.img
  fastboot flash vbmeta_vendor vbmeta_vendor.img
  fastboot flash boot boot.img
  fastboot flash vbmeta vbmeta.img
  fastboot reboot
Do NOT add --disable-verity/--disable-verification: verity is enforced
against the regenerated hashtrees. Do not wipe userdata for the trim
itself (removed packages disappear from PackageManager on boot).

Rollback: reflash stock super+vbmeta_system+vbmeta_vendor+vbmeta
(+boot) from firmware/extracted/c13/images/, or restore the
BROM/TWRP backups. (Flashing stock super alone is NOT a rollback:
its vendor hashtree would not match the testkey vbmeta_vendor.)

Warnings: stock OTA will not apply over trimmed partitions; Play
Integrity will not pass (unlocked bootloader + testkey vbmeta) - same
as the Magisk setup. Full research: docs/guides/TRIMMED_FIRMWARE_RESEARCH.md
EOF
( cd "$OUTDIR" && sha256sum super.img vbmeta_system.img vbmeta_vendor.img vbmeta.img boot.img > SHA256SUMS.txt )
[ -n "${SUDO_USER:-}" ] && chown -R "$SUDO_USER" "$OUTDIR" || true
echo "done. Output: $OUTDIR"
ls -lh "$OUTDIR"
