function Get-FileDateMetadataKind([string]$Extension, [string]$Reader) {
  if ($Reader -eq 'Filename') { return }
  switch ($Extension) {
    { $_ -in '.jpg', '.jpeg', '.tif', '.tiff', '.heic', '.heif' } { return 'Image' }
    { $_ -in '.mp4', '.mov' } { return 'Video' }
    '.m4a' { if ($Reader -eq 'ExifTool') { return 'Audio' } }
  }
}

function Convert-ExifToolFileDate([string]$Value, [string]$Source, [string]$Path, [switch]$AllowDateOnly) {
  $match = [regex]::Match($Value, '^(?<date>[0-9]{4}[:-][0-9]{2}[:-][0-9]{2})(?:[ T](?<time>[0-9]{2}:[0-9]{2}:[0-9]{2})(?:\.[0-9]+)?(?:Z|[+-][0-9]{2}:?[0-9]{2})?)?$')
  if (!$match.Success) { return }
  $day = $match.Groups['date'].Value.Replace('-', ':')
  $time = $match.Groups['time'].Value
  $candidate = if ($time) {
    if ($Source.StartsWith('QuickTime:', [StringComparison]::Ordinal) -and "$day $time" -eq '1904:01:01 00:00:00') { return }
    ConvertTo-FileDate "$day $time" 'yyyy:MM:dd HH:mm:ss' $Source
  } else {
    ConvertTo-FileDate $day 'yyyy:MM:dd' $Source
  }
  if (!$candidate -and $Path) {
    Write-Warning "Invalid $Source date '$Value' in '$Path' (minimum $minimumNameDateText); ignoring this candidate."
  }
  if ($time -or $AllowDateOnly) { return $candidate }
}

function Convert-ExifToolFileMetadata($Record, [string]$Kind, [switch]$Probe) {
  # APP1 classification probes the same dates before the actual selection pass.
  $path = if (!$Probe) { $Record.SourceFile }
  $priority = $fallback = $null
  switch ($Kind) {
    'Image' {
      $priority = Convert-ExifToolFileDate $Record.'ExifIFD:DateTimeOriginal' 'EXIF:DateTimeOriginal' $path
      if (!$priority) {
        $day = $Record.'IPTC:DateCreated'
        $time = $Record.'IPTC:TimeCreated'
        $fallback = Convert-ExifToolFileDate $day 'IPTC:DateCreated' $path -AllowDateOnly
        if ($fallback -and $time) {
          $timed = Convert-ExifToolFileDate "$day $time" 'IPTC:DateCreated' $path
          if ($timed) { $fallback = $timed }
        }
        if (!$fallback) {
          $fallback = Convert-ExifToolFileDate $Record.'XMP-photoshop:DateCreated' 'XMP-photoshop:DateCreated' $path -AllowDateOnly
        }
      }
    }
    'Video' {
      $priority = Convert-ExifToolFileDate $Record.'Keys:CreationDate' 'QuickTime:CreationDate' $path
      if (!$priority) { $priority = Convert-ExifToolFileDate $Record.'QuickTime:CreateDate' 'QuickTime:CreateDate' $path }
    }
    'Audio' { $priority = Convert-ExifToolFileDate $Record.'QuickTime:CreateDate' 'QuickTime:CreateDate' $path }
  }
  [pscustomobject]@{ Priority = $priority; Fallback = $fallback }
}

function Read-ExifToolFileDates([string]$Application, $Items) {
  if (!$Items.Count) { return }
  $paths = @($Items | ForEach-Object { $_.FullName })
  $result = Invoke-ExifToolDateRead $Application $paths
  if ($result.ExitCode -ne 0) {
    $detail = Get-ExifToolExitDetails $result $paths
    throw "ExifTool metadata read failed (exit $($result.ExitCode)): $detail"
  }
  if (![string]::IsNullOrWhiteSpace($result.ErrorText)) {
    throw "ExifTool metadata read failed (stderr): $($result.ErrorText.Trim())"
  }
  ConvertFrom-ExifToolFileDates $result.Json $paths
}

function Test-RecoverableExifToolWarning([string]$Message, $Record) {
  if ($Message -cmatch '\A(?:Invalid EXIF text encoding for (?:UserComment|GPSProcessingMethod)|IPTCDigest is not current[.] XMP may be out of sync|\[minor\] Unrecognized MakerNotes|\[Minor\] Extracted only 1000 photoshop:DocumentAncestors items[.] Ignore minor errors to extract all|\[minor\] Text/EXIF chunk\(s\) found after PNG IDAT \(may be ignored by some readers\))(?: \[x[1-9][0-9]*\])?\z') {
    return $true
  }
  if ($Message -cmatch '\AMalformed APP1 EXIF segment(?: \[x[1-9][0-9]*\])?\z') {
    # Keep the existing date policy: allow fallback, but don't pick a date from an ambiguous read.
    $kind = Get-FileDateMetadataKind ([IO.Path]::GetExtension($Record.SourceFile)) 'ExifTool'
    if ($kind) {
      $dates = Convert-ExifToolFileMetadata $Record $kind -Probe
      if ($dates.Priority -or $dates.Fallback) { return $false }
      # Family 4 instance tags can expose a date that the normal selector does not use.
      foreach ($property in $Record.PSObject.Properties) {
        if ($property.Name -match '\A([^:]+):Copy[0-9]+:([^:]+)\z') {
          $tag = "$($Matches[1]):$($Matches[2])"
          $dates = Convert-ExifToolFileMetadata ([pscustomobject]@{ $tag = $property.Value }) $kind -Probe
          if ($dates.Priority -or $dates.Fallback) { return $false }
        }
      }
      return $true
    }
  }
  return $false
}

function Get-ExifToolExitDetails($Result, [string[]]$Paths) {
  $details = [Collections.Generic.List[string]]::new()
  $warnings = [Collections.Generic.List[string]]::new()
  $recoverableSample = [Collections.Generic.List[string]]::new()
  $recoverableCount = 0
  $stderr = ([string]$Result.ErrorText).Trim()
  $reported = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  if (![string]::IsNullOrWhiteSpace($Result.Json)) {
    try {
      # Read diagnostics only. A failed process never supplies usable dates.
      Read-ExifToolDateRecords $Result.Json | ForEach-Object {
        $record = $_
        $file = $record.SourceFile
        if ($file -and [IO.Path]::IsPathRooted($file)) {
          $null = $reported.Add([IO.Path]::GetFullPath($file))
        }
        foreach ($property in $record.PSObject.Properties) {
          if ($property.Name -match '\AExifTool:(?:Copy[0-9]+:)?(Warning|Error)\z' -and
              ![string]::IsNullOrWhiteSpace($property.Value)) {
            $kind = $Matches[1]
            if ($kind -ieq 'Error') {
              $details.Add("$file -- Error: $($property.Value)")
            } elseif (Test-RecoverableExifToolWarning $property.Value $record) {
              $recoverableCount++
              if ($recoverableSample.Count -lt 3) {
                $recoverableSample.Add("$file -- Warning: $($property.Value)")
              }
            } else {
              $warnings.Add("$file -- Warning: $($property.Value)")
            }
          }
        }
      }
    } catch {
      $details.Add("Could not read JSON diagnostics: $($_.Exception.Message)")
    }
  }
  if ($stderr) { $details.Add("stderr: $stderr") }
  $details.AddRange($warnings)
  $noDiagnostics = !$details.Count
  if ($recoverableCount) {
    $details.Add("ExifTool also reported $recoverableCount recoverable JSON warning record(s).")
    if ($noDiagnostics) {
      $details.Add('No stderr or fatal JSON diagnostic explains the nonzero exit.')
      $details.Add('Sample recoverable warnings (not confirmed causes):')
      $details.AddRange($recoverableSample)
    }
  } elseif ($noDiagnostics) {
    $details.Add('ExifTool reported no stderr or JSON diagnostics.')
  }
  $missing = @($Paths | Where-Object { !$reported.Contains($_) })
  if ($missing.Count) {
    $sample = ($missing | Select-Object -First 3) -join "', '"
    $details.Add("No JSON record for $($missing.Count) of $($Paths.Count) input file(s); first paths: '$sample'.")
  } elseif ($noDiagnostics) {
    $details.Add("All $($Paths.Count) input files returned records; no failing file was identified.")
  }
  return ($details -join "`n")
}

function Invoke-ExifToolDateRead([string]$Application, [string[]]$Paths) {
  # The stdin argfile avoids Windows command-line recoding and path quoting.
  $argLines = foreach ($path in $Paths) {
    if ($path -match '[\r\n]') { '#[CSTR]' + $path.Replace('\', '\\').Replace("`r", '\r').Replace("`n", '\n') }
    else { $path }
  }
  $utf8 = [Text.UTF8Encoding]::new($false, $true)
  $bytes = $utf8.GetBytes(($argLines -join "`n") + "`n")
  $start = [Diagnostics.ProcessStartInfo]::new($Application)
  # One -q removes progress summaries; family 4 keeps duplicate diagnostics in JSON.
  $start.Arguments = '-config "" -q -charset filename=UTF8 -json -G1:4 -api QuickTimeUTC=0 -EXIF:DateTimeOriginal -IPTC:DateCreated -IPTC:TimeCreated -XMP-photoshop:DateCreated -Keys:CreationDate -QuickTime:CreateDate -Error -Warning -@ -'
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
    $inputStream = $process.StandardInput.BaseStream
    try { $inputStream.Write($bytes, 0, $bytes.Length) } finally { $inputStream.Dispose() }
    $process.WaitForExit()
    [pscustomobject]@{
      ExitCode = $process.ExitCode
      ErrorText = $errors.GetAwaiter().GetResult()
      Json = $output.GetAwaiter().GetResult()
    }
  } finally {
    $process.Dispose()
  }
}

function Read-ExifToolDateRecords([string]$Json) {
  # ConvertFrom-Json overwrites duplicate keys, which could hide a warning or error.
  if ($PSVersionTable.PSEdition -eq 'Desktop') { Add-Type -AssemblyName System.Runtime.Serialization -ErrorAction Stop }
  $bytes = [Text.UTF8Encoding]::new($false, $true).GetBytes($Json)
  $reader = [Runtime.Serialization.Json.JsonReaderWriterFactory]::CreateJsonReader($bytes, [Xml.XmlDictionaryReaderQuotas]::Max)
  try {
    if ($reader.MoveToContent() -ne 'Element' -or $reader.GetAttribute('type') -cne 'array') {
      throw 'ExifTool metadata read failed: expected a JSON array.'
    }
    $reader.ReadStartElement()
    while ($reader.MoveToContent() -eq 'Element') {
      if ($reader.GetAttribute('type') -cne 'object') {
        throw 'ExifTool metadata read failed: expected a JSON record object.'
      }
      $record = @{}
      $reader.ReadStartElement()
      while ($reader.MoveToContent() -eq 'Element') {
        $key = $reader.LocalName
        if ($reader.NamespaceURI -ceq 'item') { $key = $reader.GetAttribute('item') }
        if ($record.ContainsKey($key)) {
          throw "ExifTool metadata read failed: duplicate JSON field '$key'."
        }
        $type = $reader.GetAttribute('type')
        if ($type -cne 'string' -and ($type -cne 'number' -or $key -notmatch '\A(?:ExifIFD|IPTC|XMP-photoshop|Keys|QuickTime):')) {
          throw "ExifTool metadata read failed: invalid metadata value for '$key'."
        }
        $record.Add($key, $reader.ReadElementContentAsString())
      }
      $reader.ReadEndElement()
      [pscustomobject]$record
    }
    $reader.ReadEndElement()
    if ($reader.MoveToContent() -ne 'None') { throw 'ExifTool metadata read failed: data after JSON array.' }
  } finally {
    $reader.Dispose()
  }
}

function ConvertFrom-ExifToolFileDates([string]$Json, [string[]]$Paths) {
  $records = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
  $requested = [Collections.Generic.HashSet[string]]::new($Paths, [StringComparer]::Ordinal)
  foreach ($record in (Read-ExifToolDateRecords $Json)) {
    if ($record.SourceFile -isnot [string] -or
        ![IO.Path]::IsPathRooted($record.SourceFile) -or
        ([IO.Path]::DirectorySeparatorChar -eq '\' -and [IO.Path]::GetPathRoot($record.SourceFile).Length -lt 3)) {
      throw 'ExifTool metadata read failed: expected a record with an absolute SourceFile.'
    }
    $file = [IO.Path]::GetFullPath($record.SourceFile)
    if (!$requested.Contains($file)) { throw "ExifTool returned an unexpected metadata result for '$file'." }
    if ($records.ContainsKey($file)) { throw "ExifTool returned duplicate metadata results for '$file'." }
    $fatal = @(foreach ($property in $record.PSObject.Properties) {
      if ($property.Name -match '\AExifTool:(?:Copy[0-9]+:)?(Warning|Error)\z') {
        $kind = $Matches[1]
        $diagnostic = $property.Value
        if ($kind -ieq 'Warning' -and (Test-RecoverableExifToolWarning $diagnostic $record)) {
          Write-Warning "ExifTool warning for '${file}': $diagnostic"
        } else {
          "${kind}: $diagnostic"
        }
      }
    })
    if ($fatal.Count) { throw "ExifTool metadata read failed for '${file}': $($fatal -join '; ')" }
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
  Convert-WindowsShellFileDate $value $property $Item.FullName
}

function Convert-WindowsShellFileDate($Value, [string]$Property, [string]$Path) {
  $date = if ($Value -is [datetime]) {
    if (Test-SupportedNameDate $Value) {
      New-FileDate ($Value.AddTicks(-($Value.Ticks % [TimeSpan]::TicksPerSecond))) $true $Property
    } else {
      Write-Warning "$Property in '$Path' is before $minimumNameDateText; ignoring it."
    }
  }
  if ($Property -eq 'System.Photo.DateTaken') { [pscustomobject]@{ Priority = $date; Fallback = $null } }
  else { [pscustomobject]@{ Priority = $null; Fallback = $date } }
}
