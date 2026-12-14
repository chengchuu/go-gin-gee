# Put the selected metadata or filename date first without rewriting file data.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory)][string]$Path,
  [switch]$Recurse,
  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions,
  [switch]$SkipCommonFiles = $true,
  [ValidateNotNullOrEmpty()][string[]]$FileType = 'All',
  [ValidateSet('ExifTool', 'WindowsShell', 'Filename')][string]$MetadataSource = 'ExifTool',
  [switch]$DateSourceLabel,
  [ValidateSet('_', '-')][string]$Separator = '_',
  [ValidateSet('Stop', 'SuffixBySize')][string]$OnCollision = 'Stop',
  [switch]$UseFileSystemDates
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
try {
  $cutoffUtc = if ($UseFileSystemDates) {
    if (!$DateSourceLabel) { throw '-UseFileSystemDates requires -DateSourceLabel.' }
    [datetime]::UtcNow
  }
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/common-file-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/media-extensions.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/file-date-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/file-date-metadata.ps1')
  . (Join-Path $PSScriptRoot 'lib/file-date-collisions.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')

  $ErrorActionPreference = 'Stop'
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $presetExtensions = @(Get-MediaExtensions -FileType $FileType)
  $suffixBySize = $OnCollision -eq 'SuffixBySize'
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters
  $shellReader = $null

  try {
    switch ($MetadataSource) {
      'ExifTool' {
        $application = Get-Command exiftool -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (!$application) {
          throw 'ExifTool is not on PATH. See guides/POWERSHELL_FILE_DATE_PREFIX.md for setup, or use -MetadataSource Filename or WindowsShell (Windows only).'
        }
      }
      'WindowsShell' {
        if ([IO.Path]::DirectorySeparatorChar -ne '\') { throw '-MetadataSource WindowsShell requires Windows.' }
        $shellReader = New-Object -ComObject Shell.Application
      }
    }

    if ([IO.Path]::DirectorySeparatorChar -eq '/' -and $Path.Contains('\')) {
      throw "Use a directory path without backslashes on Unix: '$Path'."
    }
    $root = Get-Item -LiteralPath $Path -Force
    if ($root -isnot [IO.DirectoryInfo]) { throw "Expected a filesystem directory: '$Path'." }
    Assert-IncludedDirectory $root $exclusions
    $items = @(Get-IncludedRenameItems $root.FullName $exclusions 'File' $Recurse -RequireLiteralDirectories | Where-Object {
      (!$SkipCommonFiles -or !$commonFileNames.Contains($_.Name)) -and
      (Test-FilenameTextFilter $filenameFilter $_.Name) -and
      (Test-RegularDateFile $_) -and ($presetExtensions.Count -eq 0 -or $presetExtensions -icontains $_.Extension.TrimStart('.'))
    })
    [string[]]$paths = @($items | ForEach-Object { $_.FullName })
    [Array]::Sort($paths, $items, [StringComparer]::Ordinal)
    if ($MetadataSource -eq 'ExifTool') {
      $records = Read-ExifToolFileDates $application.Source @($items | Where-Object { Get-FileDateMetadataKind $_.Extension $MetadataSource })
    }

    $entries = [Collections.Generic.List[object]]::new()
    $unchanged = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $directories = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($item in $items) {
      $kind = Get-FileDateMetadataKind $item.Extension $MetadataSource
      $metadata = if ($kind -and $MetadataSource -eq 'ExifTool') { Convert-ExifToolFileMetadata $records[$item.FullName] $kind }
        elseif ($kind) { Read-WindowsShellFileDate $shellReader $item $kind }
      $name = Get-DatePrefixedName $item $metadata $Separator -SuffixBySize:$suffixBySize -DateSourceLabel:$DateSourceLabel -FileSystemCutoffUtc $cutoffUtc
      if (!$name) { continue }
      $entry = [pscustomobject]@{
        Item = $item; ParentPath = $item.DirectoryName; NewName = $name.Name; CleanName = $name.CleanName
        Suffix = $name.Suffix; Source = $name.Source; Hash = $null; TempPath = $null
        Label = $name.Label; LabelKept = $name.LabelKept
        TargetPath = [IO.Path]::Combine($item.DirectoryName, $name.Name)
      }
      if ([string]::Equals($item.Name, $entry.NewName, [StringComparison]::Ordinal)) {
        $unchanged.Add($item.FullName, $entry)
      } else {
        $entries.Add($entry)
        if (!$directories.ContainsKey($entry.ParentPath)) {
          $directories.Add($entry.ParentPath, (New-DateDirectoryIndex $entry.ParentPath))
        }
      }
    }
  } finally {
    if ($shellReader) { $null = [Runtime.InteropServices.Marshal]::ReleaseComObject($shellReader) }
  }

  if ($suffixBySize) { Set-DateCollisionSuffixes $entries $directories $unchanged }
  Assert-DateTargets $entries $directories $unchanged
  $approved = @(
    foreach ($entry in $entries) {
      $action = "Rename to '$($entry.NewName)' [$($entry.Source)]"
      if ($entry.LabelKept) { $action += " (kept $($entry.Label) label for the same date)" }
      if ($PSCmdlet.ShouldProcess($entry.Item.FullName, $action)) { $entry }
    }
  )
  if ($WhatIfPreference) {
    Write-Host "Preview complete. Would rename $($entries.Count) file(s)."
  } elseif ($approved.Count) {
    Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_date_prefix_' -NoOverwrite
  } elseif (!$entries.Count) {
    Write-Host 'No file names need changes.'
  }
} finally {
  Write-ElapsedTime $elapsedTimer.Elapsed
}
