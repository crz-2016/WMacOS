$ErrorActionPreference = 'Stop'

function Assert-True {
  param([bool]$Condition, [string]$Message)
  if (-not $Condition) { throw "ASSERT FAILED: $Message" }
}

function Invoke-Script {
  param([string]$Path, [string]$TestRoot)
  $previous = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & $Path -TestRoot $TestRoot 2>$null | Out-Null
    return $LASTEXITCODE
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

$repo = Split-Path -Parent $PSScriptRoot
$install = Join-Path $repo 'scripts/install.ps1'
$root = Join-Path $env:TEMP ('mactheme-screen-' + [guid]::NewGuid().ToString('N'))

try {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $code = Invoke-Script -Path $install -TestRoot $root
  Assert-True ($code -eq 0) 'install must complete with screen adaptation'

  $layoutPath = Join-Path $root 'layout.json'
  Assert-True (Test-Path $layoutPath) 'install must write a screen adaptation layout'
  $layout = Get-Content -Path $layoutPath -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($layout.mode -eq 'screen-adaptive') 'layout must be screen-adaptive'
  Assert-True ($layout.width -gt 0) 'layout must record a positive width'
  Assert-True ($layout.height -gt 0) 'layout must record a positive height'
  Assert-True ($layout.scale -gt 0) 'layout must record a positive scale'

  $wallpaper = Join-Path $root 'wallpaper-adapted.bmp'
  Assert-True (Test-Path $wallpaper) 'install must generate an adapted wallpaper'
  $bytes = [IO.File]::ReadAllBytes($wallpaper)
  $bitmapWidth = [BitConverter]::ToInt32($bytes, 18)
  $bitmapHeight = [BitConverter]::ToInt32($bytes, 22)
  Assert-True ($bitmapWidth -eq $layout.width) 'wallpaper width must match detected screen'
  Assert-True ($bitmapHeight -eq $layout.height) 'wallpaper height must match detected screen'

  $theme = Get-Content -Path (Join-Path $root 'MacTheme-Minimal.theme') -Raw
  Assert-True ($theme -match 'wallpaper-adapted\.bmp') 'theme must reference the adapted wallpaper'

  Write-Host 'PASS: screen adaptation seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
