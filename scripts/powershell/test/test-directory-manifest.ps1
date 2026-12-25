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
  # ISO timestamp-shaped filter strings can otherwise be coerced to DateTime
  # by ConvertFrom-Json, changing the replayed scope on PowerShell 7.
  $includeIso = '2026-01-01T00:00:00Z'
  $excludeIso = '2026-01-02T00:00:00Z'
  $timestampManifest = Join-Path $fixture.FullName 'timestamp-filter.json'
  # Windows does not allow colons in filenames, but can still verify that the
  # explicit filter strings round-trip verbatim.
  $unixNames = [IO.Path]::DirectorySeparatorChar -eq '/'
  $includeFile = Join-Path $root $(if ($unixNames) { "keep-$includeIso.txt" } else { 'keep.txt' })
  $excludedFile = Join-Path $root $(if ($unixNames) { "skip-$includeIso-$excludeIso.txt" } else { 'skip.txt' })
  [IO.File]::WriteAllText($includeFile, 'included')
  [IO.File]::WriteAllText($excludedFile, 'excluded')
  $log = & $tool -Mode Create -Path $root -ManifestPath $timestampManifest -IncludeText $includeIso -ExcludeText $excludeIso
  if ($LASTEXITCODE) { throw "Could not create timestamp-filtered manifest: $log" }
  if ($unixNames -and "$log" -notmatch 'files=1') { throw "Incorrect timestamp filter scope: $log" }
  $null = Invoke-Check Verify 0 $timestampManifest -Strict
  $null = & $tool -Mode Verify -Path $root -ManifestPath $timestampManifest -Strict -IncludeText $includeIso -ExcludeText $excludeIso
  if ($LASTEXITCODE) { throw 'Equivalent explicit timestamp-shaped filters were rejected.' }
  [IO.File]::Delete($includeFile)
  [IO.File]::Delete($excludedFile)
  $null = Invoke-Check Create 2
  [IO.File]::Delete($manifest)
  $nested = [IO.Directory]::CreateDirectory((Join-Path $root 'album'))
  # Keep the source ASCII so Windows PowerShell 5.1 reads the fixture correctly.
  $accentedName = "a[1] $([char]0x00E9).jpg"
  $asset = Join-Path $nested.FullName $accentedName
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
  if (![string]::Equals($paths, "./.hidden|./Count|./Keys|./Values|./album/$accentedName", [StringComparison]::Ordinal) -or
      $doc.version -ne 4 -or $doc.excludeFileNames -isnot [array] -or $doc.excludeFileNames.Count -ne 16 -or
      $doc.files[-1].fullPath -cne $asset -or
      $doc.files[-1].sizeBytes -ne 3 -or $doc.files[-1].sha256 -ine 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad') {
    throw "Unexpected inventory: $original"
  }
  $null = Invoke-Check Create 2
  $moved = Join-Path $fixture.FullName 'Restored'
  [IO.Directory]::Move($root, $moved)
  $root = $moved
  $asset = Join-Path $root 'renamed.jpg'
  [IO.File]::Move((Join-Path $root "album/$accentedName"), $asset)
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
  foreach ($bad in '{', "[$original]", ($original -replace '("version"\s*:\s*)4', '${1}3'),
      ($original -replace '"totalSizeBytes"\s*:\s*5\s*,', ''), $original.Replace('"./Count"', '"./Keys"')) {
    [IO.File]::WriteAllText($invalid, $bad)
    $null = Invoke-Check Verify 2 $invalid
  }
  & {
    $root = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Scoped')).FullName
    $scoped = Join-Path $fixture.FullName 'scoped.json'
    $unfiltered = Join-Path $fixture.FullName 'all.json'
    $nested = [IO.Directory]::CreateDirectory((Join-Path $root 'Thumbs.db')).FullName
    $excluded = Join-Path $nested 'DESKTOP.INI'
    [IO.File]::WriteAllText($excluded, 'metadata')
    [IO.File]::WriteAllText((Join-Path $root '.git'), 'metadata')
    [IO.File]::WriteAllText((Join-Path $nested 'desktop.ini.example'), 'abc')
    $null = & $tool -Mode Create -Path $root -ManifestPath $unfiltered -SkipCommonFiles:$false
    if ($LASTEXITCODE -ne 0) { throw 'Creation with common-file exclusions disabled failed' }
    $all = ConvertFrom-Json ([IO.File]::ReadAllText($unfiltered))
    if ($all.files.Count -ne 3 -or $all.excludeFileNames.Count -ne 0) { throw 'Opt-out scan unexpectedly excluded files' }
    if ((Invoke-Check Verify 0 $unfiltered -Strict) -notmatch 'excludedFiles=0') {
      throw 'Verification did not replay the baseline opt-out.'
    }
    $originalCommonContent = [IO.File]::ReadAllText($excluded)
    [IO.File]::WriteAllText($excluded, 'different common file contents')
    if ((Invoke-Check Verify 1 $unfiltered -Strict) -notmatch 'missing=1 unexpected=1 .*excludedFiles=0') {
      throw 'Verification ignored changes to a common file recorded in an unfiltered baseline.'
    }
    [IO.File]::WriteAllText($excluded, $originalCommonContent)

    # Fail if the scoped scan attempts to hash either excluded file.
    function Get-FileHash($Algorithm, $InputStream) {
      if ([IO.Path]::GetFileName($InputStream.Name) -in '.git','desktop.ini') { throw 'Excluded file was hashed' }
      Microsoft.PowerShell.Utility\Get-FileHash -Algorithm $Algorithm -InputStream $InputStream
    }
    $log = & $tool -Mode Create -Path $root -ManifestPath $scoped
    if ($LASTEXITCODE -ne 0 -or "$log" -notmatch 'files=1 skipped=0 excludedDirectories=0 excludedFiles=2') {
      throw "Unexpected scoped creation: $log"
    }
    $saved = ConvertFrom-Json ([IO.File]::ReadAllText($scoped))
    if ($saved.excludeFileNames.Count -ne 16 -or $saved.excludeFileNames -notcontains 'icon.ico' -or
        [Array]::IndexOf($saved.excludeFileNames, "Icon`r") -lt 0 -or $saved.totalSizeBytes -ne 3 -or
        $saved.files[0].path -cne './Thumbs.db/desktop.ini.example') { throw 'Unexpected scoped inventory' }
    $null = & $tool -Mode Verify -Path $root -ManifestPath $scoped -SkipCommonFiles -Strict
    if ($LASTEXITCODE -ne 0) { throw 'Explicit matching scope rejected' }
    $null = & $tool -Mode Verify -Path $root -ManifestPath $scoped -SkipCommonFiles:$false
    if ($LASTEXITCODE -ne 2) { throw 'Disabled preset did not conflict with saved scope' }
    $null = & $tool -Mode Verify -Path $root -ManifestPath $unfiltered -SkipCommonFiles
    if ($LASTEXITCODE -ne 2) { throw 'Enabled preset did not conflict with unfiltered baseline' }
    [IO.File]::WriteAllText($excluded, 'changed metadata')
    if ((Invoke-Check Verify 0 $scoped -Strict) -notmatch 'excludedFiles=2') { throw 'Saved scope was not replayed' }

    # The recorded list, not the current preset, is authoritative.
    $timestampName = '2026-12-07T08:01:02.000Z'
    $saved.excludeFileNames += 'custom.txt', $timestampName
    [IO.File]::WriteAllText((Join-Path $root 'custom.txt'), 'not in baseline')
    $expectedExcluded = 3
    if ([IO.Path]::DirectorySeparatorChar -eq '/') {
      [IO.File]::WriteAllText((Join-Path $root $timestampName), 'also not in baseline')
      $expectedExcluded++
    }
    [IO.File]::WriteAllText($scoped, (ConvertTo-Json $saved -Depth 4))
    if ((Invoke-Check Verify 0 $scoped -Strict) -notmatch "excludedFiles=$expectedExcluded\b") { throw 'Recorded filename was not excluded' }
    $null = & $tool -Mode Verify -Path $root -ManifestPath $scoped -SkipCommonFiles
    if ($LASTEXITCODE -ne 2) { throw 'Current preset did not conflict with the different saved list' }
    foreach ($badFileScope in @($null, 'desktop.ini', @('../desktop.ini'), @('desktop.ini.example'))) {
      $saved.excludeFileNames = $badFileScope
      [IO.File]::WriteAllText($scoped, (ConvertTo-Json $saved -Depth 4))
      $null = Invoke-Check Verify 2 $scoped
    }
  }
  & {
    $root = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Docs')).FullName
    $readme = Join-Path $root 'ReadMe.MD'
    $current = Join-Path $fixture.FullName 'docs-current.json'
    $previous = Join-Path $fixture.FullName 'docs-previous.json'
    [IO.File]::WriteAllText($readme, 'original')
    $null = Invoke-Check Create 0 $current
    $preset = ConvertFrom-Json ([IO.File]::ReadAllText($current))
    if ($preset.excludeFileNames -cnotcontains 'README.md' -or $preset.files.Count -ne 0) {
      throw 'Default manifest did not exclude README.md.'
    }
    $null = & $tool -Mode Create -Path $root -ManifestPath $previous -SkipCommonFiles:$false
    if ($LASTEXITCODE -ne 0) { throw 'README opt-out creation failed.' }
    $prior = ConvertFrom-Json ([IO.File]::ReadAllText($previous))
    if ($prior.files.Count -ne 1 -or $prior.files[0].path -cne './ReadMe.MD') { throw 'README opt-out failed.' }
    # Simulate a baseline that included README.md.
    $prior.excludeFileNames = @($preset.excludeFileNames -ne 'README.md')
    [IO.File]::WriteAllText($previous, (ConvertTo-Json $prior -Depth 4))
    $null = Invoke-Check Verify 0 $previous -Strict
    [IO.File]::WriteAllText($readme, 'edited')
    $null = Invoke-Check Verify 0 $current -Strict
    if ((Invoke-Check Verify 1 $previous -Strict) -notmatch 'missing=1 unexpected=1') {
      throw 'Verification dropped README.md from the previous baseline.'
    }
  }
  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    & {
      $root = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Finder')).FullName
      $icon = Join-Path $root "iCoN`r"
      $current = Join-Path $fixture.FullName 'finder.json'
      $all = Join-Path $fixture.FullName 'finder-all.json'
      [IO.File]::WriteAllText($icon, 'icon')
      [IO.File]::WriteAllText((Join-Path $root 'Icon'), 'keep')
      $null = Invoke-Check Create 0 $current
      $null = & $tool -Mode Create -Path $root -ManifestPath $all -SkipCommonFiles:$false
      if ($LASTEXITCODE) { throw 'Finder icon opt-out failed.' }
      [IO.File]::WriteAllText($icon, 'changed')
      if ((Invoke-Check Verify 0 $current -Strict) -notmatch 'files=1 .*excludedFiles=1') { throw 'Incorrect Finder icon scope.' }
      $null = Invoke-Check Verify 1 $all -Strict
    }
  }
  # Change a file after it has been read but before the post-hash check.
  function Get-FileHash($Algorithm,$InputStream) {
    $hash = Microsoft.PowerShell.Utility\Get-FileHash -Algorithm $Algorithm -InputStream $InputStream
    if ($InputStream.Name -eq $asset) {
      # OpenRead does not share writes on Windows. Release it after hashing.
      $InputStream.Dispose()
      [IO.File]::SetLastWriteTimeUtc($asset, $mtime.AddDays(-1))
    }
    return $hash
  }
  $failed = Join-Path $fixture.FullName 'incomplete.json'
  $stderr = [Console]::Error
  $diagnostics = [IO.StringWriter]::new()
  try {
    [Console]::SetError($diagnostics)
    $null = Invoke-Check Create 2 $failed
    $message = $diagnostics.ToString().Trim()
    if ($message -cne 'Manifest operation incomplete: File changed during scan: ./renamed.jpg') {
      throw "Expected the post-hash file-change diagnostic, got: $message"
    }
  } finally {
    [Console]::SetError($stderr)
    $diagnostics.Dispose()
  }
  if (Test-Path -LiteralPath $failed) { throw 'Incomplete baseline was published' }
  Write-Host 'Directory manifest regressions passed.'
} finally { Remove-Item -LiteralPath $fixture.FullName -Recurse -Force }
