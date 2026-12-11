Import-Module (Join-Path $PSScriptRoot 'Common.psm1') -Force

function Add-HighFidExecutionPlan {
  param([string]$Root, [hashtable]$Entry)

  $path = Join-Path $Root 'execution-plan.json'
  $plan = New-Object 'System.Collections.Generic.List[object]'
  if (Test-Path $path) {
    try {
      $existing = Get-Content $path -Raw -Encoding UTF8 | ConvertFrom-Json
      if ($existing -is [array]) {
        foreach ($item in $existing) { $plan.Add($item) }
      }
      elseif ($null -ne $existing) {
        $plan.Add($existing)
      }
    }
    catch {
    }
  }

  $record = [ordered]@{ Timestamp = (Get-Date).ToString('o') }
  foreach ($key in $Entry.Keys) { $record[$key] = $Entry[$key] }
  $plan.Add([pscustomobject]$record)
  $plan.ToArray() | ConvertTo-Json -Depth 10 | Set-Content $path -Encoding UTF8
}

function Invoke-HighFidExternalCommand {
  param(
    [string]$Description,
    [string]$FilePath,
    [string[]]$Arguments = @(),
    [string]$Root,
    [string]$TestRoot
  )

  $entry = [ordered]@{
    Action     = $Description
    FilePath   = $FilePath
    Arguments  = @($Arguments)
    Execution  = if ($TestRoot) { 'planned' } else { 'executed' }
  }

  if ($TestRoot) {
    Add-HighFidExecutionPlan -Root $Root -Entry $entry
    return [pscustomobject]@{ Executed = $false; ExitCode = 0; Description = $Description }
  }

  $command = Get-Command $FilePath -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $command) { throw "Required command not found: $FilePath" }

  & $command.Source @Arguments | Out-Null
  $exitCode = $LASTEXITCODE
  $entry.ExitCode = $exitCode
  Add-HighFidExecutionPlan -Root $Root -Entry $entry
  if ($exitCode -ne 0) { throw "$Description failed with exit code $exitCode." }

  return [pscustomobject]@{ Executed = $true; ExitCode = $exitCode; Description = $Description }
}

function Install-HighFidWingetTool {
  param([string]$Tool, [string]$WingetId, [string]$Root, [string]$TestRoot)

  $arguments = @('install', '--id', $WingetId, '--exact', '--accept-source-agreements', '--accept-package-agreements', '--silent')

  if ($TestRoot) {
    $null = Invoke-HighFidExternalCommand -Description "Install $Tool from winget" -FilePath 'winget' -Arguments $arguments -Root $Root -TestRoot $TestRoot
    return [pscustomobject]@{ Installed = $true; Execution = 'planned'; WingetId = $WingetId }
  }

  $state = Get-HighFidToolState
  if ($state.$Tool) {
    Add-HighFidExecutionPlan -Root $Root -Entry @{
      Action = "Preserve existing $Tool installation"
      Tool = $Tool
      Execution = 'skipped'
    }
    return [pscustomobject]@{ Installed = $true; Execution = 'preserved'; WingetId = $WingetId }
  }

  $null = Invoke-HighFidExternalCommand -Description "Install $Tool from winget" -FilePath 'winget' -Arguments $arguments -Root $Root -TestRoot $TestRoot
  $state = Get-HighFidToolState
  if (-not $state.$Tool) { throw "$Tool was not detected after winget install." }
  return [pscustomobject]@{ Installed = $true; Execution = 'installed'; WingetId = $WingetId }
}

function Install-HighFidRainmeter {
  param([string]$Root, [string]$TestRoot)

  $tool = Install-HighFidWingetTool -Tool 'Rainmeter' -WingetId 'Rainmeter.Rainmeter' -Root $Root -TestRoot $TestRoot
  $sourceSkins = Join-Path $Root 'skins/MacTheme'
  $targetSkins = Join-Path $env:APPDATA 'Rainmeter/Skins/MacTheme'
  $skins = @('Dock', 'MenuBar', 'Launchpad', 'Spotlight')

  if ($TestRoot) {
    Add-HighFidExecutionPlan -Root $Root -Entry @{
      Action = 'Copy MacTheme Rainmeter skins'
      Source = $sourceSkins
      Target = $targetSkins
      Execution = 'planned'
    }
    foreach ($skin in $skins) {
      $null = Invoke-HighFidExternalCommand -Description "Activate Rainmeter skin $skin" -FilePath 'Rainmeter.exe' -Arguments @('!ActivateConfig', "MacTheme\$skin", "$($skin).ini") -Root $Root -TestRoot $TestRoot
    }
    return [pscustomobject]@{ Installed = $tool.Installed; SkinLoaded = $true; Execution = $tool.Execution; SkinRoot = $targetSkins }
  }

  if (Test-Path $sourceSkins) {
    New-Item -ItemType Directory -Path $targetSkins -Force | Out-Null
    Copy-Item -Path (Join-Path $sourceSkins '*') -Destination $targetSkins -Recurse -Force
  }
  Add-HighFidExecutionPlan -Root $Root -Entry @{
    Action = 'Copy MacTheme Rainmeter skins'
    Source = $sourceSkins
    Target = $targetSkins
    Execution = 'executed'
  }

  $state = Get-HighFidToolState
  if (-not $state.RainmeterPath) { throw 'Rainmeter executable was not found after install.' }
  foreach ($skin in $skins) {
    $null = Invoke-HighFidExternalCommand -Description "Activate Rainmeter skin $skin" -FilePath $state.RainmeterPath -Arguments @('!ActivateConfig', "MacTheme\$skin", "$($skin).ini") -Root $Root -TestRoot $TestRoot
  }

  return [pscustomobject]@{ Installed = $true; SkinLoaded = $true; Execution = $tool.Execution; SkinRoot = $targetSkins }
}

function Install-HighFidWindhawk {
  param([string]$Root, [string]$TestRoot, [string]$RepoRoot)

  $tool = Install-HighFidWingetTool -Tool 'Windhawk' -WingetId 'RamenSoftware.Windhawk' -Root $Root -TestRoot $TestRoot
  $mods = @('taskbar-style', 'start-menu-style', 'explorer-compact')
  $sourceRoot = Join-Path $RepoRoot 'assets/windhawk'
  $installedMods = @()

  foreach ($mod in $mods) {
    $source = Join-Path $sourceRoot "$mod.wh.cpp"
    $description = "Install Windhawk mod $mod"

    if (-not (Test-Path $source)) {
      Add-HighFidExecutionPlan -Root $Root -Entry @{
        Action = "Windhawk mod source missing: $mod"
        Source = $source
        Execution = 'requires-source'
      }
      continue
    }

    $null = Invoke-HighFidExternalCommand -Description $description -FilePath 'windhawk.exe' -Arguments @('--install-mod', $source) -Root $Root -TestRoot $TestRoot
    $installedMods += $mod
  }

  return [pscustomobject]@{
    Installed = $tool.Installed
    Enabled = ($installedMods.Count -gt 0)
    Execution = $tool.Execution
    Mods = $mods
    InstalledMods = $installedMods
    SourceRoot = $sourceRoot
  }
}

function Install-HighFidTranslucentTB {
  param([string]$Root, [string]$TestRoot)

  $tool = Install-HighFidWingetTool -Tool 'TranslucentTB' -WingetId 'CharlesMilette.TranslucentTB' -Root $Root -TestRoot $TestRoot

  if ($TestRoot) {
    $null = Invoke-HighFidExternalCommand -Description 'Start TranslucentTB' -FilePath 'explorer.exe' -Arguments @('shell:AppsFolder\TranslucentTB!App') -Root $Root -TestRoot $TestRoot
    return [pscustomobject]@{ Enabled = $true; Execution = $tool.Execution; Mode = 'Acrylic' }
  }

  $state = Get-HighFidToolState
  $enabled = $false
  if ($state.TranslucentTBFamilyName) {
    $null = Invoke-HighFidExternalCommand -Description 'Start TranslucentTB' -FilePath 'explorer.exe' -Arguments @("shell:AppsFolder\$($state.TranslucentTBFamilyName)!App") -Root $Root -TestRoot $TestRoot
    $enabled = $true
  }
  else {
    Add-HighFidExecutionPlan -Root $Root -Entry @{
      Action = 'TranslucentTB package family name unavailable; manual start required'
      Execution = 'skipped'
    }
  }

  return [pscustomobject]@{ Enabled = $enabled; Execution = $tool.Execution; Mode = $(if ($enabled) { 'Acrylic' } else { 'Unavailable' }) }
}

function Get-HighFidRegistryDefaultValue {
  param([string]$Path)
  $item = Get-Item -Path $Path -ErrorAction SilentlyContinue
  if (-not $item) { return $null }
  return $item.GetValue($null, $null)
}

function Get-HighFidSystemAssetState {
  $cursorPath = 'HKCU:\Control Panel\Cursors'
  $cursorNames = @('Arrow', 'AppStarting', 'Wait', 'Help', 'Crosshair', 'IBeam', 'No', 'SizeNS', 'SizeWE', 'SizeNWSE', 'SizeNESW', 'SizeAll', 'UpArrow', 'Hand')
  $cursorItem = Get-Item -Path $cursorPath -ErrorAction SilentlyContinue
  $cursors = [ordered]@{}
  foreach ($name in $cursorNames) {
    $cursors[$name] = if ($cursorItem -and $cursorItem.GetValueNames() -contains $name) { $cursorItem.GetValue($name) } else { $null }
  }

  $soundEvents = @('SystemAsterisk', 'SystemExclamation', 'SystemNotification', 'SystemQuestion', 'WindowsLogon', 'WindowsLogoff', 'MenuCommand', 'MenuPopUp', 'Open', 'Close')
  $sounds = [ordered]@{}
  foreach ($event in $soundEvents) {
    $sounds[$event] = Get-HighFidRegistryDefaultValue -Path "HKCU:\AppEvents\Schemes\Apps\.Default\$event\.Current"
  }

  $iconValues = @('3', '4', '5', '6', '7', '15', '16', '31', '40', '43', '44', '45', '46', '47', '48', '49', '50', '51', '52', '53', '54')
  $icons = [ordered]@{}
  foreach ($path in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons')) {
    $item = Get-Item -Path $path -ErrorAction SilentlyContinue
    $values = [ordered]@{}
    if ($item) {
      foreach ($name in $iconValues) {
        if ($item.GetValueNames() -contains $name) { $values[$name] = $item.GetValue($name) }
      }
    }
    $icons[$path] = [pscustomobject]$values
  }

  return [pscustomobject]@{ Cursors = [pscustomobject]$cursors; Sounds = [pscustomobject]$sounds; ShellIcons = [pscustomobject]$icons }
}

function Set-HighFidRegistryString {
  param([string]$Path, [string]$Name, [string]$Value, [string]$Root, [string]$TestRoot, [string]$Description)

  if ($TestRoot) {
    Add-HighFidExecutionPlan -Root $Root -Entry @{ Action = $Description; Path = $Path; Name = $Name; Value = $Value; Execution = 'planned' }
    return
  }

  if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
  if ($null -eq $Value -or $Value -eq '') {
    Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
  }
  else {
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType String -Force | Out-Null
  }
}

function Set-HighFidRegistryDefault {
  param([string]$Path, [string]$Value, [string]$Root, [string]$TestRoot, [string]$Description)

  if ($TestRoot) {
    Add-HighFidExecutionPlan -Root $Root -Entry @{ Action = $Description; Path = $Path; Name = '(default)'; Value = $Value; Execution = 'planned' }
    return
  }

  if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
  $key = Get-Item -Path $Path -ErrorAction SilentlyContinue
  if ($null -eq $Value -or $Value -eq '') {
    if ($key) { $key.DeleteValue($null, $false) }

  }
  else {
    Set-Item -Path $Path -Value $Value
  }
}

function Remove-HighFidRegistryKey {
  param([string]$Path, [string]$Root, [string]$TestRoot, [string]$Description)

  if ($TestRoot) {
    Add-HighFidExecutionPlan -Root $Root -Entry @{ Action = $Description; Path = $Path; Execution = 'planned' }
    return
  }
  if (Test-Path $Path) { Remove-Item -Path $Path -Recurse -Force -ErrorAction SilentlyContinue }
}

function Set-HighFidSystemAssets {
  param([string]$Root, [string]$TestRoot, [string]$RepoRoot)

  $assetBase = Join-Path $RepoRoot 'assets/core'
  $arrow = Join-Path $assetBase 'cursors/arrow.cur'
  $notify = Join-Path $assetBase 'sounds/notify.wav'
  $iconMap = [ordered]@{
    '3'  = 'recycle-bin.ico'
    '4'  = 'folder.ico'
    '5'  = 'explorer.ico'
    '6'  = 'file.ico'
    '15' = 'file.ico'
    '16' = 'folder.ico'
    '47' = 'this-pc.ico'
  }
  $shellIconPaths = @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons')
  $pathExisted = [ordered]@{}
  foreach ($path in $shellIconPaths) { $pathExisted[$path] = [bool](Test-Path $path) }

  $state = Get-HighFidSystemAssetState
  $managed = [ordered]@{
    CursorNames = @($state.Cursors.PSObject.Properties.Name)
    SoundEvents = @($state.Sounds.PSObject.Properties.Name)
    ShellIconPaths = @($shellIconPaths)
    ShellIconKeys = @($iconMap.Keys)
    ShellIconPathsExisted = [pscustomobject]$pathExisted
  }
  $backupPath = Join-Path $Root 'system-assets.original.json'
  [pscustomobject]@{ State = $state; Managed = $managed } | ConvertTo-Json -Depth 12 | Set-Content $backupPath -Encoding UTF8

  foreach ($name in $managed.CursorNames) {
    Set-HighFidRegistryString -Path 'HKCU:\Control Panel\Cursors' -Name $name -Value $arrow -Root $Root -TestRoot $TestRoot -Description "Set cursor $name"
  }
  foreach ($event in $managed.SoundEvents) {
    Set-HighFidRegistryDefault -Path "HKCU:\AppEvents\Schemes\Apps\.Default\$event\.Current" -Value $notify -Root $Root -TestRoot $TestRoot -Description "Set sound $event"
  }
  foreach ($path in $shellIconPaths) {
    foreach ($key in $iconMap.Keys) {
      $icon = Join-Path $assetBase ("icons/" + $iconMap[$key])
      Set-HighFidRegistryString -Path $path -Name $key -Value $icon -Root $Root -TestRoot $TestRoot -Description "Set shell icon $key"
    }
  }

  $null = Invoke-HighFidExternalCommand -Description 'Refresh system cursors and UI parameters' -FilePath 'rundll32.exe' -Arguments @('user32.dll,UpdatePerUserSystemParameters') -Root $Root -TestRoot $TestRoot
  return [pscustomobject]@{ BackupPath = $backupPath; Icons = $true; Cursors = $true; Sounds = $true }
}

function Restore-HighFidSystemAssets {
  param([string]$Root, [string]$TestRoot)

  $backupPath = Join-Path $Root 'system-assets.original.json'
  if (-not (Test-Path $backupPath)) { return $false }
  $backup = Get-Content $backupPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $state = $backup.State
  $managed = $backup.Managed

  foreach ($name in $managed.CursorNames) {
    $property = $state.Cursors.PSObject.Properties[$name]
    $value = if ($property) { $property.Value } else { $null }
    Set-HighFidRegistryString -Path 'HKCU:\Control Panel\Cursors' -Name $name -Value $value -Root $Root -TestRoot $TestRoot -Description "Restore cursor $name"
  }
  foreach ($event in $managed.SoundEvents) {
    $property = $state.Sounds.PSObject.Properties[$event]
    $value = if ($property) { $property.Value } else { $null }
    Set-HighFidRegistryDefault -Path "HKCU:\AppEvents\Schemes\Apps\.Default\$event\.Current" -Value $value -Root $Root -TestRoot $TestRoot -Description "Restore sound $event"
  }
  foreach ($path in $managed.ShellIconPaths) {
    $pathStateProperty = $state.ShellIcons.PSObject.Properties[$path]
    foreach ($key in $managed.ShellIconKeys) {
      $value = $null
      if ($pathStateProperty) {
        $keyProperty = $pathStateProperty.Value.PSObject.Properties[$key]
        if ($keyProperty) { $value = $keyProperty.Value }
      }
      Set-HighFidRegistryString -Path $path -Name $key -Value $value -Root $Root -TestRoot $TestRoot -Description "Restore shell icon $key"
    }
    $existedProperty = $managed.ShellIconPathsExisted.PSObject.Properties[$path]
    if (-not $existedProperty -or -not [bool]$existedProperty.Value) {
      Remove-HighFidRegistryKey -Path $path -Root $Root -TestRoot $TestRoot -Description "Remove created Shell Icons key $path"
    }
  }

  $null = Invoke-HighFidExternalCommand -Description 'Refresh system cursors and UI parameters after rollback' -FilePath 'rundll32.exe' -Arguments @('user32.dll,UpdatePerUserSystemParameters') -Root $Root -TestRoot $TestRoot
  return $true
}

Export-ModuleMember -Function Add-HighFidExecutionPlan, Invoke-HighFidExternalCommand, Install-HighFidWingetTool, Install-HighFidRainmeter, Install-HighFidWindhawk, Install-HighFidTranslucentTB, Get-HighFidSystemAssetState, Set-HighFidSystemAssets, Restore-HighFidSystemAssets
