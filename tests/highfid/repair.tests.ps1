$repo=Split-Path -Parent (Split-Path -Parent $PSScriptRoot); $r=Join-Path $env:TEMP ('hfid-repair-'+[guid]::NewGuid().ToString('N')); try {
  & (Join-Path $repo 'scripts/highfid/rainmeter.ps1') -Install -TestRoot $r | Out-Null
  & (Join-Path $repo 'scripts/highfid/dock.ps1') -Install -TestRoot $r | Out-Null
  $out = & (Join-Path $repo 'scripts/highfid/repair.ps1') -TestRoot $r 2>&1 | Out-String
  if($LASTEXITCODE -ne 0){throw "repair failed: $out"}
  if($out -notmatch '"Repaired"\s*:\s*true'){throw 'repair result missing'}
  if(-not (Test-Path (Join-Path $r 'repair.log'))){throw 'repair log missing'}
  $log = Get-Content (Join-Path $r 'repair.log') -Raw -Encoding UTF8
  if($log -notmatch 'Reapplied rainmeter.json'){throw 'repair must reapply rainmeter'}
  if($log -notmatch 'Reapplied dock.json'){throw 'repair must reapply dock'}
  Write-Host 'PASS: repair seam'
} finally { if(Test-Path $r){Remove-Item $r -Recurse -Force} }
