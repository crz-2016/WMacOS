[CmdletBinding()]
param([switch]$Install,[switch]$Status,[string]$TestRoot)

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

$root = Get-HighFidRoot -TestRoot $TestRoot
$config = Join-Path $root 'window-controls.json'
if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'window controls configuration'
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  [pscustomobject]@{ Enabled=$true; Buttons=@('close','minimize','maximize'); Style='macOS-like'; Mode='high-fidelity' } | ConvertTo-Json -Depth 4 | Set-Content $config -Encoding UTF8
}
if (-not $Install -or $Status) {
  if (-not (Test-Path $config)) { [pscustomobject]@{ Enabled=$false; Buttons=@() } | ConvertTo-Json -Compress -Depth 4; exit 0 }
  Get-Content $config -Raw -Encoding UTF8
}
exit 0
