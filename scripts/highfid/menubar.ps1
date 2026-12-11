[CmdletBinding()]
param([switch]$Install,[switch]$Status,[string]$TestRoot)
$root = if ($TestRoot) { $TestRoot } else { Join-Path $env:LOCALAPPDATA 'MacThemeHighFid' }
$config = Join-Path $root 'menubar.json'
$skin = Join-Path $root 'skins/MacTheme/MenuBar.ini'
if ($Install) {
  New-Item -ItemType Directory -Path (Split-Path $skin) -Force | Out-Null
  @('[Rainmeter]','Update=1000','[Metadata]','Name=MacTheme MenuBar','[MenuBar]','Meter=String','Text=MacTheme','FontColor=30,30,30,220','FontSize=12') | Set-Content $skin -Encoding UTF8
  [pscustomobject]@{ Enabled=$true; Skin='skins/MacTheme/MenuBar.ini'; Position='top'; Mode='high-fidelity' } | ConvertTo-Json -Depth 4 | Set-Content $config -Encoding UTF8
}
if (-not (Test-Path $config)) { [pscustomobject]@{ Enabled=$false; Skin='skins/MacTheme/MenuBar.ini'; Position='top' } | ConvertTo-Json -Compress; exit 0 }
Get-Content $config -Raw -Encoding UTF8
exit 0
