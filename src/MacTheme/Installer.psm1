$script:WallpaperPngBase64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII='

function Get-MacThemeRoot {
  param([string]$TestRoot)
  if ($TestRoot) { return $TestRoot }
  return (Join-Path $env:LOCALAPPDATA 'MacTheme')
}

function Write-Log {
  param([string]$Root, [string]$Name, [string]$Message)
  $line = '[{0}] {1}' -f (Get-Date).ToString('o'), $Message
  Add-Content -Path (Join-Path $Root $Name) -Value $line -Encoding UTF8
}

function Get-PersonalizationState {
  param([string]$Root, [bool]$TestMode)
  if ($TestMode) {
    $snapshot = Join-Path $Root 'personalization.original.json'
    if (Test-Path $snapshot) {
      return Get-Content -Path $snapshot -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    return [pscustomobject]@{ Wallpaper = ''; WallpaperStyle = '10'; TileWallpaper = '0' }
  }

  $desktop = Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -ErrorAction SilentlyContinue
  return [pscustomobject]@{
    Wallpaper      = if ($desktop.WallPaper) { $desktop.WallPaper } else { '' }
    WallpaperStyle = if ($desktop.WallpaperStyle) { $desktop.WallpaperStyle } else { '10' }
    TileWallpaper  = if ($desktop.TileWallpaper) { $desktop.TileWallpaper } else { '0' }
  }
}

function Set-PersonalizationState {
  param([string]$Root, [bool]$TestMode, [object]$State)
  $stateFile = Join-Path $Root 'personalization.current.json'
  $payload = [pscustomobject]@{
    Wallpaper      = [string]$State.Wallpaper
    WallpaperStyle = [string]$State.WallpaperStyle
    TileWallpaper  = [string]$State.TileWallpaper
    ThemeApplied   = [bool]$State.ThemeApplied
  }
  $payload | ConvertTo-Json -Depth 4 | Set-Content -Path $stateFile -Encoding UTF8

  if (-not $TestMode) {
    $desktop = 'HKCU:\Control Panel\Desktop'
    New-ItemProperty -Path $desktop -Name WallPaper -Value $payload.Wallpaper -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $desktop -Name WallpaperStyle -Value $payload.WallpaperStyle -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $desktop -Name TileWallpaper -Value $payload.TileWallpaper -PropertyType String -Force | Out-Null
    try {
      & rundll32.exe user32.dll,UpdatePerUserSystemParameters 2>$null | Out-Null
    } catch {
      Write-Log -Root $Root -Name 'install.log' -Message 'Wallpaper refresh call failed; registry values were still written.'
    }
  }
}

function Install-MacTheme {
  param([string]$TestRoot)

  $testMode = [bool]$TestRoot
  $root = Get-MacThemeRoot -TestRoot $TestRoot
  New-Item -ItemType Directory -Path $root -Force | Out-Null

  $createdFiles = @()
  try {
    $snapshot = Join-Path $root 'personalization.original.json'
    if (-not (Test-Path $snapshot)) {
      $original = Get-PersonalizationState -Root $root -TestMode $testMode
      $original | ConvertTo-Json -Depth 4 | Set-Content -Path $snapshot -Encoding UTF8
    }

    $wallpaper = Join-Path $root 'wallpaper.png'
    [IO.File]::WriteAllBytes($wallpaper, [Convert]::FromBase64String($script:WallpaperPngBase64))
    $createdFiles += $wallpaper

    $themeFile = Join-Path $root 'MacTheme-Minimal.theme'
    $theme = @(
      '[Theme]',
      'DisplayName=MacTheme Minimal',
      '',
      '[Control Panel\Desktop]',
      "Wallpaper=$wallpaper",
      'TileWallpaper=0',
      'WallpaperStyle=10',
      '',
      '[MasterThemeSelector]',
      'MTSM=DABJDKT'
    )
    $theme | Set-Content -Path $themeFile -Encoding UTF8
    $createdFiles += $themeFile

    if ($env:MACTEME_FAIL_AFTER_ASSET_WRITE -eq '1') {
      throw 'Injected failure after asset write'
    }

    $applied = [pscustomobject]@{
      Wallpaper      = $wallpaper
      WallpaperStyle = '10'
      TileWallpaper  = '0'
      ThemeApplied   = $true
    }
    Set-PersonalizationState -Root $root -TestMode $testMode -State $applied

    $manifest = [pscustomobject]@{
      version     = 1
      installedAt = (Get-Date).ToString('o')
      root        = $root
      snapshot    = 'personalization.original.json'
      files       = @($createdFiles)
      testMode    = $testMode
    }
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $root 'rollback-manifest.json') -Encoding UTF8

    $elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    Write-Log -Root $root -Name 'install.log' -Message "Install completed. TestMode=$testMode Elevated=$elevated"
  }
  catch {
    $snapshot = Join-Path $root 'personalization.original.json'
    if (Test-Path $snapshot) {
      $original = Get-Content -Path $snapshot -Raw -Encoding UTF8 | ConvertFrom-Json
      $restore = [pscustomobject]@{
        Wallpaper      = $original.Wallpaper
        WallpaperStyle = $original.WallpaperStyle
        TileWallpaper  = $original.TileWallpaper
        ThemeApplied   = $false
      }
      Set-PersonalizationState -Root $root -TestMode $testMode -State $restore
    }
    foreach ($file in $createdFiles) { if (Test-Path $file) { Remove-Item -Path $file -Force } }
    Write-Log -Root $root -Name 'install.log' -Message "Install failed and rolled back: $($_.Exception.Message)"
    throw
  }
}

function Uninstall-MacTheme {
  param([string]$TestRoot)

  $testMode = [bool]$TestRoot
  $root = Get-MacThemeRoot -TestRoot $TestRoot
  $manifestPath = Join-Path $root 'rollback-manifest.json'
  if (-not (Test-Path $manifestPath)) {
    throw "Rollback manifest not found at $manifestPath"
  }

  $manifest = Get-Content -Path $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $snapshot = Join-Path $root $manifest.snapshot
  $original = Get-Content -Path $snapshot -Raw -Encoding UTF8 | ConvertFrom-Json
  $restored = [pscustomobject]@{
    Wallpaper      = $original.Wallpaper
    WallpaperStyle = $original.WallpaperStyle
    TileWallpaper  = $original.TileWallpaper
    ThemeApplied   = $false
  }

  Set-PersonalizationState -Root $root -TestMode $testMode -State $restored
  foreach ($file in $manifest.files) { if (Test-Path $file) { Remove-Item -Path $file -Force } }
  Write-Log -Root $root -Name 'uninstall.log' -Message "Uninstall completed. TestMode=$testMode"
}

Export-ModuleMember -Function Install-MacTheme, Uninstall-MacTheme
