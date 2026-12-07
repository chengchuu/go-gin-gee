$ErrorActionPreference = 'Stop'
$tool = Join-Path (Split-Path -Parent $PSScriptRoot) 'directory-manifest.ps1'
$fixture = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())))
$root = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Photos')).FullName
$manifest = Join-Path $fixture.FullName 'baseline.json'

function Invoke-Check([string]$Mode, [int]$Status, [string]$File = $manifest, [switch]$Strict) {
  $log = @(& $tool -Mode $Mode -Path $root -ManifestPath $File -Strict:$Strict)
  if ($LASTEXITCODE -ne $Status) { throw "Expected $Mode status $Status, got ${LASTEXITCODE}: $log" }
  return $log -join [Environment]::NewLine
}

try {
  & $tool -Mode Create -Path $root
  if ($LASTEXITCODE -ne 0) { throw 'Default creation failed' }
  $defaults = @(Get-ChildItem -LiteralPath $fixture.FullName -Filter 'Photos-????????.manifest.json')
  if ($defaults.Count -ne 1) { throw 'Missing dated sibling manifest' }
  $empty = ConvertFrom-Json ([IO.File]::ReadAllText($defaults[0].FullName))
  if ($empty.totalSizeBytes -ne 0) { throw 'Expected zero totalSizeBytes for empty directory' }
  $null = Invoke-Check Verify 0 $defaults[0].FullName
  $null = Invoke-Check Create 0
  $null = Invoke-Check Verify 0
  $null = Invoke-Check Create 2
  [IO.File]::Delete($manifest)
  $nested = [IO.Directory]::CreateDirectory((Join-Path $root 'album'))
  $asset = Join-Path $nested.FullName "a[1] $([char]0xe9).jpg"
  [IO.File]::WriteAllText($asset, 'abc')
  foreach ($name in 'Keys','Values','Count','.hidden') {
    [IO.File]::WriteAllText((Join-Path $root $name), '')
  }
  [IO.File]::WriteAllBytes((Join-Path $root '.hidden'), [byte[]](1,2))
  if ($env:OS -eq 'Windows_NT') {
    [IO.File]::SetAttributes((Join-Path $root '.hidden'), [IO.FileAttributes]::Hidden)
  }
  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    $null = New-Item -ItemType SymbolicLink -Path (Join-Path $root 'cycle') -Target $root
    & mkfifo (Join-Path $root 'pipe')
    if ($LASTEXITCODE) { throw 'Cannot create FIFO fixture' }
    $aliasDir = New-Item -ItemType SymbolicLink -Path (Join-Path $fixture.FullName 'alias') -Target $nested.FullName
    $null = Invoke-Check Create 2 (Join-Path $aliasDir.FullName 'inside.json')
  }
  $null = Invoke-Check Create 2 (Join-Path $nested.FullName 'inside.json')
  if ([IO.File]::Exists((Join-Path $nested.FullName 'inside.json'))) { throw 'Created manifest inside tree' }
  $output = Invoke-Check Create 0
  if ([IO.Path]::DirectorySeparatorChar -eq '/' -and $output -notmatch 'skipped=2') { throw 'Skipped entries were not reported' }
  $original = [IO.File]::ReadAllText($manifest)
  $doc = ConvertFrom-Json $original
  if (($doc.totalSizeBytes -isnot [int] -and $doc.totalSizeBytes -isnot [long]) -or $doc.totalSizeBytes -ne 5) {
    throw 'Expected five bytes across nested and hidden files'
  }
  $paths = $doc.files.path -join '|'
  if ($paths -cne "./.hidden|./Count|./Keys|./Values|./album/a[1] $([char]0xe9).jpg" -or
      $doc.version -ne 3 -or $doc.files[-1].fullPath -cne $asset -or
      $doc.files[-1].sizeBytes -ne 3 -or $doc.files[-1].sha256 -ine 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad') {
    throw "Unexpected inventory: $original"
  }
  $null = Invoke-Check Create 2
  $moved = Join-Path $fixture.FullName 'Restored'
  [IO.Directory]::Move($root, $moved)
  $root = $moved
  $asset = Join-Path $root 'renamed.jpg'
  [IO.File]::Move((Join-Path $root "album/a[1] $([char]0xe9).jpg"), $asset)
  [IO.File]::Move((Join-Path $root 'Count'), (Join-Path $root 'New'))
  [IO.File]::SetLastWriteTimeUtc($asset, [datetime]::UtcNow.AddDays(-1))
  if ((Invoke-Check Verify 0 -Strict) -notmatch 'missing=0 unexpected=0') { throw 'Rename, move or timestamp change failed' }
  $excluded = [IO.Directory]::CreateDirectory((Join-Path $root 'node_modules'))
  $hiddenAsset = Join-Path $excluded.FullName 'moved.jpg'
  [IO.File]::Move($asset, $hiddenAsset)
  if ((Invoke-Check Verify 1) -notmatch 'missing=1 unexpected=0 .*excludedDirectories=1') { throw 'Move out of scope was not detected' }
  [IO.File]::Move($hiddenAsset, $asset)
  $extra = Join-Path $root 'extra.txt'
  [IO.File]::WriteAllText($extra, '')
  if ((Invoke-Check Verify 0) -notmatch 'missing=0 unexpected=1') { throw 'Extra duplicate not reported' }
  $null = Invoke-Check Verify 1 -Strict
  [IO.File]::Delete($extra)
  [IO.File]::Delete((Join-Path $root 'New'))
  $diff = Invoke-Check Verify 1
  if ($diff -notmatch 'missing=1 unexpected=0' -or $diff -notmatch 'Missing 1 of 3' -or
      $diff -notmatch '\./Count' -or $diff -notmatch '\./Keys' -or $diff -notmatch '\./Values') {
    throw 'Duplicate shortfall or candidate paths not reported'
  }
  [IO.File]::WriteAllText((Join-Path $root 'New'), '')
  $mtime = [IO.File]::GetLastWriteTimeUtc($asset)
  [IO.File]::WriteAllText($asset, 'xyz')
  [IO.File]::SetLastWriteTimeUtc($asset, $mtime)
  if ((Invoke-Check Verify 1) -notmatch 'missing=1 unexpected=1') { throw 'Same-size content edit not detected' }
  if ([IO.File]::ReadAllText($manifest) -cne $original) { throw 'Baseline was overwritten' }
  $invalid = Join-Path $fixture.FullName 'invalid.json'
  foreach ($scope in 'null','"album"','[null]','[1]','["../album"]','["ALBUM"]') {
    # The final scope is valid by itself, but contradicts the stored album entry.
    $bad = $original -replace '("excludeNames"\s*:\s*)\[[^\]]*\]', ('${1}' + $scope)
    [IO.File]::WriteAllText($invalid, $bad)
    $null = Invoke-Check Verify 2 $invalid
  }
  foreach ($badTotal in '4','"5"','null','5.5') {
    [IO.File]::WriteAllText($invalid, ($original -replace '("totalSizeBytes"\s*:\s*)5', ('${1}' + $badTotal)))
    $null = Invoke-Check Verify 2 $invalid
  }
  foreach ($bad in '{', "[$original]", ($original -replace '("version"\s*:\s*)3', '${1}2'),
      ($original -replace '"totalSizeBytes"\s*:\s*5\s*,', ''), $original.Replace('"./Count"', '"./Keys"')) {
    [IO.File]::WriteAllText($invalid, $bad)
    $null = Invoke-Check Verify 2 $invalid
  }
  # Change a file after it has been read but before the post-hash check.
  function Get-FileHash($Algorithm,$InputStream) {
    $hash = Microsoft.PowerShell.Utility\Get-FileHash -Algorithm $Algorithm -InputStream $InputStream
    if ($InputStream.Name -eq $asset) { [IO.File]::SetLastWriteTimeUtc($asset, [datetime]::UtcNow.AddDays(-2)) }
    return $hash
  }
  $failed = Join-Path $fixture.FullName 'incomplete.json'
  $null = Invoke-Check Create 2 $failed
  if (Test-Path -LiteralPath $failed) { throw 'Incomplete baseline was published' }
  Write-Host 'Directory manifest regressions passed.'
} finally { Remove-Item -LiteralPath $fixture.FullName -Recurse -Force }
