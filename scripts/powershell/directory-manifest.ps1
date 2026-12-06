# Inventory file contents, or compare them with a previously saved baseline.
[CmdletBinding()]
param(
  [Parameter(Mandatory)][ValidateSet('Create','Verify')][string]$Mode,
  [Parameter(Mandatory)][string]$Path,
  [string]$ManifestPath,
  [string[]]$ExcludeNames,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')

$ErrorActionPreference = 'Stop'
$unix = [IO.Path]::DirectorySeparatorChar -eq '/'
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$ordinal = [StringComparer]::Ordinal

function Test-RegularFile($Item) {
  return ($Item -is [IO.FileInfo] -and !($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
    (!$unix -or $Item.UnixStat.ItemType -eq 'File'))
}

function Get-FileRecord($Item, [string]$RelativePath) {
  $length = $Item.Length
  $mtime = $Item.LastWriteTimeUtc
  $stream = [IO.File]::OpenRead($Item.FullName)
  try {
    $hash = (Get-FileHash -Algorithm SHA256 -InputStream $stream).Hash
  } finally { $stream.Dispose() }
  $after = Get-Item -LiteralPath $Item.FullName -Force
  if (!(Test-RegularFile $after) -or $after.Length -ne $length -or $after.LastWriteTimeUtc -ne $mtime -or
      ($unix -and ($Item.UnixStat.Inode -ne $after.UnixStat.Inode -or $Item.UnixStat.DeviceId -ne $after.UnixStat.DeviceId))) {
    throw "File changed during scan: $RelativePath"
  }
  return [ordered]@{ path=$RelativePath; sizeBytes=$length; modifiedUtc=$mtime.ToString('o'); sha256=$hash }
}

function Get-TotalSizeBytes($Records) {
  # Keep integer precision above 2^53 and fail rather than round an Int64 overflow.
  [decimal]$total = 0
  foreach ($record in $Records) { $total += $record.sizeBytes }
  return [long]$total
}

function Read-Baseline([string]$File) {
  if (!(Test-RegularFile (Get-Item -LiteralPath $File -Force))) { throw "Expected a regular manifest file: $File" }
  $json = [IO.File]::ReadAllText($File, $utf8)
  # ConvertFrom-Json can unwrap a single-element top-level array.
  if (!$json.TrimStart().StartsWith('{')) { throw 'Expected a JSON manifest object.' }
  $doc = ConvertFrom-Json -InputObject $json
  if ($doc.version -isnot [int] -and $doc.version -isnot [long] -or $doc.version -notin 1,2 -or
      $doc.algorithm -cne 'SHA256' -or $doc.files -isnot [array]) { throw 'Invalid or unsupported manifest.' }
  $scope = @{ NoDefaultExclusions = $true }
  if ($doc.version -eq 2) {
    if ($doc.excludeNames -isnot [array]) { throw 'Manifest version 2 requires an excludeNames array.' }
    if ($doc.excludeNames.Count) {
      $scope.ExcludeNames = $doc.excludeNames
      # PowerShell 7 can coerce an ISO-shaped directory name to DateTime.
      # Read its original JSON spelling rather than reformatting the date.
      if ($PSVersionTable.PSEdition -eq 'Core' -and
          @($doc.excludeNames | Where-Object { $_ -is [datetime] }).Count) {
        $raw = [Text.Json.JsonDocument]::Parse($json)
        try {
          $scope.ExcludeNames = @(foreach ($element in $raw.RootElement.GetProperty('excludeNames').EnumerateArray()) {
            $element.GetString()
          })
        } finally { $raw.Dispose() }
      }
    }
  }
  $recorded = New-DirectoryExclusionSet $scope
  $entries = [Collections.Generic.SortedDictionary[string,object]]::new($ordinal)
  foreach ($record in $doc.files) {
    # Manifest paths are comparison keys only; never open a path supplied by the baseline.
    if ($record.path -isnot [string] -or !$record.path.StartsWith('./', [StringComparison]::Ordinal) -or
        $record.path.Substring(2) -match '(^$|^/|/$|//|(^|/)\.{1,2}(/|$))' -or
        ($record.sizeBytes -isnot [int] -and $record.sizeBytes -isnot [long]) -or $record.sizeBytes -lt 0 -or
        $record.sha256 -isnot [string] -or $record.sha256 -notmatch '\A[0-9a-f]{64}\z') { throw 'Invalid manifest file entry.' }
    $parts = $record.path.Substring(2).Split('/')
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
      if ($recorded.Contains($parts[$i])) { throw "Manifest entry under excluded directory: $($record.path)" }
    }
    # Depending on the PowerShell version, JSON dates can be strings or DateTime objects.
    $date = $record.modifiedUtc
    if ($date -is [string]) {
      $date = [datetime]::ParseExact($date, 'o', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
    }
    if ($date -isnot [datetime] -or $date.Kind -ne [DateTimeKind]::Utc) { throw 'Expected a UTC modification timestamp.' }
    $record.modifiedUtc = $date.ToString('o')
    $entries.Add($record.path, $record)
  }
  if ($null -ne $doc.PSObject.Properties['totalSizeBytes']) {
    if (($doc.totalSizeBytes -isnot [int] -and $doc.totalSizeBytes -isnot [long]) -or
        $doc.totalSizeBytes -ne (Get-TotalSizeBytes $doc.files)) {
      throw 'Invalid manifest: totalSizeBytes must be the integer sum of file sizes.'
    }
  }
  return @{ Files = $entries; Exclusions = $recorded }
}

try {
  $root = Get-Item -LiteralPath $Path -Force
  if ($root -isnot [IO.DirectoryInfo] -or ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Expected a real directory: $Path"
  }
  if (!$ManifestPath) {
    if ($Mode -eq 'Verify' -or !$root.Parent) { throw '-ManifestPath is required for verification or a filesystem root.' }
    $ManifestPath = Join-Path $root.Parent.FullName ("{0}-{1:yyyyMMdd}.manifest.json" -f $root.Name, (Get-Date))
  }
  $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ManifestPath)
  $parent = Get-Item -LiteralPath ([IO.Path]::GetDirectoryName($file)) -Force
  if ($parent -isnot [IO.DirectoryInfo]) { throw 'Manifest parent must be an existing directory.' }
  if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Manifest parent must not be a link or junction.' }
  if (!$unix) {
    for ($p = $parent; $null -ne $p; $p = $p.Parent) {
      if ($p.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Use a physical manifest directory, not a link or junction.' }
    }
  }
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  if ($Mode -eq 'Verify') {
    $saved = Read-Baseline $file
    if (($PSBoundParameters.ContainsKey('ExcludeNames') -or $PSBoundParameters.ContainsKey('NoDefaultExclusions')) -and
        !$exclusions.SetEquals($saved.Exclusions)) { throw 'Requested exclusions differ from the manifest scope.' }
    $exclusions = $saved.Exclusions
    $baseline = $saved.Files
  }
  elseif (Test-Path -LiteralPath $file) { throw "Manifest already exists: $file" }

  Assert-IncludedDirectory $root $exclusions
  Assert-IncludedDirectory $parent $exclusions
  $files = [Collections.Generic.SortedDictionary[string,object]]::new($ordinal)
  $pending = [Collections.Generic.Stack[object]]::new()
  # An explicit relative prefix also keeps ISO-date filenames from being
  # coerced to DateTime by older versions of ConvertFrom-Json.
  $pending.Push(@{ dir=$root; prefix='./' })
  $excludedDirectories = 0
  $skipped = 0
  while ($pending.Count) {
    $node = $pending.Pop()
    $dir = Get-Item -LiteralPath $node.dir.FullName -Force
    if ($dir -isnot [IO.DirectoryInfo] -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "Directory changed during scan: $($node.dir.FullName)"
    }
    if (($unix -and $dir.UnixStat.DeviceId -eq $parent.UnixStat.DeviceId -and $dir.UnixStat.Inode -eq $parent.UnixStat.Inode) -or
        (!$unix -and [StringComparer]::OrdinalIgnoreCase.Equals($dir.FullName.TrimEnd('\'), $parent.FullName.TrimEnd('\')))) {
      throw 'Store the manifest outside the scanned directory.'
    }
    foreach ($item in Get-ChildItem -LiteralPath $dir.FullName -Force) {
      $relative = $node.prefix + $item.Name
      if (Test-RegularFile $item) {
        $files.Add($relative, (Get-FileRecord $item $relative))
      } elseif ($item -is [IO.DirectoryInfo] -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        if ($exclusions.Contains($item.Name)) { $excludedDirectories++; continue }
        $pending.Push(@{ dir=$item; prefix=$relative + '/' })
      } else {
        Write-Output "Skipped (link or special file): $relative"
        $skipped++
      }
    }
  }
  if ($Mode -eq 'Create') {
    $records = @($files.get_Values())
    [string[]]$names = @($exclusions)
    [Array]::Sort($names, [StringComparer]::OrdinalIgnoreCase)
    $json = [ordered]@{ version=2; excludeNames=$names; algorithm='SHA256'; totalSizeBytes=(Get-TotalSizeBytes $records); files=$records } | ConvertTo-Json -Depth 4
    $temp = Join-Path $parent.FullName ([IO.Path]::GetRandomFileName())
    $stream = [IO.File]::Open($temp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
      try {
        $bytes = $utf8.GetBytes($json)
        $stream.Write($bytes, 0, $bytes.Length)
      } finally { $stream.Dispose() }
      [IO.File]::Move($temp, $file)
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
    Write-Output "Created: $file (files=$($files.get_Count()) skipped=$skipped excludedDirectories=$excludedDirectories)"
    exit 0
  }

  $missing = $unexpected = $changed = $timestampOnly = 0
  foreach ($key in $baseline.get_Keys()) {
    if (!$files.ContainsKey($key)) { Write-Output "Missing: $key"; $missing++; continue }
    $old = $baseline[$key]
    $new = $files[$key]
    if ($old.sizeBytes -ne $new.sizeBytes -or $old.sha256 -ine $new.sha256) {
      Write-Output "Content changed: $key"; $changed++
    } elseif ($old.modifiedUtc -cne $new.modifiedUtc) {
      Write-Output "Timestamp only: $key"; $timestampOnly++
    }
  }
  foreach ($key in $files.get_Keys()) {
    if (!$baseline.ContainsKey($key)) { Write-Output "Unexpected: $key"; $unexpected++ }
  }
  Write-Output "Summary: files=$($files.get_Count()) missing=$missing unexpected=$unexpected changed=$changed timestampOnly=$timestampOnly skipped=$skipped excludedDirectories=$excludedDirectories"
  if ($missing -or $unexpected -or $changed) { exit 1 }
  Write-Output 'OK: regular file paths and contents match.'
  exit 0
} catch {
  [Console]::Error.WriteLine("Manifest operation incomplete: $($_.Exception.Message)")
  exit 2
}
