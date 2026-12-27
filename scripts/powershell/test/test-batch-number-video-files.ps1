$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'batch-number-video-files.ps1'
. (Join-Path $PSScriptRoot 'rename-test-helpers.ps1')
$root = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())))
try {
  $names = 'movie.MP4','VID0001.MP4','VID0003.mkv','note.txt','skip.mts'
  for ($i = 0; $i -lt $names.Count; $i++) {
    $file = Join-Path $root.FullName $names[$i]
    [IO.File]::WriteAllText($file, $names[$i])
    [IO.File]::SetLastWriteTimeUtc($file, [datetime]::UtcNow.Date.AddMinutes($i))
  }
  $argsList = @($scriptPath, '-Path', $root.FullName)
  Assert-RenamePreview -Arguments $argsList -OriginalNames $names[0..1] -FinalNames @('VID0001.MP4','VID0002.MP4')
  $blocker = [IO.Directory]::CreateDirectory((Join-Path $root.FullName 'VID0002.MP4'))
  Assert-ExclusionError { & $scriptPath -Path $root.FullName } '*Target already occupied*'
  $blocker.Delete()
  $engine = (Get-Process -Id $PID).Path
  $output = @(& {
    $ErrorActionPreference = 'Continue'
    'y','n' | & $engine -NoProfile -File @argsList -Confirm 2>&1
  })
  if ($LASTEXITCODE -eq 0 -or ($output -join ' ') -notmatch 'Target already occupied') { throw 'Declined dependency was not detected' }
  foreach ($name in $names) {
    if ([IO.File]::ReadAllText((Join-Path $root.FullName $name)) -cne $name) { throw "Changed before approval: $name" }
  }
  & $scriptPath -Path $root.FullName
  $expected = 'VID0001.MP4','VID0002.MP4','VID0003.mkv','note.txt','skip.mts'
  for ($i = 0; $i -lt $expected.Count; $i++) {
    if ([IO.File]::ReadAllText((Join-Path $root.FullName $expected[$i])) -cne $names[$i]) { throw "Wrong file: $($expected[$i])" }
  }
  $unicode = [IO.Directory]::CreateDirectory((Join-Path $root.FullName 'unicode'))
  $softHyphenName = "VID$([char]0xad)0001.mp4"
  [IO.File]::WriteAllText((Join-Path $unicode.FullName $softHyphenName), 'video')
  Assert-RenamePreview -Arguments @($scriptPath,'-Path',$unicode.FullName) -OriginalNames @($softHyphenName) -FinalNames @('VID0001.mp4')
  & $scriptPath -Path $unicode.FullName
  $actualNames = @(Get-ChildItem -LiteralPath $unicode.FullName -File)
  if ($actualNames.Count -ne 1 -or ![string]::Equals($actualNames[0].Name, 'VID0001.mp4', [StringComparison]::Ordinal)) {
    throw 'Numbering did not produce the exact final name'
  }
  $original = 'a.mp4','b.mp4'
  $final = 'VID0001.mp4','VID0002.mp4'
  foreach ($scenario in 'staging', 'finalization', 'blocked-restore') {
    $fixture = [IO.Directory]::CreateDirectory((Join-Path $root.FullName $scenario))
    for ($i = 0; $i -lt $original.Count; $i++) {
      $file = Join-Path $fixture.FullName $original[$i]
      [IO.File]::WriteAllText($file, $original[$i])
      [IO.File]::SetLastWriteTimeUtc($file, [datetime]::UtcNow.Date.AddMinutes($i))
    }
    $failAt = if ($scenario -eq 'staging') { 2 } else { 4 }
    $expected = switch ($scenario) {
      'staging' { $original }
      'finalization' { $final[0]; $original[1] }
      'blocked-restore' { $final[0] }
    }
    Assert-RenameFailure -Directory $fixture.FullName -Original $original -Final $final `
      -Invoke { & $scriptPath -Path $fixture.FullName } -FailAt $failAt -Expected $expected `
      -BlockRestore:($scenario -eq 'blocked-restore')
  }
} finally { Remove-Item -LiteralPath $root.FullName -Recurse -Force }
