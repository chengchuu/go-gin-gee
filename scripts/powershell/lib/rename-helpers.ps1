function Test-RenameDestinationExists([string]$Path) {
  try { $null = [IO.File]::GetAttributes($Path); return $true }
  catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { return $false }
}

function Move-FileExclusively([string]$Source, [string]$Destination) {
  if ([IO.Path]::DirectorySeparatorChar -eq '\') {
    [IO.File]::Move($Source, $Destination)
    return
  }
  if (!$IsMacOS -and !$IsLinux) { throw 'Exclusive renames require Windows, macOS, or Linux.' }
  # .NET's Unix File.Move can call overwriting rename after a separate existence check.
  if (!('GeeScripts.ExclusiveRename' -as [type])) {
    Add-Type -TypeDefinition @'
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace GeeScripts {
    public static class ExclusiveRename {
        private const int AtCurrentDirectory = -100;
        private const uint MacRenameExclusive = 4;
        private const uint LinuxRenameNoReplace = 1;

        [DllImport("libSystem.B.dylib", EntryPoint = "renamex_np", SetLastError = true)]
        private static extern int RenameMac(string source, string destination, uint flags);

        [DllImport("libc", EntryPoint = "renameat2", SetLastError = true)]
        private static extern int RenameLinux(int sourceDirectory, string source,
            int destinationDirectory, string destination, uint flags);

        public static void Move(string source, string destination, bool macOS) {
            int result = macOS ? RenameMac(source, destination, MacRenameExclusive)
                : RenameLinux(AtCurrentDirectory, source, AtCurrentDirectory, destination, LinuxRenameNoReplace);
            if (result != 0) throw new Win32Exception(Marshal.GetLastWin32Error());
        }
    }
}
'@
  }
  [GeeScripts.ExclusiveRename]::Move($Source, $Destination, $IsMacOS)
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

function Complete-PlannedRename {
  param($Entry, [switch]$NoOverwrite)

  Invoke-RenameStep -Entry $Entry -Source $Entry.TempPath -Destination $Entry.NewName -NoOverwrite:$NoOverwrite
  $Entry.TempPath = $null
  Write-Host ("Renamed: {0} -> {1}" -f $Entry.Item.Name, $Entry.NewName)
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
      if ($null -eq $entry.PSObject.Properties['Finalized']) {
        $entry | Add-Member -NotePropertyName Finalized -NotePropertyValue $false
      }
      do {
        $tempName = '{0}{1}.tmp' -f $TemporaryPrefix, [guid]::NewGuid().ToString('N')
        $tempPath = Join-Path $entry.ParentPath $tempName
      } while (Test-Path -LiteralPath $tempPath)
      Invoke-RenameStep -Entry $entry -Source $entry.Item.FullName -Destination $tempName -NoOverwrite:$NoOverwrite
      $entry.TempPath = $tempPath
      if ($FinalizeEach) {
        Complete-PlannedRename -Entry $entry -NoOverwrite:$NoOverwrite
        $entry.Finalized = $true
      }
    }
    if (!$FinalizeEach) {
      foreach ($entry in $Entries) { Complete-PlannedRename -Entry $entry -NoOverwrite:$NoOverwrite }
    }
  } catch {
    foreach ($entry in $Entries) {
      try {
        if ($null -ne $entry.TempPath) {
          Invoke-RenameStep -Entry $entry -Source $entry.TempPath -Destination $entry.Item.Name -NoOverwrite:$NoOverwrite
        } elseif ($entry.PSObject.Properties['Finalized'] -and $entry.Finalized) {
          if (Test-RenameDestinationExists $entry.TargetPath) {
            Invoke-RenameStep -Entry $entry -Source $entry.TargetPath -Destination $entry.Item.Name -NoOverwrite:$NoOverwrite
          }
        }
      } catch {
        $restoreKind = if ($null -ne $entry.TempPath) { 'temporary item' } else { 'renamed item' }
        Write-Warning ("Could not restore {0}: {1}" -f $restoreKind, $_.Exception.Message) -WarningAction Continue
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
    $targets = [Collections.Generic.Dictionary[string,object]]::new((Get-RenameTargetComparer $parent.Key))
    foreach ($entry in $parent.Value) {
      if (!$targets.ContainsKey($entry.TargetPath)) { $targets[$entry.TargetPath] = [Collections.Generic.List[object]]::new() }
      $targets[$entry.TargetPath].Add($entry)
    }
    foreach ($target in $targets.GetEnumerator()) {
      if ($target.Value.Count -gt 1) { ,$target.Value }
    }
  }
}
