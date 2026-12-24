# Classify structured warning text only. Each reader decides whether to continue.
function Get-ExifToolWarningKind([string]$Message) {
  $text = $Message -creplace ' \[x[1-9][0-9]*\]\z', ''
  switch -CaseSensitive -Regex ($text) {
    '\AIPTCDigest is not current[.] XMP may be out of sync\z' { return 'IPTCDigestMismatch' }
    '\AInvalid EXIF text encoding for UserComment\z' { return 'UserCommentEncoding' }
    '\AInvalid EXIF text encoding for GPSProcessingMethod\z' { return 'GPSProcessingMethodEncoding' }
    '\ABad length ICC_Profile \(length [0-9]+\)\z' { return 'ICCProfileLength' }
    '\AMalformed APP1 EXIF segment\z' { return 'MalformedAPP1EXIF' }
    '\AInvalid xref table\z' { return 'InvalidPdfXref' }
    '\A\[minor\] Improper EXIF header\z' { return 'ImproperEXIFHeader' }
    '\ABad Photoshop IRB resource "BIM\\x04"\z' { return 'PhotoshopIRBBIM04' }
    '\A\[minor\] Unrecognized MakerNotes\z' { return 'UnrecognizedMakerNotes' }
    '\A\[minor\] Error reading MotionPhoto video/mp4 from trailer\z' { return 'MotionPhotoTrailer' }
    '\A\[Minor\] Extracted only 1000 photoshop:DocumentAncestors items[.] Ignore minor errors to extract all\z' {
      return 'DocumentAncestorsLimit'
    }
    '\A\[minor\] Text/EXIF chunk\(s\) found after PNG IDAT \(may be ignored by some readers\)\z' {
      return 'PNGMetadataAfterIDAT'
    }
    default { return 'Unknown' }
  }
}
