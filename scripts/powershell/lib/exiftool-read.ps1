function Invoke-ExifToolRead([string]$Application, [string[]]$Paths, [string]$ReadArguments) {
  # The stdin argfile avoids Windows command-line recoding and path quoting.
  $argLines = foreach ($path in $Paths) {
    if ($path -match '[\r\n]') { '#[CSTR]' + $path.Replace('\', '\\').Replace("`r", '\r').Replace("`n", '\n') }
    else { $path }
  }
  $utf8 = [Text.UTF8Encoding]::new($false, $true)
  $bytes = $utf8.GetBytes(($argLines -join "`n") + "`n")
  $start = [Diagnostics.ProcessStartInfo]::new($Application)
  # One -q removes progress summaries; family 4 keeps duplicate diagnostics in JSON.
  $start.Arguments = '-config "" -q -charset filename=UTF8 -json -G1:4 ' + $ReadArguments + ' -Error -Warning -@ -'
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

function Read-ExifToolRecords([string]$Json, [string]$Context, [string]$NumericFieldPattern = '(?!)') {
  # ConvertFrom-Json overwrites duplicate keys, which could hide a warning or error.
  if ($PSVersionTable.PSEdition -eq 'Desktop') { Add-Type -AssemblyName System.Runtime.Serialization -ErrorAction Stop }
  $bytes = [Text.UTF8Encoding]::new($false, $true).GetBytes($Json)
  $reader = [Runtime.Serialization.Json.JsonReaderWriterFactory]::CreateJsonReader($bytes, [Xml.XmlDictionaryReaderQuotas]::Max)
  try {
    if ($reader.MoveToContent() -ne 'Element' -or $reader.GetAttribute('type') -cne 'array') {
      throw "ExifTool ${Context} read failed: expected a JSON array."
    }
    $reader.ReadStartElement()
    while ($reader.MoveToContent() -eq 'Element') {
      if ($reader.GetAttribute('type') -cne 'object') {
        throw "ExifTool ${Context} read failed: expected a JSON record object."
      }
      $record = @{}
      $reader.ReadStartElement()
      while ($reader.MoveToContent() -eq 'Element') {
        $key = $reader.LocalName
        if ($reader.NamespaceURI -ceq 'item') { $key = $reader.GetAttribute('item') }
        if ($record.ContainsKey($key)) {
          throw "ExifTool ${Context} read failed: duplicate JSON field '$key'."
        }
        $type = $reader.GetAttribute('type')
        if ($type -cne 'string' -and ($type -cne 'number' -or $key -notmatch $NumericFieldPattern)) {
          throw "ExifTool ${Context} read failed: invalid metadata value for '$key'."
        }
        $record.Add($key, $reader.ReadElementContentAsString())
      }
      $reader.ReadEndElement()
      [pscustomobject]$record
    }
    $reader.ReadEndElement()
    if ($reader.MoveToContent() -ne 'None') { throw "ExifTool ${Context} read failed: data after JSON array." }
  } finally {
    $reader.Dispose()
  }
}
