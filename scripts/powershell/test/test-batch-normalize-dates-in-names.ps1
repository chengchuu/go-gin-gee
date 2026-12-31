# PowerShell
# Regression checks for batch-normalize-dates-in-names.ps1.
#
# Windows GitBash
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\test\test-batch-normalize-dates-in-names.ps1"
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -File "scripts/powershell/test/test-batch-normalize-dates-in-names.ps1"

[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ErrorActionPreference = 'Stop'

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

$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) "batch-normalize-dates-in-names.ps1"
$testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("date-filename-test-{0}" -f ([guid]::NewGuid().ToString('N')))
$childDir = Join-Path $testRoot "child"
$dirModeRoot = Join-Path $testRoot "24-0401_notes"
$dirModeChild = Join-Path $dirModeRoot "23-0102-child"
$pureDateDir = Join-Path $testRoot "22_1225"
$collisionRoot = Join-Path $testRoot "collision"

function Assert-Collision([string[]]$Arguments) {
  $engine = (Get-Process -Id $PID).Path
  # Windows PowerShell wraps redirected native stderr in error records.
  $ErrorActionPreference = 'Continue'
  $PSNativeCommandUseErrorActionPreference = $false
  $log = & $engine -NoProfile -ExecutionPolicy Bypass -File $scriptPath @Arguments 2>&1
  if ($LASTEXITCODE -ne 1 -or ($log -join ' ') -notlike '*Rename collision detected*') {
    throw "Expected collision preflight to exit with code 1, got ${LASTEXITCODE}: $log"
  }
}

function Assert-NoDateRename($Arguments, [string]$TargetType) {
  foreach ($preview in $true, $false) {
    $output = (& $scriptPath @Arguments -WhatIf:$preview 6>&1) -join ' '
    if (!$output.Contains("No $TargetType names need changes.") -or $output -match '\[(PREVIEW|RENAMED)\]') {
      throw "Expected an unchanged date normalization plan: $output"
    }
  }
}

try {
  New-Item -ItemType Directory -Path $testRoot | Out-Null
  New-Item -ItemType Directory -Path $childDir | Out-Null
  New-Item -ItemType Directory -Path $dirModeChild | Out-Null
  New-Item -ItemType Directory -Path $pureDateDir | Out-Null

  New-Item -ItemType File -Path (Join-Path $testRoot "26-0802-project-topic.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25-0330_Video.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "20-0818_TypeScript_Project.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "26-0230-invalid.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "26_0230-invalid.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "20260802-already-formatted.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25-0714") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25_0715") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25-0716.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25_0717.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25_0718-project.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25_0719_Project.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $testRoot "25-0720topic.md") | Out-Null
  New-Item -ItemType File -Path (Join-Path $childDir "25-0105-child-note.md") | Out-Null

  & $scriptPath -Path $testRoot

  Assert-DirectoryHasName -Directory $testRoot -Name "20260802-project-topic.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250330_Video.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20200818_TypeScript_Project.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "26-0230-invalid.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "26_0230-invalid.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20260802-already-formatted.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250714"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250715"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250716.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250717.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250718-project.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250719_Project.md"
  Assert-DirectoryHasName -Directory $testRoot -Name "20250720topic.md"
  Assert-DirectoryHasName -Directory $childDir -Name "25-0105-child-note.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "26-0802-project-topic.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "25-0330_Video.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "20-0818_TypeScript_Project.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "25-0714"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "25_0715"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "25-0716.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "25_0717.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "25_0718-project.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "25_0719_Project.md"

  & $scriptPath -Path $testRoot -Recurse

  Assert-DirectoryHasName -Directory $childDir -Name "20250105-child-note.md"
  Assert-DirectoryDoesNotHaveName -Directory $childDir -Name "25-0105-child-note.md"

  New-Item -ItemType File -Path (Join-Path $testRoot "27-1201-preview.md") | Out-Null
  & $scriptPath -Path $testRoot -WhatIf

  Assert-DirectoryHasName -Directory $testRoot -Name "27-1201-preview.md"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "20271201-preview.md"

  & $scriptPath -Path $testRoot -TargetType Directory -Recurse

  $renamedDirModeRoot = Join-Path $testRoot "20240401_notes"
  Assert-DirectoryHasName -Directory $testRoot -Name "20240401_notes"
  Assert-DirectoryHasName -Directory $renamedDirModeRoot -Name "20230102-child"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "24-0401_notes"
  Assert-DirectoryHasName -Directory $testRoot -Name "20221225"
  Assert-DirectoryDoesNotHaveName -Directory $testRoot -Name "22_1225"

  New-Item -ItemType Directory -Path $collisionRoot | Out-Null
  foreach ($name in 'gee-25-0721.md', 'gee-25_0721.md') {
    [IO.File]::WriteAllText((Join-Path $collisionRoot $name), $name)
  }

  Assert-Collision @('-Path', $collisionRoot)

  Assert-DirectoryHasName $collisionRoot 'gee-25-0721.md'
  Assert-DirectoryHasName $collisionRoot 'gee-25_0721.md'
  Assert-DirectoryDoesNotHaveName $collisionRoot 'gee-20250721.md'
  $occupiedTarget = [IO.Directory]::CreateDirectory((Join-Path $collisionRoot 'gee-20250721.md'))
  & $scriptPath -Path $collisionRoot -OnCollision SuffixByNumber
  if (!$occupiedTarget.Exists -or
      [IO.File]::ReadAllText((Join-Path $collisionRoot 'gee-20250721_2.md')) -cne 'gee-25-0721.md' -or
      [IO.File]::ReadAllText((Join-Path $collisionRoot 'gee-20250721_3.md')) -cne 'gee-25_0721.md') {
    throw 'Non-leading date collision did not preserve the existing directory and both sources.'
  }
  Assert-NoDateRename @{ Path = $collisionRoot; OnCollision = 'SuffixByNumber' } 'file'

  . (Join-Path $PSScriptRoot "rename-test-helpers.ps1")
  $media = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'media'))
  $mediaChild = [IO.Directory]::CreateDirectory((Join-Path $media.FullName '25_0714-folder'))
  [IO.File]::WriteAllText((Join-Path $media.FullName '2025_07_14-photo.HEIC'), 'photo')
  [IO.File]::WriteAllText((Join-Path $media.FullName '2025_07_14-notes.md'), 'notes')
  [IO.File]::WriteAllText((Join-Path $mediaChild.FullName '2025_07_14-video.MP4'), 'video')
  Assert-RenamePreview -Arguments @($scriptPath, '-Path', $media.FullName, '-FileType', 'Image', '-Recurse') `
    -OriginalNames @('2025_07_14-photo.HEIC') -FinalNames @('20250714-photo.HEIC')
  Assert-RenamePreview -Arguments @($scriptPath, '-Path', $media.FullName, '-FileType', 'Image,Video', '-Recurse') `
    -OriginalNames @('2025_07_14-photo.HEIC', '2025_07_14-video.MP4') -FinalNames @('20250714-photo.HEIC', '20250714-video.MP4')
  Assert-DirectoryHasName $media.FullName '2025_07_14-photo.HEIC'
  & $scriptPath -Path $media.FullName -FileType Image -Recurse
  Assert-DirectoryHasName $media.FullName '20250714-photo.HEIC'
  Assert-DirectoryHasName $media.FullName '2025_07_14-notes.md'
  Assert-DirectoryHasName $mediaChild.FullName '2025_07_14-video.MP4'
  & $scriptPath -Path $media.FullName -FileType Video -Recurse
  Assert-DirectoryHasName $mediaChild.FullName '20250714-video.MP4'
  & $scriptPath -Path $media.FullName -FileType All
  Assert-DirectoryHasName $media.FullName '20250714-notes.md'
  & $scriptPath -Path $media.FullName -TargetType Directory -FileType Audio,Image
  Assert-DirectoryHasName $media.FullName '20250714-folder'

  $calendar = New-Item -ItemType Directory -Path (Join-Path $testRoot 'calendar')
  $chineseYear = [char]0x5E74
  $chineseMonth = [char]0x6708
  $digit = [char]::ConvertFromUtf32(0x1D7D8)
  $calendarCases = [ordered]@{
    '26-0721.md' = '20260721.md'
    '26_0722.MD' = '20260722.MD'
    'gee-26-0721.md' = 'gee-20260721.md'
    'gee_26_0721.MD' = 'gee_20260721.MD'
    'go-gin-gee-startup-26-0705.sh' = 'go-gin-gee-startup-20260705.sh'
    'ready-20260721.md' = 'ready-20260721.md'
    'A26-0721B_24_0229-C.tar.gz' = 'A20260721B_20240229-C.tar.gz'
    'A_202507_14_0721.JPG' = 'A_20250714_0721.JPG'
    'A_26-2025_0714.JPG' = 'A_26-20250714.JPG'
    'A_26_0721_201405_10.JPG' = 'A_20260721_201405_10.JPG'
    'clock_20260721_201405_10_0721.JPG' = 'clock_20260721_201405_10_0721.JPG'
    'short_26_0721_201405_10_0721.JPG' = 'short_20260721_201405_10_0721.JPG'
    'long_2026_0721_201405_10-26-0721.JPG' = 'long_20260721_201405_10-20260721.JPG'
    'bad_2023_02_29_0721_to_26-0721.md' = 'bad_2023_02_29_0721_to_20260721.md'
    'bad_2023.2.29-0721.md' = 'bad_2023.2.29-0721.md'
    'old_2004_12_31_0721.md' = 'old_2004_12_31_0721.md'
    'A_26-0230_to_04_1231.md' = 'A_26-0230_to_04_1231.md'
    'A_126-0721_26_07210.md' = 'A_126-0721_26_07210.md'
    "A${digit}26-0721_to_26_0721${digit}.md" = "A${digit}26-0721_to_26_0721${digit}.md"
    'A.26-0721' = 'A.26-0721'
    'PHOTO_2023.1.2.jpg' = 'PHOTO_20230102.jpg'
    '2023.12.2-clip.MOV' = '20231202-clip.MOV'
    'A2023.1.22B_2024.2.29.jpg' = 'A20230122B_20240229.jpg'
    'PHOTO_2023.12.02.ORIGINAL.jpg' = 'PHOTO_20231202.ORIGINAL.jpg'
    '2005.1.1.jpg' = '20050101.jpg'
    '2004.12.31_2023.2.29_2024_02_29.jpg' = '2004.12.31_2023.2.29_20240229.jpg'
    '2023.13.1_2023.4.31.jpg' = '2023.13.1_2023.4.31.jpg'
    '12023.1.2_2023.001.2_2023.1.222.jpg' = '12023.1.2_2023.001.2_2023.1.222.jpg'
    'v1.2.3.notes.2023.1.2' = 'v1.2.3.notes.2023.1.2'
    '2004_12_31_to_2005_01_01.JPG' = '2004_12_31_to_20050101.JPG'
    '0137_1108_014311_02_1010_11_05.md' = '0137_1108_014311_02_1010_11_05.md'
    '20041231.md' = '20041231.md'
    ("2004${chineseYear}12${chineseMonth}_2005${chineseYear}1${chineseMonth}.md") = "2004${chineseYear}12${chineseMonth}_200501.md"
    '2025_07_14.md' = '20250714.md'
    'A_2025_07_14_B.md' = 'A_20250714_B.md'
    'A2025_07_14_B.MD' = 'A20250714_B.MD'
    'A_2025_0714_C.md' = 'A_20250714_C.md'
    'A_202507_14_D.md' = 'A_20250714_D.md'
    'A2024_02_29_to_202503_01.md' = 'A20240229_to_20250301.md'
    'Batch2025_2026_07_14.md' = 'Batch2025_20260714.md'
    '25-0714.A_2025_07_14.md' = '20250714.A_20250714.md'
    'A_2025_02_29.md' = 'A_2025_02_29.md'
    'A_12025_07_14.md' = 'A_12025_07_14.md'
    'A_2025_07_140.md' = 'A_2025_07_140.md'
    'A.2025_07_14' = 'A.2025_07_14'
    ("A2025${chineseYear}7${chineseMonth}B2024${chineseYear}12${chineseMonth}C.md") = 'A202507B202412C.md'
    ("2025${chineseYear}13${chineseMonth}_topic.md") = "2025${chineseYear}13${chineseMonth}_topic.md"
    ("2025${chineseYear}0${chineseMonth}_topic.md") = "2025${chineseYear}0${chineseMonth}_topic.md"
  }
  foreach ($name in $calendarCases.Keys) { [IO.File]::WriteAllText((Join-Path $calendar.FullName $name), $name) }
  $changes = @($calendarCases.Keys | Where-Object { $_ -cne $calendarCases[$_] })
  Assert-RenamePreview -Arguments @($scriptPath, '-Path', $calendar.FullName) `
    -OriginalNames $changes -FinalNames @($changes | ForEach-Object { $calendarCases[$_] })
  foreach ($name in $changes) { Assert-DirectoryHasName $calendar.FullName $name }
  $calendarWarnings = & $scriptPath -Path $calendar.FullName 3>&1
  foreach ($invalid in '2004.12.31','2023.2.29','2023.13.1','2023.4.31','20260230') {
    if (!"$calendarWarnings".Contains("Invalid date '$invalid'")) { throw "Missing warning for $invalid" }
  }
  $invalidThirteen = "2025${chineseYear}13${chineseMonth}"
  $invalidZero = "2025${chineseYear}0${chineseMonth}"
  if ("$calendarWarnings" -notlike "*Invalid date '20041231'*2005-01-01*" -or
      "$calendarWarnings" -notlike "*Invalid Chinese year/month '2004*" -or
      "$calendarWarnings" -notlike '*Invalid date*2025_02_29*' -or
      "$calendarWarnings" -notlike "*Invalid Chinese year/month*$invalidThirteen*" -or
      "$calendarWarnings" -notlike "*Invalid Chinese year/month*$invalidZero*") { throw 'Missing invalid calendar or Chinese month warning' }
  foreach ($name in $calendarCases.Keys) {
    if ([IO.File]::ReadAllText((Join-Path $calendar.FullName $calendarCases[$name])) -cne $name) { throw "Wrong result for $name" }
  }
  Assert-NoDateRename @{ Path = $calendar.FullName } 'file'
  $boundary = Join-Path $testRoot 'boundary'
  $null = [IO.Directory]::CreateDirectory((Join-Path $boundary '2004_12_31'))
  $null = [IO.Directory]::CreateDirectory((Join-Path $boundary '2005_01_01'))
  [IO.File]::WriteAllText((Join-Path $boundary '04-1231.txt'), 'old')
  [IO.File]::WriteAllText((Join-Path $boundary '05_0101.txt'), 'boundary')
  $null = [IO.Directory]::CreateDirectory((Join-Path $boundary 'archive-05_0101'))
  $params = @{Path=$boundary; TargetType='All'; Century=1900}
  $log = (& $scriptPath @params -WhatIf 6>&1 3>&1) -join ' '
  if ($log -notmatch 'Would rename 1 item' -or $log -notmatch "Invalid date '19050101' in 'archive-05_0101'") { throw $log }
  Assert-DirectoryHasName $boundary '2005_01_01'
  & $scriptPath @params
  Assert-DirectoryHasName $boundary '20050101'
  Assert-DirectoryHasName $boundary '2004_12_31'
  Assert-DirectoryHasName $boundary '04-1231.txt'
  $warnings = & $scriptPath -Path $boundary -Century ([int]::MaxValue) 3>&1
  if ("$warnings" -notmatch 'Invalid date.*04-1231') { throw "Missing expanded year warning: $warnings" }
  Assert-DirectoryHasName $boundary '04-1231.txt'
  & $scriptPath -Path $boundary -Century 2000
  Assert-DirectoryHasName $boundary '20050101.txt'
  Assert-DirectoryHasName $boundary '04-1231.txt'
  Assert-DirectoryHasName $boundary 'archive-05_0101'
  & $scriptPath -Path $boundary -TargetType Directory -Century 2100
  Assert-DirectoryHasName $boundary 'archive-21050101'
  Assert-NoDateRename @{ Path = $boundary; TargetType = 'Directory'; Century = 2100 } 'directory'

  $chineseCases = [ordered]@{
    ("2025${chineseYear}07${chineseMonth}_topic") = '202507_topic'
    ("2025${chineseYear}7${chineseMonth}_topic") = '202507_topic'
    ("2025${chineseYear}7${chineseMonth}Topic") = '202507Topic'
    ("2025${chineseYear}07${chineseMonth}") = '202507'
    ("2025${chineseYear}7${chineseMonth}") = '202507'
  }
  foreach ($name in $chineseCases.Keys) {
    $chineseCase = [IO.Directory]::CreateDirectory((Join-Path $testRoot ("chinese-" + [guid]::NewGuid().ToString('N'))))
    [IO.File]::WriteAllText((Join-Path $chineseCase.FullName $name), $name)
    & $scriptPath -Path $chineseCase.FullName
    Assert-DirectoryHasName $chineseCase.FullName $chineseCases[$name]
  }
  $null = [IO.Directory]::CreateDirectory((Join-Path $calendar.FullName 'A_2025_0714_B'))
  & $scriptPath -Path $calendar.FullName -TargetType Directory
  Assert-DirectoryHasName $calendar.FullName 'A_20250714_B'
  $chineseDirName = "2025${chineseYear}7${chineseMonth}_directory"
  $invalidChineseDirName = "2025${chineseYear}13${chineseMonth}_directory"
  $chineseDir = [IO.Directory]::CreateDirectory((Join-Path $calendar.FullName $chineseDirName))
  $invalidChineseDir = [IO.Directory]::CreateDirectory((Join-Path $calendar.FullName $invalidChineseDirName))
  & $scriptPath -Path $calendar.FullName -TargetType Directory
  Assert-DirectoryHasName $calendar.FullName '202507_directory'
  Assert-DirectoryHasName $calendar.FullName $invalidChineseDirName

  $dotted = Join-Path $testRoot 'dotted'
  $topic = "$([char]0x5A5A)$([char]0x793C)"
  $album = [IO.Directory]::CreateDirectory((Join-Path $dotted "2023.12.2_$topic"))
  $photo = Join-Path $album.FullName 'party.2023.1.2.JPG'
  [IO.File]::WriteAllText($photo, 'original bytes')
  [IO.File]::WriteAllText((Join-Path $album.FullName '2023.1.2.txt'), 'notes')
  $hash = (Get-FileHash -LiteralPath $photo -Algorithm SHA256).Hash
  $size = (Get-Item -LiteralPath $photo).Length
  $options = @{Path=$dotted; TargetType='All'; Recurse=$true; FileType='Image'}
  $preview = @(& $scriptPath @options -WhatIf 6>&1 | ForEach-Object { "$_" })
  Assert-DirectoryHasName $album.FullName 'party.2023.1.2.JPG'
  $applied = @(& $scriptPath @options 6>&1 | ForEach-Object { "$_" })
  $plan = @($preview -clike '[[]PREVIEW[]]*' | ForEach-Object { $_.Substring(10) })
  $actual = @($applied -clike '[[]RENAMED[]]*' | ForEach-Object { $_.Substring(10) })
  if ($plan.Count -ne 2 -or ($plan -join '|') -cne ($actual -join '|')) { throw "Unexpected dotted plan: $preview / $applied" }
  $finalAlbum = Join-Path $dotted "20231202_$topic"
  Assert-DirectoryHasName $finalAlbum '2023.1.2.txt'
  Assert-DirectoryHasName $finalAlbum 'party.20230102.JPG'
  $finalPhoto = Join-Path $finalAlbum 'party.20230102.JPG'
  if ((Get-Item -LiteralPath $finalPhoto).Length -ne $size -or
      (Get-FileHash -LiteralPath $finalPhoto -Algorithm SHA256).Hash -cne $hash) { throw 'Dotted rename changed file contents.' }
  Assert-NoDateRename $options 'item'

  $dots = Join-Path $testRoot 'dotted-collision'
  foreach ($dir in '2023.1.2','2023.01.02') { $null = [IO.Directory]::CreateDirectory((Join-Path $dots $dir)) }
  Assert-Collision @('-Path', $dots, '-TargetType', 'Directory')
  foreach ($dir in '2023.1.2','2023.01.02') { Assert-DirectoryHasName $dots $dir }
  & $scriptPath -Path $dots -TargetType Directory -OnCollision SuffixByNumber
  foreach ($dir in '20230102','20230102_2') { Assert-DirectoryHasName $dots $dir }

  $mixed = Join-Path $testRoot 'mixed'
  $nested = [IO.Directory]::CreateDirectory((Join-Path $mixed '25-0101/25_0102'))
  [IO.File]::WriteAllText((Join-Path $nested.FullName 'A_1609459200000.JPG'), 'photo')
  [IO.File]::WriteAllText((Join-Path $nested.FullName '25_0103.txt'), 'notes')
  $protected = [IO.Directory]::CreateDirectory((Join-Path $mixed '25-0104/node_modules'))
  [IO.File]::WriteAllText((Join-Path $protected.FullName '25_0105.jpg'), 'protected')
  $preview = @($scriptPath, '-Path', $mixed, '-TargetType', 'All', '-FileType', 'Image', '-ConvertUnixMilliseconds')
  Assert-RenamePreview -Arguments $preview -OriginalNames '25-0101' -FinalNames '20250101' -TargetType item
  Assert-RenamePreview -Arguments ($preview + '-Recurse') -TargetType item `
    -OriginalNames @('25-0101', '25_0102', 'A_1609459200000.JPG') `
    -FinalNames @('20250101', '20250102', 'A_20210101_000000.JPG')
  Assert-DirectoryHasName $nested.FullName 'A_1609459200000.JPG'
  & $scriptPath -Path $mixed -TargetType All -FileType Image -Recurse -ConvertUnixMilliseconds
  $renamed = Join-Path $mixed '20250101/20250102'
  Assert-DirectoryHasName $renamed '25_0103.txt'
  Assert-DirectoryHasName $protected.FullName '25_0105.jpg'
  if ([IO.File]::ReadAllText((Join-Path $renamed 'A_20210101_000000.JPG')) -cne 'photo') {
    throw 'Mixed rename changed the file contents.'
  }

  $mixedCollision = Join-Path $testRoot 'mixed-collision'
  $null = [IO.Directory]::CreateDirectory((Join-Path $mixedCollision '25-0101'))
  [IO.File]::WriteAllText((Join-Path $mixedCollision '25_0101'), 'file')
  [IO.File]::WriteAllText((Join-Path $mixedCollision '25_0102.txt'), 'unrelated')
  Assert-Collision @('-Path', $mixedCollision, '-TargetType', 'All')
  foreach ($name in '25-0101', '25_0101', '25_0102.txt') { Assert-DirectoryHasName $mixedCollision $name }

  $timestamps = New-Item -ItemType Directory -Path (Join-Path $testRoot 'timestamps')
  $timestampCases = [ordered]@{
    'A_1796630061100_B.md' = 'A_20261207_075421_B.md'
    'A1796630061999_B.md' = 'A20261207_075421_B.md'
    'A_11796630061100.md' = 'A_11796630061100.md'
    'A_1796630061.md' = 'A_1796630061.md'
    'A.1796630061100' = 'A.1796630061100'
  }
  $midnight = [DateTimeOffset]::new(2026, 12, 8, 0, 0, 0, [TimeSpan]::Zero)
  $minimum = [DateTimeOffset]::new(2005, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
  $tooEarly = "Early_$($minimum.AddMilliseconds(-1).ToUnixTimeMilliseconds()).md"
  $timestampCases[$tooEarly] = $tooEarly
  $timestampCases["First_$($minimum.ToUnixTimeMilliseconds()).md"] = 'First_20050101_000000.md'
  $timestampCases["Last_$($midnight.AddMilliseconds(-1).ToUnixTimeMilliseconds()).md"] = 'Last_20261207_235959.md'
  foreach ($candidate in $midnight, $midnight.AddHours(1), $midnight.AddDays(1)) {
    $name = "Skip_$($candidate.ToUnixTimeMilliseconds()).md"
    $timestampCases[$name] = $name
  }
  foreach ($name in $timestampCases.Keys) { [IO.File]::WriteAllText((Join-Path $timestamps.FullName $name), $name) }
  & $scriptPath -Path $timestamps.FullName
  foreach ($name in $timestampCases.Keys) { Assert-DirectoryHasName $timestamps.FullName $name }
  $unixWithCounter = 'unix_1600000000000_10_0721.JPG'
  [IO.File]::WriteAllText((Join-Path $timestamps.FullName $unixWithCounter), $unixWithCounter)
  $timestampCases[$unixWithCounter] = 'unix_20200913_122640_10_0721.JPG'
  & {
    function Get-Date { $midnight.AddHours(12).UtcDateTime }
    & $scriptPath -Path $timestamps.FullName -ConvertUnixMilliseconds -OnCollision SuffixByNumber -WhatIf
    foreach ($name in $timestampCases.Keys) { Assert-DirectoryHasName $timestamps.FullName $name }
    $timestampWarnings = & $scriptPath -Path $timestamps.FullName -ConvertUnixMilliseconds 3>&1
    if (@($timestampWarnings | Where-Object { "$_" -like '*not before today in UTC*' }).Count -ne 3) {
      throw 'Expected warnings for midnight, earlier today, and a future date'
    }
    if ("$timestampWarnings" -notlike '*predates the supported range*') { throw 'Missing pre-2005 timestamp warning' }
    Assert-NoDateRename @{ Path = $timestamps.FullName; ConvertUnixMilliseconds = $true } 'file'
  }
  foreach ($name in $timestampCases.Keys) {
    if ([IO.File]::ReadAllText((Join-Path $timestamps.FullName $timestampCases[$name])) -cne $name) { throw "Wrong result for $name" }
  }

  $compact = New-Item -ItemType Directory -Path (Join-Path $testRoot 'compact-timestamps')
  $shot = [string][char]0x622A + [char]0x56FE
  $picture = [string][char]0x56FE + [char]0x7247
  $letter = [char]::ConvertFromUtf32(0x20000)
  $compactCases = [ordered]@{
    'IMG20141227204205_01.JPG' = 'IMG_20141227_204205_01.JPG'
    'compact_20260721201405_10_0721.JPG' = 'compact_20260721_201405_10_0721.JPG'
    'photo_20141227_204205_01_2024.2.29.jpg' = 'photo_20141227_204205_01_20240229.jpg'
    '120141227_204205_01.md' = '120141227_20420501.md'
    "${digit}20141227204205.jpg" = "${digit}20141227204205.jpg"
    "20141227204205123${digit}.jpg" = "20141227204205123${digit}.jpg"
    "${letter}20141227204205${letter}.jpg" = "${letter}_20141227_204205_${letter}.jpg"
    "QQ_$($shot)_20141010084845.png" = "QQ_$($shot)_20141010_084845.png"
    "QQ_$($picture)_20141227204205AbC.jpg" = "QQ_$($picture)_20141227_204205_AbC.jpg"
    "QQ_$($shot)_20141010084845123.png" = "QQ_$($shot)_20141010_084845_123.png"
    'IMG20141227204205-x.jpg' = 'IMG_20141227_204205-x.jpg'
    "A$($picture)20141227204205123$($picture).md" = "A$($picture)_20141227_204205_123_$($picture).md"
    'A_201412272042051.md' = 'A_201412272042051.md'
    'A_2014122720420512.md' = 'A_2014122720420512.md'
    'A_201412272042051234.md' = 'A_201412272042051234.md'
    'A_11796630061100.md' = 'A_11796630061100.md'
    'A_20041231235959.md' = 'A_20041231235959.md'
    'A_20140230120000.md' = 'A_20140230120000.md'
    'A_20390231000000.md' = 'A_20390231000000.md'
    'A_20400231000000.md' = 'A_20400231000000.md'
  }
  foreach ($name in $compactCases.Keys) { [IO.File]::WriteAllText((Join-Path $compact.FullName $name), $name) }
  $compactWarnings = @(& $scriptPath -Path $compact.FullName 3>&1 | Where-Object { "$_" -like '*Invalid timestamp*' })
  if ($compactWarnings.Count -ne 2 -or "$compactWarnings" -notlike '*20140230120000*' -or "$compactWarnings" -notlike '*20390231000000*') {
    throw "Expected invalid compact timestamp warnings for 2014 and 2039 only: $compactWarnings"
  }
  foreach ($name in $compactCases.Keys) {
    if ([IO.File]::ReadAllText((Join-Path $compact.FullName $compactCases[$name])) -cne $name) { throw "Wrong result for $name" }
  }
  Assert-NoDateRename @{ Path = $compact.FullName } 'file'

  $timestampCollision = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'timestamp-collision'))
  $sameSecond = 'A_1600000000000.md', 'A_1600000000999.md'
  foreach ($name in $sameSecond) { [IO.File]::WriteAllText((Join-Path $timestampCollision.FullName $name), $name) }
  Assert-Collision @('-Path', $timestampCollision.FullName, '-ConvertUnixMilliseconds', '-WhatIf')
  Assert-Collision @('-Path', $timestampCollision.FullName, '-ConvertUnixMilliseconds', '-OnCollision', 'Stop')
  foreach ($name in $sameSecond) { Assert-DirectoryHasName $timestampCollision.FullName $name }

  $suffixRoot = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'numeric-suffixes'))
  $sources = @('promphoto_1756398389206.JPG', 'PROMPHOTO_1756398389282.JPG', 'PROMPHOTO_1756398389999.JPG', 'PROMPHOTO_2025_08_28_162629_2.JPG')
  $targets = @('promphoto_20250828_162629.JPG', 'PROMPHOTO_20250828_162629_3.JPG', 'PROMPHOTO_20250828_162629_4.JPG', 'PROMPHOTO_20250828_162629_2.JPG')
  for ($i = $sources.Length - 1; $i -ge 0; $i--) { [IO.File]::WriteAllText((Join-Path $suffixRoot.FullName $sources[$i]), $sources[$i]) }
  $suffixArgs = @($scriptPath, '-Path', $suffixRoot.FullName, '-ConvertUnixMilliseconds', '-OnCollision', 'SuffixByNumber')
  Assert-RenamePreview -Arguments $suffixArgs -OriginalNames $sources -FinalNames $targets
  foreach ($name in $sources) { Assert-DirectoryHasName $suffixRoot.FullName $name }
  & $scriptPath -Path $suffixRoot.FullName -ConvertUnixMilliseconds -OnCollision SuffixByNumber
  for ($i = 0; $i -lt $sources.Length; $i++) {
    Assert-DirectoryHasName $suffixRoot.FullName $targets[$i]
    if ([IO.File]::ReadAllText((Join-Path $suffixRoot.FullName $targets[$i])) -cne $sources[$i]) { throw "Wrong result for $($sources[$i])" }
  }
  Assert-NoDateRename @{Path=$suffixRoot.FullName; ConvertUnixMilliseconds=$true; OnCollision='SuffixByNumber'} 'file'

  $occupied = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'occupied-suffixes'))
  foreach ($name in 'a_1600000000000.md', 'a_1600000000999.md', 'A_20200913_122640.md', 'A_20200913_122640_4.md') {
    [IO.File]::WriteAllText((Join-Path $occupied.FullName $name), $name)
  }
  $null = [IO.Directory]::CreateDirectory((Join-Path $occupied.FullName 'A_20200913_122640_2.md'))
  & $scriptPath -Path $occupied.FullName -ConvertUnixMilliseconds -OnCollision SuffixByNumber
  foreach ($pair in @(@('a_20200913_122640_3.md', 'a_1600000000000.md'), @('a_20200913_122640_5.md', 'a_1600000000999.md'),
      @('A_20200913_122640.md', 'A_20200913_122640.md'), @('A_20200913_122640_4.md', 'A_20200913_122640_4.md'))) {
    if ([IO.File]::ReadAllText((Join-Path $occupied.FullName $pair[0])) -cne $pair[1]) { throw "Occupied-target case lost $($pair[1])" }
  }
  if (!(Test-Path -LiteralPath (Join-Path $occupied.FullName 'A_20200913_122640_2.md') -PathType Container)) { throw 'Occupied suffix directory changed.' }

  $suffixDates = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'suffix-dates'))
  $suffixDateSource = 'gee-26-0721-202607.md'
  [IO.File]::WriteAllText((Join-Path $suffixDates.FullName $suffixDateSource), 'source')
  [IO.File]::WriteAllText((Join-Path $suffixDates.FullName 'gee-20260721-202607.md'), 'occupied')
  foreach ($number in 2..9) {
    [IO.File]::WriteAllText((Join-Path $suffixDates.FullName "gee-20260721-202607_$number.md"), 'occupied')
  }
  $suffixDateTarget = 'gee-20260721-202607_32.md'
  Assert-RenamePreview -Arguments @($scriptPath, '-Path', $suffixDates.FullName, '-OnCollision', 'SuffixByNumber') `
    -OriginalNames $suffixDateSource -FinalNames $suffixDateTarget
  & $scriptPath -Path $suffixDates.FullName -OnCollision SuffixByNumber
  if ([IO.File]::ReadAllText((Join-Path $suffixDates.FullName $suffixDateTarget)) -cne 'source') {
    throw 'Date collision suffix did not preserve the source contents.'
  }
  Assert-NoDateRename @{ Path = $suffixDates.FullName; OnCollision = 'SuffixByNumber' } 'file'

  $recursive = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'recursive-suffixes'))
  $early = [IO.Directory]::CreateDirectory((Join-Path $recursive.FullName 'Album_1756398389206.v1'))
  $late = [IO.Directory]::CreateDirectory((Join-Path $recursive.FullName 'Album_1756398389282.v1'))
  $protected = [IO.Directory]::CreateDirectory((Join-Path $late.FullName 'node_modules'))
  [IO.File]::WriteAllText((Join-Path $protected.FullName '25-0102.txt'), 'protected')
  # A protected descendant keeps its parent out of the collision group entirely.
  $latest = [IO.Directory]::CreateDirectory((Join-Path $recursive.FullName 'Album_1756398389999.v1'))
  [IO.File]::WriteAllText((Join-Path $early.FullName '25-0101.txt'), 'ordinal first')
  [IO.File]::WriteAllText((Join-Path $early.FullName '25_0101.txt'), 'ordinal second')
  [IO.File]::WriteAllText((Join-Path $latest.FullName '.gitkeep'), 'keep')
  [IO.File]::WriteAllText((Join-Path $latest.FullName '26-0103.txt'), 'latest')
  $recursiveArgs = @($scriptPath, '-Path', $recursive.FullName, '-TargetType', 'All', '-Recurse', '-ConvertUnixMilliseconds', '-OnCollision', 'SuffixByNumber')
  Assert-RenamePreview -Arguments $recursiveArgs -TargetType item `
    -OriginalNames @('Album_1756398389206.v1', 'Album_1756398389999.v1', '25-0101.txt', '25_0101.txt', '26-0103.txt') `
    -FinalNames @('Album_20250828_162629.v1', 'Album_20250828_162629.v1_2', '20250101.txt', '20250101_2.txt', '20260103.txt')
  Assert-DirectoryHasName $early.FullName '25_0101.txt'
  & $scriptPath -Path $recursive.FullName -TargetType All -Recurse -ConvertUnixMilliseconds -OnCollision SuffixByNumber
  $firstAlbum = Join-Path $recursive.FullName 'Album_20250828_162629.v1'
  $secondAlbum = Join-Path $recursive.FullName 'Album_20250828_162629.v1_2'
  if ([IO.File]::ReadAllText((Join-Path $firstAlbum '20250101.txt')) -cne 'ordinal first' -or
      [IO.File]::ReadAllText((Join-Path $firstAlbum '20250101_2.txt')) -cne 'ordinal second' -or
      [IO.File]::ReadAllText((Join-Path $secondAlbum '20260103.txt')) -cne 'latest' -or
      [IO.File]::ReadAllText((Join-Path $secondAlbum '.gitkeep')) -cne 'keep' -or
      [IO.File]::ReadAllText((Join-Path $protected.FullName '25-0102.txt')) -cne 'protected') { throw 'Recursive suffixing changed or misplaced an item.' }
  Assert-NoDateRename @{Path=$recursive.FullName; TargetType='All'; Recurse=$true; ConvertUnixMilliseconds=$true; OnCollision='SuffixByNumber'} 'item'

  $original = "25-0101.md", "25-0102.md"
  $final = "20250101.md", "20250102.md"
  foreach ($scenario in "confirm", "finalize", "restore") {
    $fixture = New-Item -ItemType Directory -Path (Join-Path $testRoot $scenario)
    foreach ($name in $original) { New-Item -ItemType File -Path (Join-Path $fixture.FullName $name) | Out-Null }
    if ($scenario -eq "confirm") {
      Assert-RenamePreview -Arguments @($scriptPath, "-Path", $fixture.FullName) -OriginalNames $original -FinalNames $final
      Assert-RenameConfirmation -Arguments @($scriptPath, "-Path", $fixture.FullName) `
        -Directory $fixture.FullName -ExpectedNames @($original[0], $final[1])
    } else {
      & {
        . (Join-Path (Split-Path -Parent $PSScriptRoot) 'lib/rename-helpers.ps1')
        $nativeMove = ${function:Move-FileExclusively}
        $finalPath = Join-Path $fixture.FullName $final[1]
        function Move-FileExclusively($Source, $Destination) {
          if ($Destination -ceq $finalPath) {
            # Arrive after the destination precheck to exercise the native no-replace guarantee.
            [IO.File]::WriteAllText($Destination, 'late destination')
            if ($scenario -eq 'restore') { [IO.File]::WriteAllText((Join-Path $fixture.FullName $original[1]), 'late original') }
          }
          & $nativeMove $Source $Destination
        }
        $entries = for ($i = 0; $i -lt $original.Length; $i++) {
          [pscustomobject]@{
            Item = Get-Item -LiteralPath (Join-Path $fixture.FullName $original[$i]); ParentPath = $fixture.FullName
            NewName = $final[$i]; TargetPath = Join-Path $fixture.FullName $final[$i]; TempPath = $null; DisplayChange = $final[$i]
          }
        }
        Assert-ExclusionError { Invoke-ApprovedRenamePlan $entries '__tmp_dateformat_' -NoOverwrite } "*Rename failed:*$($final[1])*"
        if ([IO.File]::ReadAllText($finalPath) -cne 'late destination') { throw 'Overwrote a late destination.' }
        Assert-DirectoryHasName $fixture.FullName $final[0]
        Assert-DirectoryHasName $fixture.FullName $original[1]
        if ($scenario -eq 'restore') {
          if (!$entries[1].TempPath -or ![IO.File]::Exists($entries[1].TempPath) -or
              [IO.File]::ReadAllText((Join-Path $fixture.FullName $original[1])) -cne 'late original') { throw 'Rollback overwrote a late original or lost the staged file.' }
        } elseif ($entries[1].TempPath -and [IO.File]::Exists($entries[1].TempPath)) { throw 'Rollback left a staged file.' }
      }
    }
  }
  & {
    . (Join-Path (Split-Path -Parent $PSScriptRoot) 'lib/rename-helpers.ps1')
    $from = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'exclusive-source'))
    $to = [IO.Directory]::CreateDirectory((Join-Path $testRoot 'exclusive-destination'))
    [IO.File]::WriteAllText((Join-Path $from.FullName 'marker'), 'source')
    # The underlying operation must refuse even an empty destination directory.
    $rejected = $false
    try { Move-FileExclusively $from.FullName $to.FullName }
    catch [System.Management.Automation.MethodInvocationException] { $rejected = $true }
    if (!$rejected -or ![IO.File]::Exists((Join-Path $from.FullName 'marker')) -or
        @(Get-ChildItem -LiteralPath $to.FullName -Force).Count) { throw 'Exclusive rename replaced or changed an occupied directory.' }
  }
  Write-Host "All regression checks passed." -ForegroundColor Green
} finally {
  if (Test-Path -LiteralPath $testRoot) {
    Remove-Item -LiteralPath $testRoot -Recurse -Force
  }
}
