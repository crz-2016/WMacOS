[CmdletBinding()]
param([switch]$Install,[switch]$Status,[string]$TestRoot)

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

$root = Get-HighFidRoot -TestRoot $TestRoot
$config = Join-Path $root 'shell-mods.json'
if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'shell mods configuration'
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  [pscustomobject]@{ Enabled=$true; Mods=@('taskbar-style','start-menu-style','explorer-compact'); Mode='high-fidelity' } | ConvertTo-Json -Depth 4 | Set-Content $config -Encoding UTF8
}
if (-not $Install -or $Status) {
  if (-not (Test-Path $config)) { [pscustomobject]@{ Enabled=$false; Mods=@() } | ConvertTo-Json -Compress -Depth 4; exit 0 }
  Get-Content $config -Raw -Encoding UTF8
}
exit 0
