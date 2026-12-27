. (Join-Path $PSScriptRoot 'batch-output.ps1')
. (Join-Path $PSScriptRoot 'directory-index.ps1')

function Test-RenameDestinationExists([string]$Path) {
  try { $null = [IO.File]::GetAttributes($Path); return $true }
  catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { return $false }
}

function Move-FileExclusively([string]$Source, [string]$Destination) {
  $windows = [IO.Path]::DirectorySeparatorChar -eq '\'
  if (!$windows -and !$IsMacOS -and !$IsLinux) { throw 'Exclusive renames require Windows, macOS, or Linux.' }
  # Use a same-volume, no-replacement operation for either a file or a directory.
  if (!('GeeScripts.ExclusiveRename' -as [type])) {
    Add-Type -TypeDefinition @'
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace GeeScripts {
    public static class ExclusiveRename {
        private const int AtCurrentDirectory = -100;
        private const uint MacRenameExclusive = 4;
        private const uint LinuxRenameNoReplace = 1;

        [DllImport("kernel32.dll", EntryPoint = "MoveFileExW", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
        private static extern bool MoveWindows(string source, string destination, uint flags);

        [DllImport("libSystem.B.dylib", EntryPoint = "renamex_np", SetLastError = true)]
        private static extern int RenameMac(string source, string destination, uint flags);

        [DllImport("libc", EntryPoint = "renameat2", SetLastError = true)]
        private static extern int RenameLinux(int sourceDirectory, string source,
            int destinationDirectory, string destination, uint flags);

        public static void Move(string source, string destination, bool windows, bool macOS) {
            if (windows) {
                if (!MoveWindows(source, destination, 0)) throw new Win32Exception(Marshal.GetLastWin32Error());
                return;
            }
            // .NET's Unix move can call overwriting rename after a separate existence check.
            int result = macOS ? RenameMac(source, destination, MacRenameExclusive)
                : RenameLinux(AtCurrentDirectory, source, AtCurrentDirectory, destination, LinuxRenameNoReplace);
            if (result != 0) throw new Win32Exception(Marshal.GetLastWin32Error());
        }
    }
}
'@
  }
  [GeeScripts.ExclusiveRename]::Move($Source, $Destination, $windows, $IsMacOS)
}

function Invoke-RenameStep {
  param($Entry, [string]$Source, [string]$Destination, [switch]$NoOverwrite)

  $destinationPath = [IO.Path]::Combine($Entry.ParentPath, $Destination)
  try {
    if ($NoOverwrite) {
      if (Test-RenameDestinationExists $destinationPath) { throw "Destination already exists: '$destinationPath'." }
      Move-FileExclusively $Source $destinationPath
    } else {
      Rename-Item -LiteralPath $Source -NewName $Destination -ErrorAction Stop -Confirm:$false -WhatIf:$false
    }
  } catch {
    throw "Rename failed: '$Source' -> '$destinationPath' (original: '$($Entry.Item.FullName)', final: '$($Entry.TargetPath)'). $($_.Exception.Message)"
  }
}

function Get-ApprovedRenames($Entries, $Caller, [string]$Root, [switch]$Preview) {
  foreach ($entry in $Entries) {
    $detail = ''
    if ($entry.PSObject.Properties['LabelKept']) {
      $detail = " [$($entry.Source)]"
      if ($entry.LabelKept) { $detail += " (kept $($entry.Label) label for the same date)" }
    }
    $from = Get-BatchDisplayPath $Root $entry.Item.FullName
    $to = Get-BatchDisplayPath $Root $entry.TargetPath
    $message = "$from -> $to$detail"
    if ($Preview) {
      Write-BatchChange -Preview -Message $message
    } elseif ($Caller.ShouldProcess($entry.Item.FullName, "Rename to '$($entry.NewName)'$detail")) {
      $entry | Add-Member -NotePropertyName DisplayChange -NotePropertyValue $message
      $entry
    }
  }
}

function Complete-PlannedRename {
  param($Entry, [switch]$NoOverwrite)

  Invoke-RenameStep -Entry $Entry -Source $Entry.TempPath -Destination $Entry.NewName -NoOverwrite:$NoOverwrite
  $Entry.TempPath = $null
  Write-BatchChange 'RENAMED' $Entry.DisplayChange
}

function Invoke-ApprovedRenamePlan {
  param(
    [object[]]$Entries,
    [string]$TemporaryPrefix,
    [switch]$FinalizeEach,
    [switch]$NoOverwrite
  )

  # The caller supplies the approved order. Directories finish individually
  # so moving a parent cannot invalidate a child's temporary path.
  try {
    foreach ($entry in $Entries) {
      do {
        $tempName = '{0}{1}.tmp' -f $TemporaryPrefix, [guid]::NewGuid().ToString('N')
        $tempPath = Join-Path $entry.ParentPath $tempName
      } while (Test-Path -LiteralPath $tempPath)
      Invoke-RenameStep -Entry $entry -Source $entry.Item.FullName -Destination $tempName -NoOverwrite:$NoOverwrite
      $entry.TempPath = $tempPath
      if ($FinalizeEach) {
        Complete-PlannedRename -Entry $entry -NoOverwrite:$NoOverwrite
      }
    }
    if (!$FinalizeEach) {
      foreach ($entry in $Entries) { Complete-PlannedRename -Entry $entry -NoOverwrite:$NoOverwrite }
    }
  } catch {
    foreach ($entry in $Entries) {
      if ($null -eq $entry.TempPath) { continue }
      try {
        Invoke-RenameStep -Entry $entry -Source $entry.TempPath -Destination $entry.Item.Name -NoOverwrite:$NoOverwrite
      } catch {
        Write-Warning ("Could not restore temporary item: {0}" -f $_.Exception.Message) -WarningAction Continue
      }
    }
    throw
  }
}

function Test-SameFilesystemPath {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Left,

    [Parameter(Mandatory = $true)]
    [string]$Right
  )

  if ($IsWindows -or $env:OS -eq "Windows_NT") {
    return [string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)
  }

  if ([string]::Equals($Left, $Right, [System.StringComparison]::Ordinal)) {
    return $true
  }

  if (![string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)) {
    return $false
  }

  $leftIdentity = if ($IsMacOS) {
    & stat -f "%d:%i" -- $Left 2>$null
  } else {
    & stat -c "%d:%i" -- $Left 2>$null
  }

  $rightIdentity = if ($IsMacOS) {
    & stat -f "%d:%i" -- $Right 2>$null
  } else {
    & stat -c "%d:%i" -- $Right 2>$null
  }

  return ($LASTEXITCODE -eq 0 -and $leftIdentity -eq $rightIdentity)
}

function Get-RenameTargetComparer([string]$Path) {
  if ($IsWindows -or $env:OS -eq 'Windows_NT') {
    return [StringComparer]::OrdinalIgnoreCase
  }
  if ($IsLinux) {
    return [StringComparer]::Ordinal
  }
  if ($IsMacOS) {
    return [StringComparer]::OrdinalIgnoreCase
  }
  return [StringComparer]::Ordinal
}

function Get-RenameCollisionGroups($Entries) {
  $parents = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
  foreach ($entry in $Entries) {
    if (!$parents.ContainsKey($entry.ParentPath)) { $parents[$entry.ParentPath] = [Collections.Generic.List[object]]::new() }
    $parents[$entry.ParentPath].Add($entry)
  }
  foreach ($parent in $parents.GetEnumerator()) {
    if ($parent.Value.Count -lt 2) { continue }
    $directory = if ($IsMacOS) { New-DateDirectoryIndex $parent.Key -CaseInsensitive }
    $comparer = if ($directory) { $directory.Comparer } else { Get-RenameTargetComparer $parent.Key }
    $targets = [Collections.Generic.Dictionary[string,object]]::new($comparer)
    foreach ($entry in $parent.Value) {
      $key = if ($directory) { Get-DateTargetKey $directory $entry.NewName } else { $entry.NewName }
      if (!$targets.ContainsKey($key)) { $targets[$key] = [Collections.Generic.List[object]]::new() }
      $targets[$key].Add($entry)
    }
    foreach ($target in $targets.GetEnumerator()) {
      if ($target.Value.Count -gt 1) { ,$target.Value }
    }
  }
}
