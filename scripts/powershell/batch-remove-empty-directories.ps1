# Preview empty directories. Add -Delete to remove them permanently.
# pwsh -NoProfile -File scripts/powershell/batch-remove-empty-directories.ps1 -Path ./files -Recurse

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [switch]$Recurse,
  [switch]$IncludePlaceholderFiles,
  [switch]$IncludeEmptySubtrees,
  [switch]$Delete,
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
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters

  $ErrorActionPreference = 'Stop'

  function Get-DeletionRestriction($Item) {
    if ($Item.Attributes -band [IO.FileAttributes]::ReadOnly) {
      return "Read-only attribute: $($Item.Name)"
    }
    if (!('GeeScripts.DeleteAccess' -as [type])) {
      Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace GeeScripts {
    public static class DeleteAccess {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateFile(string path, uint rights, uint share,
            System.IntPtr security, uint disposition, uint flags, System.IntPtr template);

        [DllImport("libc", SetLastError = true)]
        private static extern int access(string path, int mode);

        public static int Check(string path, bool unix) {
            // POSIX removal requires write and search access on the parent.
            if (unix) return access(System.IO.Path.GetDirectoryName(path), 3) == 0
                ? 0 : Marshal.GetLastWin32Error();

            // Request DELETE access with all sharing, OPEN_EXISTING and directory
            // support. Never request delete-on-close or follow a final reparse point.
            using (var handle = CreateFile(path, 0x10000, 7, System.IntPtr.Zero,
                                           3, 0x02200000, System.IntPtr.Zero)) {
                return handle.IsInvalid ? Marshal.GetLastWin32Error() : 0;
            }
        }
    }
}
'@
    }
    $code = [GeeScripts.DeleteAccess]::Check($Item.FullName, $unix)
    if ($code) {
      if (($unix -and $code -in 1,13,30) -or (!$unix -and $code -in 5,19,32,33)) {
        throw [UnauthorizedAccessException]::new("$($Item.Name): $([ComponentModel.Win32Exception]::new($code).Message)")
      }
      throw [ComponentModel.Win32Exception]::new($code)
    }
  }

  function Write-CleanupSkip($Node, [string]$Reason) {
    $Node.Parent.Blocked = $true
    $counts.Skipped++
    Write-BatchChange 'SKIPPED' "Directory: $($Node.Path) ($Reason)"
  }

  function Write-CleanupFailure($Node, $Exception) {
    # Only access, sharing, busy, read-only filesystem and nonempty errors
    # are local to a candidate. Propagate unrelated I/O errors.
    if ($Exception -is [IO.IOException]) {
      $code = $Exception.HResult
      if ($unix) {
        # ENOTEMPTY is 66 on macOS and 39 on Linux.
        $notEmpty = if ($IsMacOS) { 66 } else { 39 }
        if ($code -notin 1,13,16,30,$notEmpty) { throw $Exception }
      } elseif (($code -band 0xffff) -notin 5,19,32,33,145) { throw $Exception }
    }
    $counts.Failed++
    Write-CleanupSkip $Node $Exception.Message
  }

  function Get-RealDirectory {
    param([string]$LiteralPath)

    Assert-LiteralRenamePath $LiteralPath
    $directory = Get-Item -LiteralPath $LiteralPath -Force
    if ($directory -isnot [System.IO.DirectoryInfo] -or
        ($directory.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
      throw "Expected a real filesystem directory at '$LiteralPath'."
    }
    return $directory
  }

  try {
    if ($IncludeEmptySubtrees -and !$Recurse) {
      throw '-IncludeEmptySubtrees requires -Recurse.'
    }

    $placeholderNames = [Collections.Generic.HashSet[string]]::new(
      [string[]]@('.gitkeep', '.DS_Store'), [StringComparer]::Ordinal)
    $unix = [IO.Path]::DirectorySeparatorChar -eq '/'
    $counts = @{ Skipped = 0; Failed = 0 }
    $root = Get-RealDirectory $Path
    Assert-IncludedDirectory $root $exclusions
    $rootNode = [pscustomobject]@{ Path = $root.FullName; Parent = $null; Eligible = $false; Blocked = $false }
    $pending = [System.Collections.Generic.Queue[object]]::new()
    $scanned = [System.Collections.Generic.List[object]]::new()
    $pending.Enqueue($rootNode)

    # Scan every candidate before making changes. The root is only a traversal entry.
    while ($pending.Count -gt 0) {
      $node = $pending.Dequeue()
      $isRoot = $null -eq $node.Parent
      try {
        $directory = Get-RealDirectory $node.Path
        $entries = @(Get-ChildItem -LiteralPath $node.Path -Force)
      } catch [UnauthorizedAccessException], [IO.IOException] {
        if ($isRoot) { throw }
        Write-CleanupFailure $node $_.Exception
        $node.Parent.Eligible = $false
        continue
      }
      foreach ($entry in $entries) {
        if ($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
          $node.Eligible = $false
        } elseif ($entry -is [System.IO.DirectoryInfo]) {
          if ($exclusions.Contains($entry.Name)) { $node.Eligible = $false; continue }
          if ($Recurse -or $isRoot) {
            $pending.Enqueue([pscustomobject]@{
              Path = $entry.FullName
              Parent = $node
              Eligible = $true
              Blocked = $false
              Directory = $entry
              Placeholders = [Collections.Generic.Dictionary[string,IO.FileInfo]]::new([StringComparer]::Ordinal)
            })
          }
          if (!$IncludeEmptySubtrees) { $node.Eligible = $false }
        } elseif (!$isRoot -and $IncludePlaceholderFiles -and
                  $entry -is [System.IO.FileInfo] -and $placeholderNames.Contains($entry.Name) -and
                  (!$unix -or $entry.UnixStat.ItemType -eq 'File')) {
          $node.Placeholders.Add($entry.Name, $entry)
        } else {
          $node.Eligible = $false
        }
      }
      if (!$isRoot) {
        $node.Directory = $directory
        $scanned.Add($node)
      }
    }

    # Reversing breadth-first traversal visits the deepest directories first. Any ineligible child
    # keeps its parent out of the plan, even if other children can be removed.
    $plan = [System.Collections.Generic.List[object]]::new()
    for ($index = $scanned.Count - 1; $index -ge 0; $index--) {
      $node = $scanned[$index]
      $directoryName = [IO.Path]::GetFileName($node.Path)
      if (!(Test-FilenameTextFilter $filenameFilter $directoryName -Directory)) { $node.Eligible = $false }
      if ($node.Eligible) {
        try {
          foreach ($item in @($node.Directory) + @($node.Placeholders.Values)) {
            $reason = Get-DeletionRestriction $item
            if ($reason) {
              Write-CleanupSkip $node $reason
              $node.Eligible = $false
              break
            }
          }
        } catch [UnauthorizedAccessException], [IO.IOException] {
          Write-CleanupFailure $node $_.Exception
          $node.Eligible = $false
        }
      }
      if ($node.Eligible) {
        $plan.Add($node)
      } else {
        $node.Parent.Eligible = $false
      }
    }

    $removed = 0
    foreach ($node in $plan) {
      $action = 'Permanently delete directory'
      if ($node.Placeholders.Count -gt 0) {
        $action += ' and its placeholders (' + ($node.Placeholders.Keys -join ', ') + ')'
      }
      if (!$Delete -or $WhatIfPreference) {
        foreach ($file in $node.Placeholders.Values) {
          Write-BatchChange -Preview -Message "File: $($file.FullName)"
        }
        Write-BatchChange -Preview -Message "Directory: $($node.Path)"
        continue
      }
      if ($node.Blocked -or !$PSCmdlet.ShouldProcess($node.Path, $action)) {
        $reason = if ($node.Blocked) { 'Child directory retained' } else { 'Not confirmed' }
        Write-CleanupSkip $node $reason
        continue
      }

      try {
        # Recheck ancestors from the root down after confirmation.
        $ancestors = [System.Collections.Generic.Stack[string]]::new()
        for ($ancestor = $node; $null -ne $ancestor; $ancestor = $ancestor.Parent) {
          $ancestors.Push($ancestor.Path)
        }
        foreach ($directoryPath in $ancestors) { $null = Get-RealDirectory $directoryPath }
        $current = @(Get-ChildItem -LiteralPath $node.Path -Force)
        $reason = $null
        foreach ($entry in $current) {
          $planned = $node.Placeholders[$entry.Name]
          if ($entry -isnot [IO.FileInfo] -or
              ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
              ($unix -and $entry.UnixStat.ItemType -ne 'File') -or
              !$planned -or $entry.Length -ne $planned.Length -or
              $entry.LastWriteTimeUtc -ne $planned.LastWriteTimeUtc -or
              ($unix -and ($entry.UnixStat.DeviceId -ne $planned.UnixStat.DeviceId -or
                           $entry.UnixStat.Inode -ne $planned.UnixStat.Inode))) {
            $reason = 'Directory contents changed before deletion'
            break
          }
          $reason = Get-DeletionRestriction $entry
          if ($reason) { break }
        }
        # The listing and placeholder checks can outlive the original attributes.
        if (!$reason) { $reason = Get-DeletionRestriction (Get-RealDirectory $node.Path) }
        if ($reason) {
          Write-CleanupSkip $node $reason
          continue
        }
        foreach ($entry in $current) {
          [IO.File]::Delete($entry.FullName)
          Write-BatchChange 'DELETED' "File: $($entry.FullName)"
        }
        [IO.Directory]::Delete($node.Path, $false)
      } catch [UnauthorizedAccessException], [IO.IOException] {
        Write-CleanupFailure $node $_.Exception
        continue
      }
      $removed++
      Write-BatchChange 'DELETED' "Directory: $($node.Path)"
    }

    if (!$Delete -or $WhatIfPreference) {
      $summary = "Preview complete. Would delete $($plan.Count) directory(s)."
    } else {
      $summary = "Cleanup complete. Deleted $removed directory(s)."
    }
    Write-Host "$summary Skipped $($counts.Skipped) directory(s) ($($counts.Failed) failed)."
    if ($counts.Failed) { exit 1 }
  } catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
  }
} finally {
  Write-ElapsedTime $elapsedTimer.Elapsed
}
