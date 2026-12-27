# Small, self-contained documents for real ExifTool reads. No Office installation required.
Add-Type -AssemblyName System.IO.Compression

function New-TestPdf([string]$Path, [switch]$XrefStream) {
  # ASCII only: character offsets are byte offsets in the cross-reference table.
  $pdf = "%PDF-1.5`n"
  $offsets = @(0)
  $xref = "xref`n0 4`n0000000000 65535 f `n"
  $id = 0
  foreach ($object in @(
    '/Type /Catalog /Pages 2 0 R',
    '/Type /Pages /Kids [3 0 R] /Count 1',
    '/Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Resources << >>'
  )) {
    $id++
    $offsets += $pdf.Length
    $xref += $pdf.Length.ToString('D10') + " 00000 n `n"
    $pdf += "$id 0 obj`n<< $object >>`nendobj`n"
  }
  if ($XrefStream) {
    # Binary entries: type (1 byte), big-endian offset (2), generation (2).
    $entries = [byte[]]@(0,0,0,255,255)
    $offsets += $pdf.Length
    foreach ($offset in $offsets[1..4]) { $entries += [byte[]]@(1,($offset -shr 8),($offset -band 255),0,0) }
    $prefix = $pdf + "4 0 obj`n<< /Type /XRef /Root 1 0 R /Size 5 /W [1 2 2] /Length 25 >>`nstream`n"
    $suffix = "`nendstream`nendobj`nstartxref`n$($pdf.Length)`n%%EOF`n"
    [IO.File]::WriteAllBytes($Path, [Text.Encoding]::ASCII.GetBytes($prefix) + $entries + [Text.Encoding]::ASCII.GetBytes($suffix))
    return
  }
  $pdf += $xref + "trailer`n<< /Size 4 /Root 1 0 R >>`nstartxref`n$($pdf.Length)`n%%EOF`n"
  [IO.File]::WriteAllText($Path, $pdf, [Text.Encoding]::ASCII)
}

function Get-TestOfficeParts([string]$Format) {
  $rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
  $rels = 'http://schemas.openxmlformats.org/package/2006/relationships'
  $types = 'http://schemas.openxmlformats.org/package/2006/content-types'
  $mime = 'application/vnd.openxmlformats-officedocument'
  $parts = [ordered]@{ '[Content_Types].xml' = ''; '_rels/.rels' = '' }
  $extra = ''
  switch ($Format) {
    DOCX {
      $main = 'word/document.xml'
      $type = "$mime.wordprocessingml.document.main+xml"
      $parts[$main] = '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>Test</w:t></w:r></w:p></w:body></w:document>'
    }
    XLSX {
      $main = 'xl/workbook.xml'
      $type = "$mime.spreadsheetml.sheet.main+xml"
      $sheetNS = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
      $parts[$main] = "<workbook xmlns='$sheetNS' xmlns:r='$rel'><sheets><sheet name='Test' sheetId='1' r:id='rId1'/></sheets></workbook>"
      $parts['xl/_rels/workbook.xml.rels'] = "<Relationships xmlns='$rels'><Relationship Id='rId1' Type='$rel/worksheet' Target='worksheets/sheet1.xml'/></Relationships>"
      $parts['xl/worksheets/sheet1.xml'] = "<worksheet xmlns='$sheetNS'><sheetData/></worksheet>"
      $extra = "<Override PartName='/xl/worksheets/sheet1.xml' ContentType='$mime.spreadsheetml.worksheet+xml'/>"
    }
    PPTX {
      $main = 'ppt/presentation.xml'
      $type = "$mime.presentationml.presentation.main+xml"
      $parts[$main] = '<p:presentation xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:sldSz cx="9144000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>'
    }
  }
  $parts['[Content_Types].xml'] = @"
<Types xmlns="$types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/$main" ContentType="$type"/>
  $extra
</Types>
"@
  $parts['_rels/.rels'] = "<Relationships xmlns='$rels'><Relationship Id='rId1' Type='$rel/officeDocument' Target='$main'/></Relationships>"
  return $parts
}

function New-TestZip([string]$Path, $Parts) {
  $file = [IO.File]::Open($Path, 'CreateNew', 'Write')
  try {
    $zip = [IO.Compression.ZipArchive]::new($file, 'Create', $true)
    try {
      foreach ($part in $Parts.GetEnumerator()) {
        $entry = $zip.CreateEntry($part.Key).Open()
        try {
          $bytes = [Text.Encoding]::UTF8.GetBytes($part.Value)
          $entry.Write($bytes, 0, $bytes.Length)
        } finally { $entry.Dispose() }
      }
    } finally { $zip.Dispose() }
  } finally { $file.Dispose() }
}
