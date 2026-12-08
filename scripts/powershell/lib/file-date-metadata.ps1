function Get-FileDateMetadataKind([string]$Extension, [string]$Reader) {
  if ($Reader -eq 'Filename') { return }
  switch ($Extension) {
    { $_ -in '.jpg', '.jpeg', '.tif', '.tiff', '.heic', '.heif' } { return 'Image' }
    { $_ -in '.mp4', '.mov' } { return 'Video' }
    '.m4a' { if ($Reader -eq 'ExifTool') { return 'Audio' } }
  }
}

function Convert-ExifToolFileDate([string]$Value, [string]$Source, [switch]$AllowDateOnly) {
  $match = [regex]::Match($Value, '^(?<date>[0-9]{4}[:-][0-9]{2}[:-][0-9]{2})(?:[ T](?<time>[0-9]{2}:[0-9]{2}:[0-9]{2})(?:\.[0-9]+)?(?:Z|[+-][0-9]{2}:?[0-9]{2})?)?$')
  if (!$match.Success) { return }
  $day = $match.Groups['date'].Value.Replace('-', ':')
  $time = $match.Groups['time'].Value
  if ($time) {
    if ($Source.StartsWith('QuickTime:', [StringComparison]::Ordinal) -and "$day $time" -eq '1904:01:01 00:00:00') { return }
    ConvertTo-FileDate "$day $time" 'yyyy:MM:dd HH:mm:ss' $Source
  } elseif ($AllowDateOnly) {
    ConvertTo-FileDate $day 'yyyy:MM:dd' $Source
  }
}

function Convert-ExifToolFileMetadata($Record, [string]$Kind) {
  $priority = $fallback = $null
  switch ($Kind) {
    'Image' {
      $priority = Convert-ExifToolFileDate $Record.'ExifIFD:DateTimeOriginal' 'EXIF:DateTimeOriginal'
      if (!$priority) {
        $day = $Record.'IPTC:DateCreated'
        $time = $Record.'IPTC:TimeCreated'
        if ($day -and $time) { $fallback = Convert-ExifToolFileDate "$day $time" 'IPTC:DateCreated' }
        if (!$fallback) { $fallback = Convert-ExifToolFileDate $day 'IPTC:DateCreated' -AllowDateOnly }
        if (!$fallback) {
          $fallback = Convert-ExifToolFileDate $Record.'XMP-photoshop:DateCreated' 'XMP-photoshop:DateCreated' -AllowDateOnly
        }
      }
    }
    'Video' {
      $priority = Convert-ExifToolFileDate $Record.'Keys:CreationDate' 'QuickTime:CreationDate'
      if (!$priority) { $priority = Convert-ExifToolFileDate $Record.'QuickTime:CreateDate' 'QuickTime:CreateDate' }
    }
    'Audio' { $priority = Convert-ExifToolFileDate $Record.'QuickTime:CreateDate' 'QuickTime:CreateDate' }
  }
  [pscustomobject]@{ Priority = $priority; Fallback = $fallback }
}

function Read-ExifToolFileDates([string]$Application, $Items) {
  if (!$Items.Count) { return }
  # An argument file on stdin avoids the Windows command-line limit and preserves Unicode paths.
  $paths = @($Items | ForEach-Object { $_.FullName })
  $argLines = foreach ($path in $paths) {
    if ($path -match '[\r\n]') { '#[CSTR]' + $path.Replace('\', '\\').Replace("`r", '\r').Replace("`n", '\n') }
    else { $path }
  }
  $utf8 = [Text.UTF8Encoding]::new($false, $true)
  $start = [Diagnostics.ProcessStartInfo]::new($Application)
  # A stale sync digest is advisory; other parser warnings can indicate a partial read even at exit 0.
  $start.Arguments = '-config "" -charset filename=UTF8 -json -G1 -api QuickTimeUTC=0 -api "NoWarning=^IPTCDigest is not current[.] XMP may be out of sync$" -EXIF:DateTimeOriginal -IPTC:DateCreated -IPTC:TimeCreated -XMP-photoshop:DateCreated -Keys:CreationDate -QuickTime:CreateDate -Error -Warning -@ -'
  $start.UseShellExecute = $false
  $start.RedirectStandardInput = $true
  $start.RedirectStandardOutput = $true
  $start.RedirectStandardError = $true
  $start.StandardOutputEncoding = $utf8
  $start.StandardErrorEncoding = $utf8
  $process = [Diagnostics.Process]::Start($start)
  try {
    $output = $process.StandardOutput.ReadToEndAsync()
    $errors = $process.StandardError.ReadToEndAsync()
    $bytes = $utf8.GetBytes(($argLines -join "`n") + "`n")
    $inputStream = $process.StandardInput.BaseStream
    try { $inputStream.Write($bytes, 0, $bytes.Length) } finally { $inputStream.Dispose() }
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw "ExifTool metadata read failed (exit $($process.ExitCode)): $($errors.GetAwaiter().GetResult().Trim())" }
    $json = $output.GetAwaiter().GetResult()
  } finally {
    $process.Dispose()
  }
  ConvertFrom-ExifToolFileDates $json $paths
}

function ConvertFrom-ExifToolFileDates([string]$Json, [string[]]$Paths) {
  $records = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
  # Preserve timestamps as strings on versions where ConvertFrom-Json parses ISO strings by default.
  $jsonOptions = @{}
  if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $jsonOptions.DateKind = 'String' }
  foreach ($record in ($json | ConvertFrom-Json @jsonOptions)) {
    $file = [IO.Path]::GetFullPath($record.SourceFile)
    $diagnostic = @($record.'ExifTool:Error', $record.'ExifTool:Warning' | Where-Object { $_ }) -join '; '
    if ($diagnostic) { throw "ExifTool metadata read failed for '$file': $diagnostic" }
    $records.Add($file, $record)
  }
  foreach ($path in $paths) {
    if (!$records.ContainsKey($path)) { throw "ExifTool returned no metadata result for '$path'." }
  }
  return ,$records
}

function Read-WindowsShellFileDate($Shell, $Item, [string]$Kind) {
  $property = if ($Kind -eq 'Image') { 'System.Photo.DateTaken' } else { 'System.Media.DateEncoded' }
  $folder = $Shell.NameSpace($Item.DirectoryName)
  if (!$folder) { throw "Windows Shell could not open '$($Item.DirectoryName)'." }
  try {
    $file = $folder.ParseName($Item.Name)
    if (!$file) { throw "Windows Shell could not open '$($Item.FullName)'." }
    try { $value = $file.ExtendedProperty($property) }
    finally { $null = [Runtime.InteropServices.Marshal]::ReleaseComObject($file) }
  } finally { $null = [Runtime.InteropServices.Marshal]::ReleaseComObject($folder) }
  Convert-WindowsShellFileDate $value $property
}

function Convert-WindowsShellFileDate($Value, [string]$Property) {
  $date = if ($Value -is [datetime] -and $Value.Year -gt 1) {
    New-FileDate ($Value.AddTicks(-($Value.Ticks % [TimeSpan]::TicksPerSecond))) $true $Property
  }
  if ($Property -eq 'System.Photo.DateTaken') { [pscustomobject]@{ Priority = $date; Fallback = $null } }
  else { [pscustomobject]@{ Priority = $null; Fallback = $date } }
}
