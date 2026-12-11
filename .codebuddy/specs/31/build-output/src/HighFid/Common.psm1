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

function Test-HighFidWriteAllowed {
  param([string]$TestRoot)
  if ($TestRoot) { return $true }
  return (Test-HighFidAdmin)
}

function Get-HighFidComponents {
  return @(
    [pscustomobject]@{ Name = 'Rainmeter'; Config = 'rainmeter.json'; Script = 'rainmeter.ps1' }
    [pscustomobject]@{ Name = 'Dock'; Config = 'dock.json'; Script = 'dock.ps1' }
    [pscustomobject]@{ Name = 'MenuBar'; Config = 'menubar.json'; Script = 'menubar.ps1' }
    [pscustomobject]@{ Name = 'Launchpad'; Config = 'launchpad.json'; Script = 'launchpad.ps1' }
    [pscustomobject]@{ Name = 'Spotlight'; Config = 'spotlight.json'; Script = 'spotlight.ps1' }
    [pscustomobject]@{ Name = 'TranslucentTB'; Config = 'translucenttb.json'; Script = 'translucenttb.ps1' }
    [pscustomobject]@{ Name = 'Windhawk'; Config = 'windhawk.json'; Script = 'windhawk.ps1' }
    [pscustomobject]@{ Name = 'ShellMods'; Config = 'shell-mods.json'; Script = 'shell-mods.ps1' }
    [pscustomobject]@{ Name = 'SystemAssets'; Config = 'system-assets.json'; Script = 'assets.ps1' }
    [pscustomobject]@{ Name = 'WindowControls'; Config = 'window-controls.json'; Script = 'window-controls.ps1' }
  )
}

function Get-HighFidComponentMap {
  $map = [ordered]@{}
  foreach ($component in Get-HighFidComponents) { $map[$component.Name] = $component.Config }
  return $map
}

function Get-HighFidComponentScriptMap {
  $map = [ordered]@{}
  foreach ($component in Get-HighFidComponents) { $map[$component.Name] = $component.Script }
  return $map
}

function Test-HighFidComponentEnabled {
  param([object]$Data)
  if ($null -eq $Data) { return $false }

  foreach ($property in @('Enabled', 'Installed', 'SkinLoaded')) {
    if ($Data.PSObject.Properties.Name -contains $property) {
      return [bool]$Data.$property
    }
  }

  foreach ($property in @('Icons', 'Cursors', 'Sounds')) {
    if ($Data.PSObject.Properties.Name -contains $property -and [bool]$Data.$property) {
      return $true
    }
  }

  return $false
}

function Get-HighFidDisplayMetrics {
  try {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    $screen = [System.Windows.Forms.Screen]::PrimaryScreen
    if ($null -ne $screen) {
      $bitmap = New-Object System.Drawing.Bitmap 1, 1
      $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
      try {
        $dpiX = [double]$graphics.DpiX
      }
      finally {
        $graphics.Dispose()
        $bitmap.Dispose()
      }
      $scale = if ($dpiX -gt 0) { [math]::Round($dpiX / 96.0, 2) } else { 1.0 }
      return [pscustomobject]@{
        Width  = [int]$screen.Bounds.Width
        Height = [int]$screen.Bounds.Height
        ScaleX = $scale
        Source = 'PrimaryScreen'
      }
    }
  }
  catch {
  }

  try {
    $video = Get-CimInstance Win32_VideoController -ErrorAction Stop |
      Where-Object { $_.CurrentHorizontalResolution -and $_.CurrentVerticalResolution } |
      Select-Object -First 1
    if ($video) {
      return [pscustomobject]@{
        Width  = [int]$video.CurrentHorizontalResolution
        Height = [int]$video.CurrentVerticalResolution
        ScaleX = 1.0
        Source = 'Win32_VideoController'
      }
    }
  }
  catch {
  }

  return [pscustomobject]@{ Width = 1; Height = 1; ScaleX = 1.0; Source = 'Unavailable' }
}

function Get-HighFidToolState {
  $programFiles = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, (Join-Path $env:LOCALAPPDATA 'Programs')) | Where-Object { $_ }

  $rainmeterPaths = foreach ($base in $programFiles) {
    Join-Path $base 'Rainmeter\Rainmeter.exe'
  }
  $windhawkPaths = foreach ($base in $programFiles) {
    Join-Path $base 'Windhawk\windhawk.exe'
  }

  $rainmeterCommand = Get-Command 'rainmeter.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
  $windhawkCommand = Get-Command 'windhawk.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
  $rainmeterPath = if ($rainmeterCommand) { $rainmeterCommand.Source } else { @($rainmeterPaths | Where-Object { Test-Path $_ } | Select-Object -First 1) }
  $windhawkPath = if ($windhawkCommand) { $windhawkCommand.Source } else { @($windhawkPaths | Where-Object { Test-Path $_ } | Select-Object -First 1) }

  $translucentPackage = $null
  try {
    $translucentPackage = Get-AppxPackage -Name '*TranslucentTB*' -ErrorAction SilentlyContinue | Select-Object -First 1
  }
  catch {
    $translucentPackage = $null
  }

  return [pscustomobject][ordered]@{
    Rainmeter              = [bool]$rainmeterPath
    RainmeterPath          = [string]$rainmeterPath
    Windhawk               = [bool]$windhawkPath
    WindhawkPath           = [string]$windhawkPath
    TranslucentTB          = [bool]$translucentPackage
    TranslucentTBFamilyName = [string]$translucentPackage.PackageFamilyName
  }
}

function Remove-HighFidManagedComponents {
  param([string]$Root)

  foreach ($component in Get-HighFidComponents) {
    $path = Join-Path $Root $component.Config
    if (Test-Path $path) { Remove-Item -Path $path -Force }
  }
  $skins = Join-Path $Root 'skins'
  if (Test-Path $skins) { Remove-Item -Path $skins -Recurse -Force }
}

function Assert-HighFidWriteAllowed {
  param([string]$TestRoot, [string]$Operation)
  if (-not (Test-HighFidWriteAllowed -TestRoot $TestRoot)) {
    Write-Error "Administrator privileges required for $Operation."
    exit 1
  }
}

Export-ModuleMember -Function Get-HighFidRoot, Test-HighFidAdmin, Test-HighFidWriteAllowed, Get-HighFidComponents, Get-HighFidComponentMap, Get-HighFidComponentScriptMap, Test-HighFidComponentEnabled, Get-HighFidDisplayMetrics, Get-HighFidToolState, Remove-HighFidManagedComponents, Assert-HighFidWriteAllowed
