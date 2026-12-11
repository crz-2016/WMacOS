[CmdletBinding()]
param([switch]$Install,[switch]$Status,[string]$TestRoot)
$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
$config = Join-Path $root 'shell-mods.json'
if ($Install) {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  [pscustomobject]@{ Enabled=$true; Mods=@('taskbar-style','start-menu-style','explorer-compact'); Mode='high-fidelity' } | ConvertTo-Json -Depth 4 | Set-Content $config -Encoding UTF8
}
if (-not (Test-Path $config)) { [pscustomobject]@{ Enabled=$false; Mods=@() } | ConvertTo-Json -Compress; exit 0 }
Get-Content $config -Raw -Encoding UTF8
exit 0
