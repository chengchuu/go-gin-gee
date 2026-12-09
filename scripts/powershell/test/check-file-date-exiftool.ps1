# Optional integration check. Copies all inputs before writing test metadata.
param(
  [Parameter(Mandatory)][string]$SamplesPath,
  [Parameter(Mandatory)][string]$Mp4Path,
  [Parameter(Mandatory)][string]$IPhoneHeicPath,
  [Parameter(Mandatory)][ValidatePattern('^[0-9]{8}_[0-9]{6}$')][string]$IPhoneCapturePrefix
)

$ErrorActionPreference = 'Stop'
$exiftool = (Get-Command exiftool -CommandType Application | Select-Object -First 1).Source
$subject = Join-Path (Split-Path -Parent $PSScriptRoot) 'batch-prefix-file-dates.ps1'
$root = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))))
$hashes = @{}

function Get-FixtureHash([string]$Path) {
  $stream = [IO.File]::OpenRead($Path)
  try { (Get-FileHash -InputStream $stream).Hash }
  finally { $stream.Dispose() }
}

function Copy-DateFixture([string]$Source, [string]$Name, [string]$Expected, [string[]]$Tags, [switch]$FilenameDate) {
  $copy = [IO.Path]::Combine($root.FullName, $Name)
  [IO.File]::Copy((Get-Item -LiteralPath $Source).FullName, $copy)
  if ($Tags.Count) {
    & $exiftool -overwrite_original @Tags $copy | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Could not prepare '$copy'." }
  }
  $label = if ($FilenameDate) { 'NAM' } else { 'MET' }
  $labeled = $Expected -creplace '^([0-9]{8}(?:_[0-9]{6})?)_', "`$1_${label}_"
  $hashes[$labeled] = Get-FixtureHash $copy
}

try {
  $jpeg = Join-Path $SamplesPath 'ExifTool.jpg'
  $tiff = Join-Path $SamplesPath 'ExifTool.tif'
  $mov = Join-Path $SamplesPath 'QuickTime.mov'
  $fallback = '-EXIF:DateTimeOriginal=', '-IPTC:DateCreated=2026:08:01', '-IPTC:TimeCreated=01:02:03+09:00'
  $missing = '-EXIF:DateTimeOriginal=', '-IPTC:DateCreated=', '-IPTC:TimeCreated=', '-XMP-photoshop:DateCreated='
  Copy-DateFixture $jpeg 'jpeg_20250101.JPG' '20260801_010203_jpeg.JPG' @('-EXIF:DateTimeOriginal=2026:08:01 01:02:03', '-IPTC:DateCreated=2025:07:01')
  Copy-DateFixture $jpeg 'iptc_20260802.jpg' '20260801_010203_iptc.jpg' $fallback
  Copy-DateFixture $tiff 'tiff_20250101.tif' '20260801_010203_tiff.tif' @('-EXIF:DateTimeOriginal=2026:08:01 01:02:03')
  Copy-DateFixture $tiff 'tiff-missing_20260802.TIFF' '20260802_tiff-missing.TIFF' $missing -FilenameDate
  Copy-DateFixture $jpeg 'jpeg-missing_20260802.jpg' '20260802_jpeg-missing.jpg' $missing -FilenameDate
  Copy-DateFixture $IPhoneHeicPath 'iphone_20000101.HEIC' "${IPhoneCapturePrefix}_iphone.HEIC"
  Copy-DateFixture (Join-Path $SamplesPath 'QuickTime.heic') 'heic-missing_20260802.heic' '20260802_heic-missing.heic' -FilenameDate

  $both = '-Keys:CreationDate=2026:08:01 01:02:03+09:00', '-QuickTime:CreateDate=2026:07:01 01:02:03'
  $only = '-Keys:CreationDate=', '-QuickTime:CreateDate=2026:08:01 01:02:03'
  $epoch = '-Keys:CreationDate=', '-QuickTime:CreateDate=1904:01:01 00:00:00'
  Copy-DateFixture $mov 'mov-both_20250101.mov' '20260801_010203_mov-both.mov' $both
  Copy-DateFixture $mov 'mov-only_20250101.mov' '20260801_010203_mov-only.mov' $only
  Copy-DateFixture $mov 'mov-epoch_20250101.mov' '20250101_mov-epoch.mov' $epoch -FilenameDate
  Copy-DateFixture $Mp4Path 'mp4-both_20250101.mp4' '20260801_010203_mp4-both.mp4' $both
  Copy-DateFixture $Mp4Path 'mp4-only_20250101.mp4' '20260801_010203_mp4-only.mp4' $only
  Copy-DateFixture $Mp4Path 'mp4-epoch_20250101.mp4' '20250101_mp4-epoch.mp4' $epoch -FilenameDate
  Copy-DateFixture (Join-Path $SamplesPath 'QuickTime.m4a') 'audio_20250101.m4a' '20260801_010203_audio.m4a' @('-QuickTime:CreateDate=2026:08:01 01:02:03')
  Copy-DateFixture (Join-Path $SamplesPath 'MP3.mp3') 'year_20250101.mp3' '20250101_year.mp3' -FilenameDate
  $unicode = 'caf' + [char]0x00E9
  Copy-DateFixture (Join-Path $root.FullName 'jpeg-missing_20260802.jpg') "${unicode}_20260802.jpg" "20260802_${unicode}.jpg" -FilenameDate
  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    Copy-DateFixture (Join-Path $root.FullName 'jpeg-missing_20260802.jpg') "raw\line`nbreak_20260802.jpg" "20260802_raw\line`nbreak.jpg" -FilenameDate
  }

  # A corrupt image is not read in Video mode, but aborts the unfiltered batch.
  $corrupt = Join-Path $root.FullName 'bad_20260802.jpg'
  [IO.File]::WriteAllBytes($corrupt, [byte[]](255, 216, 255))
  & $subject -Path $root.FullName -FileType Video -WhatIf
  $failed = $false
  try { & $subject -Path $root.FullName }
  catch {
    if ($_.Exception.Message -notlike '*ExifTool metadata read failed*') { throw }
    $failed = $true
  }
  if (!$failed -or !(Test-Path -LiteralPath (Join-Path $root.FullName 'jpeg_20250101.JPG')) -or
      (Test-Path -LiteralPath (Join-Path $root.FullName '20260801_010203_mov-both.mov'))) {
    throw 'The failed reader did not stop the entire batch before mutation.'
  }
  [IO.File]::Delete($corrupt)

  & $subject -Path $root.FullName -DateSourceLabel
  & $subject -Path $root.FullName -DateSourceLabel -MetadataSource Filename
  $items = @(Get-ChildItem -LiteralPath $root.FullName -Force)
  if ($items.Count -ne $hashes.Count) { throw 'Unexpected number of files after rename.' }
  foreach ($item in $items) {
    if ($hashes.Keys -cnotcontains $item.Name -or (Get-FixtureHash $item.FullName) -cne $hashes[$item.Name]) {
      throw "Unexpected name or changed bytes: '$($item.Name)'."
    }
  }
  Write-Host "ExifTool integration passed: $($items.Count) labeled files, including the supplied HEIC capture fixture. All file hashes preserved."
} finally { $root.Delete($true) }
