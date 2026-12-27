# pwsh -NoProfile -File scripts/powershell/test/test-batch-pad-numeric-filename-prefixes.ps1
$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'batch-pad-numeric-filename-prefixes.ps1'
$engine = (Get-Process -Id $PID).Path
$root = Join-Path ([System.IO.Path]::GetTempPath()) ('pad-filenames-test-' + [guid]::NewGuid().ToString('N'))

function New-Fixture {
  param([string]$Directory, [string[]]$Names)
  $null = New-Item -ItemType Directory -Path $Directory -Force
  foreach ($name in $Names) {
    [System.IO.File]::WriteAllText((Join-Path $Directory $name), $name)
  }
}

function Assert-Names {
  param([string]$Directory, [string[]]$Expected)
  $actual = @(Get-ChildItem -LiteralPath $Directory -File | ForEach-Object { $_.Name })
  if (@(Compare-Object $actual $Expected -CaseSensitive).Count) {
    throw "Unexpected filenames in ${Directory}: $actual"
  }
}

function Invoke-Padding {
  param([int]$ExpectedStatus, [string[]]$Arguments)
  # Windows PowerShell surfaces native stderr as error records; inspect the process status instead.
  $ErrorActionPreference = 'Continue'
  $output = & $engine -NoProfile -ExecutionPolicy Bypass -File $scriptPath @Arguments 2>&1
  $ErrorActionPreference = 'Stop'
  if ($LASTEXITCODE -ne $ExpectedStatus) {
    throw "Expected status $ExpectedStatus, got ${LASTEXITCODE}: $output"
  }
}

try {
  $normal = Join-Path $root 'normal'
  $names = @('1S_A.mp3', '12S_A.mp3', '123S_A.mp3', '1234S_A.mp3', 'ABS_A.mp3', 'S_A.mp3', '13s_A.mp3', '12_A.mp3', '1.S', '7S_[A].MP3')
  New-Fixture $normal $names
  $child = Join-Path $normal '2S_directory'
  New-Fixture $child @('2S_A.mp3')
  Invoke-Padding 0 @('-Path', $normal, '-Separator', 'S', '-Length', '3', '-WhatIf', '-Recurse')
  Assert-Names $normal $names
  Assert-Names $child @('2S_A.mp3')
  Invoke-Padding 0 @('-Path', $normal, '-Separator', 'S', '-Length', '3')
  Assert-Names $normal @('001S_A.mp3', '012S_A.mp3', '123S_A.mp3', '1234S_A.mp3', 'ABS_A.mp3', 'S_A.mp3', '13s_A.mp3', '12_A.mp3', '1.S', '007S_[A].MP3')
  Assert-Names $child @('2S_A.mp3')
  Invoke-Padding 0 @('-Path', $normal, '-Separator', 'S', '-Length', '3', '-Recurse')
  Assert-Names $child @('002S_A.mp3')
  if ([System.IO.File]::ReadAllText((Join-Path $normal '001S_A.mp3')) -cne '1S_A.mp3') { throw 'File content changed' }
  Invoke-Padding 0 @('-Path', $normal, '-Separator', 'S', '-Length', '3', '-Recurse')

  $media = Join-Path $root 'media'
  $mediaChild = Join-Path $media 'child'
  New-Fixture $media @('1S_track.OGG', '2S_notes.txt', '3S_photo.HEIC')
  New-Fixture $mediaChild @('4S_track.MP3', '5S_clip.MP4')
  $mediaArgs = @('-Path', $media, '-Separator', 'S', '-Length', '3', '-Recurse')
  Invoke-Padding 0 ($mediaArgs + @('-FileType', 'Audio', '-WhatIf'))
  Assert-Names $media @('1S_track.OGG', '2S_notes.txt', '3S_photo.HEIC')
  Assert-Names $mediaChild @('4S_track.MP3', '5S_clip.MP4')
  Invoke-Padding 0 ($mediaArgs + @('-FileType', 'Audio'))
  Assert-Names $media @('001S_track.OGG', '2S_notes.txt', '3S_photo.HEIC')
  Assert-Names $mediaChild @('004S_track.MP3', '5S_clip.MP4')
  Invoke-Padding 0 ($mediaArgs + @('-FileType', 'Image,Video'))
  Assert-Names $media @('001S_track.OGG', '2S_notes.txt', '003S_photo.HEIC')
  Assert-Names $mediaChild @('004S_track.MP3', '005S_clip.MP4')
  Invoke-Padding 0 $mediaArgs
  Assert-Names $media @('001S_track.OGG', '002S_notes.txt', '003S_photo.HEIC')
  Assert-Names $mediaChild @('004S_track.MP3', '005S_clip.MP4')
  Invoke-Padding 1 ($mediaArgs + @('-FileType', 'Unknown'))

  $docs = Join-Path $root 'documents'
  New-Fixture $docs @('1S_note.md', '2S_data.XLSX', '3S_slides.ppt', '4S_deck.pptx', '5S_photo.jpg', '6S_archive.zip')
  $docArgs = @('-Path', $docs, '-Separator', 'S', '-Length', '2')
  Invoke-Padding 0 ($docArgs + @('-FileType', 'document'))
  Assert-Names $docs @('01S_note.md', '02S_data.XLSX', '03S_slides.ppt', '04S_deck.pptx', '5S_photo.jpg', '6S_archive.zip')
  New-Fixture $docs @('7S_sheet.xls')
  Invoke-Padding 0 ($docArgs + @('-FileType', 'Document,Image'))
  Assert-Names $docs @('01S_note.md', '02S_data.XLSX', '03S_slides.ppt', '04S_deck.pptx', '05S_photo.jpg', '6S_archive.zip', '07S_sheet.xls')

  $literal = Join-Path $root 'literal'
  New-Fixture $literal @('01[S]_A.mp3', '2[S]_B')
  Invoke-Padding 0 @('-Path', $literal, '-Separator', '[S]', '-Length', '3', '-PadChar', '9')
  Assert-Names $literal @('901[S]_A.mp3', '992[S]_B')

  $numeric = Join-Path $root 'numeric'
  $nonAscii = ([char]0xFF11).ToString() + 'S_A.mp3'
  $long = '123456789012345678901234567890S_A.mp3'
  New-Fixture $numeric @($nonAscii, $long, '2S_moreS.mp3', '01S_A.mp3')
  Invoke-Padding 0 @('-Path', $numeric, '-Separator', 'S', '-Length', '3')
  Assert-Names $numeric @($nonAscii, $long, '002S_moreS.mp3', '001S_A.mp3')

  $collision = Join-Path $root 'collision'
  New-Fixture $collision @('5S_safe.mp3')
  $nested = Join-Path $collision 'nested'
  New-Fixture $nested @('1S_A.mp3', '01S_A.mp3')
  Invoke-Padding 1 @('-Path', $collision, '-Separator', 'S', '-Length', '3', '-Recurse')
  Assert-Names $collision @('5S_safe.mp3')
  Assert-Names $nested @('1S_A.mp3', '01S_A.mp3')
  Invoke-Padding 1 @('-Path', $collision, '-Separator', 'S', '-Length', '3', '-Recurse', '-WhatIf')

  $existing = Join-Path $root 'existing'
  New-Fixture $existing @('1S_A.mp3', '001S_A.mp3', '2S_B.mp3')
  Invoke-Padding 1 @('-Path', $existing, '-Separator', 'S', '-Length', '3')
  Assert-Names $existing @('1S_A.mp3', '001S_A.mp3', '2S_B.mp3')

  $separate = Join-Path $root 'separate'
  foreach ($name in @('a', 'b')) { New-Fixture (Join-Path $separate $name) @('1S_A.mp3') }
  Invoke-Padding 0 @('-Path', $separate, '-Separator', 'S', '-Length', '3', '-Recurse')
  foreach ($name in @('a', 'b')) { Assert-Names (Join-Path $separate $name) @('001S_A.mp3') }

  $confirm = Join-Path $root 'confirm'
  New-Fixture $confirm @('1S_A.mp3')
  $confirmArgs = @('-NoProfile','-ExecutionPolicy','Bypass','-File',$scriptPath,'-Path',$confirm,'-Separator','S','-Length','3','-Confirm')
  $declined = 'n' | & $engine @confirmArgs
  if ($LASTEXITCODE -ne 0) { throw "Confirmation decline failed: $declined" }
  Assert-Names $confirm @('1S_A.mp3')
  $accepted = 'y' | & $engine @confirmArgs
  if ($LASTEXITCODE -ne 0) { throw "A single affirmative response did not complete the rename: $accepted" }
  Assert-Names $confirm @('001S_A.mp3')
  if ([IO.File]::ReadAllText((Join-Path $confirm '001S_A.mp3')) -cne '1S_A.mp3') { throw 'Confirmed rename changed the contents.' }

  if ($IsLinux) {
    $caseDistinct = Join-Path $root 'case-distinct'
    New-Fixture $caseDistinct @('1S_a.mp3', '1S_A.mp3')
    Invoke-Padding 0 @('-Path', $caseDistinct, '-Separator', 'S', '-Length', '3')
    Assert-Names $caseDistinct @('001S_a.mp3', '001S_A.mp3')
  }

  $empty = Join-Path $root 'empty'
  $null = New-Item -ItemType Directory -Path $empty
  Invoke-Padding 0 @('-Path', $empty, '-Separator', 'S', '-Length', '3')
  Invoke-Padding 1 @('-Path', (Join-Path $root 'missing'), '-Separator', 'S', '-Length', '3')
  Invoke-Padding 1 @('-Path', $empty, '-Separator', 'S', '-Length', '0')
  Invoke-Padding 1 @('-Path', $empty, '-Separator', 'S', '-Length', '3', '-PadChar', '/')
  Write-Host 'All filename padding regression checks passed.'
} finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
