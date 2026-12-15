# PowerShell
# Regression checks for batch-convert-name-case.ps1.
#
# Windows GitBash
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\test\test-batch-convert-name-case.ps1"
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -File "scripts/powershell/test/test-batch-convert-name-case.ps1"

[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot "rename-test-helpers.ps1")

function Assert-Exists {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Path
  )

  if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
    throw "Expected file does not exist: $Path"
  }
}

function Assert-NotExists {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Path
  )

  if (Test-Path -LiteralPath $Path) {
    throw "Unexpected file exists: $Path"
  }
}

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

$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) "batch-convert-name-case.ps1"
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("filename-case-test-{0}" -f ([guid]::NewGuid().ToString('N')))
$childDir = Join-Path $testRoot "child"
$dirModeRoot = Join-Path $testRoot "Dir_Mode"
$dirModeChild = Join-Path $dirModeRoot "Child_Dir"
$filterRoot = Join-Path $testRoot "filter"

try {
  New-Item -ItemType Directory -Path $testRoot | Out-Null
  New-Item -ItemType Directory -Path $childDir | Out-Null
  New-Item -ItemType Directory -Path $dirModeChild | Out-Null
  New-Item -ItemType Directory -Path $filterRoot | Out-Null

  New-Item -ItemType File -Path (Join-Path $testRoot "abc-123.txt") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "NAME-OK.TXT") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "xtm.dvd-halfcd2.mkv") | Out-Null
  New-Item -ItemType File -Path (Join-Path $childDir "nested.txt") | Out-Null

  & $scriptPath -Path $testRoot -Mode Upper

  Assert-Exists (Join-Path $testRoot "ABC-123.txt")
  Assert-Exists (Join-Path $testRoot "NAME-OK.TXT")
  Assert-Exists (Join-Path $testRoot "XTM.DVD-HALFCD2.mkv")
  Assert-Exists (Join-Path $childDir "nested.txt")
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "abc-123.txt"

  & $scriptPath -Path $testRoot -Mode Upper -Recurse

  Assert-Exists (Join-Path $childDir "NESTED.txt")
  Assert-DirectoryDoesNotHaveName -Directory $childDir -Name "nested.txt"

  & $scriptPath -Path $testRoot -Mode Upper -Recurse

  New-Item -ItemType File -Path (Join-Path $testRoot "MIXED-Case.MKV") | Out-Null
  & $scriptPath -Path $testRoot -Mode Lower

  Assert-DirectoryHasName -Directory $testRoot -Name "mixed-case.MKV"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "MIXED-Case.MKV"

  New-Item -ItemType File -Path (Join-Path $testRoot "EXTENSION-Test.JPG") | Out-Null
  & $scriptPath -Path $testRoot -Mode Lower -IncludeExtension

  Assert-DirectoryHasName -Directory $testRoot -Name "extension-test.jpg"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "EXTENSION-Test.JPG"

  New-Item -ItemType File -Path (Join-Path $testRoot "preview.txt") | Out-Null
  & $scriptPath -Path $testRoot -Mode Upper -WhatIf

  Assert-DirectoryHasName -Directory $testRoot -Name "preview.txt"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "PREVIEW.txt"

  New-Item -ItemType File -Path (Join-Path $filterRoot "VIDEO_SAMPLE.MKV") | Out-Null
  New-Item -ItemType File -Path (Join-Path $filterRoot "IMAGE_SAMPLE.PNG") | Out-Null
  New-Item -ItemType File -Path (Join-Path $filterRoot "NOTE_SAMPLE.TXT") | Out-Null

  & $scriptPath -Path $filterRoot -Mode Lower -FileType Video

  Assert-DirectoryHasName -Directory $filterRoot -Name "video_sample.MKV"
  Assert-DirectoryHasName -Directory $filterRoot -Name "IMAGE_SAMPLE.PNG"
  Assert-DirectoryHasName -Directory $filterRoot -Name "NOTE_SAMPLE.TXT"
  Assert-DirectoryDoesNotHaveName -Directory $filterRoot -Name "VIDEO_SAMPLE.MKV"

  & $scriptPath -Path $filterRoot -Mode Lower -FileType Image

  Assert-DirectoryHasName -Directory $filterRoot -Name "image_sample.PNG"
  Assert-DirectoryHasName -Directory $filterRoot -Name "NOTE_SAMPLE.TXT"
  Assert-DirectoryDoesNotHaveName -Directory $filterRoot -Name "IMAGE_SAMPLE.PNG"

  & $scriptPath -Path $filterRoot -Mode Upper -FileType Image,Video,image
  Assert-DirectoryHasName $filterRoot "IMAGE_SAMPLE.PNG"
  Assert-DirectoryHasName $filterRoot "VIDEO_SAMPLE.MKV"

  $audioRoot = New-Item -ItemType Directory -Path (Join-Path $filterRoot "audio")
  foreach ($name in "TRACK.Mp3", "ALBUM.FlAc", "ART.PnG", "CLIP.MkV", "LYRICS.LrC") {
    New-Item -ItemType File -Path (Join-Path $audioRoot.FullName $name) | Out-Null
  }
  Assert-RenamePreview -Arguments @($scriptPath, "-Path", $filterRoot, "-Mode", "Lower", "-FileType", "Audio", "-Recurse") `
    -OriginalNames @("TRACK.Mp3", "ALBUM.FlAc") -FinalNames @("track.Mp3", "album.FlAc")
  Assert-DirectoryHasName $audioRoot.FullName "TRACK.Mp3"
  Assert-DirectoryHasName $audioRoot.FullName "ALBUM.FlAc"
  & $scriptPath -Path $filterRoot -Mode Lower -FileType Audio -Recurse
  foreach ($name in "track.Mp3", "album.FlAc", "ART.PnG", "CLIP.MkV", "LYRICS.LrC") {
    Assert-DirectoryHasName $audioRoot.FullName $name
  }
  & $scriptPath -Path $audioRoot.FullName -Mode Lower -FileType Audio -IncludeExtension
  Assert-DirectoryHasName $audioRoot.FullName "track.mp3"
  Assert-DirectoryHasName $audioRoot.FullName "album.flac"
  Assert-DirectoryHasName $audioRoot.FullName "ART.PnG"

  Assert-RenamePreview -Arguments @($scriptPath, "-Path", $testRoot, "-Mode", "Lower", "-TargetType", "Directory", "-FileType", "Audio", "-Recurse") `
    -OriginalNames @("Child_Dir", "Dir_Mode") -FinalNames @("child_dir", "dir_mode") -TargetType Directory
  Assert-DirectoryHasName $testRoot "Dir_Mode"
  Assert-DirectoryHasName $dirModeRoot "Child_Dir"
  & $scriptPath -Path $testRoot -Mode Lower -TargetType Directory -FileType Audio -Recurse

  $lowerDirModeRoot = Join-Path $testRoot "dir_mode"
  Assert-DirectoryHasName -Directory $testRoot -Name "dir_mode"
  Assert-DirectoryHasName -Directory $lowerDirModeRoot -Name "child_dir"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "Dir_Mode"

  $previewRoot = New-Item -ItemType Directory -Path (Join-Path $testRoot "preview-fixtures")
  $original = "aa.txt", "zz.txt"
  $final = "AA.txt", "ZZ.txt"
  foreach ($name in $original) {
    New-Item -ItemType File -Path (Join-Path $previewRoot.FullName $name) | Out-Null
  }
  Assert-RenamePreview -Arguments @($scriptPath, "-Path", $previewRoot.FullName) -OriginalNames $original -FinalNames $final
  foreach ($name in $original) {
    Assert-DirectoryHasName $previewRoot.FullName $name
  }
  if (@(Get-ChildItem -LiteralPath $previewRoot.FullName -Force).Count -ne $original.Count) {
    throw "Preview changed the fixture directory contents."
  }
  Assert-RenameConfirmation -Arguments @($scriptPath, "-Path", $previewRoot.FullName) `
    -Directory $previewRoot.FullName -ExpectedNames @($original[0], $final[1])
  Write-Host ("Case-insensitive fixture lookup: {0}" -f (Test-Path -LiteralPath (Join-Path $previewRoot.FullName $final[0])))

  $collisionRoot = New-Item -ItemType Directory -Path (Join-Path $testRoot "collision")
  New-Item -ItemType File -Path (Join-Path $collisionRoot.FullName "blocked.txt") | Out-Null
  $output = @(& (Get-Process -Id $PID).Path -NoProfile -File $scriptPath -Path $collisionRoot.FullName -Mode Upper -WhatIf)
  if ($LASTEXITCODE -ne 0 -or ($output -join ' ') -notlike '*Would rename 1 file*') {
    throw "Case-only preview should not mistake the original file for a collision."
  }
  if (!(Test-Path -LiteralPath (Join-Path $collisionRoot.FullName "BLOCKED.txt"))) {
    New-Item -ItemType Directory -Path (Join-Path $collisionRoot.FullName "BLOCKED.txt") | Out-Null
    try {
      & $scriptPath -Path $collisionRoot.FullName -Mode Upper -WhatIf
      throw "Expected an existing-target collision."
    } catch {
      if ($_.Exception.Message -notlike '*Target already exists*') { throw }
    }
    Assert-DirectoryHasName $collisionRoot.FullName "blocked.txt"
    Assert-DirectoryHasName $collisionRoot.FullName "BLOCKED.txt"
  }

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
      -Invoke { & $scriptPath -Path $fixture.FullName -Mode Upper -ErrorAction Continue } `
      -FailAt $failAt -Expected $expected -BlockRestore:($scenario -eq "restore")
  }

  $fixture = New-Item -ItemType Directory -Path (Join-Path $testRoot "nested-failure")
  $original = "child", "parent"
  $final = "CHILD", "PARENT"
  New-Item -ItemType Directory -Path (Join-Path (Join-Path $fixture.FullName $original[1]) $original[0]) | Out-Null
  Assert-RenameFailure -Directory $fixture.FullName -Original $original -Final $final `
    -Invoke { & $scriptPath -Path $fixture.FullName -Mode Upper -TargetType Directory -Recurse } `
    -FailAt 4 -Expected $original[1] -NestedFinal $final[0]

  Test-DirectoryExclusions -Root $testRoot -ScriptPath $scriptPath
  Test-CommonFileExclusions -Root $testRoot -ScriptPath $scriptPath
  Test-MixedRenameTargets -Root $testRoot -ScriptPath $scriptPath
  $display = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'display'))
  $nestedDisplay = $display.CreateSubdirectory('nested')
  $leaf = if ([IO.Path]::DirectorySeparatorChar -eq '/') { "a`n[RENAMED] b.txt" } else { 'abc.txt' }
  [IO.File]::WriteAllText((Join-Path $nestedDisplay.FullName $leaf), 'sample')
  $driveName = 'Test' + [guid]::NewGuid().ToString('N')
  $null = New-PSDrive -Name $driveName -PSProvider FileSystem -Root $display.FullName
  try {
    $preview = @(& $scriptPath -Path "${driveName}:/" -Recurse -WhatIf 6>&1)
    Assert-DirectoryHasName $nestedDisplay.FullName $leaf
    $actual = @(& $scriptPath -Path "${driveName}:/" -Recurse 6>&1)
    $from = (Join-Path 'nested' $leaf).Replace("`n", '\u000A')
    $to = (Join-Path 'nested' $leaf.ToUpperInvariant().Replace('.TXT', '.txt')).Replace("`n", '\u000A')
    if ([string]$preview[0] -cne "[PREVIEW] $from -> $to" -or [string]$actual[0] -cne "[RENAMED] $from -> $to") {
      throw "Unexpected relative display: $preview / $actual"
    }
  } finally {
    Remove-PSDrive -Name $driveName
  }
  $lowerFixture = Join-Path $testRoot "lower-exclusions"
  foreach ($name in "KEEP-ME", "CHANGE-ME") {
    $null = [IO.Directory]::CreateDirectory((Join-Path $lowerFixture $name))
  }
  & $scriptPath -Path $lowerFixture -TargetType Directory -Mode Lower -ExcludeNames "keep-me"
  Assert-DirectoryHasName $lowerFixture "KEEP-ME"
  Assert-DirectoryHasName $lowerFixture "change-me"

  Write-Host "All regression checks passed." -ForegroundColor Green
} finally {
  if (Test-Path -LiteralPath $testRoot) {
    Remove-Item -LiteralPath $testRoot -Recurse -Force
  }
}
