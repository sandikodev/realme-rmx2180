<#
.SYNOPSIS
  Flash the trimmed C.13 firmware (super + vbmeta chain + stock boot)
  via TWRP fastbootd. For Realme C15 RMX2180 (MT6765), build C.13.

.DESCRIPTION
  Safe-by-default sequence:
    1. Verify every file in the release folder against SHA256SUMS.txt.
    2. Verify exactly one fastboot device is present, product is
       RMX2180, is-userspace is "yes" (TWRP fastbootd), unlocked "yes".
    3. Flash super, vbmeta_system, vbmeta_vendor, boot, vbmeta -
       aborting on the first failure.
    4. Reboot and poll adb until boot_completed, then print verity
       state and third-party packages.

  Prerequisites (see docs/guides/06-... for the full community guide):
    - Device already UBL-unlocked and TWRP installed in recovery.
    - Device currently in TWRP fastbootd (TWRP > Advanced > Fastboot),
      screen awake, USB cable connected.
    - fastboot/adb from Android platform-tools.
    - Google USB Driver installed on Windows (fastboot interface);
      without it `fastboot devices` stays empty (Code 28).

.PARAMETER ReleaseDir
  Folder containing super.img, vbmeta*.img, boot.img, SHA256SUMS.txt.
  Defaults to the canonical release path via UNC; pass -ReleaseDir to flash
  a locally extracted SourceForge release (01-Firmware/Trimmed-Rootless/).

.PARAMETER Serial
  Device serial for -s. Empty (default) auto-requires exactly one
  fastboot device to be present.

.PARAMETER CheckOnly
  Run hash + device verification only; do not flash anything.

.PARAMETER SkipHashVerify
  Skip the (slow, minutes-long over UNC) SHA256 verification pass.
  Intended only for an immediate retry after a partial flash when
  the same release folder was already fully verified moments ago -
  flashing must start while the TWRP fastbootd screen is awake,
  otherwise the gadget suspends mid-transfer (observed failure:
  AdbWriteEndpointSync failed around chunk 3-20 of super).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\scripts\flash_trim.ps1 -CheckOnly
  powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\scripts\flash_trim.ps1
#>
param(
  [string]$ReleaseDir = '\\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\firmware\release-trim-20261212-2340',
  [string]$Serial = '',
  [switch]$CheckOnly,
  [switch]$SkipHashVerify
)

# NOTE (Windows PowerShell 5.1): do NOT use 'Stop' here. In 5.1, any
# native-command stderr line (fastboot writes its normal output to
# stderr) becomes a terminating NativeCommandError under 'Stop' before
# we can inspect it. 'Continue' + explicit $LASTEXITCODE checks after
# every native call (below) gives the same fail-fast behavior safely.
$ErrorActionPreference = 'Continue'

function Resolve-Tool([string]$PreferredPath, [string]$Name) {
  if ($PreferredPath -and (Test-Path $PreferredPath)) { return $PreferredPath }
  $cmd = Get-Command $Name -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  throw "$Name not found. Install Android platform-tools (see guide 06, Langkah 4)."
}

$Fastboot = Resolve-Tool 'C:\Android\Sdk\platform-tools\fastboot.exe' 'fastboot.exe'
$Adb      = Resolve-Tool 'C:\Android\Sdk\platform-tools\adb.exe' 'adb.exe'

function Fastboot-Args {
  $a = @()
  if ($Serial) { $a += @('-s', $Serial) }
  return $a
}

# ---- 1. Verify release files against SHA256SUMS.txt ----
$sumsFile = Join-Path $ReleaseDir 'SHA256SUMS.txt'
if (-not (Test-Path $sumsFile)) { throw "SHA256SUMS.txt missing in $ReleaseDir" }
if ($SkipHashVerify) {
  Write-Host "== SKIP hash verification (-SkipHashVerify; only safe immediately after a passed verification of the same folder) =="
} else {
Write-Host "== Verifying release files in $ReleaseDir =="
foreach ($line in (Get-Content $sumsFile)) {
  if ($line -notmatch '^([0-9a-fA-F]{64})\s+(.+)$') { continue }
  $expected = $Matches[1].ToUpper()
  $file = Join-Path $ReleaseDir $Matches[2].Trim()
  if (-not (Test-Path $file)) { throw "MISSING: $file" }
  $actual = (Get-FileHash $file -Algorithm SHA256).Hash
  if ($actual -ne $expected) { throw "HASH MISMATCH: $file (expected $expected, got $actual)" }
  Write-Host "  OK $($Matches[2].Trim())"
}
}

# ---- 2. Verify device is in TWRP fastbootd ----
Write-Host "== Checking fastboot device =="
$devices = (& $Fastboot devices) -join "`n"
Write-Host $devices
$serials = @()
foreach ($line in ($devices -split "`n")) {
  if ($line -match '^(\S+)\s+fastboot') { $serials += $Matches[1] }
}
if ($Serial) {
  if ($serials -notcontains $Serial) { throw "Serial $Serial not in fastboot mode. Open TWRP > Advanced > Fastboot, wake the screen with a TAP (not Power), replug USB, and retry." }
} else {
  if ($serials.Count -ne 1) { throw "Expected exactly one fastboot device, found $($serials.Count). Connect the phone in TWRP fastbootd (Advanced > Fastboot) and retry." }
  $Serial = $serials[0]
}

function Get-Var([string]$Name) {
  $out = (& $Fastboot -s $Serial getvar $Name 2>&1 | Out-String)
  if ($out -match "$Name`: (.+)") { return $Matches[1].Trim() }
  return ''
}

$product    = Get-Var 'product'
$isUserspace = Get-Var 'is-userspace'
$unlocked   = Get-Var 'unlocked'
Write-Host "  product=$product is-userspace=$isUserspace unlocked=$unlocked"
if ($product -ne 'RMX2180')    { throw "Wrong product '$product' (expected RMX2180). Aborting." }
if ($isUserspace -ne 'yes')    { throw "Not in userspace fastboot (is-userspace='$isUserspace'). Use TWRP > Advanced > Fastboot, not LK fastboot. Aborting." }
if ($unlocked -ne 'yes')       { throw "Bootloader is not unlocked. This firmware requires UBL. Aborting." }

if ($CheckOnly) {
  Write-Host "CHECK ONLY: all verifications passed, nothing flashed."
  exit 0
}

# ---- 3. Flash sequence ----
$steps = @(
  @('super',         'super.img'),
  @('vbmeta_system', 'vbmeta_system.img'),
  @('vbmeta_vendor', 'vbmeta_vendor.img'),
  @('boot',          'boot.img'),
  @('vbmeta',        'vbmeta.img')
)
foreach ($step in $steps) {
  $part = $step[0]; $file = Join-Path $ReleaseDir $step[1]
  if ($part -eq 'super') {
    Write-Host "== Flashing super (several minutes; keep the phone screen awake by tapping the SCREEN - not Power - and do not unplug) =="
  } else {
    Write-Host "== Flashing $part =="
  }
  & $Fastboot -s $Serial flash $part $file
  if ($LASTEXITCODE -ne 0) { throw "Flash of $part FAILED with exit code $LASTEXITCODE. Device may be in a partial state: re-enter TWRP fastbootd and re-run this script." }
}

# ---- 4. Reboot + verify ----
Write-Host "== Rebooting to system =="
& $Fastboot -s $Serial reboot
if ($LASTEXITCODE -ne 0) { throw "fastboot reboot failed ($LASTEXITCODE)" }

Write-Host "== Waiting for boot_completed (first boot can take a few minutes) =="
$booted = $false
for ($i = 1; $i -le 36; $i++) {
  Start-Sleep -Seconds 10
  $state = (& $Adb -s $Serial shell getprop sys.boot_completed 2>$null) -join ''
  if ($state.Trim() -eq '1') { $booted = $true; break }
}
if (-not $booted) { throw "boot_completed not reached within 6 minutes. Check the phone screen; rollback instructions are in guide 06." }

Write-Host "== Post-flash checks =="
Write-Host ("  veritymode: " + ((& $Adb -s $Serial shell getprop ro.boot.veritymode) -join '').Trim())
Write-Host "  third-party packages:"
& $Adb -s $Serial shell pm list packages -3
Write-Host "DONE. Now verify in TWRP: adb reboot recovery must still show TWRP after a system boot (native persistence)."
