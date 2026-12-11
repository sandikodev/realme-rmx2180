# Remove the stale Windows WPD (MTP) device node for the RMX2180 so the
# old cached friendly name (e.g. "RMX2185") is forgotten and Windows
# re-enumerates the device with the name reported by the device itself.
#
# Why this exists: Windows caches the MTP friendly name per
# VID/PID/serial instance. After flashing a recovery/ROM that changes
# ro.product.model, Explorer keeps showing the OLD name until the node
# is removed. Verified 2026-12-11 (RMX2185 -> RMX2180 after removal).
#
# Usage: run from an elevated PowerShell prompt, or just run it and
# approve the UAC prompt (script relaunches itself elevated).
# The device must be connected (recovery or system, MTP enabled).

param(
    [string]$InstanceId = "USB\VID_22D9&PID_2765&MI_00\7&359FC678&0&0000"
)

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Requesting elevation (approve the UAC prompt)..."
    $argv = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -InstanceId `"$InstanceId`""
    $p = Start-Process powershell.exe -Verb RunAs -ArgumentList $argv -Wait -PassThru
    exit $p.ExitCode
}

Write-Host "Removing WPD node: $InstanceId"
pnputil /remove-device $InstanceId
Start-Sleep -Seconds 3
Write-Host "Scanning for hardware changes..."
pnputil /scan-devices
Start-Sleep -Seconds 5
Write-Host "Current WPD devices:"
pnputil /enum-devices /connected /class WPD
