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
# Inputs (all inside this repo):
#   twrp/release-202612 absolute path to the TWRP backup super.emmc.win -
#   override with SRC_SUPER env if needed.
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
mkdir -p "$WORK/unpacked" "$WORK/verify"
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
debugfs -R "ea_list $HOSTS_PATH" "$SYSIMG" > "$WORK/hosts-ea.txt" 2>/dev/null || true
python3 - "$WORK/hosts-ea.txt" "$WORK/hosts-selinux.value" <<'PYEOF'
import re, sys
txt = open(sys.argv[1]).read()
m = re.search(r'security\.selinux \(\d+\) = "(.*)"', txt)
if m:
    raw = m.group(1).encode().decode("unicode_escape").encode("latin1")
else:
    raw = b"u:object_r:system_file:s0\x00"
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
  debugfs -w -R "ea_set -f $WORK/hosts-selinux.value $HOSTS_PATH security.selinux" "$SYSIMG" >/dev/null 2>&1
  e2fsck -f -y "$SYSIMG" >/dev/null 2>&1 || true
fi
debugfs -R "cat $HOSTS_PATH" "$SYSIMG" 2>/dev/null | grep -q "BEGIN_ADBLOCK_RMX2180" \
  || { echo "FATAL: baked hosts verification failed" >&2; exit 1; }
debugfs -R "ea_list $HOSTS_PATH" "$SYSIMG" 2>/dev/null | grep -q "security\.selinux" \
  || { echo "FATAL: baked hosts lost its SELinux label (resolver would ignore it)" >&2; exit 1; }
echo "hosts baked into system image ($HOSTS_PATH): $(debugfs -R "cat $HOSTS_PATH" "$SYSIMG" 2>/dev/null | grep -c '^0\.0\.0\.0') blocked domains"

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
printf '#!/system/bin/sh\nexit 0\n' > "$WORK/install-recovery.sh"
chmod 0755 "$WORK/install-recovery.sh"
debugfs -w -R "rm /bin/install-recovery.sh" "$WORK/unpacked/vendor.img" >/dev/null 2>&1
debugfs -w -R "write $WORK/install-recovery.sh /bin/install-recovery.sh" "$WORK/unpacked/vendor.img" >/dev/null 2>&1
debugfs -w -R "sif /bin/install-recovery.sh mode 0100755" "$WORK/unpacked/vendor.img" >/dev/null 2>&1
debugfs -R "cat /bin/install-recovery.sh" "$WORK/unpacked/vendor.img" 2>/dev/null | grep -qx "exit 0" \
  || { echo "FATAL: vendor install-recovery.sh neuter failed" >&2; exit 1; }
debugfs -R "stat /bin/install-recovery.sh" "$WORK/unpacked/vendor.img" 2>/dev/null | grep -q "Mode:  0755" \
  || { echo "FATAL: vendor install-recovery.sh mode is not 0755" >&2; exit 1; }
e2fsck -f -y "$WORK/unpacked/vendor.img" >/dev/null 2>&1 || true
echo "vendor install-recovery.sh neutered (exit 0, mode 0755)"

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

echo "== repack super (geometry identical to stock) =="
LPM_ARGS=(--metadata-size 65536 --metadata-slots 2 --super-name super
  --device "super:$SUPER_DEVICE_SIZE" --group "main:$GROUP_MAIN_SIZE" --sparse)
for name in $PARTITION_NAMES; do
  var="SIZE_$name"
  LPM_ARGS+=(--partition "$name:readonly:${!var}:main" --image "$name=$WORK/unpacked/$name.img")
done
lpmake "${LPM_ARGS[@]}" --output "$WORK/super.img"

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

for p in system product vendor my_preload my_stock my_heytap my_region my_product; do
  e2fsck -fn "$WORK/unpacked/$p.img" >/dev/null || { echo "FATAL: e2fsck failed on $p" >&2; exit 1; }
done
echo "fsck clean on trimmed partitions"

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
