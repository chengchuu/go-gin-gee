# Windows PowerShell's File.Move may copy across volumes. Never request COPY_ALLOWED.
if ([IO.Path]::DirectorySeparatorChar -eq '\' -and !('GeeScripts.MonthFiles' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace GeeScripts {
    public static class MonthFiles {
        [StructLayout(LayoutKind.Sequential)]
        private struct Info {
            public uint Attributes, CreationLow, CreationHigh, AccessLow, AccessHigh,
                        WriteLow, WriteHigh, Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        private static extern SafeFileHandle CreateFile(string path, uint access, uint share,
            IntPtr security, uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", SetLastError=true)]
        private static extern bool GetFileInformationByHandle(SafeFileHandle handle, out Info info);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        private static extern bool MoveFileEx(string source, string target, uint flags);

        public static string Identity(string path) {
            // OPEN_EXISTING and BACKUP_SEMANTICS allow directory handles without write access.
            using (var handle = CreateFile(path, 0, 7, IntPtr.Zero, 3, 0x02000000, IntPtr.Zero)) {
                if (handle.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
                return OpenFileIdentity(handle);
            }
        }
        public static string OpenFileIdentity(SafeFileHandle handle) {
            Info info;
            if (!GetFileInformationByHandle(handle, out info))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            return String.Format("{0}:{1}:{2}", info.Volume, info.IndexHigh, info.IndexLow);
        }
        public static void Rename(string source, string target) {
            if (!MoveFileEx(source, target, 0)) throw new Win32Exception(Marshal.GetLastWin32Error());
        }
    }
}
'@
}

function Get-MonthIdentity($Item) {
  if ([IO.Path]::DirectorySeparatorChar -eq '\') {
    return [GeeScripts.MonthFiles]::Identity($Item.FullName)
  }
  if ($null -eq $Item.UnixStat.DeviceId -or $null -eq $Item.UnixStat.Inode) {
    throw "Cannot identify '$($Item.FullName)'."
  }
  return "$($Item.UnixStat.DeviceId):$($Item.UnixStat.Inode)"
}

function Get-MonthVolume($Item) {
  return (Get-MonthIdentity $Item).Split(':')[0]
}

function Assert-MonthVolume($File, $Directory) {
  $from = Get-MonthVolume $File
  $to = Get-MonthVolume $Directory
  if (!$from -or !$to) { throw "Unknown volume: '$($File.FullName)' -> '$($Directory.FullName)'." }
  if ($from -ne $to) {
    throw "Cross-volume moves are not supported: '$($File.FullName)' -> '$($Directory.FullName)'. Use Copy, verify the destination, then delete the source manually only if satisfied."
  }
}

function Move-MonthFile([string]$Source, [string]$Target) {
  if ([IO.Path]::DirectorySeparatorChar -eq '\') {
    [GeeScripts.MonthFiles]::Rename($Source, $Target)
  } else {
    Move-FileExclusively $Source $Target
  }
}

function Assert-MonthPathLength([string]$Path, [bool]$Directory) {
  $limit = if ($Directory) { 248 } else { 260 }
  if ($Path.Length -ge $limit -or [IO.Path]::GetFileName($Path).Length -gt 255) {
    throw "Path too long for Windows PowerShell: '$Path'."
  }
}

function Get-MonthSnapshot($File) {
  [pscustomobject]@{
    Path = $File.FullName
    Identity = Get-MonthIdentity $File
    Size = $File.Length
    Modified = $File.LastWriteTimeUtc
    Created = $File.CreationTimeUtc
  }
}

function Get-StableMonthFile($Snapshot) {
  $file = Get-Item -LiteralPath $Snapshot.Path -Force -ErrorAction Stop
  if (!(Test-RegularDateFile $file) -or $file.Length -ne $Snapshot.Size -or
      $file.LastWriteTimeUtc -ne $Snapshot.Modified -or (Get-MonthIdentity $file) -ne $Snapshot.Identity) {
    throw "File changed during transfer: '$($Snapshot.Path)'."
  }
  return $file
}

function Get-MonthHash($Snapshot, $Cache) {
  $null = Get-StableMonthFile $Snapshot
  $key = "$($Snapshot.Identity):$($Snapshot.Size):$($Snapshot.Modified.Ticks)"
  if ($null -ne $Cache -and $Cache.ContainsKey($key)) { return $Cache[$key] }
  # Windows PowerShell 5.1 can prompt for ProviderPath when hashing by path under -Confirm.
  $stream = [IO.File]::OpenRead($Snapshot.Path)
  try {
    $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256 -ErrorAction Stop).Hash
  } finally {
    $stream.Dispose()
  }
  $null = Get-StableMonthFile $Snapshot
  if (!$hash) { throw "Cannot hash '$($Snapshot.Path)'." }
  if ($null -ne $Cache) { $Cache[$key] = $hash }
  return $hash
}

function Set-MonthCopyTimes($Snapshot, $Path) {
  try {
    [IO.File]::SetCreationTimeUtc($Path, $Snapshot.Created)
    if ([IO.File]::GetCreationTimeUtc($Path) -ne $Snapshot.Created) {
      Write-Warning "Creation time could not be preserved for '$($Snapshot.Path)'."
    }
  } catch {
    Write-Warning "Cannot preserve creation time for '$($Snapshot.Path)': $($_.Exception.Message)"
  }
  [IO.File]::SetLastWriteTimeUtc($Path, $Snapshot.Modified)
  $actual = [IO.File]::GetLastWriteTimeUtc($Path)
  if ($actual -ne $Snapshot.Modified) {
    # FAT stores modification times in two-second increments; exFAT uses 10 ms.
    $format = [IO.DriveInfo]::new($Path).DriveFormat
    $step = switch ($format) {
      'FAT' { 20000000 }
      'FAT32' { 20000000 }
      'exFAT' { 100000 }
      default { 1 }
    }
    if ($actual.Ticks % $step -or [Math]::Abs(($actual - $Snapshot.Modified).Ticks) -ge $step) {
      throw "Modification time verification failed for '$($Snapshot.Path)'."
    }
  }
}

function Copy-MonthFile($Entry, $Cache) {
  $source = $Entry.Snapshot
  $hash = Get-MonthHash $source $Cache
  $stage = $Entry.Stage
  $stream = [IO.File]::Open($stage, 'CreateNew', 'Write', 'None')
  $published = $false
  $stageId = $null
  try {
    try {
      $stageId = if ([IO.Path]::DirectorySeparatorChar -eq '\') {
        # The stage is exclusively open. Identify that handle without reopening its path.
        [GeeScripts.MonthFiles]::OpenFileIdentity($stream.SafeFileHandle)
      } else {
        Get-MonthIdentity (Get-Item -LiteralPath $stage -Force -ErrorAction Stop)
      }
      $reader = [IO.File]::OpenRead($source.Path)
      try { $reader.CopyTo($stream) } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
    $staged = Get-Item -LiteralPath $stage -Force -ErrorAction Stop
    if (!(Test-RegularDateFile $staged) -or (Get-MonthIdentity $staged) -ne $stageId) {
      throw "Staged file changed: '$stage'."
    }
    # Finish all writes before hashing so the verified timestamp stays valid through publication.
    Set-MonthCopyTimes $source $stage
    $copy = Get-MonthSnapshot (Get-Item -LiteralPath $stage -Force -ErrorAction Stop)
    if ($copy.Identity -ne $stageId -or $copy.Size -ne $source.Size -or (Get-MonthHash $copy $null) -ne $hash) {
      throw "Copy verification failed for '$($source.Path)'."
    }
    $null = Get-StableMonthFile $source
    $null = Get-StableMonthFile $copy
    Move-MonthFile $stage $Entry.Target
    $published = $true
  } finally {
    if (!$published -and (Test-RenameDestinationExists $stage)) {
      $remaining = Get-Item -LiteralPath $stage -Force -ErrorAction Stop
      if ((Test-RegularDateFile $remaining) -and (Get-MonthIdentity $remaining) -eq $stageId) {
        [IO.File]::Delete($stage)
      } else {
        Write-Warning "Cannot verify ownership; inspect staging path manually: '$stage'."
      }
    }
  }
}
