# PowerShell
# Regression checks for batch-replace-name-text.ps1.
#
# Windows GitBash
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\test\test-batch-replace-name-text.ps1"
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -File "scripts/powershell/test/test-batch-replace-name-text.ps1"

[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot "rename-test-helpers.ps1")

function Assert-DirectoryHasName {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Directory,

    [Parameter(Mandatory = $true)]
    [string]$Name
  )

  $names = Get-ChildItem -LiteralPath $Directory -Force | ForEach-Object { $_.Name }
  if (!($names -ccontains $Name)) {
    throw "Expected directory '$Directory' to contain entry named '$Name'"
  }
}

function Assert-DirectoryDoesNotHaveName {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Directory,

    [Parameter(Mandatory = $true)]
    [string]$Name
  )

  $names = Get-ChildItem -LiteralPath $Directory -Force | ForEach-Object { $_.Name }
  if ($names -ccontains $Name) {
    throw "Unexpected directory entry '$Name' exists in '$Directory'"
  }
}

function Assert-Throws {
  param(
    [Parameter(Mandatory = $true)]
    [scriptblock]$ScriptBlock,

    [Parameter(Mandatory = $true)]
    [string]$Message
  )

  try {
    & $ScriptBlock
  } catch {
    return
  }

  throw $Message
}

$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) "batch-replace-name-text.ps1"
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("replace-filename-test-{0}" -f ([guid]::NewGuid().ToString('N')))
$childDir = Join-Path $testRoot "child"
$dirModeRoot = Join-Path $testRoot "dir_mode"
$dirModeChild = Join-Path $dirModeRoot "child_dir"
$hyphenRoot = Join-Path $testRoot "hyphen"

try {
  New-Item -ItemType Directory -Path $testRoot | Out-Null
  New-Item -ItemType Directory -Path $childDir | Out-Null
  New-Item -ItemType Directory -Path $dirModeChild | Out-Null

  New-Item -ItemType File -Path (Join-Path $testRoot "my_file_name.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "abc[topic.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "already-ok.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $childDir "child_file_name.md") | Out-Null

  & $scriptPath -Path $testRoot -Replace="_=-" -Replace="[=-" -Replace="abc=xyz"

  Assert-DirectoryHasName -Directory $testRoot -Name "my-file-name.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "xyz-topic.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "already-ok.md"
  Assert-DirectoryHasName -Directory $childDir -Name "child_file_name.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "my_file_name.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "abc[topic.md"

  & $scriptPath -Path $testRoot -Replace "_=-" -Recurse

  Assert-DirectoryHasName -Directory $childDir -Name "child-file-name.md"
  Assert-DirectoryDoesNotHaveName -Directory $childDir -Name "child_file_name.md"

  New-Item -ItemType File -Path (Join-Path $testRoot "preview_file.md") | Out-Null
  & $scriptPath -Path $testRoot -Replace "_=-" -WhatIf

  Assert-DirectoryHasName -Directory $testRoot -Name "preview_file.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "preview-file.md"

  & $scriptPath -Path $testRoot -Replace "_=-" -TargetType Directory -FileType Image -Recurse

  $renamedDirModeRoot = Join-Path $testRoot "dir-mode"
  Assert-DirectoryHasName -Directory $testRoot -Name "dir-mode"
  Assert-DirectoryHasName -Directory $renamedDirModeRoot -Name "child-dir"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "dir_mode"

  New-Item -ItemType Directory -Path $hyphenRoot | Out-Null
  New-Item -ItemType File -Path (Join-Path $hyphenRoot "project-topic.md") | Out-Null
  & $scriptPath -Path $hyphenRoot -Replace "-=_"

  Assert-DirectoryHasName -Directory $hyphenRoot -Name "project_topic.md"
  Assert-DirectoryDoesNotHaveName -Directory $hyphenRoot -Name "project-topic.md"
  & $scriptPath -Path $hyphenRoot -Replace "project=PROJECT"
  Assert-DirectoryHasName $hyphenRoot "PROJECT_topic.md"
  Assert-DirectoryDoesNotHaveName $hyphenRoot "project_topic.md"

  $media = New-Item -ItemType Directory -Path (Join-Path $testRoot "media")
  $nested = New-Item -ItemType Directory -Path (Join-Path $media.FullName "nested")
  foreach ($name in "clip_one.Mp4", "note_one.md", "part_one.ts") {
    New-Item -ItemType File -Path (Join-Path $nested.FullName $name) | Out-Null
  }
  & $scriptPath -Path $media.FullName -Replace "_=-" -FileType Video -Replace ".Mp4=.txt" -Recurse -WhatIf
  Assert-DirectoryHasName $nested.FullName "clip_one.Mp4"
  Assert-DirectoryHasName $nested.FullName "part_one.ts"

  New-Item -ItemType File -Path (Join-Path $nested.FullName "clip-one.txt") | Out-Null
  Assert-Throws -ScriptBlock {
    & $scriptPath -Path $media.FullName -Replace "_=-" -FileType Video -Replace ".Mp4=.txt" -Recurse -WhatIf
  } -Message "Expected a collision with an excluded file to block all renames."
  Assert-DirectoryHasName $nested.FullName "part_one.ts"
  Assert-DirectoryHasName $nested.FullName "clip_one.Mp4"

  Remove-Item -LiteralPath (Join-Path $nested.FullName "clip-one.txt")
  & $scriptPath -Path $media.FullName -Replace "_=-" -FileType Video -Replace ".Mp4=.txt" -Recurse
  Assert-DirectoryHasName $nested.FullName "clip-one.txt"
  Assert-DirectoryHasName $nested.FullName "part-one.ts"
  Assert-DirectoryHasName $nested.FullName "note_one.md"

  Assert-Throws -ScriptBlock {
    & $scriptPath -Path $testRoot -Replace -TargetType File
  } -Message "Expected missing replacement value to throw."

  $extensions = New-Item -ItemType Directory -Path (Join-Path $testRoot "extensions")
  $subdir = New-Item -ItemType Directory -Path (Join-Path $extensions.FullName "sub.dir")
  $before = "EXAMPLE-VIDEO.TEST 1080P.mp4", "EXAMPLE VIDEO.mp4", "EXAMPLE-VIDEO TEST.mkv", "EXAMPLE.VIDEO.MOV", "EXAMPLE  VIDEO.mp4"
  $after = "EXAMPLE_VIDEOTEST_1080P.mp4", "EXAMPLE_VIDEO.mp4", "EXAMPLE_VIDEO_TEST.mkv", "EXAMPLEVIDEO.MOV", "EXAMPLE__VIDEO.mp4"
  foreach ($name in ($before + @("note.one.txt", "no extension"))) {
    New-Item -ItemType File -Path (Join-Path $subdir.FullName $name) | Out-Null
  }
  $rules = @("-Replace=-=_", "-Replace=.=", "-Replace= =_")
  & $scriptPath -Path $extensions.FullName -FileType Video -ExcludeExtension @rules
  Assert-DirectoryHasName $subdir.FullName $before[0]
  Assert-RenamePreview -Arguments (@($scriptPath, "-Path", $extensions.FullName, "-FileType", "Video", "-Recurse", "-ExcludeExtension") + $rules) -OriginalNames $before -FinalNames $after
  foreach ($name in $before) {
    Assert-DirectoryHasName $subdir.FullName $name
  }
  & $scriptPath -Path $extensions.FullName -FileType Video -Recurse -ExcludeExtension @rules
  foreach ($name in $after) {
    Assert-DirectoryHasName $subdir.FullName $name
  }
  Assert-DirectoryHasName $subdir.FullName "note.one.txt"
  Assert-DirectoryHasName $subdir.FullName "no extension"
  & $scriptPath -Path $subdir.FullName -ExcludeExtension -Replace " =_"
  Assert-DirectoryHasName $subdir.FullName "no_extension"
  try {
    & $scriptPath -Path $subdir.FullName -ExcludeExtension -Replace "no_extension=" -WhatIf
    throw "Expected the empty filename to be rejected."
  } catch {
    if ($_.Exception.Message -notlike '*Invalid replacement result*') { throw }
  }
  Assert-DirectoryHasName $subdir.FullName "no_extension"
  & $scriptPath -Path $extensions.FullName -TargetType Directory -ExcludeExtension -Replace ".="
  Assert-DirectoryHasName $extensions.FullName "subdir"

  $collisionRoot = New-Item -ItemType Directory -Path (Join-Path $testRoot "collision")
  foreach ($name in "a-b.mp4", "a b.mp4", "c-d.mp4") {
    New-Item -ItemType File -Path (Join-Path $collisionRoot.FullName $name) | Out-Null
  }
  try {
    & $scriptPath -Path $collisionRoot.FullName -ExcludeExtension -Replace "-=_" -Replace " =_" -WhatIf
    throw "Expected duplicate destinations to block the preview."
  } catch {
    if ($_.Exception.Message -notlike '*Rename collision detected*') { throw }
  }
  Assert-DirectoryHasName $collisionRoot.FullName "c-d.mp4"
  Assert-DirectoryDoesNotHaveName $collisionRoot.FullName "c_d.mp4"

  $previewRoot = New-Item -ItemType Directory -Path (Join-Path $testRoot "preview-fixtures")
  $original = "aa_.txt", "zz_.txt"
  $final = "aa-.txt", "zz-.txt"
  foreach ($name in $original) {
    New-Item -ItemType File -Path (Join-Path $previewRoot.FullName $name) | Out-Null
  }
  Assert-RenamePreview -Arguments @($scriptPath, "-Path", $previewRoot.FullName, "-Replace=_=-") -OriginalNames $original -FinalNames $final
  foreach ($name in $original) {
    Assert-DirectoryHasName $previewRoot.FullName $name
  }
  if (@(Get-ChildItem -LiteralPath $previewRoot.FullName -Force).Count -ne $original.Count) {
    throw "Preview changed the fixture directory contents."
  }
  Assert-RenameConfirmation -Arguments @($scriptPath, "-Path", $previewRoot.FullName, "-Replace=_=-") `
    -Directory $previewRoot.FullName -ExpectedNames @($original[0], $final[1])

  foreach ($scenario in "stage", "finalize", "restore") {
    $fixture = New-Item -ItemType Directory -Path (Join-Path $testRoot $scenario)
    foreach ($name in $original) {
      New-Item -ItemType File -Path (Join-Path $fixture.FullName $name) | Out-Null
    }
    $failAt = if ($scenario -eq "stage") { 2 } else { 4 }
    $expected = switch ($scenario) {
      "stage" { $original }
      "finalize" { $final[0]; $original[1] }
      "restore" { $final[0] }
    }
    Assert-RenameFailure -Directory $fixture.FullName -Original $original -Final $final `
      -Invoke { & $scriptPath -Path $fixture.FullName -Replace "_=-" -ErrorAction Continue } `
      -FailAt $failAt -Expected $expected -BlockRestore:($scenario -eq "restore")
  }

  $fixture = New-Item -ItemType Directory -Path (Join-Path $testRoot "nested-failure")
  $original = "child_dir", "parent_dir"
  $final = "child-dir", "parent-dir"
  New-Item -ItemType Directory -Path (Join-Path (Join-Path $fixture.FullName $original[1]) $original[0]) | Out-Null
  Assert-RenameFailure -Directory $fixture.FullName -Original $original -Final $final `
    -Invoke { & $scriptPath -Path $fixture.FullName -Replace "_=-" -TargetType Directory -Recurse } `
    -FailAt 4 -Expected $original[1] -NestedFinal $final[0]

  $presetRoot = New-Item -ItemType Directory -Path (Join-Path $testRoot "presets")
  $presetChild = New-Item -ItemType Directory -Path (Join-Path $presetRoot.FullName "nested")
  foreach ($name in "cover_art.PnG", "track_one.OgG", "clip_one.Mp4", "lyrics_one.LrC") {
    New-Item -ItemType File -Path (Join-Path $presetChild.FullName $name) | Out-Null
  }
  $previewArgs = @($scriptPath, "-Path", $presetRoot.FullName, "-Recurse")
  Assert-RenamePreview -Arguments ($previewArgs + @("-FileType", "Image", "-Replace=_=-", "-Replace=PnG=jpg")) `
    -OriginalNames @("cover_art.PnG") -FinalNames @("cover-art.jpg")
  Assert-RenamePreview -Arguments ($previewArgs + @("-FileType", "Audio", "-ExcludeExtension", "-Replace=_=-", "-Replace=OgG=mp3")) `
    -OriginalNames @("track_one.OgG") -FinalNames @("track-one.OgG")
  foreach ($name in "cover_art.PnG", "track_one.OgG", "clip_one.Mp4", "lyrics_one.LrC") {
    Assert-DirectoryHasName $presetChild.FullName $name
  }
  Assert-RenamePreview -Arguments ($previewArgs + @("-FileType", "Video,Audio", "-Replace=_=-")) `
    -OriginalNames @("clip_one.Mp4", "track_one.OgG") -FinalNames @("clip-one.Mp4", "track-one.OgG")
  & $scriptPath -Path $presetRoot.FullName -FileType Image -Recurse -Replace "_=-" -Replace "PnG=jpg"
  & $scriptPath -Path $presetRoot.FullName -FileType Audio -Recurse -ExcludeExtension -Replace "_=-" -Replace "OgG=mp3"
  foreach ($name in "cover-art.jpg", "track-one.OgG", "clip_one.Mp4", "lyrics_one.LrC") {
    Assert-DirectoryHasName $presetChild.FullName $name
  }
  & $scriptPath -Path $presetRoot.FullName -FileType Audio -TargetType Directory -Replace "nested=renamed"
  Assert-DirectoryHasName $presetRoot.FullName "renamed"

  $preflight = Join-Path $testRoot "preflight"
  $null = [IO.Directory]::CreateDirectory($preflight)
  Set-Content -LiteralPath (Join-Path $preflight "track.mp3") -Value "source"
  $occupiedPath = Join-Path $preflight ".occupied.mp3"
  Set-Content -LiteralPath $occupiedPath -Value "destination"
  if ($env:OS -eq "Windows_NT") {
    $occupied = Get-Item -LiteralPath $occupiedPath -Force
    $occupied.Attributes = $occupied.Attributes -bor [IO.FileAttributes]::Hidden
  }
  foreach ($preview in $true, $false) {
    Assert-ExclusionError {
      & $scriptPath -Path $preflight -FileType Audio -Replace "track=.occupied" -WhatIf:$preview
    } '*Target already exists*'
    foreach ($invalid in "track=sub/track", "track=sub\track") {
      Assert-ExclusionError {
        & $scriptPath -Path $preflight -FileType Audio -ExcludeExtension -Replace $invalid -WhatIf:$preview
      } '*Invalid replacement result*'
    }
  }
  Assert-DirectoryHasName $preflight "track.mp3"
  Assert-DirectoryHasName $preflight ".occupied.mp3"
  if (@(Get-ChildItem -LiteralPath $preflight -Force).Count -ne 2 -or [IO.File]::ReadAllText($occupiedPath).Trim() -ne "destination") {
    throw "Failed validation changed the preflight fixture."
  }
  $softHyphen = [char]0x00AD
  $unicodeName = "track${softHyphen}two.mp3"
  Set-Content -LiteralPath (Join-Path $preflight $unicodeName) -Value "source"
  & $scriptPath -Path $preflight -FileType Audio -Replace "$softHyphen="
  Assert-DirectoryHasName $preflight "tracktwo.mp3"
  if (@(Get-ChildItem -LiteralPath $preflight -Force | Where-Object { $_.Name.Contains([string]$softHyphen) }).Count -ne 0) {
    throw "The literal replacement did not remove the soft hyphen."
  }

  Test-DirectoryExclusions -Root $testRoot -ScriptPath $scriptPath -Replace
  Test-CommonFileExclusions -Root $testRoot -ScriptPath $scriptPath -Replace
  Test-MixedRenameTargets -Root $testRoot -ScriptPath $scriptPath -Replace

  $mixed = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'mixed-collision')).FullName
  $null = [IO.Directory]::CreateDirectory((Join-Path $mixed 'a-b'))
  [IO.File]::WriteAllText((Join-Path $mixed 'a b'), 'source')
  [IO.File]::WriteAllText((Join-Path $mixed 'other-file'), 'other')
  foreach ($preview in $true,$false) {
    Assert-ExclusionError {
      & $scriptPath -Path $mixed -TargetType All -Replace '-=_' -Replace ' =_' -WhatIf:$preview
    } '*Rename collision detected*'
    foreach ($name in 'a-b','a b','other-file') { Assert-DirectoryHasName $mixed $name }
  }
  $excludedCollision = Join-Path $testRoot "excluded-collision"
  foreach ($name in ".git", "git", "other") {
    $null = [IO.Directory]::CreateDirectory((Join-Path $excludedCollision $name))
  }
  $hiddenTarget = Get-Item -LiteralPath (Join-Path $excludedCollision ".git") -Force
  if ($env:OS -eq "Windows_NT") {
    $hiddenTarget.Attributes = $hiddenTarget.Attributes -bor [IO.FileAttributes]::Hidden
  }
  foreach ($preview in $true, $false) {
    Assert-ExclusionError {
      & $scriptPath -Path $excludedCollision -TargetType Directory -ExcludeNames ".git" -Replace "git=.git" -Replace "other=changed" -WhatIf:$preview
    } '*Target already exists*'
    foreach ($name in ".git", "git", "other") { Assert-DirectoryHasName $excludedCollision $name }
    Assert-DirectoryDoesNotHaveName $excludedCollision "changed"
  }

  # Construct Unicode samples without requiring a UTF-8 BOM on Windows PowerShell.
  $hello = "$([char]0x4F60)$([char]0x597D)"
  $shanghai = "$([char]0x4E0A)$([char]0x6D77)"
  $photos = "$([char]0x7167)$([char]0x7247)"
  $tokyo = "$([char]0x6771)$([char]0x4EAC)"
  $seoul = "$([char]0xC11C)$([char]0xC6B8)"
  $mixedCjk = "$hello$([char]0x3042)$([char]0x30AB)$([char]0x3105)$seoul"
  $letters = "$([char]0x03B1)$([char]0x0416)e$([char]0x0301)"
  $han = [char]::ConvertFromUtf32(0x20000)
  $emoji = [char]::ConvertFromUtf32(0x1F600)
  $world = "$hello$([char]0x4E16)$([char]0x754C)"
  $zero = [char]0x3007
  $cases = [ordered]@{
    '_A_b1.jpg'='A_b1.jpg'; '_A_b2_.jpg'='A_b2.jpg'; 'A_____b3.jpg'='A_b3.jpg'
    '___A___B___.JPG'='A_B.JPG'
    "${hello}123.jpg"="${hello}_123.jpg"; "${hello}hello.jpg"="${hello}_hello.jpg"
    "hi$hello.jpg"="hi_$hello.jpg"; "A${hello}B.jpg"="A_${hello}_B.jpg"
    "${shanghai}20261222$photos.jpg"="${shanghai}_20261222_$photos.jpg"
    "${tokyo}Tokyo.jpg"="${tokyo}_Tokyo.jpg"; "${seoul}Seoul.jpg"="${seoul}_Seoul.jpg"
    "HELLO___${shanghai}2026_.JPG"="HELLO_${shanghai}_2026.JPG"
    "$world.jpg"="$world.jpg"; 'HELLO123.jpg'='HELLO123.jpg'
    "A${zero}2.jpg"="A_${zero}_2.jpg"
    "$han$letters$mixedCjk"="${han}_${letters}_$mixedCjk"
    "$hello-$emoji+X.$hello!A.EXT__"="$hello-$emoji+X.$hello!A.EXT__"
    "X${hello}.A${seoul}_.Tar.GZ"="X_$hello.A_${seoul}_.Tar.GZ"
    "A$emoji$hello${emoji}2"="A$emoji$hello${emoji}2"
    ("long" + ('_' * 120) + "end")='long_end'
  }
  $formatRoot = [IO.Directory]::CreateDirectory((Join-Path $testRoot '__format__')).FullName
  $original = [IO.Directory]::CreateDirectory((Join-Path $formatRoot "__Album${hello}__")).FullName
  $formatted = Join-Path $formatRoot "Album_$hello"
  $hashes = @{}
  foreach ($name in $cases.Keys) {
    $file = Join-Path $original $name
    [IO.File]::WriteAllText($file, "test:$name")
    $hashes[$name] = (Get-FileHash -LiteralPath $file).Hash
  }
  $manifest = Join-Path (Split-Path -Parent $PSScriptRoot) 'directory-manifest.ps1'
  $baseline = Join-Path $testRoot 'format.manifest.json'
  & $manifest -Path $formatRoot -Mode Create -ManifestPath $baseline
  if ($LASTEXITCODE) { throw 'Manifest creation failed.' }
  $options = @{ Path=$formatRoot; TargetType='All'; FormatName=$true; ExcludeExtension=$true; Recurse=$true; SkipCommonFiles=$true }
  & $scriptPath @options -WhatIf
  foreach ($name in $cases.Keys) {
    if ((Get-FileHash -LiteralPath (Join-Path $original $name)).Hash -ne $hashes[$name]) { throw "Preview changed '$name'." }
  }
  & $scriptPath @options
  foreach ($name in $cases.Keys) {
    $file = Join-Path $formatted $cases[$name]
    Assert-DirectoryHasName $formatted $cases[$name]
    if ((Get-FileHash -LiteralPath $file).Hash -ne $hashes[$name] -or
        (Get-Item -LiteralPath $file).Length -ne [Text.Encoding]::UTF8.GetByteCount("test:$name")) {
      throw "Formatting changed '$name'."
    }
  }
  & $manifest -Path $formatRoot -Mode Verify -ManifestPath $baseline -Strict
  if ($LASTEXITCODE) { throw 'Strict manifest verification failed.' }
  $again = (& $scriptPath @options *>&1) -join ' '
  if ($again -notlike '*No item names need changes.*') { throw "Formatting was not idempotent: $again" }

  $lengthRoot = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'length')).FullName
  foreach ($name in '_first.txt','z.txt') { [IO.File]::WriteAllText((Join-Path $lengthRoot $name), $name) }
  # The replacement alone fits; inserting separators exceeds the component limit.
  $expanded = "a$([char]0x4E2D)" * 70
  foreach ($preview in $true,$false) {
    try {
      & $scriptPath -Path $lengthRoot -FormatName -Replace "z=$expanded" -WhatIf:$preview
      throw 'Accepted an overlong formatted filename.'
    } catch [IO.PathTooLongException] {
      Assert-DirectoryHasName $lengthRoot '_first.txt'
      Assert-DirectoryHasName $lengthRoot 'z.txt'
    }
  }

  $combined = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'combined')).FullName
  Assert-ExclusionError { & $scriptPath -Path $combined } '*At least one replacement is required*'
  Assert-ExclusionError { & $scriptPath -Path $combined -FormatName -Replace 'invalid' } '*Invalid replacement value*'
  foreach ($name in "___${hello}123___.jpg",'__keep-  (NEW)[1]__.JPG','__keep_skip.jpg','__keep.txt','__other.JPG') {
    [IO.File]::WriteAllText((Join-Path $combined $name), $name)
  }
  & $scriptPath -Path $combined -FileType Image -IncludeText keep -ExcludeText skip -ExcludeExtension -Replace '-=_' -Replace ' =_' -Replace '(=_' -Replace ')=' -Replace '[=_' -Replace ']=_' -Replace 'NEW=OLD' -Replace "OLD=$hello" -FormatName
  foreach ($name in "keep_${hello}_1.JPG",'__keep_skip.jpg','__keep.txt','__other.JPG') { Assert-DirectoryHasName $combined $name }
  & $scriptPath -Path $combined -FormatName -IncludeText $hello
  Assert-DirectoryHasName $combined "${hello}_123.jpg"
  & $scriptPath -Path $combined -FormatName -IncludeText other -Replace 'JPG=a__B'
  Assert-DirectoryHasName $combined 'other.a__B'

  $dirs = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'directories')).FullName
  foreach ($dir in '__A.B__','__skip__','__parent__/node_modules') {
    $null = [IO.Directory]::CreateDirectory((Join-Path $dirs $dir))
  }
  & $scriptPath -Path $dirs -TargetType Directory -Recurse -ExcludeNames '__skip__' -FormatName
  foreach ($dir in 'A.B','__skip__','__parent__') { Assert-DirectoryHasName $dirs $dir }

  foreach ($failure in @(
    @{ Names=@('A_B.jpg','___A___B___.jpg'); Error='*Target already exists*' },
    @{ Names=@('_A__B.jpg','A_B_.jpg'); Error='*Rename collision detected*' },
    @{ Names=@('____.jpg'); Error='*empty formatted name*' },
    @{ Names=@('___'); Directory=$true; Error='*empty formatted name*' },
    @{ Names=@('_.._'); Directory=$true; Error='*Invalid replacement result*' }
  )) {
    $unsafe = [IO.Directory]::CreateDirectory((Join-Path $testRoot ([guid]::NewGuid().ToString()))).FullName
    [IO.File]::WriteAllText((Join-Path $unsafe '__other.jpg'), 'other')
    foreach ($name in $failure.Names) {
      $entry = Join-Path $unsafe $name
      if ($failure.Directory) { $null = [IO.Directory]::CreateDirectory($entry) }
      else { [IO.File]::WriteAllText($entry, $name) }
    }
    foreach ($preview in $true,$false) {
      Assert-ExclusionError { & $scriptPath -Path $unsafe -TargetType All -FormatName -WhatIf:$preview } $failure.Error
      foreach ($name in $failure.Names + '__other.jpg') { Assert-DirectoryHasName $unsafe $name }
    }
  }

  Write-Host "All regression checks passed." -ForegroundColor Green
} finally {
  if (Test-Path -LiteralPath $testRoot) {
    Remove-Item -LiteralPath $testRoot -Recurse -Force
  }
}
