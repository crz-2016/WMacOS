$repo=Split-Path -Parent (Split-Path -Parent $PSScriptRoot); $r=Join-Path $env:TEMP ('hfid-settings-'+[guid]::NewGuid().ToString('N')); try {
  & (Join-Path $repo 'scripts/highfid/rainmeter.ps1') -Install -TestRoot $r | Out-Null
  & (Join-Path $repo 'scripts/highfid/dock.ps1') -Install -TestRoot $r | Out-Null
  & (Join-Path $repo 'scripts/highfid/menubar.ps1') -Install -TestRoot $r | Out-Null
  & (Join-Path $repo 'scripts/highfid/windhawk.ps1') -Install -TestRoot $r | Out-Null
  $settings=Join-Path $repo 'scripts/highfid/settings.ps1'
  $out=& $settings -Status -TestRoot $r 2>&1 | Out-String
  if($LASTEXITCODE -ne 0){throw "status failed: $out"}
  if($out -notmatch '"Rainmeter"\s*:\s*true'){throw 'rainmeter status missing'}
  if($out -notmatch '"Dock"\s*:\s*true'){throw 'dock status missing'}
  if($out -notmatch '"Windhawk"\s*:\s*(true|false)'){throw 'windhawk status missing'}
  & $settings -Component Dock -Disable -TestRoot $r | Out-Null
  if($LASTEXITCODE -ne 0){throw 'disable failed'}
  $out=& $settings -Status -TestRoot $r 2>&1 | Out-String
  if($out -notmatch '"Dock"\s*:\s*false'){throw 'dock disable not reflected'}
  & $settings -Component Dock -Enable -TestRoot $r | Out-Null
  if($LASTEXITCODE -ne 0){throw 'enable failed'}
  Write-Host 'PASS: high-fid settings seam'
} finally { if(Test-Path $r){Remove-Item $r -Recurse -Force} }
