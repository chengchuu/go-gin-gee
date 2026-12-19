. (Join-Path $PSScriptRoot 'exiftool-read.ps1')

# Do not infer a subtype from a generic container signature or from the filename.
function Get-ExtensionSignature([string]$Path) {
  $stream = [IO.File]::OpenRead($Path)
  try {
    $header = [byte[]]::new(20)
    $count = 0
    while ($count -lt $header.Length) {
      $read = $stream.Read($header, $count, $header.Length - $count)
      if (!$read) { break }
      $count += $read
    }
    $hex = [BitConverter]::ToString($header, 0, $count)
    if ($count -ge 12 -and $hex.StartsWith('FF-D8-FF-', [StringComparison]::Ordinal)) { return 'JPEG' }
    if ($stream.Length -ge 33 -and $hex.StartsWith('89-50-4E-47-0D-0A-1A-0A-00-00-00-0D-49-48-44-52-', [StringComparison]::Ordinal)) { return 'PNG' }
    if ($count -eq 20 -and $hex -cmatch '\A52-49-46-46-(?:[0-9A-F]{2}-){4}57-45-42-50-56-50-38-(?:20|4C|58)-') { return 'WEBP' }
  } finally { $stream.Dispose() }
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
    foreach ($property in $record.PSObject.Properties) {
      if ($property.Name -match '\AExifTool:(?:Copy[0-9]+:)?(?:Warning|Error)\z') {
        throw "ExifTool format read failed for '${path}': $($property.Value)"
      }
    }
    if (!$record.'File:FileType' -or !$record.'File:MIMEType') {
      throw "ExifTool format read failed: missing format fields for '$path'."
    }
    $records.Add($path, $record)
  }
  foreach ($path in $Paths) {
    if (!$records.ContainsKey($path)) { throw "ExifTool format read failed: no result for '$path'." }
  }
  return ,$records
}
