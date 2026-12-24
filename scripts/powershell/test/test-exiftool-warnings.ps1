$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'lib/exiftool-warnings.ps1')

function Assert-WarningKind([string]$Message, [string]$Expected) {
  $actual = Get-ExifToolWarningKind $Message
  if ($actual -cne $Expected) { throw "Expected $Expected for '$Message', got '$actual'." }
}

$cases = @{
  'IPTCDigest is not current. XMP may be out of sync' = 'IPTCDigestMismatch'
  'Invalid EXIF text encoding for UserComment' = 'UserCommentEncoding'
  'Invalid EXIF text encoding for GPSProcessingMethod' = 'GPSProcessingMethodEncoding'
  'Bad length ICC_Profile (length 548)' = 'ICCProfileLength'
  'Malformed APP1 EXIF segment' = 'MalformedAPP1EXIF'
  'Invalid xref table' = 'InvalidPdfXref'
  '[minor] Improper EXIF header' = 'ImproperEXIFHeader'
  'Bad Photoshop IRB resource "BIM\x04"' = 'PhotoshopIRBBIM04'
  '[minor] Unrecognized MakerNotes' = 'UnrecognizedMakerNotes'
  '[minor] Error reading MotionPhoto video/mp4 from trailer' = 'MotionPhotoTrailer'
  '[Minor] Extracted only 1000 photoshop:DocumentAncestors items. Ignore minor errors to extract all' = 'DocumentAncestorsLimit'
  '[minor] Text/EXIF chunk(s) found after PNG IDAT (may be ignored by some readers)' = 'PNGMetadataAfterIDAT'
}
foreach ($message in $cases.Keys) {
  foreach ($suffix in '', ' [x1]', ' [x2]', ' [x12]') {
    Assert-WarningKind ($message + $suffix) $cases[$message]
  }
  foreach ($suffix in ' [x0]', ' [x01]', ' [X2]', ' [x-1]', ' [x2] [x3]', ' extra', "`n", " [x$([char]0xFF12)]") {
    Assert-WarningKind ($message + $suffix) 'Unknown'
  }
  Assert-WarningKind $message.ToLowerInvariant() 'Unknown'
  Assert-WarningKind "Error: $message" 'Unknown'
}
Assert-WarningKind 'Bad length ICC_Profile (length 0)' 'ICCProfileLength'
Assert-WarningKind '[Minor] Improper EXIF header' 'Unknown'
Assert-WarningKind 'Improper EXIF header' 'Unknown'
Assert-WarningKind 'Bad length ICC_Profile (length -1)' 'Unknown'
Assert-WarningKind 'Bad ICC_Profile table (0 entries)' 'Unknown'
Assert-WarningKind 'Bad Photoshop IRB resource "BIM\x05"' 'Unknown'
Assert-WarningKind ('Bad Photoshop IRB resource "BIM' + [char]4 + '"') 'Unknown'
Assert-WarningKind 'Invalid EXIF text encoding for GPSAreaInformation' 'Unknown'
Assert-WarningKind '' 'Unknown'
Write-Host 'ExifTool warning classification regressions passed.'
