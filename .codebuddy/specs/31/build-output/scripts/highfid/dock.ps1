[CmdletBinding()]
param([switch]$Install,[switch]$Status,[string]$TestRoot)

$common = Join-Path $PSScriptRoot '..\..\src\HighFid\Common.psm1'
Import-Module $common -Force

$root = Get-HighFidRoot -TestRoot $TestRoot
$config = Join-Path $root 'dock.json'
$skin = Join-Path $root 'skins/MacTheme/Dock.ini'

if ($Install) {
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'Dock configuration'
  $display = Get-HighFidDisplayMetrics
  $width = [int][math]::Min([math]::Max(240, 420 * $display.ScaleX), [math]::Max(240, $display.Width - 40))
  $height = [int][math]::Max(48, 64 * $display.ScaleX)
  New-Item -ItemType Directory -Path (Split-Path $skin) -Force | Out-Null
  @('[Rainmeter]','Update=1000','[Metadata]','Name=MacTheme Dock','[Dock]','Meter=Image',"W=$width","H=$height",'SolidColor=245,245,247,190') | Set-Content $skin -Encoding UTF8
  [pscustomobject]@{ Enabled=$true; Skin='skins/MacTheme/Dock.ini'; Position='bottom'; Layout=$display; Mode='high-fidelity' } | ConvertTo-Json -Depth 5 | Set-Content $config -Encoding UTF8
}
if (-not $Install -or $Status) {
  if (-not (Test-Path $config)) { [pscustomobject]@{ Enabled=$false; Skin='skins/MacTheme/Dock.ini'; Position='bottom' } | ConvertTo-Json -Compress -Depth 4; exit 0 }
  Get-Content $config -Raw -Encoding UTF8
}
exit 0
