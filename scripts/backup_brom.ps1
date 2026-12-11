$ErrorActionPreference = "Continue"
Set-Location "C:\Users\VIVOBOOK PRO\mtkclient"
$py = "C:\Users\VIVOBOOK PRO\mtkclient\.venv\Scripts\python.exe"
$mtk = "C:\Users\VIVOBOOK PRO\mtkclient\mtk.py"
# Artifacts land directly in the WSL workdir (single source of truth);
# only the mtkclient tool itself lives on the Windows host.
$bromDir = "\\wsl.localhost\Ubuntu\home\dev\realme-rmx2180\backup\brom-$(Get-Date -Format yyyyMMdd)"
$outDir = "$bromDir\partitions"
$logFile = "$bromDir\brom_backup.log"
New-Item -ItemType Directory -Force -Path $outDir,"C:\Users\VIVOBOOK PRO\mtkclient\logs" | Out-Null

"=== Read-only BROM Partition Backup (WinUSB) Started $(Get-Date -Format o) ===" | Out-File -Encoding utf8 $logFile
& $py -u $mtk rl --skip super,userdata,cache $outDir *>> $logFile
$ec = $LASTEXITCODE
"=== mtk.py rl exit code: $ec ($(Get-Date -Format o)) ===" | Out-File -Encoding utf8 -Append $logFile

if ($ec -eq 0) {
  $files = Get-ChildItem -Path $outDir -File
  $hashes = foreach ($f in $files) {
    $h = (Get-FileHash $f.FullName -Algorithm SHA256).Hash
    "$h  $($f.Name)"
  }
  $hashes | Out-File -Encoding utf8 "$bromDir\SHA256SUMS.txt"
  "=== Dumped $($files.Count) files and wrote SHA256SUMS.txt ===" | Out-File -Encoding utf8 -Append $logFile
  # mtkclient can exit 0 after a degraded session (e.g. DA handshake
  # dropped mid-dump) leaving zero-byte partition files behind.
  # Never treat that as success: report it loudly and exit non-zero.
  $zero = @($files | Where-Object { $_.Length -eq 0 })
  if ($zero.Count -gt 0 -or $files.Count -lt 40) {
    $msg = "WARNING: INCOMPLETE DUMP - $($files.Count) files, $($zero.Count) zero-byte: $($zero.Name -join ', '). Re-run after PMIC reset (unplug, hold Power+VolDown 20s, replug holding VolUp+VolDown with this script already waiting)."
    Write-Warning $msg
    $msg | Out-File -Encoding utf8 -Append $logFile
    exit 2
  }
  Write-Host "Dump validation OK: $($files.Count) files, none zero-byte."
}
