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
    & $Path -TestRoot $TestRoot -NonInteractive 2>$null | Out-Null
    return $LASTEXITCODE
  }
  finally {
    $ErrorActionPreference = $previous
  }
}

$repo = Split-Path -Parent $PSScriptRoot
$install = Join-Path $repo 'scripts/install.ps1'
$uninstall = Join-Path $repo 'scripts/uninstall.ps1'
$root = Join-Path $env:TEMP ('mactheme-test-' + [guid]::NewGuid().ToString('N'))

try {
  New-Item -ItemType Directory -Path $root -Force | Out-Null
  $originalState = Join-Path $root 'personalization.original.json'
  [IO.File]::WriteAllText($originalState, '{"Wallpaper":"before","WallpaperStyle":"0","TileWallpaper":"0"}')

  $installCode = Invoke-Script -Path $install -TestRoot $root
  Assert-True ($installCode -eq 0) 'install command must exit 0 without admin'

  $manifest = Join-Path $root 'rollback-manifest.json'
  Assert-True (Test-Path $manifest) 'install must create a rollback manifest'

  $manifestData = Get-Content -Path $manifest -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($null -ne $manifestData.snapshot) 'rollback manifest must contain a snapshot reference'
  Assert-True ($manifestData.files.Count -gt 0) 'rollback manifest must contain installed files'

  $themeFile = Join-Path $root 'MacTheme-Minimal.theme'
  Assert-True (Test-Path $themeFile) 'install must apply a minimal theme file'
  $themeContent = Get-Content -Path $themeFile -Raw
  Assert-True ($themeContent -match '\[Theme\]') 'theme file must be a valid theme document'

  $stateFile = Join-Path $root 'personalization.current.json'
  Assert-True (Test-Path $stateFile) 'install must record current personalization state'
  $state = Get-Content -Path $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($state.ThemeApplied -eq $true) 'install must make theme application observable'

  $installLog = Join-Path $root 'install.log'
  Assert-True (Test-Path $installLog) 'install must write a reviewable log'

  $uninstallCode = Invoke-Script -Path $uninstall -TestRoot $root
  Assert-True ($uninstallCode -eq 0) 'uninstall command must exit 0'

  $restored = Get-Content -Path $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($restored.Wallpaper -eq 'before') 'uninstall must restore wallpaper'
  Assert-True ($restored.ThemeApplied -eq $false) 'uninstall must clear theme application state'

  $uninstallLog = Join-Path $root 'uninstall.log'
  Assert-True (Test-Path $uninstallLog) 'uninstall must write a reviewable log'

  $env:MACTEME_FAIL_AFTER_ASSET_WRITE = '1'
  $failCode = Invoke-Script -Path $install -TestRoot $root
  Remove-Item Env:MACTEME_FAIL_AFTER_ASSET_WRITE -ErrorAction SilentlyContinue
  Assert-True ($failCode -ne 0) 'injected install failure must exit non-zero'
  Assert-True (-not (Test-Path $themeFile)) 'failed install must remove written theme file'
  $rolledBack = Get-Content -Path $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
  Assert-True ($rolledBack.Wallpaper -eq 'before') 'failed install must restore wallpaper'
  Assert-True ($rolledBack.ThemeApplied -eq $false) 'failed install must clear theme state'

  Write-Host 'PASS: install-uninstall CLI seam'
}
finally {
  if (Test-Path $root) { Remove-Item -Path $root -Recurse -Force }
}
