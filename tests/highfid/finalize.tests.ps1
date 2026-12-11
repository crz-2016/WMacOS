$repo=Split-Path -Parent (Split-Path -Parent $PSScriptRoot); $r=Join-Path $env:TEMP ('hfid-finalize-'+[guid]::NewGuid().ToString('N')); try {
  & (Join-Path $repo 'scripts/highfid/rainmeter.ps1') -Install -TestRoot $r | Out-Null
  & (Join-Path $repo 'scripts/highfid/dock.ps1') -Install -TestRoot $r | Out-Null
  & (Join-Path $repo 'scripts/highfid/assets.ps1') -Install -TestRoot $r | Out-Null
  $out = & (Join-Path $repo 'scripts/highfid/finalize.ps1') -Uninstall -Evidence -TestRoot $r 2>&1 | Out-String
  if($LASTEXITCODE -ne 0){throw "finalize failed: $out"}
  foreach($f in @('rainmeter.json','dock.json','system-assets.json')){ if(Test-Path (Join-Path $r $f)){throw "config not removed: $f"} }
  $e=Join-Path $r 'evidence'
  foreach($f in @('screenshots.txt','logs.txt','rollback-check.txt','win10-26h2-checklist.txt')){ if(-not (Test-Path (Join-Path $e $f))){throw "evidence missing: $f"} }
  if(-not (Test-Path (Join-Path $r 'uninstall.log'))){throw 'uninstall log missing'}
  $rollbackCheck = Get-Content (Join-Path $e 'rollback-check.txt') -Raw -Encoding UTF8
  if($rollbackCheck -match 'tests passed'){throw 'rollback evidence must not claim unrun tests passed'}
  Write-Host 'PASS: finalize seam'
} finally { if(Test-Path $r){Remove-Item $r -Recurse -Force} }
