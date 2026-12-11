function Get-HighFidRoot {
  param([string]$TestRoot)
  if ($TestRoot) { return $TestRoot }
  return (Join-Path $env:LOCALAPPDATA 'MacThemeHighFid')
}

function Test-HighFidAdmin {
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal($identity)
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-HighFidPersonalization {
  param([string]$Root, [bool]$TestMode)

  if ($TestMode) {
    $snapshot = Join-Path $Root 'personalization.original.json'
    if (Test-Path $snapshot) {
      return Get-Content -Path $snapshot -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    return [pscustomobject]@{
      Wallpaper    = ''
      AccentColor  = 0
      ThemeApplied = $false
    }
  }

  $desktop = Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -ErrorAction SilentlyContinue
  $dwm = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\DWM' -ErrorAction SilentlyContinue
  return [pscustomobject]@{
    Wallpaper    = if ($desktop.WallPaper) { [string]$desktop.WallPaper } else { '' }
    AccentColor  = if ($null -ne $dwm.AccentColor) { [long]$dwm.AccentColor } else { 0 }
    ThemeApplied = $false
  }
}

function Set-HighFidPersonalization {
  param([string]$Root, [bool]$TestMode, [object]$State)

  $payload = [pscustomobject]@{
    Wallpaper    = [string]$State.Wallpaper
    AccentColor  = [long]$State.AccentColor
    ThemeApplied = [bool]$State.ThemeApplied
  }
  $payload | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $Root 'personalization.current.json') -Encoding UTF8

  if ($TestMode) { return }

  New-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallPaper -Value $payload.Wallpaper -PropertyType String -Force | Out-Null
  $dword = [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32]($payload.AccentColor -band 0xFFFFFFFFL)), 0)
  New-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\DWM' -Name AccentColor -Value $dword -PropertyType DWord -Force | Out-Null
  rundll32.exe user32.dll,UpdatePerUserSystemParameters 2>$null | Out-Null
}

function New-HighFidWallpaper {
  param([string]$Path)

  $width = 16
  $height = 16
  $rowSize = [int]([math]::Floor((($width * 3 + 3) / 4) * 4))
  $pixelDataSize = $rowSize * $height
  $fileSize = 54 + $pixelDataSize
  $stream = [IO.File]::Open($Path, [IO.FileMode]::Create)
  try {
    $writer = New-Object IO.BinaryWriter($stream)
    $writer.Write([Text.Encoding]::ASCII.GetBytes('BM'))
    $writer.Write([int]$fileSize)
    $writer.Write([int]0)
    $writer.Write([int]54)
    $writer.Write([int]40)
    $writer.Write([int]$width)
    $writer.Write([int]$height)
    $writer.Write([int16]1)
    $writer.Write([int16]24)
    $writer.Write([int]0)
    $writer.Write([int]$pixelDataSize)
    $writer.Write([int]2835)
    $writer.Write([int]2835)
    $writer.Write([int]0)
    $writer.Write([int]0)
    for ($row = 0; $row -lt $height; $row++) {
      for ($col = 0; $col -lt $width; $col++) {
        $writer.Write([byte]247)
        $writer.Write([byte]245)
        $writer.Write([byte]245)
        $writer.Write([byte]0)
      }
      $padding = $rowSize - ($width * 3)
      for ($p = 0; $p -lt $padding; $p++) { $writer.Write([byte]0) }
    }
  }
  finally {
    $stream.Dispose()
  }
}

function Get-HighFidPlan {
  return [pscustomobject]@{
    mode        = 'high-fidelity'
    tools       = @()
    changes     = @('wallpaper', 'accent color', 'rollback manifest')
    adminNeeded = $true
  }
}

function Install-HighFidTheme {
  param([string]$TestRoot)

  $testMode = [bool]$TestRoot
  $root = Get-HighFidRoot -TestRoot $TestRoot
  if (-not $testMode -and -not (Test-HighFidAdmin)) {
    throw 'Administrator privileges required for high-fidelity install.'
  }
  New-Item -ItemType Directory -Path $root -Force | Out-Null

  $snapshot = Join-Path $root 'personalization.original.json'
  $original = Get-HighFidPersonalization -Root $root -TestMode $testMode
  $original | ConvertTo-Json -Depth 4 | Set-Content -Path $snapshot -Encoding UTF8

  $wallpaper = Join-Path $root 'wallpaper-highfid.bmp'
  New-HighFidWallpaper -Path $wallpaper

  $applied = [pscustomobject]@{
    Wallpaper    = $wallpaper
    AccentColor  = 0xFFFF7A00
    ThemeApplied = $true
  }
  Set-HighFidPersonalization -Root $root -TestMode $testMode -State $applied

  $manifest = [pscustomobject]@{
    version     = 1
    mode        = 'high-fidelity'
    installedAt = (Get-Date).ToString('o')
    root        = $root
    snapshot    = 'personalization.original.json'
    files       = @($wallpaper)
  }
  $manifest | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $root 'rollback-manifest.json') -Encoding UTF8
  Add-Content -Path (Join-Path $root 'install.log') -Value "[$(Get-Date -Format o)] Installed high-fidelity baseline. TestMode=$testMode" -Encoding UTF8
  return $manifest
}

function Invoke-HighFidRollback {
  param([string]$TestRoot)

  $testMode = [bool]$TestRoot
  $root = Get-HighFidRoot -TestRoot $TestRoot
  $manifestPath = Join-Path $root 'rollback-manifest.json'
  if (-not (Test-Path $manifestPath)) { throw 'Rollback manifest not found.' }

  $manifest = Get-Content -Path $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $original = Get-Content -Path (Join-Path $root $manifest.snapshot) -Raw -Encoding UTF8 | ConvertFrom-Json
  Set-HighFidPersonalization -Root $root -TestMode $testMode -State $original
  foreach ($file in $manifest.files) { if (Test-Path $file) { Remove-Item -Path $file -Force } }
  Add-Content -Path (Join-Path $root 'rollback.log') -Value "[$(Get-Date -Format o)] Restored high-fidelity baseline." -Encoding UTF8
}

function Get-HighFidStatus {
  param([string]$TestRoot)
  $root = Get-HighFidRoot -TestRoot $TestRoot
  $manifestPath = Join-Path $root 'rollback-manifest.json'
  return [pscustomobject]@{
    Root      = $root
    Installed = [bool](Test-Path $manifestPath)
    Manifest  = $manifestPath
  }
}

Export-ModuleMember -Function Install-HighFidTheme, Invoke-HighFidRollback, Get-HighFidStatus, Get-HighFidPlan, Test-HighFidAdmin
