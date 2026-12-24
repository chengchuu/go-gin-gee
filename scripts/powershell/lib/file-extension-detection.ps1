. (Join-Path $PSScriptRoot 'exiftool-read.ps1')
. (Join-Path $PSScriptRoot 'exiftool-warnings.ps1')
. (Join-Path $PSScriptRoot 'document-extension-detection.ps1')

function Get-IsoBoxSize([byte[]]$Header) {
  return ([long]$Header[0] -shl 24) + ([long]$Header[1] -shl 16) + ([long]$Header[2] -shl 8) + $Header[3]
}

function Test-IsoImageMetadataBox([IO.BinaryReader]$Reader) {
  $stream = $Reader.BaseStream
  # Skip ordinary top-level boxes by size, without reading their payloads.
  for ($i = 0; $i -lt 32; $i++) {
    $offset = $stream.Position
    $header = $Reader.ReadBytes(8)
    if ($header.Length -ne 8) { return $false }
    $size = Get-IsoBoxSize $header
    if ($size -lt 8 -or $size -gt ($stream.Length - $offset)) { return $false }
    # A full-box header and at least one child header must fit.
    if ([Text.Encoding]::ASCII.GetString($header, 4, 4) -ceq 'meta') { return $size -ge 20 }
    $stream.Position = $offset + $size
  }
  return $false
}

function Get-IsoImageSignature([IO.BinaryReader]$Reader, [byte[]]$Header) {
  $size = Get-IsoBoxSize $Header
  # Only examine an ordinary, bounded first ftyp box with a complete brand
  # list and space for a subsequent box header. Do not scan for stray brands.
  if ($size -lt 16 -or $size -gt 4096 -or ($size % 4) -ne 0 -or $size -gt ($Reader.BaseStream.Length - 8)) {
    return @{ Reason = 'ambiguous or incomplete ISO BMFF file type box (ftyp)' }
  }
  $Reader.BaseStream.Position = 0
  $box = $Reader.ReadBytes([int]$size)
  if ($box.Length -ne $size) { return @{ Reason = 'incomplete ISO BMFF file type box (ftyp)' } }
  $ascii = [Text.Encoding]::ASCII
  $major = $ascii.GetString($box, 8, 4)
  $compatible = @(for ($offset = 16; $offset -lt $size; $offset += 4) {
    $ascii.GetString($box, $offset, 4)
  })
  if ([string]::Equals($major, 'heic', [StringComparison]::Ordinal)) {
    # Accept HEVC still-image and structural brands, not sequence or other
    # codec brands. Require an explicit compatible HEVC still-image brand.
    $allowed = @('heic','heix','mif1','mif2','miaf','MiHB','MiHA','MiHE','tmap')
    $hasStillBrand = $false
    foreach ($brand in $compatible) {
      if ([Array]::IndexOf($allowed, $brand) -lt 0) {
        if ($brand -cnotmatch '\A[\x20-\x7e]{4}\z') { return @{ Reason = 'malformed HEIC compatible brand' } }
        return @{ Reason = "ambiguous HEIC file type box (unexpected compatible brand '$brand')" }
      }
      if ($brand -cmatch '\Ahei[cx]\z') { $hasStillBrand = $true }
    }
    if (!$hasStillBrand) { return @{ Reason = 'insufficient HEIC evidence (no compatible HEVC still-image brand)' } }
    if (!(Test-IsoImageMetadataBox $Reader)) { return @{ Reason = 'insufficient HEIC evidence (no complete top-level meta box found)' } }
    return @{ Format = 'HEIC' }
  }
  switch -CaseSensitive ($major) {
    { $_ -cin 'avif','avis' } { return @{ Reason = 'recognized but unsupported format: AVIF' } }
    { $_ -cin 'mp41','mp42' } { return @{ Reason = 'recognized but unsupported format: MP4' } }
    'qt  ' { return @{ Reason = 'recognized but unsupported format: QuickTime' } }
    { $_ -cin 'hevc','hevx' } { return @{ Reason = 'recognized but unsupported format: HEVC image sequence' } }
    'heix' { return @{ Reason = 'recognized but unsupported format: HEIF (heix major brand)' } }
    default {
      if ($major -cnotmatch '\A[\x20-\x7e]{4}\z') { return @{ Reason = 'malformed ISO BMFF major brand' } }
      return @{ Reason = "ambiguous or unsupported ISO BMFF brand '$major'" }
    }
  }
}

# Do not infer a subtype from a generic container signature or from the filename.
function Get-ExtensionSignature([string]$Path) {
  $stream = [IO.File]::OpenRead($Path)
  $reader = [IO.BinaryReader]::new($stream)
  try {
    $header = $reader.ReadBytes(20)
    $hex = [BitConverter]::ToString($header)
    if ($hex.StartsWith('25-50-44-46-2D')) { return Get-PdfSignature $reader $header }
    if ($hex.StartsWith('50-4B-03-04')) { return Get-OfficeSignature $reader }
    if ($hex.StartsWith('50-4B-05-06')) { return @{ Reason = 'recognized but unsupported format: empty ZIP' } }
    if ($hex.StartsWith('D0-CF-11-E0-A1-B1-1A-E1')) { return @{ Reason = 'recognized but unsupported format: compound document' } }
    if ($hex -cmatch '\AFF-D8-FF(?:-|\z)') {
      if ($header.Length -ge 12) { return @{ Format = 'JPEG' } }
      return @{ Reason = 'incomplete JPEG signature' }
    }
    if ($hex -cmatch '\A89-50-4E-47-0D-0A-1A-0A(?:-|\z)') {
      if ($stream.Length -ge 33 -and $hex.StartsWith('89-50-4E-47-0D-0A-1A-0A-00-00-00-0D-49-48-44-52-', [StringComparison]::Ordinal)) {
        return @{ Format = 'PNG' }
      }
      return @{ Reason = 'ambiguous or incomplete PNG header' }
    }
    if ($header.Length -ge 8 -and [Text.Encoding]::ASCII.GetString($header, 4, 4) -ceq 'ftyp') {
      return Get-IsoImageSignature $reader $header
    }
    if ($hex -cmatch '\A52-49-46-46(?:-|\z)') {
      if ($header.Length -ge 12) {
        $form = [Text.Encoding]::ASCII.GetString($header, 8, 4)
        if ($form -ceq 'WAVE') { return @{ Reason = 'recognized but unsupported format: WAVE' } }
        if ($form -ceq 'AVI ') { return @{ Reason = 'recognized but unsupported format: AVI' } }
        if ($form -ceq 'WEBP' -and $header.Length -eq 20) {
          $chunk = [Text.Encoding]::ASCII.GetString($header, 12, 4)
          $stream.Position = 4
          $riffSize = [long]$reader.ReadUInt32()
          $stream.Position = 16
          $chunkSize = [long]$reader.ReadUInt32()
          if ($chunk -cin 'VP8 ','VP8L','VP8X' -and $chunkSize -gt 0 -and
              (12 + $chunkSize + ($chunkSize % 2)) -le $riffSize -and ($riffSize + 8) -le $stream.Length -and
              ($chunk -cne 'VP8X' -or $chunkSize -eq 10)) { return @{ Format = 'WEBP' } }
        }
      }
      return @{ Reason = 'ambiguous or incomplete RIFF signature' }
    }
    return @{ Reason = 'unknown file signature' }
  } finally { $reader.Dispose() }
}

function Test-ExtensionIdentification([string]$Signature, [string]$MimeType, $Record) {
  $reported = $Record.'File:FileType'
  if ($reported -cmatch '\A(?:Extended WEBP|WEBP \(lossless\))\z') { $reported = 'WEBP' }
  return [string]::Equals($reported, $Signature, [StringComparison]::Ordinal) -and
    [string]::Equals($Record.'File:MIMEType', $MimeType, [StringComparison]::Ordinal)
}

function Read-ExifToolFormats([string]$Application, [string[]]$Paths) {
  $result = Invoke-ExifToolRead $Application $Paths '-fast2 -FileType -MIMEType'
  if ($result.ExitCode -ne 0 -or ![string]::IsNullOrWhiteSpace($result.ErrorText)) {
    throw "ExifTool format read failed (exit $($result.ExitCode)): $($result.ErrorText.Trim()) $($result.Json)"
  }
  $requested = [Collections.Generic.HashSet[string]]::new($Paths, [StringComparer]::Ordinal)
  $records = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
  foreach ($record in (Read-ExifToolRecords $result.Json 'format')) {
    if (!$record.SourceFile -or ![IO.Path]::IsPathRooted($record.SourceFile) -or
        ([IO.Path]::DirectorySeparatorChar -eq '\' -and [IO.Path]::GetPathRoot($record.SourceFile).Length -lt 3)) {
      throw 'ExifTool format read failed: expected an absolute SourceFile.'
    }
    $path = [IO.Path]::GetFullPath($record.SourceFile)
    if (!$requested.Contains($path) -or $records.ContainsKey($path)) {
      throw "ExifTool format read failed: unexpected or duplicate result for '$path'."
    }
    $skipReason = $null
    $warnings = foreach ($property in $record.PSObject.Properties) {
      if ($property.Name -match '\AExifTool:(?:Copy[0-9]+:)?(Warning|Error)\z') {
        $kind = if ($Matches[1] -eq 'Warning') { Get-ExifToolWarningKind $property.Value }
        if ($kind -ceq 'InvalidPdfXref') {
          # A structural warning vetoes renaming. Still check every diagnostic.
          $skipReason = $property.Value
          continue
        }
        if ($kind -cin @(
          'IPTCDigestMismatch', 'UserCommentEncoding', 'GPSProcessingMethodEncoding',
          'ICCProfileLength', 'MalformedAPP1EXIF', 'PhotoshopIRBBIM04', 'ImproperEXIFHeader',
          'DocumentAncestorsLimit'
        )) {
          $property.Value
          continue
        }
        throw "ExifTool format read failed for '${path}': $($property.Value)"
      }
    }
    if ([string]::IsNullOrWhiteSpace($record.'File:FileType') -or [string]::IsNullOrWhiteSpace($record.'File:MIMEType')) {
      throw "ExifTool format read failed: missing format fields for '$path'."
    }
    if ($skipReason -and !(Test-ExtensionIdentification 'PDF' 'application/pdf' $record)) {
      throw "ExifTool format read failed for '${path}': $skipReason"
    }
    $record | Add-Member -NotePropertyName SkipReason -NotePropertyValue $skipReason
    foreach ($warning in $warnings) { Write-Warning "ExifTool warning for '${path}': $warning" }
    $records.Add($path, $record)
  }
  foreach ($path in $Paths) {
    if (!$records.ContainsKey($path)) { throw "ExifTool format read failed: no result for '$path'." }
  }
  return ,$records
}
