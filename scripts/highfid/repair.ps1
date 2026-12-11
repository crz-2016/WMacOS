[CmdletBinding()]
param([string]$TestRoot)

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'high-fidelity repair'
$root = Get-HighFidRoot -TestRoot $TestRoot
New-Item -ItemType Directory -Path $root -Force | Out-Null
$log = Join-Path $root 'repair.log'
Set-Content -Path $log -Value "[$(Get-Date -Format o)] Starting high-fidelity repair." -Encoding UTF8

$components = Get-HighFidComponentMap
$scripts = Get-HighFidComponentScriptMap
$reapplied = @()
$failed = @()

foreach ($name in $components.Keys) {
  $file = $components[$name]
  $path = Join-Path $root $file
  if (-not (Test-Path $path)) { continue }
  $data = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
  if (-not (Test-HighFidComponentEnabled -Data $data)) { continue }

  $scriptPath = Join-Path $PSScriptRoot $scripts[$name]
  if (-not (Test-Path $scriptPath)) {
    Add-Content -Path $log -Value "[$(Get-Date -Format o)] Missing component script for $name." -Encoding UTF8
    $failed += $file
    continue
  }

  try {
    $params = @{ Install = $true }
    if ($TestRoot) { $params.TestRoot = $TestRoot }
    & $scriptPath @params | Out-Null
    Add-Content -Path $log -Value "[$(Get-Date -Format o)] Reapplied $file." -Encoding UTF8
    $reapplied += $file
  }
  catch {
    Add-Content -Path $log -Value "[$(Get-Date -Format o)] Failed to reapply ${file}: $($_.Exception.Message)" -Encoding UTF8
    $failed += $file
  }
}

if ($reapplied.Count -eq 0 -and $failed.Count -eq 0) {
  Add-Content -Path $log -Value "[$(Get-Date -Format o)] No enabled components were available to reapply." -Encoding UTF8
}
Add-Content -Path $log -Value "[$(Get-Date -Format o)] Finished high-fidelity repair." -Encoding UTF8
$repaired = ($reapplied.Count -gt 0 -and $failed.Count -eq 0)
[pscustomobject]@{ Repaired = $repaired; Components = $reapplied; Failed = $failed; Log = $log } | ConvertTo-Json -Compress -Depth 5
if (-not $repaired) { exit 1 }
exit 0
