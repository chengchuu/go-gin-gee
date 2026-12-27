$ErrorActionPreference = 'Stop'
$scripts = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $scripts 'batch-correct-file-extensions.ps1'
$manifestTool = Join-Path $scripts 'directory-manifest.ps1'
. (Join-Path $scripts 'lib/file-extension-detection.ps1')
. (Join-Path $PSScriptRoot 'document-extension-fixtures.ps1')

# Small real images, embedded so the test needs no encoders or downloads.
$png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC'
$jpeg = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAAAP/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AP//Z'
$webp = 'UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA'
# cwebp-generated image, wrapped by webpmux with an XMP chunk to produce VP8X.
$extended = 'UklGRsgAAABXRUJQVlA4WAoAAAAEAAAAAAAAAAAAVlA4IDAAAADQAQCdASoBAAEAAgA0JaACdLoB+AADsAD+8MQL/yC5YXXI1/8gP+QH/ID/+PIAAABYTVAgcgAAADx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPjxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyIvPjwveDp4bXBtZXRhPg=='
$lossless = 'UklGRhwAAABXRUJQVlA4TA8AAAAvAAAAAAcQ/Y/+ByKi/wEA'
$wave = 'UklGRiYAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YQIAAACAgA=='
$fixture = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())))

function New-TestFile([string]$Directory, [string]$Name, [string]$Base64) {
  [IO.File]::WriteAllBytes((Join-Path $Directory $Name), [Convert]::FromBase64String($Base64))
}

function Assert-Fails([scriptblock]$Call, [string]$Message) {
  try { $null = & $Call } catch {
    if ($_.Exception.Message -notlike "*$Message*") { throw }
    return
  }
  throw "Expected failure containing '$Message'."
}

function Get-Fingerprint([string]$Directory, [string]$Name) {
  $path = Join-Path $Directory $Name
  $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
  "$hash $((Get-Item -LiteralPath $path -Force).Length)"
}

function Assert-SameLines([string[]]$Actual, [string[]]$Expected) {
  if (![StringComparer]::Ordinal.Equals(($Actual -join "`n"), ($Expected -join "`n"))) {
    throw "Expected: $($Expected -join '; '); actual: $($Actual -join '; ')"
  }
}

try {
  # Keep this script ASCII for Windows PowerShell 5.1.
  $chinese = "$([char]0x5929)$([char]0x7A7A)"
  $root = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName "Album-$chinese")).FullName
  $exifTool = Get-Command exiftool -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  $originalPath = $env:PATH
  try {
    $env:PATH = $fixture.FullName
    Assert-Fails { & $tool -Path $root -WhatIf } 'ExifTool is not on PATH'
  } finally { $env:PATH = $originalPath }

  $digestWarning = 'IPTCDigest is not current. XMP may be out of sync'
  $commentWarning = 'Invalid EXIF text encoding for UserComment'
  $gpsWarning = 'Invalid EXIF text encoding for GPSProcessingMethod'
  $iccWarning = 'Bad length ICC_Profile (length 548)'
  $app1Warning = 'Malformed APP1 EXIF segment'
  $headerWarning = '[minor] Improper EXIF header'
  $ancestorsWarning = '[Minor] Extracted only 1000 photoshop:DocumentAncestors items. Ignore minor errors to extract all'
  $irbWarning = 'Bad Photoshop IRB resource "BIM\x04"'
  # Exercise the diagnostic boundary without depending on native error wording.
  & {
    $file = Join-Path $root 'input.png'
    $jsonPath = ConvertTo-Json $file -Compress
    $json = '[{"SourceFile":' + $jsonPath + ',"File:FileType":"PNG","File:MIMEType":"image/png"}]'
    $mock = [pscustomobject]@{ ExitCode=0; ErrorText=''; Json=$json }
    function Invoke-ExifToolRead { $mock }
    $records = Read-ExifToolFormats 'mock' @($file)
    if ($records[$file].'File:FileType' -cne 'PNG') { throw 'Valid format record rejected.' }
    $mock.Json = $json.Replace('}]', ',"ExifTool:Copy1:Warning":"unexpected"}]')
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'unexpected'
    $mock.Json = $json.Replace('}]', ',"File:FileType":"JPEG"}]')
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'duplicate JSON field'
    $mock.Json = '[]'
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'no result'
    $mock.Json = $json.Replace('input.png', 'extra.png')
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'unexpected or duplicate result'
    $mock.Json = '[{}]'
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'expected an absolute SourceFile'
    $mock.Json = $json
    $mock.ErrorText = 'unexpected stderr'
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'unexpected stderr'
    $mock.ErrorText = ''
    $mock.ExitCode = 1
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'exit 1'

    $record = @{SourceFile=$file; 'File:FileType'='JPEG'; 'File:MIMEType'='image/jpeg'; 'ExifTool:Copy1:Warning'="$digestWarning [x2]"}
    $mock.Json = ConvertTo-Json -InputObject @($record) -Compress
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'exit 1'
    $mock.ExitCode = 0
    $messages = @(Read-ExifToolFormats 'mock' @($file) 3>&1)
    Assert-SameLines @($messages[0]) @("ExifTool warning for '${file}': $digestWarning [x2]")
    $record['ExifTool:Copy2:Warning'] = "$commentWarning [x2]"
    $record['ExifTool:Copy3:Warning'] = "$gpsWarning [x2]"
    $record['ExifTool:Copy4:Warning'] = 'Bad length ICC_Profile (length 132) [x2]'
    $record['ExifTool:Copy5:Warning'] = "$app1Warning [x2]"
    $record['ExifTool:Copy6:Warning'] = "$irbWarning [x2]"
    $record['ExifTool:Copy7:Warning'] = "$headerWarning [x2]"
    $record['ExifTool:Copy8:Warning'] = "$ancestorsWarning [x2]"
    $mock.Json = ConvertTo-Json -InputObject @($record) -Compress
    $messages = @(Read-ExifToolFormats 'mock' @($file) 3>&1)
    Assert-SameLines @($messages[0..7] | ForEach-Object { "$_" } | Sort-Object) (@(
      "ExifTool warning for '$file': $ancestorsWarning [x2]"
      "ExifTool warning for '$file': $headerWarning [x2]"
      "ExifTool warning for '$file': Bad length ICC_Profile (length 132) [x2]"
      "ExifTool warning for '$file': $irbWarning [x2]"
      "ExifTool warning for '$file': $gpsWarning [x2]"
      "ExifTool warning for '$file': $commentWarning [x2]"
      "ExifTool warning for '$file': $digestWarning [x2]"
      "ExifTool warning for '$file': $app1Warning [x2]"
    ) | Sort-Object)
    if (Test-ExtensionIdentification 'PNG' 'image/png' $messages[-1][$file]) { throw 'Warning bypassed agreement check.' }
    $mock.ExitCode = 1
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'exit 1'
    $mock.ExitCode = 0
    $mock.ErrorText = 'unexpected stderr'
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'unexpected stderr'
    $mock.ErrorText = ''
    foreach ($field in 'File:FileType','File:MIMEType') {
      $incomplete = $record.Clone()
      $incomplete.Remove($field)
      $mock.Json = ConvertTo-Json -InputObject @($incomplete) -Compress
      Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'missing format fields'
    }
    foreach ($other in @(
      @{'ExifTool:Warning'='unexpected'},
      @{'ExifTool:Warning'="$headerWarning [x0]"},
      @{'ExifTool:Warning'='[minor] Invalid EXIF header'},
      @{'ExifTool:Error'=$headerWarning},
      @{'ExifTool:Warning'="$irbWarning [x0]"},
      @{'ExifTool:Warning'="$irbWarning [x01]"},
      @{'ExifTool:Warning'='Bad Photoshop IRB resource "BIM\x05"'},
      @{'ExifTool:Error'=$irbWarning},
      @{'ExifTool:Warning'="$iccWarning [x0]"},
      @{'ExifTool:Warning'="$iccWarning [x01]"},
      @{'ExifTool:Warning'="$app1Warning [x0]"},
      @{'ExifTool:Warning'="$app1Warning [x01]"},
      @{'ExifTool:Warning'='[minor] Unrecognized MakerNotes'},
      @{'ExifTool:Warning'='[minor] Error reading MotionPhoto video/mp4 from trailer [x2]'},
      @{'ExifTool:Warning'=$ancestorsWarning.Replace('DocumentAncestors', 'OtherProperty')},
      @{'ExifTool:Warning'="$ancestorsWarning [x01]"},
      @{'ExifTool:Error'=$ancestorsWarning},
      @{'ExifTool:Warning'='[minor] Text/EXIF chunk(s) found after PNG IDAT (may be ignored by some readers)'},
      @{'ExifTool:Warning'='Malformed APP1 XMP segment'},
      @{'ExifTool:Warning'="$app1Warning [x2] extra"},
      @{'ExifTool:Error'=$app1Warning},
      @{'ExifTool:Warning'='Bad ICC_Profile table (0 entries)'},
      @{'ExifTool:Warning'='Bad length ICC_Profile (length unknown)'},
      @{'ExifTool:Warning'="$iccWarning [x2] extra"},
      @{'ExifTool:Error'=$iccWarning},
      @{'ExifTool:Warning'='Invalid EXIF text encoding for GPSAreaInformation'},
      @{'ExifTool:Warning'="$gpsWarning [x0]"},
      @{'ExifTool:Warning'="$gpsWarning and more"},
      @{'ExifTool:Error'=$gpsWarning},
      @{'ExifTool:Warning'="$commentWarning [x0]"},
      @{'ExifTool:Warning'="$commentWarning and more"},
      @{'ExifTool:Error'=$commentWarning},
      @{'ExifTool:Warning'="$digestWarning [x0]"},
      @{'ExifTool:Warning'="$digestWarning and more"},
      @{'ExifTool:Error'=$digestWarning},
      @{'ExifTool:Copy2:Error'='File format error'}
    )) {
      $mock.Json = ConvertTo-Json -InputObject @(($record + $other)) -Compress
      Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'ExifTool format read failed for'
    }

    $pdf = @{SourceFile=$file; 'File:FileType'='PDF'; 'File:MIMEType'='application/pdf'; 'ExifTool:Warning'='Invalid xref table [x2]'}
    $mock.Json = ConvertTo-Json -InputObject @($pdf) -Compress
    $records = Read-ExifToolFormats 'mock' @($file)
    if ($records[$file].SkipReason -cne 'Invalid xref table [x2]' -or
        (Test-ExtensionIdentification 'PNG' 'image/png' $records[$file])) { throw 'Incorrect PDF skip policy.' }
    $mock.ExitCode = 1
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'exit 1'
    $mock.ExitCode = 0
    foreach ($other in @(
      @{'ExifTool:Copy1:Warning'='Invalid secondary xref table'},
      @{'ExifTool:Copy1:Warning'='FileName encoding must be specified [x2]'},
      @{'ExifTool:Copy1:Error'='Invalid xref table'}
    )) {
      $mock.Json = ConvertTo-Json -InputObject @(($pdf + $other)) -Compress
      Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'ExifTool format read failed for'
    }
    $pdf['File:MIMEType'] = 'image/png'
    $mock.Json = ConvertTo-Json -InputObject @($pdf) -Compress
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'ExifTool format read failed for'
    $pdf.Remove('File:MIMEType')
    $mock.Json = ConvertTo-Json -InputObject @($pdf) -Compress
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'missing format fields'
  }
  foreach ($wrong in @(
      @{ Signature='PDF'; Mime='application/pdf'; Type='PDF'; ReportedMime='application/zip' },
      @{ Signature='DOCX'; Mime=$officeFormats.DOCX.MimeType; Type='ZIP'; ReportedMime=$officeFormats.DOCX.MimeType },
      @{ Signature='PPTX'; Mime=$officeFormats.PPTX.MimeType; Type='PPTX'; ReportedMime=$officeFormats.XLSX.MimeType },
      @{ Signature='HEIC'; Mime='image/heic'; Type='MP4'; ReportedMime='video/mp4' },
      @{ Signature='HEIC'; Mime='image/heic'; Type='HEIC'; ReportedMime='image/heif' },
      @{ Signature='HEIC'; Mime='image/heic'; Type='HEIF'; ReportedMime='image/heic' },
      @{ Signature='WEBP'; Mime='image/webp'; Type='Extended WEBP'; ReportedMime='image/png' },
      @{ Signature='WEBP'; Mime='image/webp'; Type='Not Extended WEBP'; ReportedMime='image/webp' }
    )) {
    $record = @{ 'File:FileType'=$wrong.Type; 'File:MIMEType'=$wrong.ReportedMime }
    if (Test-ExtensionIdentification $wrong.Signature $wrong.Mime $record) { throw "Accepted conflicting identification: $($wrong.Type) / $($wrong.ReportedMime)" }
  }
  # Mislabeled containers must fail local inspection, even if ExifTool might
  # infer a supported format using the filename.
  $negative = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Unsupported')).FullName
  New-TestZip "$negative/archive.docx" @{ 'notes.txt'='text' }
  New-TestZip "$negative/opendocument.pdf" @{ 'mimetype'='application/vnd.oasis.opendocument.text' }
  New-TestZip "$negative/misleading.pdf" @{ 'word/document.xml'='<document/>' }
  New-TestFile $negative 'legacy.pdf' '0M8R4KGxGuEAAAAAAAAAAA=='
  New-TestFile $negative 'unknown.pdf' 'AAAA'
  New-TestFile $negative 'truncated.docx' 'UEsDBA=='
  New-TestFile $negative 'partial.doc' 'JVBERi0xLjQKJSVFT0YK'
  New-TestPdf "$negative/bad-offset.doc"
  $badPdf = [IO.File]::ReadAllText("$negative/bad-offset.doc") -replace 'startxref\s+\d+', 'startxref 1'
  [IO.File]::WriteAllText("$negative/bad-offset.doc", $badPdf)
  New-TestPdf "$negative/invalid-root.xls"
  $badPdf = [IO.File]::ReadAllText("$negative/invalid-root.xls").Replace('/Root 1', '/Root 9')
  [IO.File]::WriteAllText("$negative/invalid-root.xls", $badPdf)
  $types = '[Content_Types].xml'
  $rels = '_rels/.rels'
  foreach ($case in @(
    'wrong-type','macro','template','vba','conflicting-types','two-mains','binary','absent','slideshow','properties',
    'missing-part','escaped-part','mixed-text','masked-namespace','invalid-id','wrong-body','empty-workbook',
    'wrong-target','wrong-rels-type','external','two-targets','wrong-root','broken','dtd','large','duplicate','encrypted'
  )) {
    $parts = Get-TestOfficeParts DOCX
    $path = "$negative/$case.xls"
    switch ($case) {
      'wrong-type' { $parts[$types] = $parts[$types].Replace('wordprocessingml.document','spreadsheetml.sheet') }
      'macro' { $parts[$types] = $parts[$types].Replace('openxmlformats-officedocument.wordprocessingml.document','ms-word.document.macroEnabled') }
      'template' { $parts[$types] = $parts[$types].Replace('document.main','template.main') }
      'slideshow' {
        $parts = Get-TestOfficeParts PPTX
        $parts[$types] = $parts[$types].Replace('presentation.main','slideshow.main')
      }
      'properties' { $parts['docProps/core.xml'] = '<info/>' + (' ' * 1MB) }
      'vba' { $parts['word/vbaProject.bin'] = 'test' }
      'binary' { $parts['xl/workbook.bin'] = 'test' }
      'conflicting-types' {
        $parts[$types] = $parts[$types].Replace('</Types>', '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/></Types>')
      }
      'two-mains' { $parts['xl/workbook.xml'] = (Get-TestOfficeParts XLSX)['xl/workbook.xml'] }
      'absent' { $parts.Remove($rels) }
      'missing-part' {
        $parts[$types] = $parts[$types].Replace('</Types>', '<Override PartName="/xl/workbook.xml" ContentType="application/xml"/></Types>')
      }
      'escaped-part' {
        $parts[$types] = $parts[$types].Replace('</Types>', '<Override PartName="/word/%64ocument.xml" ContentType="application/xml"/></Types>')
      }
      'mixed-text' { $parts[$rels] = $parts[$rels].Replace('</Relationships>', 'unexpected</Relationships>') }
      'masked-namespace' {
        $parts[$rels] = $parts[$rels].Replace('<Relationship ', '<Relationship xmlns="urn:wrong" NamespaceURI="http://schemas.openxmlformats.org/package/2006/relationships" ')
      }
      'invalid-id' { $parts[$rels] = $parts[$rels].Replace("Id='rId1'", "Id=' '") }
      'wrong-target' { $parts[$rels] = $parts[$rels].Replace('word/document.xml','xl/workbook.xml') }
      'wrong-rels-type' { $parts[$types] = $parts[$types].Replace('openxmlformats-package.relationships','other') }
      'external' { $parts[$rels] = $parts[$rels].Replace('Target=',"TargetMode='External' Target=") }
      'two-targets' {
        $parts[$rels] = $parts[$rels].Replace('</Relationships>', "<Relationship Id='rId2' Type='http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument' Target='word/document.xml'/></Relationships>")
      }
      'wrong-root' { $parts['word/document.xml'] = (Get-TestOfficeParts XLSX)['xl/workbook.xml'] }
      'wrong-body' {
        $parts['word/document.xml'] = '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"/></w:document>'
      }
      'empty-workbook' {
        $parts = Get-TestOfficeParts XLSX
        $parts['xl/workbook.xml'] = '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"/>'
      }
      'broken' { $parts['word/document.xml'] += '<broken>' }
      'dtd' { $parts[$rels] = '<!DOCTYPE Relationships SYSTEM "file:///not-read">' + $parts[$rels] }
      'large' { $parts[$types] += (' ' * 512KB) }
      'duplicate' { $parts = @($parts.GetEnumerator()) + @{Key=$rels; Value=$parts[$rels]} }
    }
    New-TestZip $path $parts
    if ($case -eq 'encrypted') {
      # Set the local and central encryption flags without relying on a ZIP utility.
      $bytes = [IO.File]::ReadAllBytes($path)
      $central = [BitConverter]::ToUInt32($bytes, $bytes.Length - 6)
      $bytes[6] = $bytes[6] -bor 1
      $bytes[$central + 8] = $bytes[$central + 8] -bor 1
      [IO.File]::WriteAllBytes($path, $bytes)
    }
  }
  foreach ($file in (Get-ChildItem -LiteralPath $negative)) {
    $signature = Get-ExtensionSignature $file.FullName
    if ($signature.Format -or !$signature.Reason) { throw "Unexpected format evidence for '$($file.Name)'." }
  }
  if (!$exifTool) {
    Write-Host 'PASS: missing dependency and format protocol; SKIP: real image and document tests (ExifTool not on PATH).'
    return
  }

  & {
    $unchanged = @(Get-ChildItem -LiteralPath $negative -Name | Sort-Object)
    $warnings = @(& $tool -Path $negative -FileType Document *>&1 | Where-Object { $_ -is [Management.Automation.WarningRecord] })
    if ($warnings.Count -ne $unchanged.Count) { throw 'Expected one warning per unsupported document.' }
    Assert-SameLines @(Get-ChildItem -LiteralPath $negative -Name | Sort-Object) $unchanged

    $docs = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Documents')).FullName
    $folder = [IO.Directory]::CreateDirectory((Join-Path $docs $chinese)).FullName
    $expected = @{
      'Report.doc'='Report.pdf'; "Letter-$chinese.pdf"="Letter-$chinese.docx"
      'Data.xls'='Data.xlsx'; 'Slides.ppt'='Slides.pptx'
    }
    New-TestPdf "$folder/Report.doc"
    # Preserve the first xref entry and offsets, but invalidate later entry flags.
    $broken = [IO.File]::ReadAllText("$folder/Report.doc").Replace(' 00000 n ', ' 00000 ? ')
    $invalidPdfs = @('Broken.pdf', "Broken-$chinese.doc")
    foreach ($name in $invalidPdfs) {
      [IO.File]::WriteAllText((Join-Path $folder $name), $broken, [Text.Encoding]::ASCII)
    }
    New-TestZip "$folder/Letter-$chinese.pdf" (Get-TestOfficeParts DOCX)
    New-TestZip "$folder/Data.xls" (Get-TestOfficeParts XLSX)
    New-TestZip "$folder/Slides.ppt" (Get-TestOfficeParts PPTX)
    foreach ($format in 'PDF','DOCX','XLSX','PPTX') {
      foreach ($name in "Upper.$format", "lower.$($format.ToLowerInvariant())") {
        if ($format -eq 'PDF') { New-TestPdf "$folder/$name" }
        else { New-TestZip "$folder/$name" (Get-TestOfficeParts $format) }
      }
    }
    New-TestPdf "$folder/Scan.jpg" -XrefStream
    New-TestPdf "$folder/icon.ico"
    foreach ($dir in 'Protected','node_modules') {
      $subdir = [IO.Directory]::CreateDirectory((Join-Path $docs $dir))
      New-TestPdf (Join-Path $subdir.FullName 'Keep.doc')
    }
    $baseline = Join-Path $fixture.FullName 'documents.manifest.json'
    & $manifestTool -Path $docs -Mode Create -ManifestPath $baseline
    if ($LASTEXITCODE -ne 0) { throw 'Document manifest creation failed.' }
    $options = @{ Path=$docs; FileType='Document'; Recurse=$true; OnCollision='Stop'; SkipCommonFiles=$true; ExcludeNames='Protected' }
    $before = @{}
    foreach ($name in (Get-ChildItem -LiteralPath $folder -Name)) { $before[$name] = Get-Fingerprint $folder $name }
    $lock = [IO.File]::Open("$folder/Data.xls", 'Open', 'Read', 'None')
    try {
      $blocked = $false
      try { & $tool @options } catch [IO.IOException] { $blocked = $true }
      if (!$blocked) { throw 'An unreadable Office package did not stop preflight.' }
    } finally { $lock.Dispose() }
    Assert-SameLines @(Get-ChildItem -LiteralPath $folder -Name | Sort-Object) @($before.Keys | Sort-Object)
    $changes = @($expected.GetEnumerator() | ForEach-Object {
      "$([IO.Path]::Combine($chinese, $_.Key)) -> $([IO.Path]::Combine($chinese, $_.Value))"
    } | Sort-Object)
    $preview = @(& $tool @options -WhatIf *>&1 | ForEach-Object { "$_" })
    Assert-SameLines @($preview -clike '[[]PREVIEW[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object) $changes
    Assert-SameLines @(Get-ChildItem -LiteralPath $folder -Name | Sort-Object) @($before.Keys | Sort-Object)
    foreach ($name in $before.Keys) {
      if ((Get-Fingerprint $folder $name) -cne $before[$name]) { throw "Preview changed '$name'." }
    }
    $apply = @(& $tool @options *>&1 | ForEach-Object { "$_" })
    foreach ($name in $invalidPdfs) {
      $message = "[SKIPPED] File: $(Join-Path $folder $name) (Invalid xref table)"
      if ($preview -cnotcontains $message -or $apply -cnotcontains $message) { throw "Missing PDF skip: $message" }
    }
    Assert-SameLines @($apply -clike '[[]RENAMED[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object) $changes
    & $manifestTool -Path $docs -Mode Verify -ManifestPath $baseline -Strict
    if ($LASTEXITCODE -ne 0) { throw 'Document verification failed.' }
    & $tool -Path $folder -FileType Image
    if (![IO.File]::Exists("$folder/Scan.pdf")) { throw 'Image filter missed the mislabeled PDF with an xref stream.' }
    $expected['Scan.jpg'] = 'Scan.pdf'
    & $tool -Path $docs -Recurse -ExcludeNames Protected
    $finalNames = @(foreach ($name in $before.Keys) {
      $target = if ($expected.ContainsKey($name)) { $expected[$name] } else { $name }
      if ((Get-Fingerprint $folder $target) -cne $before[$name]) { throw "Lost or modified '$target'." }
      $target
    })
    Assert-SameLines @(Get-ChildItem -LiteralPath $folder -Name | Sort-Object) @($finalNames | Sort-Object)
    foreach ($dir in 'Protected','node_modules') {
      Assert-SameLines @(Get-ChildItem -LiteralPath (Join-Path $docs $dir) -Name) @('Keep.doc')
    }

    $copies = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Copies')).FullName
    foreach ($name in 'Copy.pdf','Copy.doc','Copy.xls') { New-TestPdf "$copies/$name" }
    Assert-Fails { & $tool -Path $copies -FileType Document } 'Rename collision detected'
    Assert-SameLines @(Get-ChildItem -LiteralPath $copies -Name | Sort-Object) @('Copy.doc','Copy.pdf','Copy.xls')
    & $tool -Path $copies -FileType Document -OnCollision SuffixByNumber
    if (@(Get-ChildItem -LiteralPath $copies -Name).Count -ne 3) { throw 'Document copy count changed.' }
    foreach ($name in 'Copy.pdf','Copy_2.pdf','Copy_3.pdf') {
      if ((Get-Fingerprint $copies $name) -cne $before['Report.doc']) { throw "Lost or modified '$name'." }
    }
    Write-Host 'PASS: PDF, DOCX, XLSX and PPTX extension correction and strict content verification.'
  }

  $unicode = "Caf$([char]0x00E9) [1]"
  $nested = [IO.Directory]::CreateDirectory((Join-Path $root 'Nested.jpeg')).FullName
  $excluded = [IO.Directory]::CreateDirectory((Join-Path $root 'Protected')).FullName
  $defaultExcluded = [IO.Directory]::CreateDirectory((Join-Path $root 'node_modules')).FullName
  New-TestFile $root "$unicode.jpeg" $png
  New-TestFile $root 'JPEG.png' $jpeg
  # Populate only the temporary PNG before recording the baseline. Use a
  # relative name so native argument encoding cannot alter the Unicode path.
  New-TestFile $root 'Ancestors.png' $png
  $start = [Diagnostics.ProcessStartInfo]::new($exifTool.Source)
  $start.UseShellExecute = $false
  $start.WorkingDirectory = $root
  $start.Arguments = '-config "" -q -overwrite_original -sep , -XMP-photoshop:DocumentAncestors=' +
    ((1..1001) -join ',') + ' Ancestors.png'
  $writer = [Diagnostics.Process]::Start($start)
  try {
    $writer.WaitForExit()
    if ($writer.ExitCode) { throw 'Could not create the DocumentAncestors PNG fixture.' }
  } finally { $writer.Dispose() }
  [IO.File]::Copy((Join-Path $root 'Ancestors.png'), (Join-Path $root 'AncestorsMismatch.jpg'))
  # Build an APP13 segment with an IPTC ObjectName and a deliberately stale
  # Photoshop IPTCDigest. Both temporary copies use the same JPEG bytes.
  $ascii = [Text.Encoding]::ASCII
  $app13 = $ascii.GetBytes("Photoshop 3.0" + [char]0) +
    $ascii.GetBytes('8BIM') + [byte[]](4,4,0,0,0,0,0,6,28,2,5,0,1,65) +
    $ascii.GetBytes('8BIM') + [byte[]](4,37,0,0,0,0,0,16) + [byte[]]::new(16)
  $bytes = [Convert]::FromBase64String($jpeg)
  . (Join-Path $PSScriptRoot 'photoshop-irb-fixture.ps1')
  $irbJpeg = New-TestIrbJpeg $bytes
  foreach ($name in 'Resource.jpg','ResourceMismatch.png') {
    [IO.File]::WriteAllBytes((Join-Path $root $name), $irbJpeg)
  }
  # Complete APP1 segment with an EXIF identifier but no valid TIFF header.
  $malformed = [byte[]](255,225,0,11,69,120,105,102,0,0,0,0,0)
  foreach ($name in 'Segment.jpeg','SegmentMismatch.png') {
    [IO.File]::WriteAllBytes((Join-Path $root $name), ($bytes[0..1] + $malformed + $bytes[2..($bytes.Length - 1)]))
  }
  # APP1 with an invalid eight-byte encoding marker in EXIF UserComment.
  $app1 = [Convert]::FromBase64String('/+EAQEV4aWYAAElJKgAIAAAAAQBphwQAAQAAABoAAAAAAAAAAQCGkgcADAAAACwAAAAAAAAASU5WQUxJRCF0ZXN0')
  [IO.File]::WriteAllBytes((Join-Path $root 'Comment.png'), ($bytes[0..1] + $app1 + $bytes[2..($bytes.Length - 1)]))
  # GPS IFD with the same invalid encoding marker in GPSProcessingMethod.
  $gpsApp1 = [Convert]::FromBase64String('/+EAQEV4aWYAAElJKgAIAAAAAQAliAQAAQAAABoAAAAAAAAAAQAbAAcADAAAACwAAAAAAAAASU5WQUxJRCF0ZXN0')
  [IO.File]::WriteAllBytes((Join-Path $root 'GPS.png'), ($bytes[0..1] + $gpsApp1 + $bytes[2..($bytes.Length - 1)]))
  # JPEG APP2: one 132-byte ICC profile declaring 548 bytes (0x0224).
  $profile = [byte[]]::new(132)
  $profile[2] = 2
  $profile[3] = 0x24
  $ascii.GetBytes('acsp').CopyTo($profile, 36)
  $app2 = [byte[]](255,226,0,148) + $ascii.GetBytes('ICC_PROFILE') + [byte[]](0,1,1) + $profile
  foreach ($name in 'Profile.JPG','ProfileMismatch.png') {
    [IO.File]::WriteAllBytes((Join-Path $root $name), ($bytes[0..1] + $app2 + $bytes[2..($bytes.Length - 1)]))
  }
  $stale = [byte[]](255,216,255,237,0,($app13.Length + 2)) + $app13 + $bytes[2..($bytes.Length - 1)]
  foreach ($name in 'Digest.JPG','Mismatch.png') {
    [IO.File]::WriteAllBytes((Join-Path $root $name), $stale)
  }
  New-TestFile $root 'Web.jpg' $webp
  New-TestFile $root 'Extended.jpg' $extended
  New-TestFile $root 'Extended-lower.webp' $extended
  New-TestFile $root 'Extended-upper.WEBP' $extended
  # Keep VP8X and VP8, replacing XMP with an EXIF chunk that incorrectly
  # prefixes an empty TIFF directory with the JPEG-style Exif + two NULs.
  $headerWebP = [byte[]]([Convert]::FromBase64String($extended)[0..85] +
    $ascii.GetBytes('EXIF') + @(20,0,0,0) + $ascii.GetBytes('Exif') +
    @(0,0, 73,73,42,0,8,0,0,0, 0,0, 0,0,0,0))
  $headerWebP[4] = $headerWebP.Length - 8
  $headerWebP[20] = 8
  foreach ($name in 'Header.webp','Header-upper.WEBP','HeaderMismatch.jpg') {
    [IO.File]::WriteAllBytes((Join-Path $root $name), $headerWebP)
  }
  New-TestFile $root 'Lossless.jpg' $lossless
  $heicFixture = Join-Path $PSScriptRoot 'fixtures/heic/failure_magick.HEIC'
  foreach ($name in "$chinese.jpeg",'HEIC-lower.heic','HEIC-upper.HEIC') {
    [IO.File]::Copy($heicFixture, (Join-Path $root $name))
  }
  [IO.File]::Copy((Join-Path $PSScriptRoot 'fixtures/mp4/flower.mp4'), (Join-Path $root 'Video.jpeg'))
  # Negative ftyp fixtures isolate brand evidence from ExifTool's own parser.
  $boxCases = [ordered]@{
    'Generic.jpeg' = @(24, 'mif1', 'mif1heic')
    'Conflict.jpeg' = @(24, 'heic', 'heicavif')
    'Truncated.jpeg' = @(64, 'heic', 'mif1heic')
    'Misaligned.jpeg' = @(23, 'heic', 'mif1heic')
    'Missing-brand.jpeg' = @(24, 'heic', 'mif1miaf')
    'Missing-meta.jpeg' = @(24, 'heic', 'mif1heic')
    'AVIF.jpeg' = @(24, 'avif', 'mif1avif')
  }
  foreach ($name in $boxCases.Keys) {
    $size, $major, $brands = $boxCases[$name]
    $box = [byte[]](@(0,0,0,$size) + [Text.Encoding]::ASCII.GetBytes("ftyp$major") + @(0,0,0,0) +
      [Text.Encoding]::ASCII.GetBytes($brands) + @(0,0,0,8,102,114,101,101))
    [IO.File]::WriteAllBytes((Join-Path $root $name), $box)
  }
  New-TestFile $root 'Alias.jpeg' $jpeg
  New-TestFile $root 'Alias.jpe' $jpeg
  New-TestFile $root 'Case.JPG' $jpeg
  New-TestFile $root 'Case.PNG' $png
  $oddExtension = "NonAlias.jp$([char]0x00AD)g"
  New-TestFile $root $oddExtension $jpeg
  New-TestFile $root 'typeless' $png
  New-TestFile $root 'Unknown.jpg' 'dGV4dA=='
  New-TestFile $root 'Empty.jpg' ''
  New-TestFile $root 'Wave.jpg' $wave
  New-TestFile $root 'original-filter.txt' $png
  New-TestFile $root 'icon.ico' $png
  New-TestFile $nested 'child.jpeg' $png
  New-TestFile $excluded 'custom.jpeg' $png
  New-TestFile $defaultExcluded 'default.jpeg' $png
  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    New-TestFile $root '.hidden.jpeg' $png
    $null = New-Item -ItemType SymbolicLink -Path (Join-Path $root 'symlink.jpeg') -Target (Join-Path $root 'Case.PNG')
  }

  $baseline = Join-Path $fixture.FullName 'original.manifest.json'
  $null = & $manifestTool -Path $root -Mode Create -ManifestPath $baseline
  if ($LASTEXITCODE -ne 0) { throw 'Manifest creation failed.' }
  $originalBaseline = Get-Fingerprint $fixture.FullName 'original.manifest.json'
  $null = & $manifestTool -Path $root -Mode Verify -ManifestPath $baseline -Strict
  if ($LASTEXITCODE -ne 0) { throw 'Initial strict manifest verification failed.' }

  # Assert ExifTool actually emits the label that caused the false disagreement,
  # using the shared Unicode-safe transport on the original misnamed files.
  $extendedPath = Join-Path $root 'Extended.jpg'
  $heicPath = Join-Path $root "$chinese.jpeg"
  $records = Read-ExifToolFormats $exifTool.Source @($extendedPath, $heicPath)
  if ($records[$extendedPath].'File:FileType' -cne 'Extended WEBP' -or
      $records[$heicPath].'File:FileType' -cne 'HEIC' -or $records[$heicPath].'File:MIMEType' -cne 'image/heic') {
    throw 'Real fixtures did not produce the expected ExifTool format reports.'
  }
  $expected = [ordered]@{
    'Mismatch.png'='Mismatch.jpg'
    'Comment.png'='Comment.jpg'
    'GPS.png'='GPS.jpg'
    'ProfileMismatch.png'='ProfileMismatch.jpg'
    'SegmentMismatch.png'='SegmentMismatch.jpg'
    'ResourceMismatch.png'='ResourceMismatch.jpg'
    'HeaderMismatch.jpg'='HeaderMismatch.webp'
    'AncestorsMismatch.jpg'='AncestorsMismatch.png'
    "$unicode.jpeg"="$unicode.png"; 'JPEG.png'='JPEG.jpg'; 'Web.jpg'='Web.webp'
    'Extended.jpg'='Extended.webp'; 'Lossless.jpg'='Lossless.webp'; "$chinese.jpeg"="$chinese.heic"
  }
  $before = @{}
  foreach ($name in $expected.Keys) { $before[$name] = Get-Fingerprint $root $name }
  $names = @(Get-ChildItem -LiteralPath $root -Force -Name | Sort-Object)
  $preview = @(& $tool -Path $root -FileType Image -WhatIf *>&1 | ForEach-Object { "$_" })
  $previewChanges = @($preview -clike '[[]PREVIEW[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object)
  $expectedChanges = @($expected.GetEnumerator() | ForEach-Object { "$($_.Key) -> $($_.Value)" } | Sort-Object)
  Assert-SameLines $previewChanges $expectedChanges
  if (@($preview -clike 'Elapsed: *').Count -ne 1) { throw 'Expected one preview elapsed-time line.' }
  Assert-SameLines @(Get-ChildItem -LiteralPath $root -Force -Name | Sort-Object) $names
  $expectedWarnings = @{
    'Unknown.jpg'='unknown file signature'; 'Wave.jpg'='recognized but unsupported format: WAVE'
    'Video.jpeg'='recognized but unsupported format: MP4'; 'AVIF.jpeg'='recognized but unsupported format: AVIF'
    'Generic.jpeg'='ambiguous or unsupported ISO BMFF brand'; 'Conflict.jpeg'='ambiguous HEIC file type box'
    'Truncated.jpeg'='ambiguous or incomplete ISO BMFF file type box'
    'Misaligned.jpeg'='ambiguous or incomplete ISO BMFF file type box'
    'Missing-brand.jpeg'='insufficient HEIC evidence'
    'Missing-meta.jpeg'='insufficient HEIC evidence'
  }
  foreach ($name in $expectedWarnings.Keys) {
    if (!($preview -like "*$name*unchanged: $($expectedWarnings[$name])*")) { throw "Missing format warning for '$name'." }
  }
  foreach ($name in $expected.Keys) {
    if ((Get-Fingerprint $root $name) -cne $before[$name]) { throw "Preview modified '$name'." }
  }
  $apply = @(& $tool -Path $root -FileType Image *>&1 | ForEach-Object { "$_" })
  $appliedChanges = @($apply -clike '[[]RENAMED[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object)
  Assert-SameLines $appliedChanges $previewChanges
  $diagnostics = @{'Digest.JPG'=$digestWarning; 'Mismatch.png'=$digestWarning; 'Comment.png'=$commentWarning; 'GPS.png'=$gpsWarning}
  $diagnostics['Profile.JPG'] = $diagnostics['ProfileMismatch.png'] = $iccWarning
  $diagnostics['Segment.jpeg'] = $diagnostics['SegmentMismatch.png'] = $app1Warning
  $diagnostics['Resource.jpg'] = $diagnostics['ResourceMismatch.png'] = $irbWarning
  $diagnostics['Header.webp'] = $diagnostics['Header-upper.WEBP'] = $diagnostics['HeaderMismatch.jpg'] = $headerWarning
  $diagnostics['Ancestors.png'] = $diagnostics['AncestorsMismatch.jpg'] = $ancestorsWarning
  foreach ($name in $diagnostics.Keys) {
    $message = "ExifTool warning for '$(Join-Path $root $name)': $($diagnostics[$name])"
    if ($preview -cnotcontains $message -or $apply -cnotcontains $message) { throw "Missing diagnostic: $message" }
  }
  if (@($apply -clike 'Elapsed: *').Count -ne 1) { throw 'Expected one apply elapsed-time line.' }
  foreach ($name in $expected.Keys) {
    if ([IO.File]::Exists((Join-Path $root $name)) -or (Get-Fingerprint $root $expected[$name]) -cne $before[$name]) {
      throw "Rename did not preserve the SHA-256 and size of '$name'."
    }
  }
  $null = & $tool -Path $root -Recurse -ExcludeNames Protected -WarningAction SilentlyContinue
  $again = @(& $tool -Path $root -Recurse -ExcludeNames Protected -WarningAction SilentlyContinue *>&1)
  if (($again -join ' ') -notlike '*No file extensions need changes.*') { throw 'Repeated run was not a no-op.' }
  $currentFiles = @(Get-ChildItem -LiteralPath $root -Force -File -Name)
  $unchanged = 'Ancestors.png','Digest.JPG','Profile.JPG','Segment.jpeg','Alias.jpeg','Alias.jpe','Case.JPG','Case.PNG','typeless','Empty.jpg','icon.ico','original-filter.png','NonAlias.jpg',
    'Resource.jpg','Extended-lower.webp','Extended-upper.WEBP','Header.webp','Header-upper.WEBP','HEIC-lower.heic','HEIC-upper.HEIC'
  foreach ($name in ($unchanged + @($expectedWarnings.Keys))) {
    if ([Array]::IndexOf($currentFiles, $name) -lt 0) {
      throw "Expected '$name' with exact spelling."
    }
  }
  if (![IO.File]::Exists((Join-Path $nested 'child.png')) -or
      ![IO.File]::Exists((Join-Path $excluded 'custom.jpeg')) -or
      ![IO.File]::Exists((Join-Path $defaultExcluded 'default.jpeg'))) { throw 'Recursive or excluded directory scope was incorrect.' }
  if ([IO.Path]::DirectorySeparatorChar -eq '/' -and
      (![IO.File]::Exists((Join-Path $root '.hidden.jpeg')) -or ![IO.File]::Exists((Join-Path $root 'symlink.jpeg')))) {
    throw 'Hidden file or symlink was renamed.'
  }
  $optOut = @(& $tool -Path $root -Recurse -NoDefaultExclusions -SkipCommonFiles:$false -ExcludeNames Protected -WhatIf *>&1) -join ' '
  if ($optOut -notlike '*icon.ico -> icon.png*' -or $optOut -notlike '*default.jpeg*default.png*' -or $optOut -like '*custom.jpeg ->*') {
    throw 'Exclusion opt-outs did not preserve the explicit exclusion.'
  }
  $null = & $manifestTool -Path $root -Mode Verify -ManifestPath $baseline -Strict
  if ($LASTEXITCODE -ne 0 -or (Get-Fingerprint $fixture.FullName 'original.manifest.json') -cne $originalBaseline) {
    throw 'Strict verification did not preserve the original baseline and content inventory.'
  }

  $collision = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Collisions')).FullName
  $collisionExpected = [ordered]@{ 'PHOTO.jpe'='PHOTO_4.png'; 'PHOTO.jpeg'='PHOTO_5.png'; 'PHOTO_3.jpg'='PHOTO_3.png'; 'Other.jpeg'='Other.png' }
  foreach ($name in $collisionExpected.Keys) { New-TestFile $collision $name $png }
  # Different embedded text makes the colliding image copies distinguishable.
  New-TestFile $collision 'PHOTO.jpe' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAACnRFWHROYW1lAGZpcnN0+w4HNAAAAAxJREFUeJxj+M/AAAADAQEAyf6S7wAAAABJRU5ErkJggg=='
  New-TestFile $collision 'PHOTO.jpeg' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAAC3RFWHROYW1lAHNlY29uZGLNXmIAAAAMSURBVHicY/jPwAAAAwEBAMn+ku8AAAAASUVORK5CYII='
  New-TestFile $collision 'photo.PNG' $png
  New-TestFile $collision 'PHOTO_2.PNG' $png
  $before = @{}
  foreach ($name in (Get-ChildItem -LiteralPath $collision -Name)) { $before[$name] = Get-Fingerprint $collision $name }
  Assert-Fails { & $tool -Path $collision } 'Rename collision detected'
  Assert-SameLines @(Get-ChildItem -LiteralPath $collision -Name | Sort-Object) @($before.Keys | Sort-Object)
  $preview = @(& $tool -Path $collision -OnCollision SuffixByNumber -WhatIf *>&1 | ForEach-Object { "$_" })
  $apply = @(& $tool -Path $collision -OnCollision SuffixByNumber *>&1 | ForEach-Object { "$_" })
  $changes = @($collisionExpected.GetEnumerator() | ForEach-Object { "$($_.Key) -> $($_.Value)" } | Sort-Object)
  Assert-SameLines @($preview -clike '[[]PREVIEW[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object) $changes
  Assert-SameLines @($apply -clike '[[]RENAMED[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object) $changes
  foreach ($name in $before.Keys) {
    $final = if ($collisionExpected.Contains($name)) { $collisionExpected[$name] } else { $name }
    if ((Get-Fingerprint $collision $final) -cne $before[$name]) { throw "Collision handling lost or modified '$name'." }
  }
  if (@(Get-ChildItem -LiteralPath $collision -Name).Count -ne $before.Count) { throw 'Collision handling changed the copy count.' }
  $again = @(& $tool -Path $collision -OnCollision SuffixByNumber *>&1) -join ' '
  if ($again -notlike '*No file extensions need changes.*') { throw 'Collision rerun was not a no-op.' }

  $confirm = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Confirm')).FullName
  New-TestFile $confirm 'Extended.jpg' $extended
  $engine = (Get-Process -Id $PID).Path
  $arguments = @('-NoProfile','-File',$tool,'-Path',$confirm,'-Confirm')
  $before = Get-Fingerprint $confirm 'Extended.jpg'
  $declined = @('n' | & $engine @arguments)
  if ($LASTEXITCODE -ne 0 -or ($declined -join ' ') -notlike '*Renamed 0 file(s).*' -or
      (Get-Fingerprint $confirm 'Extended.jpg') -cne $before) { throw "Unexpected declined rename: $declined" }
  $accepted = @('y' | & $engine @arguments)
  if ($LASTEXITCODE -ne 0 -or ($accepted -join ' ') -notlike '*Renamed 1 file(s).*' -or
      (Get-Fingerprint $confirm 'Extended.webp') -cne $before) { throw "Unexpected approved rename: $accepted" }

  # A JPEG header followed by a truncated APP1 segment is identifiable but
  # produces an actual ExifTool diagnostic. One bad read invalidates the plan.
  $diagnostic = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Diagnostics')).FullName
  New-TestFile $diagnostic 'ready.jpeg' $png
  [IO.File]::WriteAllBytes((Join-Path $diagnostic 'bad.png'), [byte[]](0xFF,0xD8,0xFF,0xE1,0,250,0x45,0x78,0x69,0x66,0,0,0,0,0))
  $badBefore = Get-Fingerprint $diagnostic 'bad.png'
  $readyBefore = Get-Fingerprint $diagnostic 'ready.jpeg'
  Assert-Fails { & $tool -Path $diagnostic } 'ExifTool format read failed'
  Assert-SameLines @(Get-ChildItem -LiteralPath $diagnostic -Force -Name | Sort-Object) @('bad.png','ready.jpeg')
  if ((Get-Fingerprint $diagnostic 'bad.png') -cne $badBefore -or (Get-Fingerprint $diagnostic 'ready.jpeg') -cne $readyBefore) {
    throw 'Unexpected diagnostics modified a source file.'
  }
  Write-Host 'PASS: batch extension correction with real JPEG, PNG, WebP, HEIC, MP4, and RIFF/WAVE fixtures.'
} finally {
  Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
}
