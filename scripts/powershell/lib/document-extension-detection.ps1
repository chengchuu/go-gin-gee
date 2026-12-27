if ($PSVersionTable.PSEdition -eq 'Desktop') { Add-Type -AssemblyName System.IO.Compression }

$officeFormats = @{
  DOCX = @{
    Extension='.docx'; Aliases=@('.docx'); Part='word/document.xml'; Root='document'; Child='body'
    Namespace='http://schemas.openxmlformats.org/wordprocessingml/2006/main'
    MimeType='application/vnd.openxmlformats-officedocument.wordprocessingml.document'
  }
  XLSX = @{
    Extension='.xlsx'; Aliases=@('.xlsx'); Part='xl/workbook.xml'; Root='workbook'; Child='sheets'
    Namespace='http://schemas.openxmlformats.org/spreadsheetml/2006/main'
    MimeType='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
  }
  PPTX = @{
    Extension='.pptx'; Aliases=@('.pptx'); Part='ppt/presentation.xml'; Root='presentation'; Child='notesSz'
    Namespace='http://schemas.openxmlformats.org/presentationml/2006/main'
    MimeType='application/vnd.openxmlformats-officedocument.presentationml.presentation'
  }
}

function Get-PdfSignature([IO.BinaryReader]$Reader, [byte[]]$Header) {
  $invalid = @{ Reason = 'ambiguous or incomplete PDF structure' }
  $ascii = [Text.Encoding]::ASCII
  if ($ascii.GetString($Header) -cnotmatch '\A%PDF-(?:1\.[0-7]|2\.0)[\r\n]') { return $invalid }

  # Check that the final startxref points at a table or a cross-reference stream.
  $stream = $Reader.BaseStream
  $stream.Position = [Math]::Max(0L, $stream.Length - 8192)
  $tail = $ascii.GetString($Reader.ReadBytes(8192))
  if ($tail -cnotmatch '[\r\n]startxref\s+([0-9]{1,18})\s+%%EOF[\x00\s]*\z') { return $invalid }
  $offset = [long]$Matches[1]
  $end = $stream.Length - $Matches[0].Length
  if ($offset -lt 9 -or $offset -ge $end) { return $invalid }
  $stream.Position = 0
  $prefix = $ascii.GetString($Reader.ReadBytes([Math]::Min(8192L, $offset)))
  if ($prefix -cnotmatch '(?m)(?:^|[\r\n])\s*[1-9][0-9]*\s+[0-9]+\s+obj\b') { return $invalid }
  $stream.Position = $offset
  $xref = $ascii.GetString($Reader.ReadBytes([Math]::Min(8192L, $end - $offset)))
  if ($xref -cmatch '\Axref\s+[0-9]+\s+[1-9][0-9]*\s+[0-9]{10} [0-9]{5} [fn]\s') {
    $trailer = $tail.LastIndexOf('trailer', [StringComparison]::Ordinal)
    if ($trailer -lt 0 -or $stream.Length - $tail.Length + $trailer -le $offset -or
        $tail.Substring($trailer) -cnotmatch '(?s)\Atrailer\s*<<(.*?)>>\s*startxref\s+[0-9]+\s+%%EOF[\x00\s]*\z') { return $invalid }
    $dictionary = $Matches[1]
  } elseif ($xref -cmatch '(?s)\A[1-9][0-9]*\s+[0-9]+\s+obj\s*<<(.*?)>>\s*stream[\r\n]') {
    $dictionary = $Matches[1]
    if ($dictionary -cnotmatch '/Type\s*/XRef\b' -or $dictionary -cnotmatch '/W\s*\[' -or
        $tail -cnotmatch 'endstream\s+endobj\s+startxref\s+[0-9]+\s+%%EOF[\x00\s]*\z') { return $invalid }
  } else { return $invalid }
  if ($dictionary -cmatch '/Encrypt\b') { return @{ Reason = 'recognized but unsupported format: encrypted PDF' } }
  if ($dictionary -cnotmatch '/Root\s+([1-9][0-9]{0,17})\s+[0-9]+\s+R\b') { return $invalid }
  $rootId = [long]$Matches[1]
  if ($dictionary -cnotmatch '/Size\s+([1-9][0-9]{0,17})\b' -or $rootId -ge [long]$Matches[1]) { return $invalid }
  return @{ Format = 'PDF' }
}

# ZipArchive loads the central directory eagerly and older runtimes do not
# expose encryption flags. Accept only bounded, single-disk, ordinary ZIPs.
function Test-OfficeZipDirectory([IO.BinaryReader]$Reader) {
  $stream = $Reader.BaseStream
  if ($stream.Length -lt 22) { return $false }
  $end = $stream.Length - 22
  $stream.Position = $end
  if ($Reader.ReadUInt32() -ne 0x06054b50 -or $Reader.ReadUInt32() -ne 0) { return $false }
  $count = $Reader.ReadUInt16()
  if (!$count -or $count -gt 4096 -or $Reader.ReadUInt16() -ne $count) { return $false }
  $size = $Reader.ReadUInt32()
  $start = [long]$Reader.ReadUInt32()
  if ($size -gt 4MB -or $start + $size -ne $end -or $Reader.ReadUInt16() -ne 0) { return $false }

  $stream.Position = $start
  for ($i = 0; $i -lt $count; $i++) {
    $central = $Reader.ReadBytes(46)
    if ($central.Length -ne 46 -or [BitConverter]::ToUInt32($central, 0) -ne 0x02014b50) { return $false }
    $flags = [BitConverter]::ToUInt16($central, 8)
    $method = [BitConverter]::ToUInt16($central, 10)
    if (($flags -band 0x2041) -or $method -notin 0,8 -or [BitConverter]::ToUInt16($central, 34) -ne 0) { return $false }
    $name = $Reader.ReadBytes([BitConverter]::ToUInt16($central, 28))
    $next = $stream.Position + [BitConverter]::ToUInt16($central, 30) + [BitConverter]::ToUInt16($central, 32)
    if ($next -gt $end) { return $false }

    $stream.Position = [BitConverter]::ToUInt32($central, 42)
    $local = $Reader.ReadBytes(30)
    if ($local.Length -ne 30 -or [BitConverter]::ToUInt32($local, 0) -ne 0x04034b50 -or
        [BitConverter]::ToUInt16($local, 6) -ne $flags -or [BitConverter]::ToUInt16($local, 8) -ne $method -or
        [BitConverter]::ToUInt16($local, 26) -ne $name.Length -or
        ![Linq.Enumerable]::SequenceEqual($name, $Reader.ReadBytes($name.Length)) -or
        $stream.Position + [BitConverter]::ToUInt16($local, 28) + [BitConverter]::ToUInt32($central, 20) -gt $start) {
      return $false
    }
    # With no trailing data descriptor, both headers must declare the
    # same CRC and compressed/uncompressed sizes.
    if (!($flags -band 8) -and ![Linq.Enumerable]::SequenceEqual([byte[]]$local[14..25], [byte[]]$central[16..27])) {
      return $false
    }
    $stream.Position = $next
  }
  return $stream.Position -eq $end
}

function Read-OfficePart($Entry, [int]$Limit) {
  if (!$Entry -or !$Entry.Length -or $Entry.Length -gt $Limit -or $Entry.CompressedLength -gt $Limit + 64KB) { return }
  # Bound actual decompression as well as the declared uncompressed size.
  $reader = [IO.BinaryReader]::new($Entry.Open())
  try { $bytes = $reader.ReadBytes($Entry.Length + 1) } finally { $reader.Dispose() }
  if ($bytes.Length -eq $Entry.Length) { return ,$bytes }
}

function Read-OfficeXml($Entry, [int]$Limit, $MainFormat) {
  $bytes = Read-OfficePart $Entry $Limit
  if (!$bytes) { return }
  $settings = [Xml.XmlReaderSettings]::new()
  $settings.DtdProcessing = 'Prohibit'
  $settings.XmlResolver = $null
  $settings.MaxCharactersInDocument = $Limit
  $settings.CloseInput = $true
  $xml = [Xml.XmlReader]::Create([IO.MemoryStream]::new($bytes, $false), $settings)
  try {
    if ($MainFormat) {
      if (!$xml.IsStartElement($MainFormat.Root, $MainFormat.Namespace) -or $xml.IsEmptyElement) { return $false }
      $xml.ReadStartElement()
      $found = $false
      while ($xml.IsStartElement()) {
        if ($xml.IsStartElement($MainFormat.Child, $MainFormat.Namespace)) { $found = $true }
        $xml.Skip()
      }
      $xml.ReadEndElement()
      return $xml.MoveToContent() -eq [Xml.XmlNodeType]::None -and $found
    }
    $doc = [Xml.XmlDocument]::new()
    $doc.XmlResolver = $null
    $doc.Load($xml)
    # Package declarations contain elements, not mixed text. Use the XML
    # properties directly: PowerShell exposes attributes as properties too.
    $root = $doc.DocumentElement
    if ($root.SelectSingleNode('text()[normalize-space()]')) { return }
    return $root
  } finally { $xml.Dispose() }
}

function Test-OfficeContentTypes($Types, $Format, $Names) {
  $ns = 'http://schemas.openxmlformats.org/package/2006/content-types'
  if (!$Types -or !$Types.PSBase.LocalName.Equals('Types') -or !$Types.PSBase.NamespaceURI.Equals($ns)) { return $false }
  $parts = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  $found = $false
  $relationshipsType = 'application/vnd.openxmlformats-package.relationships+xml'
  foreach ($node in $Types.SelectNodes('*')) {
    $type = $node.GetAttribute('ContentType')
    if (!$type -or $node.PSBase.HasChildNodes -or !$node.PSBase.NamespaceURI.Equals($ns)) { return $false }
    if ($node.PSBase.LocalName.Equals('Override')) {
      $part = $node.GetAttribute('PartName')
      if (!$part.StartsWith('/') -or !$Names.Contains($part.Substring(1)) -or !$parts.Add($part)) { return $false }
      if ($part -ieq '/_rels/.rels' -and !$type.Equals($relationshipsType)) { return $false }
      if ($part.Equals('/' + $Format.Part)) {
        if (!$type.Equals($Format.MimeType + '.main+xml')) { return $false }
        $found = $true
        continue
      }
    } elseif ($node.PSBase.LocalName.Equals('Default')) {
      $extension = $node.GetAttribute('Extension')
      if (!$extension -or !$parts.Add($extension)) { return $false }
      if ($extension -ieq 'rels' -and !$type.Equals($relationshipsType)) { return $false }
    } else { return $false }
    if ($type -match '\.main\b|macroEnabled|vbaProject|vbaData') { return $false }
  }
  return $found -and ($parts.Contains('rels') -or $parts.Contains('/_rels/.rels'))
}

function Test-OfficeRelationships($Relationships, $Format) {
  $ns = 'http://schemas.openxmlformats.org/package/2006/relationships'
  $office = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument'
  if (!$Relationships -or !$Relationships.PSBase.LocalName.Equals('Relationships') -or !$Relationships.PSBase.NamespaceURI.Equals($ns)) { return $false }
  $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  $found = $false
  foreach ($node in $Relationships.SelectNodes('*')) {
    $id = $node.GetAttribute('Id')
    $type = $node.GetAttribute('Type')
    $target = $node.GetAttribute('Target')
    if (!$node.PSBase.LocalName.Equals('Relationship') -or !$node.PSBase.NamespaceURI.Equals($ns) -or
        $node.PSBase.HasChildNodes -or !$id -or !$ids.Add($id) -or !$type -or !$target) { return $false }
    $null = [Xml.XmlConvert]::VerifyNCName($id)
    if ($type -notmatch '/officeDocument$') { continue }
    if ($found -or !$type.Equals($office) -or
        ($node.HasAttribute('TargetMode') -and !$node.GetAttribute('TargetMode').Equals('Internal')) -or
        !($target.Equals($Format.Part) -or $target.Equals('/' + $Format.Part))) { return $false }
    $found = $true
  }
  return $found
}

function Get-OfficeSignature([IO.BinaryReader]$Reader) {
  $unsupported = @{ Reason = 'recognized but unsupported ZIP or Office variant' }
  $invalid = @{ Reason = 'ambiguous or incomplete Office package' }
  try {
    if (!(Test-OfficeZipDirectory $Reader)) { return @{ Reason = 'malformed, encrypted or unsupported ZIP structure' } }
    $archive = [IO.Compression.ZipArchive]::new($Reader.BaseStream, 'Read', $true)
    try {
      $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
      $propertiesBudget = 4MB
      foreach ($entry in $archive.Entries) {
        $name = $entry.FullName
        if (!$names.Add($name) -or $name -match '\\|^/|//|(?:^|/)\.{1,2}(?:/|$)') { return $invalid }
        if ($name -match '(^|/)vbaProject\.bin$|^xl/workbook\.bin$|^mimetype$') { return $unsupported }
        # ExifTool may also decompress document properties and thumbnails.
        if ($name -match '^docProps/(.*\.xml|thumbnail\.(jpe?g|wmf))$') {
          $propertiesBudget -= $entry.Length
          if ($propertiesBudget -lt 0 -or !(Read-OfficePart $entry 1MB)) { return $unsupported }
        }
      }
      if (!$names.Contains('[Content_Types].xml') -and !$names.Contains('_rels/.rels')) { return $unsupported }
      $matchesFound = @($officeFormats.Keys | Where-Object { $names.Contains($officeFormats[$_].Part) })
      if ($matchesFound.Count -ne 1) { return $invalid }
      $format = $officeFormats[$matchesFound[0]]
      $types = Read-OfficeXml $archive.GetEntry('[Content_Types].xml') 512KB
      if (!(Test-OfficeContentTypes $types $format $names)) { return @{ Reason = 'ambiguous or unsupported Office content types' } }
      $rels = Read-OfficeXml $archive.GetEntry('_rels/.rels') 512KB
      if (!(Test-OfficeRelationships $rels $format)) { return $invalid }
      if (!(Read-OfficeXml $archive.GetEntry($format.Part) 16MB -MainFormat $format)) { return $invalid }
      return @{ Format = $matchesFound[0] }
    } finally { $archive.Dispose() }
  } catch [IO.InvalidDataException], [IO.EndOfStreamException], [Xml.XmlException], [NotSupportedException] {
    return @{ Reason = 'malformed or unsupported ZIP or Office XML' }
  }
}
