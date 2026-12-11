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

function Get-MacThemeAccentSettings {
  return [pscustomobject]@{
    ColorPrevalence   = 0
    AccentColor       = 0xFFFF7A00
    ColorizationColor = 0xC4E7E5E3
  }
}

function ConvertTo-Dword {
  param([long]$Value)
  if ($Value -lt 0) { return [int]$Value }
  if ($Value -gt [int]::MaxValue) {
    return [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32]$Value), 0)
  }
  return [int]$Value
}

function Get-PersonalizationState {
  param([string]$Root, [bool]$TestMode)
  if ($TestMode) {
    $snapshot = Join-Path $Root 'personalization.original.json'
    if (Test-Path $snapshot) {
      return Get-Content -Path $snapshot -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    return [pscustomobject]@{ Wallpaper = ''; WallpaperStyle = '10'; TileWallpaper = '0'; ColorPrevalence = 0; AccentColor = 0; ColorizationColor = 0 }
  }

  $desktop = Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -ErrorAction SilentlyContinue
  $dwm = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\DWM' -ErrorAction SilentlyContinue
  return [pscustomobject]@{
    Wallpaper         = if ($desktop.WallPaper) { $desktop.WallPaper } else { '' }
    WallpaperStyle    = if ($desktop.WallpaperStyle) { $desktop.WallpaperStyle } else { '10' }
    TileWallpaper     = if ($desktop.TileWallpaper) { $desktop.TileWallpaper } else { '0' }
    ColorPrevalence   = if ($null -ne $dwm.ColorPrevalence) { [int]$dwm.ColorPrevalence } else { 0 }
    AccentColor       = if ($null -ne $dwm.AccentColor) { [uint32]([int]$dwm.AccentColor -band 0xFFFFFFFFL) } else { 0 }
    ColorizationColor = if ($null -ne $dwm.ColorizationColor) { [uint32]([int]$dwm.ColorizationColor -band 0xFFFFFFFFL) } else { 0 }
  }
}

function Set-PersonalizationState {
  param([string]$Root, [bool]$TestMode, [object]$State)
  $stateFile = Join-Path $Root 'personalization.current.json'
  $payload = [pscustomobject]@{
    Wallpaper         = [string]$State.Wallpaper
    WallpaperStyle    = [string]$State.WallpaperStyle
    TileWallpaper     = [string]$State.TileWallpaper
    ThemeApplied      = [bool]$State.ThemeApplied
    ColorPrevalence   = [int]$State.ColorPrevalence
    AccentColor       = [long]$State.AccentColor
    ColorizationColor = [long]$State.ColorizationColor
  }
  $payload | ConvertTo-Json -Depth 4 | Set-Content -Path $stateFile -Encoding UTF8

  if (-not $TestMode) {
    $desktop = 'HKCU:\Control Panel\Desktop'
    New-ItemProperty -Path $desktop -Name WallPaper -Value $payload.Wallpaper -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $desktop -Name WallpaperStyle -Value $payload.WallpaperStyle -PropertyType String -Force | Out-Null
    New-ItemProperty -Path $desktop -Name TileWallpaper -Value $payload.TileWallpaper -PropertyType String -Force | Out-Null

    $dwm = 'HKCU:\Software\Microsoft\Windows\DWM'
    New-ItemProperty -Path $dwm -Name ColorPrevalence -Value ([int]$payload.ColorPrevalence) -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $dwm -Name AccentColor -Value (ConvertTo-Dword $payload.AccentColor) -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $dwm -Name ColorizationColor -Value (ConvertTo-Dword $payload.ColorizationColor) -PropertyType DWord -Force | Out-Null

    try {
      & rundll32.exe user32.dll,UpdatePerUserSystemParameters 2>$null | Out-Null
    } catch {
      Write-Log -Root $Root -Name 'install.log' -Message 'Wallpaper refresh call failed; registry values were still written.'
    }
  }
}

function Restore-MacThemePersonalization {
  param([string]$Root, [bool]$TestMode, [object]$Original)
  $restored = [pscustomobject]@{
    Wallpaper         = $Original.Wallpaper
    WallpaperStyle    = $Original.WallpaperStyle
    TileWallpaper     = $Original.TileWallpaper
    ThemeApplied      = $false
    ColorPrevalence   = $Original.ColorPrevalence
    AccentColor       = $Original.AccentColor
    ColorizationColor = $Original.ColorizationColor
  }
  Set-PersonalizationState -Root $Root -TestMode $TestMode -State $restored
}

function Install-MacThemeVisualLayer {
  param([string]$Root)

  $repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
  $source = Join-Path $repo 'assets/core'
  $manifestPath = Join-Path $source 'manifest.json'
  if (-not (Test-Path $manifestPath)) {
    throw "Visual asset manifest not found at $manifestPath"
  }

  $manifest = Get-Content -Path $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  foreach ($asset in $manifest.assets) {
    if (-not (Test-Path (Join-Path $source $asset.path))) {
      throw "Visual asset missing: $($asset.path)"
    }
  }

  $destination = Join-Path $Root 'assets/core'
  New-Item -ItemType Directory -Path $destination -Force | Out-Null
  Copy-Item -Path (Join-Path $source '*') -Destination $destination -Recurse -Force
  return @(Get-ChildItem -Path $destination -Recurse -File | ForEach-Object { $_.FullName })
}

function Get-MacThemeScreenMetrics {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  $screen = [System.Windows.Forms.Screen]::PrimaryScreen
  $scale = 1.0
  try {
    $graphics = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    if ($graphics) {
      $scale = [double]$graphics.DpiX / 96.0
      $graphics.Dispose()
    }
  } catch {
    $scale = 1.0
  }
  $monitors = @([System.Windows.Forms.Screen]::AllScreens | ForEach-Object {
    [pscustomobject]@{
      width  = [int]$_.Bounds.Width
      height = [int]$_.Bounds.Height
      primary = [bool]$_.Primary
    }
  })
  return [pscustomobject]@{
    Width    = [int]$screen.Bounds.Width
    Height   = [int]$screen.Bounds.Height
    Scale    = [math]::Round($scale, 2)
    Monitors = $monitors
  }
}

function New-MacThemeGradientBmp {
  param([string]$Path, [int]$Width, [int]$Height)

  $rowSize = [int]([math]::Floor((($Width * 3 + 3) / 4) * 4))
  $pixelDataSize = $rowSize * $Height
  $fileSize = 54 + $pixelDataSize
  $stream = [IO.File]::Open($Path, [IO.FileMode]::Create)
  try {
    $writer = New-Object IO.BinaryWriter($stream)
    $writer.Write([Text.Encoding]::ASCII.GetBytes('BM'))
    $writer.Write([int]$fileSize)
    $writer.Write([int]0)
    $writer.Write([int]54)
    $writer.Write([int]40)
    $writer.Write([int]$Width)
    $writer.Write([int]$Height)
    $writer.Write([int16]1)
    $writer.Write([int16]24)
    $writer.Write([int]0)
    $writer.Write([int]$pixelDataSize)
    $writer.Write([int]2835)
    $writer.Write([int]2835)
    $writer.Write([int]0)
    $writer.Write([int]0)
    for ($y = 0; $y -lt $Height; $y++) {
      for ($x = 0; $x -lt $Width; $x++) {
        $t = ($x + $y) / ($Width + $Height)
        $writer.Write([byte]([int](245 - 30 * $t)))
        $writer.Write([byte]([int](247 - 35 * $t)))
        $writer.Write([byte]([int](252 - 20 * $t)))
      }
      $padding = $rowSize - ($Width * 3)
      for ($p = 0; $p -lt $padding; $p++) { $writer.Write([byte]0) }
    }
  }
  finally {
    $stream.Dispose()
  }
}

function New-MacThemeScreenAdaptation {
  param([string]$Root)

  $metrics = Get-MacThemeScreenMetrics
  $wallpaper = Join-Path $Root 'wallpaper-adapted.bmp'
  New-MacThemeGradientBmp -Path $wallpaper -Width $metrics.Width -Height $metrics.Height

  $layout = [pscustomobject]@{
    mode     = 'screen-adaptive'
    width    = $metrics.Width
    height   = $metrics.Height
    scale     = $metrics.Scale
    monitors  = @($metrics.Monitors)
    wallpaper = $wallpaper
  }
  $layout | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $Root 'layout.json') -Encoding UTF8

  return [pscustomobject]@{
    WallpaperPath = $wallpaper
    Width         = $metrics.Width
    Height        = $metrics.Height
    Scale         = $metrics.Scale
  }
}

function Get-MacThemeSettings {
  param([string]$Root)
  $path = Join-Path $Root 'settings.json'
  if (Test-Path $path) {
    return Get-Content -Path $path -Raw -Encoding UTF8 | ConvertFrom-Json
  }
  return [pscustomobject]@{ AutoStartEnabled = $false }
}

function Write-MacThemeSettings {
  param([string]$Root, [object]$Settings)
  $Settings | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $Root 'settings.json') -Encoding UTF8
}

function Initialize-MacThemeSettings {
  param([string]$Root, [bool]$TestMode)

  $settings = Get-MacThemeSettings -Root $Root
  $settings.AutoStartEnabled = $false
  Write-MacThemeSettings -Root $Root -Settings $settings

  $repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
  $settingsScript = Join-Path $repo 'scripts/settings.ps1'
  $rollbackScript = Join-Path $repo 'scripts/uninstall.ps1'
  $shortcutDir = if ($TestMode) {
    Join-Path $Root 'start-menu'
  } else {
    Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\MacTheme'
  }
  New-Item -ItemType Directory -Path $shortcutDir -Force | Out-Null

  $created = @()
  $targets = @(
    [pscustomobject]@{ Name = 'settings'; Script = $settingsScript },
    [pscustomobject]@{ Name = 'rollback'; Script = $rollbackScript }
  )
  foreach ($target in $targets) {
    if ($TestMode) {
      $path = Join-Path $shortcutDir "$($target.Name).txt"
      [IO.File]::WriteAllText($path, $target.Script)
    } else {
      $path = Join-Path $shortcutDir "$($target.Name).lnk"
      $shell = New-Object -ComObject WScript.Shell
      $shortcut = $shell.CreateShortcut($path)
      $shortcut.TargetPath = 'powershell.exe'
      $shortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$($target.Script)`""
      $shortcut.Save()
    }
    $created += $path
  }
  return @((Join-Path $Root 'settings.json')) + $created
}

function Set-MacThemeAutoStart {
  param([string]$Root, [bool]$TestMode, [bool]$Enabled)
  $settings = Get-MacThemeSettings -Root $Root
  $settings.AutoStartEnabled = $Enabled
  Write-MacThemeSettings -Root $Root -Settings $settings

  if (-not $TestMode) {
    $repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $startScript = Join-Path $repo 'scripts/start.ps1'
    $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    if ($Enabled) {
      $command = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$startScript`""
      New-ItemProperty -Path $runKey -Name MacTheme -Value $command -PropertyType String -Force | Out-Null
    }
    else {
      Remove-ItemProperty -Path $runKey -Name MacTheme -ErrorAction SilentlyContinue
    }
  }

  return $settings
}

function Get-MacThemeHelperStatus {
  param([string]$Root)
  $marker = Join-Path $Root 'runtime/running.json'
  if (Test-Path $marker) {
    return Get-Content -Path $marker -Raw -Encoding UTF8 | ConvertFrom-Json
  }
  return [pscustomobject]@{ Running = $false; ProcessId = 0 }
}

function Set-MacThemeHelperRunning {
  param([string]$Root, [bool]$TestMode, [bool]$Running)

  $runtimeDir = Join-Path $Root 'runtime'
  New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null
  $marker = Join-Path $runtimeDir 'running.json'
  $helper = Join-Path $runtimeDir 'MacThemeHelper.ahk'

  if (-not $Running) {
    if (Test-Path $marker) {
      $current = Get-Content -Path $marker -Raw -Encoding UTF8 | ConvertFrom-Json
      if (-not $TestMode -and $current.ProcessId -gt 0) {
        Stop-Process -Id $current.ProcessId -Force -ErrorAction SilentlyContinue
      }
    }
    Remove-Item -Path $marker -Force -ErrorAction SilentlyContinue
    return Get-MacThemeHelperStatus -Root $Root
  }

  $processId = 0
  if (-not $TestMode) {
    $runtimeExe = Join-Path $runtimeDir 'autohotkey/AutoHotkey64.exe'
    if (-not (Test-Path $runtimeExe)) {
      $runtimeExe = Join-Path $runtimeDir 'autohotkey/AutoHotkey32.exe'
    }
    try {
      $process = Start-Process -FilePath $runtimeExe -ArgumentList "`"$helper`"" -PassThru -WindowStyle Hidden
      if ($process) { $processId = $process.Id }
    } catch {
      $processId = 0
    }
  }

  [pscustomobject]@{ Running = $true; ProcessId = $processId } |
    ConvertTo-Json -Depth 3 |
    Set-Content -Path $marker -Encoding UTF8
  return Get-MacThemeHelperStatus -Root $Root
}

function Initialize-MacThemeHelperRuntime {
  param([string]$Root, [bool]$TestMode)

  $repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
  $source = Join-Path $repo 'src/runtime/MacThemeHelper.ahk'
  $zipSource = Join-Path $repo 'assets/runtime/AutoHotkey_2.0.33.zip'
  $runtimeDir = Join-Path $Root 'runtime'
  New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null
  $destination = Join-Path $runtimeDir 'MacThemeHelper.ahk'
  $zipDestination = Join-Path $runtimeDir 'AutoHotkey_2.0.33.zip'
  Copy-Item -Path $source -Destination $destination -Force
  Copy-Item -Path $zipSource -Destination $zipDestination -Force

  $extractDir = Join-Path $runtimeDir 'autohotkey'
  if (-not (Test-Path (Join-Path $extractDir 'AutoHotkey64.exe'))) {
    Expand-Archive -Path $zipDestination -DestinationPath $extractDir -Force
  }

  Set-MacThemeHelperRunning -Root $Root -TestMode $TestMode -Running $false | Out-Null
  return @($destination, $zipDestination)
}

function Get-MacThemeFeatures {
  param([string]$Root)
  $path = Join-Path $Root 'features.json'
  if (Test-Path $path) {
    return Get-Content -Path $path -Raw -Encoding UTF8 | ConvertFrom-Json
  }
  return [pscustomobject]@{
    Dock           = $true
    Launchpad      = $true
    Spotlight      = $true
    WindowControls = $true
    MenuBar        = $true
  }
}

function Write-MacThemeFeatures {
  param([string]$Root, [object]$Features)
  $Features | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $Root 'features.json') -Encoding UTF8
  $ini = @(
    '[Features]',
    "Dock=$([int][bool]$Features.Dock)",
    "Launchpad=$([int][bool]$Features.Launchpad)",
    "Spotlight=$([int][bool]$Features.Spotlight)",
    "WindowControls=$([int][bool]$Features.WindowControls)",
    "MenuBar=$([int][bool]$Features.MenuBar)"
  )
  $ini | Set-Content -Path (Join-Path $Root 'features.ini') -Encoding ASCII
}

function Initialize-MacThemeFeatures {
  param([string]$Root)
  $features = [pscustomobject]@{
    Dock           = $true
    Launchpad      = $true
    Spotlight      = $true
    WindowControls = $true
    MenuBar        = $true
  }
  Write-MacThemeFeatures -Root $Root -Features $features
  return @((Join-Path $Root 'features.json'), (Join-Path $Root 'features.ini'))
}

function Set-MacThemeFeature {
  param([string]$Root, [string]$Name, [bool]$Enabled)

  $allowed = @('Dock', 'Launchpad', 'Spotlight', 'WindowControls', 'MenuBar')
  if ($allowed -notcontains $Name) {
    throw "Unknown feature: $Name"
  }

  $features = Get-MacThemeFeatures -Root $Root
  $features | Add-Member -NotePropertyName $Name -NotePropertyValue $Enabled -Force
  Write-MacThemeFeatures -Root $Root -Features $features
  return $features
}

function Get-MacThemePanelStatus {
  param([string]$Root)
  $path = Join-Path $Root 'settings-panel.txt'
  return [pscustomobject]@{
    PanelLanguage = 'zh-CN'
    PanelFile     = $path
    Exists        = [bool](Test-Path $path)
  }
}

function Initialize-MacThemeSettingsPanel {
  param([string]$Root)
  $path = Join-Path $Root 'settings-panel.txt'
  $lines = @(
    'MacTheme 设置',
    '自动启动：默认关闭，可在设置中开启。',
    '功能：Dock、启动台、聚焦搜索、窗口按钮、菜单栏。',
    '使用设置命令查看状态、切换自启和功能开关。'
  )
  $lines | Set-Content -Path $path -Encoding UTF8
  return @($path)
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

    $settingFiles = Initialize-MacThemeSettings -Root $root -TestMode $testMode
    $createdFiles += $settingFiles

    $helperFiles = Initialize-MacThemeHelperRuntime -Root $root -TestMode $testMode
    $createdFiles += $helperFiles

    $featureFiles = Initialize-MacThemeFeatures -Root $root
    $createdFiles += $featureFiles

    $panelFiles = Initialize-MacThemeSettingsPanel -Root $root
    $createdFiles += $panelFiles

    $adaptation = New-MacThemeScreenAdaptation -Root $root
    $wallpaper = $adaptation.WallpaperPath
    $createdFiles += $wallpaper
    $createdFiles += (Join-Path $root 'layout.json')

    $themeFile = Join-Path $root 'MacTheme-Minimal.theme'
    $theme = @(
      '[Theme]',
      'DisplayName=MacTheme Minimal',
      'SetLogonBackground=0',
      '',
      '[Control Panel\Cursors]',
      'AppStarting=%SystemRoot%\cursors\aero_working.ani',
      'Arrow=%SystemRoot%\cursors\aero_arrow.cur',
      'Crosshair=',
      'Hand=%SystemRoot%\cursors\aero_link.cur',
      'Help=%SystemRoot%\cursors\aero_helpsel.cur',
      'IBeam=',
      'No=%SystemRoot%\cursors\aero_unavail.cur',
      'NWPen=%SystemRoot%\cursors\aero_pen.cur',
      'SizeAll=%SystemRoot%\cursors\aero_move.cur',
      'SizeNESW=%SystemRoot%\cursors\aero_nesw.cur',
      'SizeNS=%SystemRoot%\cursors\aero_ns.cur',
      'SizeNWSE=%SystemRoot%\cursors\aero_nwse.cur',
      'SizeWE=%SystemRoot%\cursors\aero_ew.cur',
      'UpArrow=%SystemRoot%\cursors\aero_up.cur',
      'Wait=%SystemRoot%\cursors\aero_busy.ani',
      'DefaultValue=Windows Default',
      '',
      '[Control Panel\Desktop]',
      "Wallpaper=$wallpaper",
      'TileWallpaper=0',
      'WallpaperStyle=10',
      'Pattern=',
      '',
      '[VisualStyles]',
      'Path=%ResourceDir%\Themes\Aero\Aero.msstyles',
      'ColorStyle=NormalColor',
      'Size=NormalSize',
      'AutoColorization=0',
      'ColorizationColor=0XC40078D4',
      'SystemMode=Light',
      'AppMode=Light',
      '',
      '[boot]',
      'SCRNSAVE.EXE=',
      '',
      '[MasterThemeSelector]',
      'MTSM=RJSPBS',
      '',
      '[Sounds]',
      'SchemeName=@%SystemRoot%\System32\mmres.dll,-800'
    )
    $theme | Set-Content -Path $themeFile -Encoding ASCII
    $createdFiles += $themeFile

    $assetFiles = Install-MacThemeVisualLayer -Root $root
    $createdFiles += $assetFiles

    $accent = Get-MacThemeAccentSettings
    $applied = [pscustomobject]@{
      Wallpaper         = $wallpaper
      WallpaperStyle    = '10'
      TileWallpaper     = '0'
      ThemeApplied      = $true
      ColorPrevalence   = $accent.ColorPrevalence
      AccentColor       = $accent.AccentColor
      ColorizationColor = $accent.ColorizationColor
    }
    Set-PersonalizationState -Root $root -TestMode $testMode -State $applied

    if (-not $testMode) {
      Invoke-Item -Path $themeFile
    }

    if ($env:MACTEME_TEST_FAIL_AFTER_THEME_APPLY -eq '1') {
      throw 'Injected failure after theme apply'
    }

    $manifest = [pscustomobject]@{
      version     = 1
      installedAt = (Get-Date).ToString('o')
      root        = $root
      snapshot     = 'personalization.original.json'
      files        = @($createdFiles)
      startupItems = @('runtime/MacThemeHelper.ahk', 'runtime/autohotkey')
      testMode     = $testMode
    }
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $root 'rollback-manifest.json') -Encoding UTF8

    Write-Log -Root $root -Name 'install.log' -Message "Install completed. TestMode=$testMode"
  }
  catch {
    $snapshot = Join-Path $root 'personalization.original.json'
    if (Test-Path $snapshot) {
      $original = Get-Content -Path $snapshot -Raw -Encoding UTF8 | ConvertFrom-Json
      Restore-MacThemePersonalization -Root $root -TestMode $testMode -Original $original
    }
    foreach ($file in $createdFiles) { if (Test-Path $file) { Remove-Item -Path $file -Force } }
    Write-Log -Root $root -Name 'install.log' -Message "Install failed and rolled back: $($_.Exception.Message)"
    throw
  }
}

function Invoke-MacThemeRollback {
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

  Set-MacThemeHelperRunning -Root $root -TestMode $testMode -Running $false | Out-Null
  Restore-MacThemePersonalization -Root $root -TestMode $testMode -Original $original
  foreach ($file in $manifest.files) { if (Test-Path $file) { Remove-Item -Path $file -Force } }
  $autoDir = Join-Path $root 'runtime/autohotkey'
  if (Test-Path $autoDir) { Remove-Item -Path $autoDir -Recurse -Force }
  Write-Log -Root $root -Name 'rollback.log' -Message "Rollback completed. TestMode=$testMode"
}

Export-ModuleMember -Function Install-MacTheme, Invoke-MacThemeRollback, Get-MacThemeSettings, Set-MacThemeAutoStart, Get-MacThemeRoot, Get-MacThemeHelperStatus, Set-MacThemeHelperRunning, Get-MacThemeFeatures, Set-MacThemeFeature, Get-MacThemePanelStatus, Get-MacThemeAccentSettings
