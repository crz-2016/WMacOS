$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

$repo = Split-Path -Parent $PSScriptRoot
$install = Join-Path $repo 'scripts/install.ps1'
$root = Join-Path $env:TEMP ('mactheme-theme-encoding-' + [guid]::NewGuid().ToString('N'))

try {
  & $install -TestRoot $root | Out-Null
  Assert-True ($LASTEXITCODE -eq 0) 'install must exit 0'

  $theme = Join-Path $root 'MacTheme-Minimal.theme'
  Assert-True (Test-Path $theme) 'theme file must be generated'

  $bytes = [IO.File]::ReadAllBytes($theme)
  $hasUtf8Bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
  Assert-True (-not $hasUtf8Bom) 'theme file must not start with a UTF-8 BOM'
  Assert-True ($bytes[0] -eq 0x5B) 'theme file must start with ['

  $content = [Text.Encoding]::ASCII.GetString($bytes)
  foreach ($section in @('[Theme]', '[Control Panel\Cursors]', '[Control Panel\Desktop]', '[VisualStyles]', '[boot]', '[MasterThemeSelector]', '[Sounds]')) {
    Assert-True ($content.Contains($section)) "theme file must contain $section"
  }
  Assert-True ($content -match 'MTSM=RJSPBS') 'theme file must use the standard MTSM selector'

  Write-Host 'PASS: theme encoding and structure seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
