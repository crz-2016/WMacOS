Import-Module (Join-Path $PSScriptRoot 'SystemIntegration.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Common.psm1') -Force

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
  param([string]$Path, [int]$Width, [int]$Height)

  $width = [math]::Max(1, $Width)
  $height = [math]::Max(1, $Height)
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
      }
      $padding = $rowSize - ($width * 3)
      for ($p = 0; $p -lt $padding; $p++) { $writer.Write([byte]0) }
    }
  }
  finally {
    $stream.Dispose()
  }
}

function Get-HighFidComponentConfigPath {
  param([string]$Root, [string]$File)
  return (Join-Path $Root $File)
}

function Read-HighFidJson {
  param([string]$Path)
  if (-not (Test-Path $Path)) { return $null }
  try {
    return Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
  }
  catch {
    return $null
  }
}

function New-HighFidComponentSnapshot {
  param([string]$Root)

  $components = Get-HighFidComponentMap
  $entries = @()
  foreach ($name in $components.Keys) {
    $file = $components[$name]
    $path = Get-HighFidComponentConfigPath -Root $Root -File $file
    $present = Test-Path $path
    $state = if ($present) { Read-HighFidJson -Path $path } else { $null }
    $entries += [pscustomobject]@{
      Name    = $name
      File    = $file
      Present = [bool]$present
      State   = $state
    }
  }

  $managedFiles = @($components.Values) + @('skins')
  return [pscustomobject]@{
    GeneratedAt  = (Get-Date).ToString('o')
    ManagedFiles = $managedFiles
    Entries      = $entries
  }
}

function Get-HighFidPlan {
  return [pscustomobject]@{
    mode        = 'high-fidelity'
    tools       = @('Rainmeter', 'Windhawk', 'TranslucentTB', 'System icons/cursors/sounds')
    changes     = @('planned wallpaper and accent color', 'planned tool installation', 'planned Rainmeter skin activation', 'planned Windhawk mod sources', 'planned TranslucentTB start', 'planned system asset changes', 'rollback manifest')
    adminNeeded = $true
  }
}

function Install-HighFidTheme {
  param([string]$TestRoot)

  $testMode = [bool]$TestRoot
  $root = Get-HighFidRoot -TestRoot $TestRoot
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'high-fidelity install'
  New-Item -ItemType Directory -Path $root -Force | Out-Null

  $snapshot = Join-Path $root 'personalization.original.json'
  $original = Get-HighFidPersonalization -Root $root -TestMode $testMode
  $original | ConvertTo-Json -Depth 4 | Set-Content -Path $snapshot -Encoding UTF8

  $display = Get-HighFidDisplayMetrics
  $wallpaper = Join-Path $root 'wallpaper-highfid.bmp'
  New-HighFidWallpaper -Path $wallpaper -Width $display.Width -Height $display.Height

  $applied = [pscustomobject]@{
    Wallpaper    = $wallpaper
    AccentColor  = 0xFFFF7A00
    ThemeApplied = $true
  }
  Set-HighFidPersonalization -Root $root -TestMode $testMode -State $applied

  $toolState = Get-HighFidToolState
  $toolSnapshot = 'tool-state.original.json'
  $toolState | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $root $toolSnapshot) -Encoding UTF8

  $componentSnapshot = 'component-snapshot.json'
  $components = New-HighFidComponentSnapshot -Root $root
  $components | ConvertTo-Json -Depth 8 | Set-Content -Path (Join-Path $root $componentSnapshot) -Encoding UTF8

  $manifest = [pscustomobject]@{
    version             = 3
    mode                = 'high-fidelity'
    installedAt         = (Get-Date).ToString('o')
    root                = $root
    snapshot            = 'personalization.original.json'
    toolSnapshot        = $toolSnapshot
    componentSnapshot   = $componentSnapshot
    systemAssetSnapshot = 'system-assets.original.json'
    files              = @($wallpaper)
    componentFiles     = @($components.ManagedFiles)
    tools              = $toolState
    display            = $display
  }
  $manifest | ConvertTo-Json -Depth 8 | Set-Content -Path (Join-Path $root 'rollback-manifest.json') -Encoding UTF8
  Add-Content -Path (Join-Path $root 'install.log') -Value "[$(Get-Date -Format o)] Installed high-fidelity baseline. TestMode=$testMode" -Encoding UTF8
  return $manifest
}

function Invoke-HighFidRollback {
  param([string]$TestRoot)

  $testMode = [bool]$TestRoot
  $root = Get-HighFidRoot -TestRoot $TestRoot
  Assert-HighFidWriteAllowed -TestRoot $TestRoot -Operation 'high-fidelity rollback'
  $manifestPath = Join-Path $root 'rollback-manifest.json'
  if (-not (Test-Path $manifestPath)) { throw 'Rollback manifest not found.' }

  $manifest = Get-Content -Path $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $original = Get-Content -Path (Join-Path $root $manifest.snapshot) -Raw -Encoding UTF8 | ConvertFrom-Json
  Set-HighFidPersonalization -Root $root -TestMode $testMode -State $original
  $assetsRestored = Restore-HighFidSystemAssets -Root $root -TestRoot $TestRoot

  Remove-HighFidManagedComponents -Root $root
  foreach ($file in $manifest.files) { if (Test-Path $file) { Remove-Item -Path $file -Force } }

  Add-Content -Path (Join-Path $root 'rollback.log') -Value "[$(Get-Date -Format o)] Restored high-fidelity baseline and removed managed component state. SystemAssetsRestored=$assetsRestored" -Encoding UTF8
}

function Get-HighFidStatus {
  param([string]$TestRoot)

  $root = Get-HighFidRoot -TestRoot $TestRoot
  $manifestPath = Join-Path $root 'rollback-manifest.json'
  $current = Read-HighFidJson -Path (Join-Path $root 'personalization.current.json')
  $toolStatePath = Join-Path $root 'tool-state.original.json'
  $originalTools = if (Test-Path $toolStatePath) { Read-HighFidJson -Path $toolStatePath } else { $null }
  $tools = Get-HighFidToolState

  $components = Get-HighFidComponentMap
  $componentState = [ordered]@{}
  foreach ($name in $components.Keys) {
    $data = Read-HighFidJson -Path (Join-Path $root $components[$name])
    $componentState[$name] = Test-HighFidComponentEnabled -Data $data
  }

  $installed = (Test-Path $manifestPath) -and ($null -ne $current) -and [bool]$current.ThemeApplied
  return [pscustomobject]@{
    Root         = $root
    Installed    = [bool]$installed
    Manifest     = $manifestPath
    ThemeApplied = if ($null -ne $current) { [bool]$current.ThemeApplied } else { $false }
    Tools        = $tools
    OriginalTools = $originalTools
    Components   = [pscustomobject]$componentState
  }
}

Export-ModuleMember -Function Install-HighFidTheme, Invoke-HighFidRollback, Get-HighFidStatus, Get-HighFidPlan
