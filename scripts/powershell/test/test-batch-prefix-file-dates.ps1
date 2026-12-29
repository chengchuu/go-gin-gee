$ErrorActionPreference = 'Stop'
$base = Split-Path -Parent $PSScriptRoot
$subject = Join-Path $base 'batch-prefix-file-dates.ps1'
. (Join-Path $base 'lib/file-date-names.ps1')
. (Join-Path $base 'lib/file-date-metadata.ps1')
. (Join-Path $base 'lib/rename-helpers.ps1')
. (Join-Path $PSScriptRoot 'rename-test-helpers.ps1')
$root = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))))
$win = [IO.Path]::DirectorySeparatorChar -eq '\'

function Assert-Equal($Actual, $Expected) {
  if (![string]::Equals([string]$Actual, [string]$Expected, [StringComparison]::Ordinal)) {
    throw "Expected [$Expected], got [$Actual]."
  }
}

function New-Case([string]$Name, $Files) {
  $directory = [IO.Directory]::CreateDirectory((Join-Path $root.FullName $Name)).FullName
  foreach ($pair in $Files.GetEnumerator()) {
    $file = Join-Path $directory $pair.Key
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
    [IO.File]::WriteAllText($file, $pair.Value)
  }
  return $directory
}

function Assert-DirectoryHasName([string]$Path, [string]$Name) {
  $found = Get-ChildItem -LiteralPath $Path -Force | Where-Object { [string]::Equals($_.Name, $Name, [StringComparison]::Ordinal) }
  if (!$found) { throw "Expected '$Name' in '$Path'." }
}

function Assert-Contents([string]$Directory, $Files) {
  foreach ($pair in $Files.GetEnumerator()) {
    $file = Join-Path $Directory $pair.Key
    Assert-DirectoryHasName ([IO.Path]::GetDirectoryName($file)) ([IO.Path]::GetFileName($file))
    Assert-Equal ([IO.File]::ReadAllText($file)) $pair.Value
  }
  Assert-Equal @(Get-ChildItem -LiteralPath $Directory -Recurse -Force -File).Count $Files.Count
}

function Assert-Winner([string]$InputName, $Metadata, [string]$Name, [string]$Source) {
  $item = [IO.FileInfo]::new((Join-Path $root.FullName $InputName))
  $result = Get-DatePrefixedName $item $Metadata '_'
  Assert-Equal $result.Name $Name
  Assert-Equal $result.Source $Source
}

function Test-RenameRecovery([string]$Scenario) {
  $folder = New-Case $Scenario @{'a.md'='a'; 'b.md'='b'; 'c.md'='c'}
  $plan = foreach ($item in (Get-ChildItem -LiteralPath $folder | Sort-Object Name)) {
    $name = "new-$($item.Name)"
    [pscustomobject]@{ Item=$item; ParentPath=$folder; NewName=$name; TargetPath=Join-Path $folder $name; TempPath=$null }
  }
  $move = (Get-Command Invoke-RenameStep).ScriptBlock
  function Invoke-RenameStep($Entry, [string]$Source, [string]$Destination, [switch]$NoOverwrite) {
    if ($Scenario -eq 'stage-failure' -and $Source -eq $plan[1].Item.FullName) { throw 'Injected staging failure.' }
    if ($Destination -eq 'new-b.md') {
      [IO.File]::WriteAllText($Entry.TargetPath, 'late destination')
      if ($Scenario -eq 'restore-blocker') { [IO.File]::WriteAllText($Entry.Item.FullName, 'late restore blocker') }
    }
    & $move -Entry $Entry -Source $Source -Destination $Destination -NoOverwrite:$NoOverwrite
  }
  $failure = if ($Scenario -eq 'stage-failure') { '*Injected staging failure*' } else { '*Destination already exists*new-b.md*' }
  $messages = @(Assert-ExclusionError { Invoke-ApprovedRenamePlan -Entries $plan -TemporaryPrefix '__tmp_test_' -NoOverwrite } $failure 3>&1) -join "`n"
  if ($Scenario -eq 'stage-failure') {
    Assert-Contents $folder @{'a.md'='a'; 'b.md'='b'; 'c.md'='c'}
  } elseif ($Scenario -eq 'restore-blocker') {
    if ($messages -notmatch 'Could not restore.*__tmp_test_' -or $messages -notmatch 'b.md') { throw "Missing recovery paths: $messages" }
    $expected = @{'new-a.md'='a'; 'new-b.md'='late destination'; 'b.md'='late restore blocker'; 'c.md'='c'}
    $expected[[IO.Path]::GetFileName($plan[1].TempPath)] = 'b'
    Assert-Contents $folder $expected
  } else {
    Assert-Contents $folder @{'new-a.md'='a'; 'new-b.md'='late destination'; 'b.md'='b'; 'c.md'='c'}
  }
}

try {
  $historical = [pscustomobject]@{SourceFile='trip.jpg'; 'ExifIFD:DateTimeOriginal'='2004:12:31 23:59:59'; 'IPTC:DateCreated'='2005:01:01'}
  $messages = @(Convert-ExifToolFileMetadata $historical 'Image' 3>&1)
  if ("$messages" -notmatch 'EXIF:DateTimeOriginal.*2004.*trip.jpg.*2005-01-01') { throw "Missing date warning: $messages" }
  Assert-Winner 'trip_20230515.jpg' $messages[-1] '20050101_trip.jpg' 'IPTC:DateCreated'
  $historical.'ExifIFD:DateTimeOriginal' = '2005:01:01 00:00:00'
  Assert-Winner 'trip_20230515.jpg' (Convert-ExifToolFileMetadata $historical 'Image') '20050101_000000_trip.jpg' 'EXIF:DateTimeOriginal'
  $oldIptc = [pscustomobject]@{SourceFile='trip.jpg'; 'IPTC:DateCreated'='2004:12:31'; 'IPTC:TimeCreated'='10:00:00'}
  $messages = @(
    Test-RecoverableExifToolWarning 'Malformed APP1 EXIF segment' $oldIptc 3>&1
    Convert-ExifToolFileMetadata $oldIptc 'Image' 3>&1
  )
  Assert-Equal $messages.Count 3
  Assert-Equal $messages[0] $true
  if ("$($messages[1])" -notmatch 'IPTC:DateCreated.*2004.*trip.jpg') { throw "Missing IPTC warning: $messages" }
  Assert-Winner 'trip_20230515.jpg' $messages[-1] '20230515_trip.jpg' 'filename'
  $video = [pscustomobject]@{SourceFile='trip.mov'; 'Keys:CreationDate'='2005:02:29 12:00:00'; 'QuickTime:CreateDate'='2005:01:01 00:00:00'}
  Assert-Winner 'trip_20230515.mov' (Convert-ExifToolFileMetadata $video 'Video') '20050101_000000_trip.mov' 'QuickTime:CreateDate'
  Assert-Winner 'trip_20230515.jpg' (Convert-WindowsShellFileDate ([datetime]'2004-12-31') 'System.Photo.DateTaken' 'trip.jpg') '20230515_trip.jpg' 'filename'
  Assert-Winner 'trip_20230515.jpg' (Convert-WindowsShellFileDate ([datetime]'2005-01-01') 'System.Photo.DateTaken' 'trip.jpg') '20050101_000000_trip.jpg' 'System.Photo.DateTaken'

  $capture = [pscustomobject]@{'ExifIFD:DateTimeOriginal'='2026:08:01 01:02:03.456+09:00'; 'IPTC:DateCreated'='2026:07:01'}
  Assert-Winner 'trip_20260601.jpg' (Convert-ExifToolFileMetadata $capture 'Image') '20260801_010203_trip.jpg' 'EXIF:DateTimeOriginal'
  $capture.'ExifIFD:DateTimeOriginal' = '0000:00:00 00:00:00'
  Assert-Winner 'trip_20260802_20260704_20260803.JPG' (Convert-ExifToolFileMetadata $capture 'Image') '20260701_trip.JPG' 'IPTC:DateCreated'
  Assert-Winner 'trip_20260601.jpg' (Convert-ExifToolFileMetadata $capture 'Image') '20260601_trip.jpg' 'filename'
  $capture.'IPTC:DateCreated' = '2026:07'
  Assert-Winner 'trip_20260802.jpg' (Convert-ExifToolFileMetadata $capture 'Image') '20260802_trip.jpg' 'filename'
  $iptc = [pscustomobject]@{'IPTC:DateCreated'='2026:07:01'; 'IPTC:TimeCreated'='04:05:06+02:00'}
  Assert-Winner 'trip_20260701.jpg' (Convert-ExifToolFileMetadata $iptc 'Image') '20260701_040506_trip.jpg' 'IPTC:DateCreated'
  $quickTime = [pscustomobject]@{'Keys:CreationDate'='2026:08:02 07:20:30-04:00'; 'QuickTime:CreateDate'='2026:08:01 12:00:00'}
  Assert-Winner 'trip_20260601.mp4' (Convert-ExifToolFileMetadata $quickTime 'Video') '20260802_072030_trip.mp4' 'QuickTime:CreationDate'
  Assert-Winner 'trip_20260601.m4a' (Convert-ExifToolFileMetadata $quickTime 'Audio') '20260801_120000_trip.m4a' 'QuickTime:CreateDate'
  $quickTime.'Keys:CreationDate' = '2026:08:02'
  $quickTime.'QuickTime:CreateDate' = '1904:01:01 00:00:00'
  Assert-Winner 'trip_20260601.mov' (Convert-ExifToolFileMetadata $quickTime 'Video') '20260601_trip.mov' 'filename'
  $encoded = Convert-WindowsShellFileDate ([datetime]::new(2026, 8, 1, 1, 2, 3, [DateTimeKind]::Utc).AddMilliseconds(42)) 'System.Media.DateEncoded'
  Assert-Winner 'trip_20260802.mp4' $encoded '20260801_010203_trip.mp4' 'System.Media.DateEncoded'
  Assert-Winner 'trip_20260702.mp4' $encoded '20260702_trip.mp4' 'filename'
  Assert-Winner 'trip_20260802.mp4' (Convert-WindowsShellFileDate '' 'System.Media.DateEncoded') '20260802_trip.mp4' 'filename'

  $decomposed = 'cafe' + [char]0x0301
  $supplementaryLetter = [char]::ConvertFromUtf32(0x10400)
  Assert-Winner "${decomposed}20260802menu.md" $null "20260802_${decomposed}_menu.md" 'filename'
  Assert-Winner "${supplementaryLetter}20260802${supplementaryLetter}.md" $null "20260802_${supplementaryLetter}_${supplementaryLetter}.md" 'filename'
  $arabicDigit = [char]0x0662
  $supplementaryDigit = [char]::ConvertFromUtf32(0x1D7CF)
  Assert-Winner "id_${arabicDigit}20260802.md" $null '' ''
  Assert-Winner "id_20260802${supplementaryDigit}.md" $null '' ''

  $photoPath = Join-Path $root.FullName 'synthetic.jpg'
  $videoPath = Join-Path $root.FullName 'synthetic.mov'
  $records = @(@{SourceFile=$videoPath; 'QuickTime:CreateDate'='2026:08:01 01:02:03'}, @{SourceFile=$photoPath}) |
    ConvertTo-Json -Compress
  $byPath = ConvertFrom-ExifToolFileDates $records @($photoPath, $videoPath)
  Assert-Equal $byPath[$videoPath].'QuickTime:CreateDate' '2026:08:01 01:02:03'
  Assert-Equal $byPath[$photoPath].SourceFile $photoPath
  Assert-ExclusionError { ConvertFrom-ExifToolFileDates '[]' @($photoPath) } '*no metadata result*'
  Assert-ExclusionError { ConvertFrom-ExifToolFileDates $records @($videoPath) } '*unexpected metadata result*'
  $duplicate = ConvertTo-Json -InputObject @(@{SourceFile=$photoPath}, @{SourceFile=$photoPath}) -Compress
  Assert-ExclusionError { ConvertFrom-ExifToolFileDates $duplicate @($photoPath) } '*duplicate metadata results*'
  $quotedPhotoPath = ConvertTo-Json -InputObject $photoPath -Compress
  foreach ($badJson in '{', '[', '[null]', '[{"SourceFile":"relative.jpg"}]', '[{"SourceFile":42}]',
      "[[{`"SourceFile`":$quotedPhotoPath}]]") {
    Assert-ExclusionError { ConvertFrom-ExifToolFileDates $badJson @($photoPath) } '*'
  }
  $warning = ConvertTo-Json -InputObject @(@{SourceFile=$photoPath; 'ExifTool:Warning'='JPEG format error'}) -Compress
  Assert-ExclusionError { ConvertFrom-ExifToolFileDates $warning @($photoPath) } '*metadata read failed*JPEG format error*'
  $duplicateWarning = "[{`"SourceFile`":$quotedPhotoPath,`"ExifTool:Warning`":`"JPEG format error`",`"ExifTool:Warning`":`"Invalid EXIF text encoding for UserComment`"}]"
  Assert-ExclusionError { ConvertFrom-ExifToolFileDates $duplicateWarning @($photoPath) } '*duplicate JSON field*ExifTool:Warning*'
  $caseVariant = ConvertTo-Json -InputObject @(@{SourceFile=$photoPath; 'ExifTool:warning'='JPEG format error'}) -Compress
  Assert-ExclusionError { ConvertFrom-ExifToolFileDates $caseVariant @($photoPath) } '*metadata read failed*JPEG format error*'
  $malformed = ConvertTo-Json -InputObject @(@{SourceFile=$photoPath; 'ExifIFD:DateTimeOriginal'=@('2019:12:15 13:39:21', '2020:01:01 00:00:00')}) -Compress
  Assert-ExclusionError { ConvertFrom-ExifToolFileDates $malformed @($photoPath) } '*Invalid metadata value*DateTimeOriginal*'

  & {
    $makerPath = Join-Path $root.FullName 'A9C3DA14E560B0D.jpg'
    [IO.File]::WriteAllText($makerPath, 'maker')
    $makerWarning = '[minor] Unrecognized MakerNotes'
    $makerRecord = @{
      SourceFile=$makerPath
      'ExifIFD:DateTimeOriginal'='2016:09:10 18:21:18'
      'ExifTool:Warning'=$makerWarning
    }
    $makerJson = ConvertTo-Json -InputObject @($makerRecord) -Compress
    $messages = @(ConvertFrom-ExifToolFileDates $makerJson @($makerPath) 3>&1)
    $makerWarnings = @($messages | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
    Assert-Equal $makerWarnings.Count 1
    if (!$makerWarnings.Message.Contains($makerWarning)) { throw "Missing MakerNotes warning: $makerWarnings" }
    $makerResult = $messages[-1]
    $makerItem = Get-Item -LiteralPath $makerPath
    $makerName = Get-DatePrefixedName $makerItem (Convert-ExifToolFileMetadata $makerResult[$makerPath] 'Image') '_' -DateSourceLabel
    Assert-Equal $makerName.Name '20160910_182118_MET_A9C3DA14E560B0D.jpg'
    Assert-Equal $makerName.Source 'EXIF:DateTimeOriginal'

    $repeated = @{
      SourceFile=$makerPath
      'ExifIFD:DateTimeOriginal'='2016:09:10 18:21:18'
      'ExifTool:Warning'= "$makerWarning [x2]"
    }
    $messages = @(ConvertFrom-ExifToolFileDates (ConvertTo-Json -InputObject @($repeated) -Compress) @($makerPath) 3>&1)
    $repeatedWarnings = @($messages | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
    Assert-Equal $repeatedWarnings.Count 1
    if (!$repeatedWarnings.Message.Contains('[x2]')) { throw "Missing repetition suffix: $repeatedWarnings" }

    $fallbackMakerPath = Join-Path $root.FullName 'maker_20260702.jpg'
    [IO.File]::WriteAllText($fallbackMakerPath, 'fallback')
    $fallbackRecord = @{
      SourceFile=$fallbackMakerPath
      'ExifTool:Warning'=$makerWarning
    }
    $fallbackJson = ConvertTo-Json -InputObject @($fallbackRecord) -Compress
    $fallbackMessages = @(ConvertFrom-ExifToolFileDates $fallbackJson @($fallbackMakerPath) 3>&1)
    $fallbackResult = $fallbackMessages[-1]
    $fallbackItem = Get-Item -LiteralPath $fallbackMakerPath
    $fallbackName = Get-DatePrefixedName $fallbackItem (Convert-ExifToolFileMetadata $fallbackResult[$fallbackMakerPath] 'Image') '_' -DateSourceLabel
    Assert-Equal $fallbackName.Name '20260702_NAM_maker.jpg'
    Assert-Equal $fallbackName.Source 'filename'

    $multipleRecord = @{
      SourceFile=$makerPath
      'ExifIFD:DateTimeOriginal'='2016:09:10 18:21:18'
      'ExifTool:Warning'=$makerWarning
      'ExifTool:Copy1:Warning'='Invalid EXIF text encoding for UserComment'
      'ExifTool:Copy2:Warning'='IPTCDigest is not current. XMP may be out of sync'
    }
    $multipleMessages = @(ConvertFrom-ExifToolFileDates (ConvertTo-Json -InputObject @($multipleRecord) -Compress) @($makerPath) 3>&1)
    Assert-Equal @($multipleMessages | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }).Count 3

    foreach ($combined in @(
      @{ Key='ExifTool:Copy1:Warning'; Value='JPEG format error'; Match='*metadata read failed*JPEG format error*' },
      @{ Key='ExifTool:Copy1:Warning'; Value='[minor] ImageDataValue is not supported'; Match='*metadata read failed*ImageDataValue is not supported*' },
      @{ Key='ExifTool:Error'; Value='File read error'; Match='*metadata read failed*File read error*' }
    )) {
      $mixedRecord = @{
        SourceFile=$makerPath
        'ExifIFD:DateTimeOriginal'='2016:09:10 18:21:18'
        'ExifTool:Warning'= $makerWarning
      }
      $mixedRecord[$combined.Key] = $combined.Value
      Assert-ExclusionError {
        ConvertFrom-ExifToolFileDates (ConvertTo-Json -InputObject @($mixedRecord) -Compress) @($makerPath) 3>$null
      } $combined.Match
    }

  }

  & {
    $unicode = -join ([char[]](0x4E2D, 0x65E5, 0xD55C, 0x00E9))
    $folder = New-Case 'exiftool-diagnostics' @{
      "$unicode [album] (one)'/20230415_0132_8.jpg"='capture'
      "$unicode [album] (one)'/${unicode}_20230416.JPG"='fallback'
    }
    $album = Join-Path $folder "$unicode [album] (one)'"
    $captureFile = Get-Item -LiteralPath (Join-Path $album '20230415_0132_8.jpg')
    $fallbackFile = Get-Item -LiteralPath (Join-Path $album "${unicode}_20230416.JPG")
    $warningText = 'Invalid EXIF text encoding for UserComment'
    $captureRecord = @{
      SourceFile=$captureFile.FullName.Replace([IO.Path]::DirectorySeparatorChar, '/')
      'ExifIFD:DateTimeOriginal'='2019:12:15 13:39:21'
      'ExifTool:Warning'=$warningText
      'ExifTool:Copy1:Warning'="$warningText [x2]"
      'ExifTool:Copy2:Warning'='[minor] Unrecognized MakerNotes [x2]'
      'ExifTool:Copy3:Warning'='Invalid EXIF text encoding for GPSProcessingMethod [x2]'
    }
    $fallbackRecord = @{
      SourceFile=$fallbackFile.FullName
      'ExifTool:Warning'=$warningText
      'ExifTool:Copy1:Warning'='IPTCDigest is not current. XMP may be out of sync'
    }
    $processResult = @{ExitCode=0; ErrorText=''; Json=''}
    function Invoke-ExifToolDateRead($Application, $Paths) {
      Assert-Equal $Paths.Count 2
      Assert-Equal $Paths[0] $captureFile.FullName
      Assert-Equal $Paths[1] $fallbackFile.FullName
      $processResult
    }
    $processResult.Json = ConvertTo-Json -InputObject @($fallbackRecord, $captureRecord) -Compress
    $messages = @(Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>&1)
    $warnings = @($messages | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
    Assert-Equal $warnings.Count 6
    if (@($warnings | Where-Object { $_.Message.Contains($fallbackFile.FullName) }).Count -ne 2 -or
        @($warnings | Where-Object { $_.Message.Contains($captureFile.FullName) }).Count -ne 4 -or
        !($warnings.Message -match 'IPTCDigest is not current') -or
        !($warnings.Message -match 'Unrecognized MakerNotes') -or
        !($warnings.Message -match 'GPSProcessingMethod \[x2\]') -or
        !($warnings.Message -match '\[x2\]')) { throw "Unexpected ExifTool warnings: $warnings" }
    $result = $messages[-1]
    $name = Get-DatePrefixedName $captureFile (Convert-ExifToolFileMetadata $result[$captureFile.FullName] 'Image') '_' -DateSourceLabel
    Assert-Equal $name.Name '20191215_133921_MET_0132_8.jpg'
    Assert-Equal $name.Source 'EXIF:DateTimeOriginal'
    $name = Get-DatePrefixedName $fallbackFile (Convert-ExifToolFileMetadata $result[$fallbackFile.FullName] 'Image') '_' -DateSourceLabel
    Assert-Equal $name.Name "20230416_NAM_${unicode}.JPG"

    $processResult.ExitCode = 1
    $samplePath = [WildcardPattern]::Escape($fallbackFile.FullName)
    Assert-ExclusionError {
      Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile)
    } "*exit 1*6 recoverable JSON warning record(s)*No stderr or fatal JSON diagnostic*not confirmed causes*$samplePath*no failing file was identified*"
    $failedRecord = @{ SourceFile = $fallbackFile.FullName; 'ExifTool:Copy1:Error' = 'File format error' }
    $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $failedRecord) -Compress
    $fatalPath = [WildcardPattern]::Escape($fallbackFile.FullName)
    Assert-ExclusionError {
      Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile)
    } "*exit 1*$fatalPath -- Error: File format error*4 recoverable JSON warning record(s)*"
    $processResult.ErrorText = 'Process diagnostic'
    $processResult.Json = '[{'
    Assert-ExclusionError {
      Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile)
    } '*exit 1*Could not read JSON diagnostics*stderr: Process diagnostic*'
    $processResult.ErrorText = ''
    $processResult.Json = ''
    Assert-ExclusionError {
      Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile)
    } '*exit 1*no stderr or JSON diagnostics*No JSON record for 2 of 2*'
    $processResult.ExitCode = 0
    $processResult.ErrorText = 'FileName encoding must be specified'
    Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) } '*stderr*FileName encoding*'
    $processResult.ErrorText = ''
    $ancestors = '[Minor] Extracted only 1000 photoshop:DocumentAncestors items. Ignore minor errors to extract all'
    $app1 = 'Malformed APP1 EXIF segment'
    foreach ($diagnostic in $ancestors, "$ancestors [x2]", $app1, "$app1 [x2]") {
      $noDate = @{ SourceFile = $fallbackFile.FullName; 'ExifTool:Warning' = $diagnostic }
      $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $noDate) -Compress
      $messages = @(Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>&1)
      $warnings = @($messages | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
      Assert-Equal @($warnings | Where-Object { $_.Message.EndsWith($diagnostic, [StringComparison]::Ordinal) }).Count 1
      $name = Get-DatePrefixedName $fallbackFile (Convert-ExifToolFileMetadata $messages[-1][$fallbackFile.FullName] 'Image') '_' -DateSourceLabel
      Assert-Equal $name.Name "20230416_NAM_${unicode}.JPG"
      Assert-Equal $name.Source 'filename'
    }
    $processResult.ExitCode = 1
    Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) } '*exit 1*5 recoverable JSON warning record(s)*'
    $processResult.ExitCode = 0
    $noDate['ExifTool:Error'] = 'File format error'
    $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $noDate) -Compress
    Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>$null } '*metadata read failed*File format error*'
    $noDate.Remove('ExifTool:Error')
    foreach ($tag in 'IPTC:DateCreated', 'XMP-photoshop:DateCreated', 'ExifIFD:Copy1:DateTimeOriginal') {
      $noDate[$tag] = '2019:12:15 13:39:21'
      $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $noDate) -Compress
      Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>$null } '*metadata read failed*Malformed APP1 EXIF segment*'
      $noDate.Remove($tag)
    }
    $noDate['ExifIFD:Copy1:DateTimeOriginal'] = '0000:00:00 00:00:00'
    $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $noDate) -Compress
    $messages = @(Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>&1)
    $name = Get-DatePrefixedName $fallbackFile (Convert-ExifToolFileMetadata $messages[-1][$fallbackFile.FullName] 'Image') '_' -DateSourceLabel
    Assert-Equal $name.Source 'filename'
    foreach ($diagnostic in @(
      @{Key='ExifTool:Copy2:Warning'; Value="$warningText and another problem"}
      @{Key='ExifTool:Copy2:Warning'; Value='Invalid EXIF text encoding for GPSAreaInformation'}
      @{Key='ExifTool:Copy2:Warning'; Value='Malformed APP1 EXIF segment'}
      @{Key='ExifTool:Copy2:Warning'; Value='[minor] Improper EXIF header'}
      @{Key='ExifTool:Copy2:Warning'; Value='[minor] Trailer data after PNG IEND chunk'}
      @{Key='ExifTool:Copy2:Warning'; Value=$ancestors.Replace('[Minor]', '[minor]')}
      @{Key='ExifTool:Copy2:Warning'; Value=$ancestors.Replace('DocumentAncestors', 'OtherProperty')}
      @{Key='ExifTool:Copy2:Warning'; Value="$app1 and another problem"}
      @{Key='ExifTool:Error'; Value='File read error'}
      @{Key='ExifTool:Copy2:Error'; Value='File not found'}
    )) {
      $captureRecord[$diagnostic.Key] = $diagnostic.Value
      $processResult.Json = ConvertTo-Json -InputObject @($fallbackRecord, $captureRecord) -Compress
      Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>$null } "*metadata read failed*$([WildcardPattern]::Escape($diagnostic.Value))*"
      $captureRecord.Remove($diagnostic.Key)
    }
    $pngWarning = '[minor] Text/EXIF chunk(s) found after PNG IDAT (may be ignored by some readers)'
    Assert-Equal (Get-FileDateMetadataKind '.png' 'ExifTool') ''
    $motion = '[minor] Error reading MotionPhoto video/mp4 from trailer'
    $icc = 'Bad length ICC_Profile (length 548)'
    $irb = 'Bad Photoshop IRB resource "BIM\x04"'
    $captureRecord['IPTC:DateCreated'] = '2018:01:02'
    $captureRecord['XMP-photoshop:DateCreated'] = '2018:01:02 03:04:05.001'
    foreach ($diagnostic in $icc, 'Bad length ICC_Profile (length 132)', "$icc [x2]", $pngWarning, "$pngWarning [x4]", $motion, "$motion [x2]", $irb, "$irb [x2]") {
      $captureRecord['ExifTool:Warning'] = $diagnostic
      $fallbackRecord['ExifTool:Warning'] = $diagnostic
      $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $fallbackRecord) -Compress
      $messages = @(Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>&1)
      $warnings = @($messages | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
      foreach ($file in $captureFile, $fallbackFile) {
        $expectedWarning = "ExifTool warning for '$($file.FullName)': $diagnostic"
        Assert-Equal @($warnings | Where-Object { $_.Message -ceq $expectedWarning }).Count 1
      }
      $result = $messages[-1]
      $name = Get-DatePrefixedName $captureFile (Convert-ExifToolFileMetadata $result[$captureFile.FullName] 'Image') '_' -DateSourceLabel
      Assert-Equal $name.Name '20191215_133921_MET_0132_8.jpg'
      Assert-Equal $name.Source 'EXIF:DateTimeOriginal'
      $name = Get-DatePrefixedName $fallbackFile (Convert-ExifToolFileMetadata $result[$fallbackFile.FullName] 'Image') '_' -DateSourceLabel
      Assert-Equal $name.Name "20230416_NAM_${unicode}.JPG"
      Assert-Equal $name.Source 'filename'
      $processResult.ExitCode = 1
      Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) } '*exit 1*recoverable JSON warning record(s)*'
      $processResult.ExitCode = 0
    }
    $processResult.ErrorText = 'unexpected stderr'
    Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) } '*unexpected stderr*'
    $processResult.ErrorText = ''
    foreach ($tag in 'IPTC:DateCreated','XMP-photoshop:DateCreated','IPTC:Copy1:DateCreated','XMP-photoshop:Copy2:DateCreated') {
      $ambiguous = $fallbackRecord.Clone()
      $ambiguous[$tag] = '2025:07:05'
      if ($tag -eq 'IPTC:DateCreated') { $ambiguous['ExifIFD:DateTimeOriginal'] = '2004:12:31 23:59:59' }
      $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $ambiguous) -Compress
      Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>$null } '*metadata read failed*Bad Photoshop IRB resource*'
    }
    Assert-Equal (Test-RecoverableExifToolWarning $irb ([pscustomobject]@{SourceFile='clip.mp4'})) $false
    $captureRecord['ExifTool:Copy4:Warning'] = $icc
    $processResult.Json = ConvertTo-Json -InputObject @($captureRecord) -Compress
    Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>$null } '*no metadata result*'
    foreach ($fatal in @(
      @{Key='ExifTool:Copy2:Error'; Value=$irb}
      @{Key='ExifTool:Copy2:Warning'; Value="$irb [x0]"}
      @{Key='ExifTool:Copy2:Warning'; Value="$irb [x01]"}
      @{Key='ExifTool:Copy2:Warning'; Value='Bad Photoshop IRB resource "BIM\x05"'}
      @{Key='ExifTool:Copy2:Warning'; Value='Malformed APP1 EXIF segment'}
      @{Key='ExifTool:Copy2:Error'; Value=$icc}
      @{Key='ExifTool:Copy2:Warning'; Value="$icc [x0]"}
      @{Key='ExifTool:Copy2:Warning'; Value="$icc [x01]"}
      @{Key='ExifTool:Copy2:Warning'; Value='Bad ICC_Profile table (0 entries)'}
      @{Key='ExifTool:Copy2:Warning'; Value='Bad length ICC_Profile (length unknown)'}
      @{Key='ExifTool:Copy2:Warning'; Value="$icc and another problem"}
      @{Key='ExifTool:Copy2:Error'; Value=$motion}
      @{Key='ExifTool:Copy2:Warning'; Value="$motion and another problem"}
      @{Key='ExifTool:Copy2:Warning'; Value=$motion.Replace('video/mp4', 'video/mov')}
      @{Key='ExifTool:Copy2:Error'; Value='File format error'}
      @{Key='ExifTool:Copy2:Warning'; Value='[minor] Trailer data after PNG IEND chunk'}
      @{Key='ExifTool:Copy2:Warning'; Value="$pngWarning and another problem"}
    )) {
      $captureRecord[$fatal.Key] = $fatal.Value
      $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $fallbackRecord) -Compress
      Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>$null } "*metadata read failed*$([WildcardPattern]::Escape($fatal.Value))*"
      $captureRecord.Remove($fatal.Key)
    }
    $captureRecord['ExifTool:Copy2:Warning'] = @('not a scalar diagnostic')
    $processResult.Json = ConvertTo-Json -InputObject @($captureRecord, $fallbackRecord) -Compress
    Assert-ExclusionError { Read-ExifToolFileDates 'mock' @($captureFile, $fallbackFile) 3>$null } '*invalid metadata value*ExifTool:Copy2:Warning*'
    Assert-Equal ([IO.File]::ReadAllText($captureFile.FullName)) 'capture'
    Assert-Equal ([IO.File]::ReadAllText($fallbackFile.FullName)) 'fallback'
  }

  if (Get-Command exiftool -CommandType Application -ErrorAction SilentlyContinue) {
    $folder = New-Case 'motion-photo' @{}
    $source = Join-Path $folder 'photo_20230101.jpg'
    $target = Join-Path $folder '20240724_235122_MET_photo.jpg'
    # One-pixel JPEG, EXIF DateTimeOriginal, and XMP declaring a 64-byte video with only 32 bytes present.
    $jpeg = [Convert]::FromBase64String('/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAAAP/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AP//Z')
    $exif = [Convert]::FromBase64String('/+EASEV4aWYAAElJKgAIAAAAAQBphwQAAQAAABoAAAAAAAAAAQADkAIAFAAAACwAAAAAAAAAMjAyNDowNzoyNCAyMzo1MToyMgA=')
    $xml = @'
<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
<rdf:Description xmlns:Container="http://ns.google.com/photos/1.0/container/" xmlns:Item="http://ns.google.com/photos/1.0/container/item/">
<Container:Directory><rdf:Seq>
<rdf:li rdf:parseType="Resource"><Container:Item Item:Mime="image/jpeg" Item:Semantic="Primary"/></rdf:li>
<rdf:li rdf:parseType="Resource"><Container:Item Item:Mime="video/mp4" Item:Semantic="MotionPhoto" Item:Length="64"/></rdf:li>
</rdf:Seq></Container:Directory></rdf:Description></rdf:RDF></x:xmpmeta>
'@
    $xmp = [Text.Encoding]::ASCII.GetBytes('http://ns.adobe.com/xap/1.0/' + [char]0 + $xml)
    $length = $xmp.Length + 2
    $app1 = [byte[]](255,225,($length -shr 8),($length -band 255)) + $xmp
    [IO.File]::WriteAllBytes($source, ($jpeg[0..1] + $exif + $app1 + $jpeg[2..($jpeg.Length - 1)] + [byte[]]::new(32)))
    # DateTimeOriginal plus an invalid UserComment marker and a 132-byte profile declaring 548 bytes.
    $iccSource = Join-Path $folder 'portrait_20200101.jpg'
    $iccTarget = Join-Path $folder '20210709_121541_MET_portrait.jpg'
    $portraitExif = [Convert]::FromBase64String('/+EAYEV4aWYAAElJKgAIAAAAAQBphwQAAQAAABoAAAAAAAAAAgADkAIAFAAAADgAAACGkgcADAAAAEwAAAAAAAAAMjAyMTowNzowOSAxMjoxNTo0MQBJTlZBTElEIXRlc3Q=')
    $profile = [byte[]]::new(132)
    $profile[2] = 2
    $profile[3] = 0x24
    [Text.Encoding]::ASCII.GetBytes('acsp').CopyTo($profile, 36)
    $app2 = [byte[]](255,226,0,148) + [Text.Encoding]::ASCII.GetBytes('ICC_PROFILE') + [byte[]](0,1,1) + $profile
    [IO.File]::WriteAllBytes($iccSource, ($jpeg[0..1] + $portraitExif + $app2 + $jpeg[2..($jpeg.Length - 1)]))
    . (Join-Path $PSScriptRoot 'photoshop-irb-fixture.ps1')
    $irbSource = Join-Path $folder 'P2_01.jpg'
    $irbTarget = Join-Path $folder '20250705_155726_MET_P2_01.jpg'
    # The EXIF fixture ends with a 19-character DateTimeOriginal and a NUL.
    $irbExif = $exif.Clone()
    [Text.Encoding]::ASCII.GetBytes('2025:07:05 15:57:26').CopyTo($irbExif, $irbExif.Length - 20)
    [IO.File]::WriteAllBytes($irbSource, (New-TestIrbJpeg $jpeg $irbExif))
    $irbHash = (Get-FileHash -LiteralPath $irbSource -Algorithm SHA256).Hash
    $irbSize = (Get-Item -LiteralPath $irbSource).Length
    $manifest = Join-Path $base 'directory-manifest.ps1'
    $baseline = Join-Path $root.FullName 'motion.manifest.json'
    $null = & $manifest -Mode Create -Path $folder -ManifestPath $baseline
    Assert-Equal $LASTEXITCODE 0
    $options = @{Path=$folder; MetadataSource='ExifTool'; DateSourceLabel=$true; OnCollision='SuffixBySize'; Recurse=$true}
    foreach ($preview in $true, $false) {
      $output = (& $subject @options -WhatIf:$preview 3>&1 6>&1) -join ' '
      if (!$output.Contains('[minor] Error reading MotionPhoto video/mp4 from trailer') -or
          !$output.Contains('20240724_235122_MET_photo.jpg')) { throw "Unexpected MotionPhoto result: $output" }
      Assert-Equal ([IO.File]::Exists($source)) $preview
      Assert-Equal ([IO.File]::Exists($target)) (!$preview)
      foreach ($warning in 'Invalid EXIF text encoding for UserComment', 'Bad length ICC_Profile (length 548)') {
        if (!$output.Contains("ExifTool warning for '$iccSource': $warning")) { throw "Missing ICC fixture diagnostic: $output" }
      }
      if (!$output.Contains('20210709_121541_MET_portrait.jpg')) { throw "Unexpected ICC result: $output" }
      Assert-Equal ([IO.File]::Exists($iccSource)) $preview
      Assert-Equal ([IO.File]::Exists($iccTarget)) (!$preview)
      if (!$output.Contains("ExifTool warning for '$irbSource': " + 'Bad Photoshop IRB resource "BIM\x04"') -or
          !$output.Contains('20250705_155726_MET_P2_01.jpg')) { throw "Unexpected IRB result: $output" }
      Assert-Equal ([IO.File]::Exists($irbSource)) $preview
      Assert-Equal ([IO.File]::Exists($irbTarget)) (!$preview)
      $irbPath = if ($preview) { $irbSource } else { $irbTarget }
      Assert-Equal (Get-Item -LiteralPath $irbPath).Length $irbSize
      Assert-Equal (Get-FileHash -LiteralPath $irbPath -Algorithm SHA256).Hash $irbHash
      $null = & $manifest -Mode Verify -Path $folder -ManifestPath $baseline -Strict
      Assert-Equal $LASTEXITCODE 0
    }
  } else { Write-Host 'SKIP: MotionPhoto, ICC, and IRB JPEG integration requires ExifTool.' }

  & {
    $cutoff = [datetime]::new(2025,1,1,0,0,0,[DateTimeKind]::Utc)
    $early = $cutoff.AddHours(-1).AddTicks(1)
    $prefix = $early.ToLocalTime().ToString('yyyyMMdd_HHmmss', [cultureinfo]::InvariantCulture)
    $options = @{ DateSourceLabel=$true; FileSystemCutoffUtc=$cutoff }
    $sample = @{Name='notes.PDF'; Extension='.PDF'; FullName='notes.PDF'; CreationTimeUtc=$early; LastWriteTimeUtc=$cutoff}
    Assert-Equal (Get-DatePrefixedName $sample $null '_' -DateSourceLabel) $null
    Assert-Equal (Get-DatePrefixedName $sample $null '_' @options).Name "$($prefix)_CRE_notes.PDF"
    $sample.LastWriteTimeUtc = $early
    Assert-Equal (Get-DatePrefixedName $sample $null '-' @options).Name "$($prefix)-CRE-notes.PDF"
    $sample.CreationTimeUtc = $early.AddTicks(1)
    Assert-Equal (Get-DatePrefixedName $sample $null '_' @options).Name "$($prefix)_MOD_notes.PDF"
    $epoch = [datetime]::new(1970,1,1,0,0,0,[DateTimeKind]::Utc)
    foreach ($invalid in $null, [datetime]::MinValue, [datetime]::FromFileTimeUtc(0), $epoch, $cutoff.AddTicks(1)) {
      $sample.CreationTimeUtc = $invalid
      $sample.LastWriteTimeUtc = $cutoff
      Assert-Equal (Get-FileSystemDate $sample $cutoff).Source 'LastWriteTimeUtc'
      $sample.LastWriteTimeUtc = $invalid
      $warning = @(Get-DatePrefixedName $sample $null '_' @options 3>&1)
      Assert-Equal $warning.Count 1
      if ("$warning" -notmatch 'No usable filesystem timestamp') { throw "Unexpected output: $warning" }
    }
    $sample.CreationTimeUtc = [datetime]::new(2005,1,1,0,0,0,[DateTimeKind]::Utc).AddTicks(-1)
    $sample.LastWriteTimeUtc = [datetime]::new(2005,1,1,12,0,0,[DateTimeKind]::Utc)
    $messages = @(Get-FileSystemDate $sample $cutoff 3>&1)
    Assert-Equal $messages[-1].Source 'LastWriteTimeUtc'
    if ("$messages" -notmatch 'CreationTimeUtc.*2005-01-01') { throw "Missing filesystem warning: $messages" }
    $meta = New-FileDate $cutoff $false 'IPTC:DateCreated'
    $chinese = '2020{0}01{1}15{2}' -f [char]0x5e74,[char]0x6708,[char]0x65e5
    foreach ($pattern in '2020-01-15','2020_01_15','2020.01.15','2020_0115','202001_15',
        '20-0115','20_0115',$chinese,"$($chinese)123456",'20141227204205','20141010084845123','IMG20141227204205AbC') {
      $sample.Name = "$pattern-report.PDF"
      Assert-Equal @(Get-DatePrefixedName $sample $null '_' -DateSourceLabel 3>&1).Count 0
      $warning = @(Get-DatePrefixedName $sample $null '_' @options 3>&1)
      Assert-Equal $warning.Count 1
      if ("$warning" -notmatch 'Unsupported date format') { throw "Unexpected output: $warning" }
      Assert-Equal (Get-DatePrefixedName $sample @{Fallback=$meta} '_' @options).Label 'MET'
    }
    # A long ID that is not a valid compact timestamp still uses fallback.
    $digit = [char]::ConvertFromUtf32(0x1D7D8)
    foreach ($id in '11796630061100', "${digit}20141227204205", "20141227204205123${digit}") {
      $sample.Name = "$id-report.PDF"
      Assert-Equal @(Get-DatePrefixedName $sample $null '_' @options 3>$null)[-1].Label 'MOD'
    }
    foreach ($label in 'CRE','MOD') {
      $sample.Name = "20250101_$($label)_report.PDF"
      Assert-Equal (Get-DatePrefixedName $sample $null '_' -DateSourceLabel).Name "20250101_NAM_$($label)_report.PDF"
      Assert-Equal (Get-DatePrefixedName $sample $null '_' @options).Name $sample.Name
      Assert-Equal (Get-DatePrefixedName $sample @{Priority=$meta} '_' @options).Name '20250101_MET_report.PDF'
    }
    $sample.Name = 'trip_20230415.PDF'
    Assert-Equal (Get-DatePrefixedName $sample $null '_' @options).Name '20230415_NAM_trip.PDF'

    $files = @{'notes.PDF'='original'}
    $folder = New-Case 'filesystem' $files
    $original = Join-Path $folder 'notes.PDF'
    [IO.File]::SetLastWriteTimeUtc($original, $early)
    $hash = (Get-FileHash -LiteralPath $original -Algorithm SHA256).Hash
    $argsFS = @{Path=$folder; MetadataSource='Filename'; UseFileSystemDates=$true; DateSourceLabel=$true}
    Assert-ExclusionError { & $subject -Path 'missing' -UseFileSystemDates -WhatIf } '*requires -DateSourceLabel*'
    Assert-ExclusionError { & $subject -Path $folder -UseFileSystemDates -DateSourceLabel:$false } '*requires -DateSourceLabel*'
    & $subject -Path $folder -MetadataSource Filename -DateSourceLabel
    & $subject @argsFS -WhatIf
    Assert-Contents $folder $files
    # Some filesystems report last write as creation time.
    $file = Get-Item -LiteralPath $original
    $result = Get-DatePrefixedName $file $null '_' -DateSourceLabel -FileSystemCutoffUtc ([datetime]::UtcNow)
    $target = Join-Path $folder $result.Name
    [IO.File]::WriteAllText($target, 'blocker')
    Assert-ExclusionError { & $subject @argsFS } '*collision detected*'
    Assert-Equal ([IO.File]::ReadAllText($original)) 'original'
    Assert-Equal ([IO.File]::ReadAllText($target)) 'blocker'
    [IO.File]::Delete($target)
    & $subject @argsFS
    & $subject @argsFS
    Assert-Equal (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash $hash
    Assert-ExclusionError {
      Get-DatePrefixedName $file $null '_' @options
    } '*File unavailable or changed*'
  }

  $inputFiles = @{
    '01371108_01431102_10101105_18991231.jpg'='old'
    '20041231_235959_trip_20050101.JPG'='mixed'
    'project_20260702_topic_20260802.MD'='one'; '20240229_220101_a_20240229_b_20240229_010101.txt'='two'
    '20260101.txt'='date-only'; 'bad_20250229_20260801_250000.md'='invalid'
    'ref_1202608021.md'='id'; 'word+20260101!name.md'='punctuation'; 'a20260102b.md'='joined'
    'q_20240229_20240229_240000.md'='invalid-clock-left'
  }
  $folder = New-Case 'selection' $inputFiles
  $engine = (Get-Process -Id $PID).Path
  $preview = (& $engine -NoProfile -File $subject -Path $folder -MetadataSource Filename -WhatIf) -join "`n"
  if ($LASTEXITCODE -ne 0 -or $preview -notmatch 'Would rename 6 file' -or
      $preview -notmatch '20050101_20041231_235959_trip.JPG' -or
      $preview -notmatch "-> 20260702_project_topic.MD \[filename\]" -or $preview -notmatch 'Invalid date') {
    throw "Unexpected preview: $preview"
  }
  Assert-Contents $folder $inputFiles
  & $subject -Path $folder -MetadataSource Filename
  Assert-Contents $folder @{
    '01371108_01431102_10101105_18991231.jpg'='old'
    '20050101_20041231_235959_trip.JPG'='mixed'
    '20260702_project_topic.MD'='one'; '20240229_010101_a_b.txt'='two'; '20260101.txt'='date-only'
    'bad_20250229_20260801_250000.md'='invalid'; 'ref_1202608021.md'='id'; '20260101_word+!name.md'='punctuation'
    '20260102_a_b.md'='joined'; '20240229_q_20240229_240000.md'='invalid-clock-left'
  }
  $preview = (& $engine -NoProfile -File $subject -Path $folder -MetadataSource Filename -WhatIf) -join "`n"
  if ($LASTEXITCODE -ne 0 -or $preview -notmatch 'Would rename 0 file') { throw "Not idempotent: $preview" }
  $dash = New-Case 'separator' @{'20240229_010203_a.md'='clock'; 'x_20260601.md'='date'}
  & $subject -Path $dash -MetadataSource Filename -Separator '-'
  Assert-Contents $dash @{'20240229_010203-a.md'='clock'; '20260601-x.md'='date'}

  foreach ($source in 'EXIF:DateTimeOriginal', 'QuickTime:CreationDate', 'QuickTime:CreateDate',
      'IPTC:DateCreated', 'XMP-photoshop:DateCreated', 'System.Photo.DateTaken', 'System.Media.DateEncoded') {
    $metadata = @{ Priority = ConvertTo-FileDate '20260801_010203' 'yyyyMMdd_HHmmss' $source }
    foreach ($separator in '_', '-') {
      $item = [IO.FileInfo]::new((Join-Path $root.FullName 'capture.JPG'))
      $result = Get-DatePrefixedName $item $metadata $separator -DateSourceLabel
      Assert-Equal $result.Name "20260801_010203${separator}MET${separator}capture.JPG"
      Assert-Equal $result.Source $source
      $item = [IO.FileInfo]::new((Join-Path $root.FullName $result.Name))
      Assert-Equal (Get-DatePrefixedName $item $metadata $separator -DateSourceLabel).Name $result.Name
      $sticky = Get-DatePrefixedName $item $null $separator -DateSourceLabel
      Assert-Equal $sticky.Name $result.Name
      Assert-Equal $sticky.Source 'filename'
      Assert-Equal $sticky.LabelKept $true
      $item = [IO.FileInfo]::new((Join-Path $root.FullName ($result.Name.Replace('MET', 'NAM'))))
      Assert-Equal (Get-DatePrefixedName $item $metadata $separator -DateSourceLabel).Name $result.Name
    }
  }
  $item = [IO.FileInfo]::new((Join-Path $root.FullName '20260801_MET_notes_20260701.md'))
  Assert-Equal (Get-DatePrefixedName $item $null '_' -DateSourceLabel).Name '20260701_NAM_notes.md'
  $item = [IO.FileInfo]::new((Join-Path $root.FullName '20260801_MET_notes.md'))
  Assert-Equal (Get-DatePrefixedName $item $null '_').Name '20260801_MET_notes.md'

  $metadata = @{ Priority = ConvertTo-FileDate '20260802' 'yyyyMMdd' 'IPTC:DateCreated' }
  foreach ($separator in '_', '-') {
    foreach ($body in '_notes', '-notes', ' notes', '123456') {
      foreach ($suffix in '', '_ALT_01') {
        $item = [IO.FileInfo]::new((Join-Path $root.FullName "20260801${separator}NAM${separator}${body}${suffix}.md"))
        $result = Get-DatePrefixedName $item $metadata $separator -DateSourceLabel -SuffixBySize
        Assert-Equal $result.Name "20260802${separator}MET${separator}${body}${suffix}.md"
      }
    }
  }

  $folder = New-Case 'sticky-preview' @{'20260801_MET_notes_20260901.md'='unchanged'}
  $preview = (& $engine -NoProfile -File $subject -Path $folder -MetadataSource Filename -DateSourceLabel -WhatIf) -join "`n"
  if ($LASTEXITCODE -ne 0 -or $preview -notmatch "-> 20260801_MET_notes.md \[filename\] \(kept MET label") {
    throw "Missing sticky label explanation: $preview"
  }
  Assert-Contents $folder @{'20260801_MET_notes_20260901.md'='unchanged'}

  foreach ($separator in '_', '-') {
    $inputs = @{
      '20260801.md'='date'; '20260801_010203.md'='timestamp'; 'no-date.md'='none'
      "20260801${separator}MET${separator}123456.md"='sticky'
      "20260801${separator}NAM${separator}notes.md"='recognized'
    }
    $expectedLabels = @{
      "20260801${separator}NAM.md"='date'; "20260801_010203${separator}NAM.md"='timestamp'; 'no-date.md'='none'
      "20260801${separator}MET${separator}123456.md"='sticky'
      "20260801${separator}NAM${separator}notes.md"='recognized'
    }
    foreach ($body in 'met_notes', 'Met_memo', 'MET1_notes', 'notes_MET', 'IMG_0001', '+!.notes') {
      $inputs["20260801${separator}$body.md"] = $body
      $expectedLabels["20260801${separator}NAM${separator}$body.md"] = $body
    }
    $folder = New-Case "labels-$separator" $inputs
    # Windows PowerShell 5.1 can misinterpret a bare '-' passed through -File.
    $quotedScript = $subject.Replace("'", "''")
    $quotedFolder = $folder.Replace("'", "''")
    $command = "& '$quotedScript' -Path '$quotedFolder' -MetadataSource Filename -DateSourceLabel -Separator '$separator' -WhatIf"
    $preview = (& $engine -NoProfile -Command $command) -join "`n"
    $previewExitCode = $LASTEXITCODE
    if ($previewExitCode -ne 0 -or $preview -notmatch "-> 20260801${separator}NAM.md \[filename\]" -or
        $preview -notmatch 'Would rename 8 file') {
      throw "Unexpected label preview for separator '$separator' (child exit code ${previewExitCode}): $preview"
    }
    Assert-Contents $folder $inputs
    & $subject -Path $folder -MetadataSource Filename -DateSourceLabel -Separator $separator
    Assert-Contents $folder $expectedLabels
    $preview = (& $engine -NoProfile -Command $command) -join "`n"
    $previewExitCode = $LASTEXITCODE
    if ($previewExitCode -ne 0 -or $preview -notmatch 'Would rename 0 file') {
      throw "Unexpected repeat preview for separator '$separator' (child exit code ${previewExitCode}): $preview"
    }
  }

  $folder = New-Case 'labeled-collisions' @{
    '20260801_MET_topic.md'='biggest'; 'topic_20260801.md'='biggest'; 'topic-20260801.md'='alt'; 'topic20260801.md'='alt'
  }
  $options = @{ Path=$folder; MetadataSource='Filename'; DateSourceLabel=$true; OnCollision='SuffixBySize' }
  & $subject @options
  $expectedLabels = @{
    '20260801_MET_topic.md'='biggest'; '20260801_NAM_topic.md'='biggest'
    '20260801_NAM_topic_ALT_01.md'='alt'; '20260801_NAM_topic_ALT_01_DUP_01.md'='alt'
  }
  Assert-Contents $folder $expectedLabels
  [IO.File]::WriteAllText((Join-Path $folder 'topic_20260801.md'), 'alt')
  & $subject @options
  $expectedLabels['20260801_NAM_topic_ALT_01_DUP_02.md'] = 'alt'
  Assert-Contents $folder $expectedLabels
  $preview = (& $engine -NoProfile -File $subject -Path $folder -MetadataSource Filename -DateSourceLabel -OnCollision SuffixBySize -WhatIf) -join "`n"
  if ($LASTEXITCODE -ne 0 -or $preview -notmatch 'Would rename 0 file') { throw "Labeled suffixes are not idempotent: $preview" }
  $reservedLabel = @{'topic_ALT_01_20260801.md'='reserved'}
  $folder = New-Case 'labeled-reserved-output' $reservedLabel
  Assert-ExclusionError {
    & $subject -Path $folder -MetadataSource Filename -DateSourceLabel -OnCollision SuffixBySize
  } '*would look like a generated collision name*'
  Assert-Contents $folder $reservedLabel

  $mixed = @{
    'photo_20260802.HEIC'='image'; 'movie_20260802.MP4'='video'; 'audio_20260802.MP3'='audio'
    'doc_20260802.md'='doc'; 'sub/sub_20260802.png'='sub'; '.git/keep_20260802.jpg'='excluded'; 'hold/cover_20260802.jpg'='excluded'
  }
  $folder = New-Case 'media' $mixed
  foreach ($invalidType in 'All,Image', 'Image,', 'Video,Bad', "A$([char]0x200B)ll") {
    Assert-ExclusionError { & $subject -Path $folder -MetadataSource Filename -FileType $invalidType } '*FileType*'
  }
  Assert-ExclusionError { & $subject -Path $folder -MetadataSource Filename -FileType Audio,All } '*FileType*'
  Assert-Contents $folder $mixed
  $combined = New-Case 'combined-media' $mixed
  & $subject -Path $combined -MetadataSource Filename -FileType 'image, VIDEO',Audio -Recurse -ExcludeNames hold
  Assert-Contents $combined @{
    '20260802_photo.HEIC'='image'; '20260802_movie.MP4'='video'; '20260802_audio.MP3'='audio'
    'doc_20260802.md'='doc'; 'sub/20260802_sub.png'='sub'; '.git/keep_20260802.jpg'='excluded'; 'hold/cover_20260802.jpg'='excluded'
  }
  & $subject -Path $folder -MetadataSource Filename -FileType Image -Recurse -ExcludeNames hold
  & $subject -Path $folder -MetadataSource Filename -FileType Video
  & $subject -Path $folder -MetadataSource Filename -FileType Audio
  Assert-Contents $folder @{
    '20260802_photo.HEIC'='image'; '20260802_movie.MP4'='video'; '20260802_audio.MP3'='audio'
    'doc_20260802.md'='doc'; 'sub/20260802_sub.png'='sub'; '.git/keep_20260802.jpg'='excluded'; 'hold/cover_20260802.jpg'='excluded'
  }
  & $subject -Path $folder -MetadataSource Filename -FileType All
  Assert-DirectoryHasName $folder '20260802_doc.md'
  Assert-ExclusionError { & $subject -Path $folder -FileType Bad } '*FileType*'
  Assert-ExclusionError { & $subject -Path $folder -MetadataSource Bad } '*MetadataSource*'
  if (!$win) { Assert-ExclusionError { & $subject -Path $folder -MetadataSource WindowsShell } '*requires Windows*' }
  $savedPath = $env:PATH
  try {
    $env:PATH = $folder
    Assert-ExclusionError { & $subject -Path (Join-Path $folder 'absent') } '*ExifTool is not on PATH*'
    & $subject -Path $folder -MetadataSource Filename
  } finally { $env:PATH = $savedPath }

  $inputFiles = @{
    'one_20260802.md'='same'; '20260802one.md'='same'; 'two_20260802.md'='diff'; '20260802two.md'='DIFF'
    'sub/one_20260802.md'='different folder'; 'block_20260802.md'='one'; 'hidden_20260802.md'='two'; '20260802_hidden.md'='hidden'
  }
  $folder = New-Case 'collisions' $inputFiles
  $null = [IO.Directory]::CreateDirectory((Join-Path $folder '20260802_block.md'))
  $hidden = Get-Item -LiteralPath (Join-Path $folder '20260802_hidden.md')
  if ($win) { $hidden.Attributes = $hidden.Attributes -bor [IO.FileAttributes]::Hidden }
  $report = & {
    $ErrorActionPreference = 'Continue'
    @(& $engine -NoProfile -File $subject -Path $folder -MetadataSource Filename -Recurse -WhatIf 2>&1) -join "`n"
  }
  if ($LASTEXITCODE -eq 0 -or $report -notmatch 'Identical content' -or $report -notmatch 'Distinct content groups: 2' -or
      $report -notmatch 'Blocker: .*20260802_block.md' -or $report -notmatch '20260802_hidden.md') { throw "Incomplete collision report: $report" }
  Assert-Contents $folder $inputFiles
  Assert-ExclusionError { & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize } '*ineligible occupant*'

  if (!$win) {
    $folder = New-Case 'link' @{'link_20260802.md'='candidate'}
    $link = Join-Path $folder '20260802_link.md'
    $null = [IO.File]::CreateSymbolicLink($link, (Join-Path $folder 'dangling'))
    Assert-ExclusionError { & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize } '*ineligible occupant*'
    Assert-DirectoryHasName $folder '20260802_link.md'
    Assert-Equal ([IO.File]::ReadAllText((Join-Path $folder 'link_20260802.md'))) 'candidate'

    $folder = New-Case 'ambiguous-directory' @{'top_20260802.md'='top'}
    $null = [IO.Directory]::CreateDirectory([IO.Path]::Combine($folder, 'dir\child'))
    Assert-ExclusionError { & $subject -Path $folder -MetadataSource Filename -Recurse } '*backslash in this directory name*'
    Assert-DirectoryHasName $folder 'top_20260802.md'
  }

  # Both source spellings point at the same destination only on insensitive filesystems.
  $case = New-Case 'case' @{'clip_20260802.md'='one'; '20260802Clip.md'='two'}
  if (Test-Path -LiteralPath (Join-Path $case 'CLIP_20260802.md')) {
    Assert-ExclusionError { & $subject -Path $case -MetadataSource Filename } '*collision detected*'
  } else {
    & $subject -Path $case -MetadataSource Filename
    $caseNames = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    $caseNames['20260802_clip.md'] = 'one'
    $caseNames['20260802_Clip.md'] = 'two'
    Assert-Contents $case $caseNames

    $case = New-Case 'case-with-opposite-directories' @{'clip_20260802.md'='one'; 'Clip-20260802.md'='two'}
    $null = [IO.Directory]::CreateDirectory((Join-Path $case 'Clip_20260802.md'))
    $null = [IO.Directory]::CreateDirectory((Join-Path $case 'clip-20260802.md'))
    & $subject -Path $case -MetadataSource Filename
    Assert-Contents $case $caseNames
  }
  if ($IsMacOS -and ([IO.DriveInfo]::new($root.FullName)).DriveFormat -eq 'apfs') {
    $sharpS = [char]0x00DF
    $foldedInputs = @{ "stra${sharpS}e_20260802.md"='one'; '20260802-strasse.md'='two'; 'probe-ss.md'='probe' }
    $case = New-Case 'apfs-case-folding' $foldedInputs
    if ([IO.File]::Exists((Join-Path $case "probe-${sharpS}.md"))) {
      Assert-ExclusionError { & $subject -Path $case -MetadataSource Filename } '*collision detected*'
      Assert-Contents $case $foldedInputs
    } else {
      & $subject -Path $case -MetadataSource Filename
      Assert-Contents $case @{ "20260802_stra${sharpS}e.md"='one'; '20260802_strasse.md'='two'; 'probe-ss.md'='probe' }
    }
    # Canonically equivalent spellings can fold differently without normalization first.
    $greek = ([string][char]0x1F88 + [char]0x0301).Normalize()
    $greekDecomposed = $greek.Normalize([Text.NormalizationForm]::FormD)
    $foldedInputs = @{ "${greek}_20260802.md"='one'; "20260802-${greekDecomposed}.md"='two' }
    $case = New-Case 'apfs-normalization' $foldedInputs
    Assert-ExclusionError { & $subject -Path $case -MetadataSource Filename } '*collision detected*'
    Assert-Contents $case $foldedInputs
  }
  $chain = New-Case 'chain' @{'20260802_title.md'='stable only with no metadata'; 'title_20260802.md'='other'}
  # A moving source must not count as a vacancy, even when opting into suffixes.
  . (Join-Path $base 'lib/file-date-collisions.ps1')
  $directories = @{$chain = New-DateDirectoryIndex $chain}
  $plans = foreach ($item in (Get-ChildItem -LiteralPath $chain)) {
    $new = if ($item.Name -eq '20260802_title.md') { '20260801_title.md' } else { '20260802_title.md' }
    [pscustomobject]@{ Item=$item; ParentPath=$chain; NewName=$new; TargetPath=Join-Path $chain $new; Source='filename'; Hash=$null }
  }
  Assert-ExclusionError { Set-DateCollisionSuffixes $plans $directories @{} } '*ineligible occupant*'

  $folder = New-Case 'suffix' @{
    '20260802-topic.md'='biggest'; 'topic_20260802.md'='aa'; '20260802topic.md'='aa'; 'topic-20260802.md'='bb'
    'topic20260802.md'='bb'; '20260802_topic_ALT_01.md'='reserved'; '20260802_topic_ALT_02_DUP_01.md'='orphan'
  }
  & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize
  $expected = @{
    '20260802_topic.md'='biggest'; '20260802_topic_ALT_01.md'='reserved'; '20260802_topic_ALT_02.md'='aa'
    '20260802_topic_ALT_02_DUP_01.md'='orphan'; '20260802_topic_ALT_02_DUP_02.md'='aa'
    '20260802_topic_ALT_03.md'='bb'; '20260802_topic_ALT_03_DUP_01.md'='bb'
  }
  Assert-Contents $folder $expected
  [IO.File]::WriteAllText((Join-Path $folder 'topic_20260802.md'), 'aa')
  [IO.File]::WriteAllText((Join-Path $folder 'topic-20260802.md'), 'larger than clean')
  & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize
  $expected['20260802_topic_ALT_02_DUP_03.md'] = 'aa'
  $expected['20260802_topic_ALT_04.md'] = 'larger than clean'
  Assert-Contents $folder $expected
  [IO.File]::Delete((Join-Path $folder '20260802_topic.md'))
  [IO.File]::Delete((Join-Path $folder '20260802_topic_ALT_02.md'))
  $expected.Remove('20260802_topic_ALT_02.md')
  [IO.File]::WriteAllText((Join-Path $folder 'topic_20260802.md'), 'aa')
  [IO.File]::WriteAllText((Join-Path $folder 'topic-20260802.md'), 'bb')
  & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize
  $expected['20260802_topic.md'] = 'aa'
  $expected['20260802_topic_ALT_03_DUP_02.md'] = 'bb'
  Assert-Contents $folder $expected
  $preview = (& $engine -NoProfile -File $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize -WhatIf) -join "`n"
  if ($LASTEXITCODE -ne 0 -or $preview -notmatch 'Would rename 0 file') { throw "Suffixes are not idempotent: $preview" }

  $folder = New-Case 'one-content-group' @{'20260802-topic.md'='same'; 'topic_20260802.md'='same'}
  & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize
  Assert-Contents $folder @{'20260802_topic.md'='same'; '20260802_topic_DUP_01.md'='same'}

  foreach ($separator in '_', '-') {
    $folder = New-Case "suffix-like-body-$separator" @{'_ALT_01_20260802.md'='same'; '_ALT_01-20260802.md'='same'}
    $stem = "20260802${separator}_ALT_01"
    $expected = @{ "$stem.md"='same'; "${stem}_DUP_01.md"='same' }
    & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize -Separator $separator
    Assert-Contents $folder $expected
    & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize -Separator $separator
    Assert-Contents $folder $expected
    [IO.File]::WriteAllText((Join-Path $folder '_ALT_01_20260802.md'), 'same')
    & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize -Separator $separator
    $expected["${stem}_DUP_02.md"] = 'same'
    Assert-Contents $folder $expected
  }
  $reservedText = @{'ALT_01_20260802.md'='one'; 'other_20260802.md'='two'}
  $folder = New-Case 'reserved-output' $reservedText
  Assert-ExclusionError { & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize } '*would look like a generated collision name*'
  Assert-Contents $folder $reservedText
  $folder = New-Case 'date-looks-like-suffix-number' @{'orphan_ALT_20260802.md'='one'}
  & $subject -Path $folder -MetadataSource Filename -OnCollision SuffixBySize
  Assert-Contents $folder @{'20260802_orphan_ALT.md'='one'}

  $folder = New-Case 'confirm' @{'20260802-topic.md'='largest'; 'topic_20260802.md'='small'}
  'n', 'y' | & $engine -NoProfile -File $subject -Path $folder -MetadataSource Filename -DateSourceLabel -OnCollision SuffixBySize -Confirm
  if ($LASTEXITCODE -ne 0) { throw 'Confirmation run failed.' }
  Assert-Contents $folder @{'20260802-topic.md'='largest'; '20260802_NAM_topic_ALT_01.md'='small'}
  foreach ($scenario in 'stage-failure', 'late-target', 'restore-blocker') { Test-RenameRecovery $scenario }

  $folder = New-Case 'exclusive' @{'file.md'='source'; 'existing.md'='target'}
  # Exercise the underlying operation directly, with no pre-check to mask an overwrite.
  $refused = $false
  try { Move-FileExclusively (Join-Path $folder 'file.md') (Join-Path $folder 'existing.md') }
  catch [System.Management.Automation.MethodInvocationException] { $refused = $true }
  if (!$refused) { throw 'Exclusive rename accepted an existing target.' }
  Assert-Contents $folder @{'file.md'='source'; 'existing.md'='target'}

  Write-Host 'Date prefix regression tests passed.'
} finally { $root.Delete($true) }
