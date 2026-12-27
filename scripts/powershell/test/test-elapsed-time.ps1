$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
$engine = (Get-Process -Id $PID).Path
. (Join-Path $tools 'lib/elapsed-time.ps1')

function Assert-ElapsedRun([string]$Name, [int]$Status, [string[]]$Arguments) {
  # Windows PowerShell can surface child stderr as error records.
  $ErrorActionPreference = 'Continue'
  $PSNativeCommandUseErrorActionPreference = $false
  $output = @(& $engine -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tools "$Name.ps1") @Arguments 2>&1)
  $code = $LASTEXITCODE
  $timings = @($output | Where-Object { "$_" -match '^Elapsed: ' })
  if ($code -ne $Status -or $timings.Count -ne 1 -or
      $timings[0] -notmatch '^Elapsed: (?:[0-9]+ ms|[0-9]+\.[0-9] s|(?:[0-9]+ h )?[0-9]+ min [0-9]+ s)$') {
    throw "Unexpected result for ${Name} (expected status $Status, got ${code}): $output"
  }
}

$durations = [ordered]@{
  '0 ms'=0; '420 ms'=0.42; '999 ms'=0.9999; '1.0 s'=1; '8.3 s'=8.3
  '59.9 s'=59.999; '1 min 0 s'=60; '2 min 14 s'=134; '59 min 59 s'=3599.999
  '1 h 0 min 0 s'=3600; '25 h 2 min 14 s'=90134
}
foreach ($case in $durations.GetEnumerator()) {
  $actual = Format-ElapsedTime ([TimeSpan]::FromTicks([long]($case.Value * [TimeSpan]::TicksPerSecond)))
  if ($actual -cne $case.Key) { throw "Expected '$($case.Key)', got '$actual'." }
}

$temp = [IO.Path]::GetTempPath()
if ([IO.Path]::DirectorySeparatorChar -eq '/') {
  # Asset copying requires physical roots, including the temporary directory.
  $temp = & /bin/sh -c 'cd "$1" && pwd -P' sh $temp
  if ($LASTEXITCODE -ne 0) { throw 'Could not resolve the temporary directory.' }
}
$fixture = [IO.Directory]::CreateDirectory((Join-Path $temp ([guid]::NewGuid().ToString('N'))))
try {
  $empty = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'empty')).FullName
  $missing = Join-Path $fixture.FullName 'missing'
  $copyTarget = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'copy')).FullName
  $copyList = Join-Path $fixture.FullName 'list.txt'
  [IO.File]::WriteAllText($copyList, '')

  foreach ($case in @(
    @{ Name='batch-add-directory-size-suffix'; Options=@() }
    @{ Name='batch-convert-name-case'; Options=@() }
    @{ Name='batch-normalize-dates-in-names'; Options=@() }
    @{ Name='batch-number-video-files'; Options=@() }
    @{ Name='batch-pad-numeric-filename-prefixes'; Options=@('-Separator','S','-Length','3') }
    @{ Name='batch-prefix-file-dates'; Options=@('-MetadataSource','Filename') }
    @{ Name='batch-remove-empty-directories'; Options=@('-Delete') }
    @{ Name='batch-remove-orphan-lrc-files'; Options=@() }
    @{ Name='batch-replace-name-text'; Options=@('-Replace=_=-') }
  )) {
    Assert-ElapsedRun $case.Name 0 (@('-Path', $empty, '-WhatIf') + $case.Options)
    Assert-ElapsedRun $case.Name 0 (@('-Path', $empty) + $case.Options)
    Assert-ElapsedRun $case.Name 1 (@('-Path', $missing) + $case.Options)
  }
  $copyArgs = @('-SourceRoot', $empty, '-DestinationRoot', $copyTarget, '-FileList', $copyList)
  Assert-ElapsedRun 'batch-copy-listed-files' 0 ($copyArgs + '-WhatIf')
  Assert-ElapsedRun 'batch-copy-listed-files' 0 $copyArgs
  [IO.File]::WriteAllText((Join-Path $empty 'asset.txt'), 'baseline')
  [IO.File]::WriteAllText($copyList, 'asset.txt')
  Assert-ElapsedRun 'batch-copy-listed-files' 0 $copyArgs
  if ([IO.File]::ReadAllText((Join-Path $copyTarget 'asset.txt')) -cne 'baseline') {
    throw 'Asset copy did not preserve its contents.'
  }
  $copyArgs[-1] = $missing
  Assert-ElapsedRun 'batch-copy-listed-files' 1 $copyArgs

  $manifest = Join-Path $fixture.FullName 'baseline.json'
  $manifestArgs = @('-Path', $empty, '-ManifestPath', $manifest)
  Assert-ElapsedRun 'directory-manifest' 0 ($manifestArgs + @('-Mode', 'Create'))
  $report = @(& (Join-Path $tools 'directory-manifest.ps1') -Path $empty -ManifestPath $manifest -Mode Verify 6>$null)
  if ($LASTEXITCODE -ne 0 -or ($report -match '^Elapsed: ') -or
      [string]$report[-1] -cne 'OK: all baseline file content copies are present.') {
    throw "Unexpected manifest success-stream output: $report"
  }
  [IO.File]::Delete((Join-Path $empty 'asset.txt'))
  Assert-ElapsedRun 'directory-manifest' 1 ($manifestArgs + @('-Mode', 'Verify'))
  Assert-ElapsedRun 'directory-manifest' 2 ($manifestArgs + @('-Mode', 'Create'))
  Write-Host 'Elapsed-time regression checks passed.'
} finally {
  $fixture.Delete($true)
}
