$ErrorActionPreference = 'Stop'
$scripts = Split-Path -Parent $PSScriptRoot
$engine = (Get-Process -Id $PID).Path
$fixture = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())))

function Assert-Refused([string]$Tool, [string[]]$Arguments, [string]$Message) {
  # Windows PowerShell can surface child stderr as error records.
  $ErrorActionPreference = 'Continue'
  $output = & $engine -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scripts "$Tool.ps1") @Arguments 2>&1
  if (!$LASTEXITCODE -or ($output -join ' ') -notmatch $Message) { throw "Expected $Tool to reject the plan: $output" }
}

try {
  $root = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'files')).FullName
  $inputEncoding = [Console]::InputEncoding
  $outputEncoding = [Console]::OutputEncoding
  try {
    [Console]::InputEncoding = [Text.Encoding]::ASCII
    [Console]::OutputEncoding = [Text.Encoding]::ASCII
    foreach ($tool in 'batch-convert-name-case', 'batch-replace-name-text', 'batch-normalize-dates-in-names') {
      $script = Join-Path $scripts "$tool.ps1"
      if ($tool -eq 'batch-replace-name-text') {
        & $script -Path $root -WhatIf -Replace 'a=b'
      } else { & $script -Path $root -WhatIf }
      if ([Console]::InputEncoding.CodePage -ne 20127 -or [Console]::OutputEncoding.CodePage -ne 20127) {
        throw "$tool changed the caller's console encoding."
      }
    }
  } finally {
    [Console]::InputEncoding = $inputEncoding
    [Console]::OutputEncoding = $outputEncoding
  }
  $softHyphen = [char]0x00AD
  $imageLookalike = "1S_2025_01_01_20250101_trip.jp${softHyphen}g"
  $monthlyLookalike = "20250101_inbox.jp${softHyphen}g"
  $videoLookalike = "video.mp${softHyphen}4"
  $lyricsLookalike = "notes.lr${softHyphen}c"
  $placeholderLookalike = ".git${softHyphen}keep"
  foreach ($name in $imageLookalike, $monthlyLookalike, $videoLookalike, $lyricsLookalike) {
    [IO.File]::WriteAllText((Join-Path $root $name), 'keep')
  }
  $placeholderDir = [IO.Directory]::CreateDirectory((Join-Path $root 'placeholder')).FullName
  [IO.File]::WriteAllText((Join-Path $placeholderDir $placeholderLookalike), 'keep')
  & (Join-Path $scripts 'batch-convert-name-case.ps1') -Path $root -FileType Image
  & (Join-Path $scripts 'batch-replace-name-text.ps1') -Path $root -FileType Image -Replace 'trip=photo'
  & (Join-Path $scripts 'batch-normalize-dates-in-names.ps1') -Path $root -FileType Image
  & (Join-Path $scripts 'batch-prefix-file-dates.ps1') -Path $root -FileType Image -MetadataSource Filename
  & (Join-Path $scripts 'batch-pad-numeric-filename-prefixes.ps1') -Path $root -FileType Image -Separator S -Length 2
  & (Join-Path $scripts 'batch-number-video-files.ps1') -Path $root
  & (Join-Path $scripts 'batch-remove-orphan-lrc-files.ps1') -Path $root
  & (Join-Path $scripts 'batch-remove-empty-directories.ps1') -Path $root -IncludePlaceholderFiles -Delete
  $names = @(Get-ChildItem -LiteralPath $root -File -Name)
  foreach ($name in $imageLookalike,$monthlyLookalike,$videoLookalike,$lyricsLookalike) {
    if ([Array]::IndexOf($names, $name) -lt 0) { throw "A lookalike was processed: '$name'." }
  }
  if (![IO.File]::Exists((Join-Path $placeholderDir $placeholderLookalike))) { throw 'Deleted a placeholder lookalike.' }
  $archive = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'archive')).FullName
  & (Join-Path $scripts 'batch-organize-files-by-month.ps1') -SourcePath $root -DestinationPath $archive -FileType Image
  if (@(Get-ChildItem -LiteralPath $archive -Force).Count) { throw 'Archived a file with a lookalike extension.' }

  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    $protected = [IO.Directory]::CreateDirectory([IO.Path]::Combine($root, 'protected', 'inside')).FullName
    $literal = [IO.Directory]::CreateDirectory([IO.Path]::Combine($root, 'protected\inside')).FullName
    [IO.File]::WriteAllText([IO.Path]::Combine($protected, 'orphan.lrc'), 'keep')
    [IO.File]::WriteAllText([IO.Path]::Combine($protected, '1S-track.mp4'), 'keep')
    [IO.File]::WriteAllText([IO.Path]::Combine($root, 'other.lrc'), 'keep')
    $baseline = Join-Path $fixture.FullName 'unsafe.json'
    Assert-Refused 'batch-remove-orphan-lrc-files' @('-Path',$root,'-Recurse','-ExcludeNames','protected') 'backslash'
    Assert-Refused 'batch-remove-empty-directories' @('-Path',$root,'-Recurse','-Delete','-ExcludeNames','protected') 'backslash'
    Assert-Refused 'batch-pad-numeric-filename-prefixes' @('-Path',$root,'-Recurse','-Separator','S','-Length','2','-ExcludeNames','protected') 'backslash'
    Assert-Refused 'batch-number-video-files' @('-Path',$literal) 'backslash'
    Assert-Refused 'directory-manifest' @('-Mode','Create','-Path',$root,'-ManifestPath',$baseline,'-ExcludeNames','protected') 'backslash'
    if ([IO.File]::Exists($baseline) -or ![IO.File]::Exists([IO.Path]::Combine($root, 'other.lrc')) -or
        ![IO.File]::Exists([IO.Path]::Combine($protected, 'orphan.lrc')) -or
        ![IO.File]::Exists([IO.Path]::Combine($protected, '1S-track.mp4'))) {
      throw 'An invalid traversal changed the fixture or produced a manifest.'
    }
    $destination = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'output')).FullName
    $list = Join-Path $fixture.FullName 'list.txt'
    [IO.File]::WriteAllText($list, '1S-track.mp4')
    Assert-Refused 'batch-copy-listed-files' @('-SourceRoot',$literal,'-DestinationRoot',$destination,'-FileList',$list) 'backslash'
    [IO.Directory]::Delete($literal)
    $fifo = Join-Path $placeholderDir '.gitkeep'
    & mkfifo $fifo
    if ($LASTEXITCODE) { throw 'Could not create placeholder FIFO.' }
    $fileType = (Get-Item -LiteralPath $fifo -Force).UnixStat.ItemType
    [IO.File]::Delete((Join-Path $placeholderDir $placeholderLookalike))
    & (Join-Path $scripts 'batch-remove-empty-directories.ps1') -Path $root -IncludePlaceholderFiles -Delete
    if ((Get-Item -LiteralPath $fifo -Force).UnixStat.ItemType -ne $fileType) { throw 'Special file treated as a placeholder.' }
  }

  # Verify two different source names cannot plan equivalent macOS destinations.
  if ($IsMacOS) {
    $collision = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'collision')).FullName
    $first = "a-$([char]0x00E9).txt"
    $second = "b-e$([char]0x0301).txt"
    [IO.File]::WriteAllText((Join-Path $collision $first), 'first')
    [IO.File]::WriteAllText((Join-Path $collision $second), 'second')
    $argsForCollision = @('-Path',$collision,'-Replace','a-=x-','-Replace','b-=x-')
    Assert-Refused 'batch-replace-name-text' ($argsForCollision + '-WhatIf') 'Rename collision'
    Assert-Refused 'batch-replace-name-text' $argsForCollision 'Rename collision'
    if ([IO.File]::ReadAllText((Join-Path $collision $first)) -ne 'first' -or
        [IO.File]::ReadAllText((Join-Path $collision $second)) -ne 'second') {
      throw 'Collision preflight changed a source.'
    }
  }
  Write-Host 'Filesystem boundary regressions passed.'
} finally {
  $fixture.Delete($true)
}
