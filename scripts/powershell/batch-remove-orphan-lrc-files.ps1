# Permanently delete LRC files without same-directory audio matches.
# pwsh -NoProfile -File scripts/powershell/batch-remove-orphan-lrc-files.ps1 -Path ./music -Recurse -WhatIf
# powershell.exe -NoProfile -File scripts\powershell\batch-remove-orphan-lrc-files.ps1 -Path E:\Music -WhatIf

[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [switch]$Recurse,
  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
. (Join-Path $PSScriptRoot 'lib/batch-output.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
try {
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/media-extensions.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters

  $ErrorActionPreference = 'Stop'
  $audioExtensions = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($extension in (Get-MediaExtensions -FileType Audio)) {
    $null = $audioExtensions.Add('.' + $extension)
  }

  Assert-LiteralRenamePath $Path
  $root = Get-Item -LiteralPath $Path -Force
  if ($root -isnot [System.IO.DirectoryInfo]) {
    throw "Path is not a filesystem directory: $Path"
  }
  if ($root.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
    throw "Use a real directory, not a directory link: $Path"
  }

  Assert-IncludedDirectory $root $exclusions
  $unix = [IO.Path]::DirectorySeparatorChar -eq '/'
  function Test-PlainLyricsFile($Item) {
    return $Item -is [IO.FileInfo] -and !($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
      (!$unix -or $Item.UnixStat.ItemType -eq 'File')
  }

  $directories = [System.Collections.Generic.Queue[string]]::new()
  $directories.Enqueue($root.FullName)
  $orphans = [System.Collections.Generic.List[IO.FileInfo]]::new()

  # Finish every directory scan before deleting anything. Do not traverse directory links.
  while ($directories.Count -gt 0) {
    $entries = @(Get-ChildItem -LiteralPath $directories.Dequeue() -Force)
    $audioNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $entries) {
      if ($entry.PSIsContainer) {
        if ($Recurse -and !$exclusions.Contains($entry.Name) -and !($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
          Assert-LiteralRenamePath $entry.FullName
          $directories.Enqueue($entry.FullName)
        }
      } elseif ($audioExtensions.Contains($entry.Extension)) {
        $null = $audioNames.Add($entry.BaseName)
      }
    }
    foreach ($entry in $entries) {
      if ([StringComparer]::OrdinalIgnoreCase.Equals($entry.Extension, '.lrc') -and (Test-PlainLyricsFile $entry) -and
          (Test-FilenameTextFilter $filenameFilter $entry.Name) -and
          !$audioNames.Contains($entry.BaseName)) {
        $orphans.Add($entry)
      }
    }
  }

  $deleted = 0
  foreach ($item in $orphans) {
    $orphan = $item.FullName
    if ($WhatIfPreference) {
      Write-BatchChange -Preview -Message "Orphan LRC file: $orphan"
    } elseif ($PSCmdlet.ShouldProcess($orphan, 'Permanently delete orphan LRC file')) {
      # Recheck the file type after preflight and any confirmation prompt.
      $current = if ($unix -and $item.Name.Contains('\')) {
        Get-ChildItem -LiteralPath $item.DirectoryName -File -Force | Where-Object {
          [StringComparer]::Ordinal.Equals($_.Name, $item.Name)
        }
      } else { Get-Item -LiteralPath $orphan -Force }
      if (!(Test-PlainLyricsFile $current)) { throw "Orphan LRC file changed before deletion: '$orphan'." }
      # File.Delete cannot recursively remove a directory if the path changes after scanning.
      [System.IO.File]::Delete($orphan)
      $deleted++
      Write-BatchChange 'DELETED' "Orphan LRC file: $orphan"
    }
  }
  if ($WhatIfPreference) {
    Write-Host ("Preview Complete! Would delete {0} orphan LRC file(s)." -f $orphans.Count)
  } else {
    Write-Host ("Task Complete! Deleted {0} orphan LRC file(s)." -f $deleted)
  }
} finally {
  Write-ElapsedTime $elapsedTimer.Elapsed
}
