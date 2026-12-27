# Copy a UTF-8 list of asset paths, preserving their relative layout.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)][string]$SourceRoot,
  [Parameter(Mandatory = $true)][string]$DestinationRoot,
  [Parameter(Mandatory = $true)][string]$FileList,
  [switch]$Force,
  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
try {
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters

  $ErrorActionPreference = 'Stop'
  function Get-RootDirectory([string]$Path) {
    Assert-LiteralRenamePath $Path
    $dir = Get-Item -LiteralPath $Path -Force
    if ($dir -isnot [IO.DirectoryInfo]) { throw "Expected filesystem directory: $Path" }
    for ($parent = $dir; $null -ne $parent; $parent = $parent.Parent) {
      if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Use a directory path without links: $($parent.FullName)"
      }
    }
    Assert-IncludedDirectory $dir $exclusions
    return $dir.FullName
  }

  function Resolve-AssetPath([string]$Root, [string[]]$Parts) {
    $path = $Root
    for ($i = 0; $i -lt $Parts.Count; $i++) {
      if ($i -lt $Parts.Count - 1 -and $exclusions.Contains($Parts[$i])) { throw "Excluded directory in asset path: $($Parts -join '/')" }
      $path = [IO.Path]::Combine($path, $Parts[$i])
      try { $attributes = [IO.File]::GetAttributes($path) }
      catch [IO.FileNotFoundException] { continue }
      catch [IO.DirectoryNotFoundException] { continue }
      if ($attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked path not allowed: $path" }
      if ($i -eq $Parts.Count - 1 -and ($attributes -band [IO.FileAttributes]::Directory) -and $exclusions.Contains($Parts[$i])) {
        throw "Excluded directory in asset path: $path"
      }
      if ($i -lt $Parts.Count - 1 -and !($attributes -band [IO.FileAttributes]::Directory)) {
        throw "Not a directory: $path"
      }
    }
    return $path
  }

  function Assert-RegularAsset($Item) {
    if ($Item -isnot [IO.FileInfo] -or ($IsUnixHost -and $Item.UnixStat.ItemType -ne 'File')) {
      throw "Expected a regular asset file: $($Item.FullName)"
    }
  }

  function Get-AssetIdentity($Item) {
    if ($IsUnixHost) { return "$($Item.UnixStat.DeviceId):$($Item.UnixStat.Inode)" }
    # Windows PowerShell does not expose a filesystem ID on FileInfo.
    if (!('AssetCopy.WindowsFileId' -as [type])) {
      Add-Type -TypeDefinition @'
  using System;
  using System.IO;
  using System.ComponentModel;
  using System.Runtime.InteropServices;
  using Microsoft.Win32.SafeHandles;
  namespace AssetCopy {
      public static class WindowsFileId {
          [StructLayout(LayoutKind.Sequential)]
          private struct FileInformation {
              public uint Attributes;
              public System.Runtime.InteropServices.ComTypes.FILETIME Created, Accessed, Written;
              public uint Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
          }
          [DllImport("kernel32.dll", SetLastError = true)]
          private static extern bool GetFileInformationByHandle(SafeFileHandle handle, out FileInformation info);
          public static string Read(string path) {
              using (var file = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) {
                  FileInformation info;
                  if (!GetFileInformationByHandle(file.SafeFileHandle, out info))
                      throw new Win32Exception(Marshal.GetLastWin32Error());
                  return info.Volume + ":" + info.IndexHigh + ":" + info.IndexLow;
              }
          }
      }
  }
'@
    }
    return [AssetCopy.WindowsFileId]::Read($Item.FullName)
  }

  function Assert-CopyDestination([string]$Path) {
    if (Test-Path -LiteralPath $Path) {
      $existing = Get-Item -LiteralPath $Path -Force
      if (!$existing.PSIsContainer) { Assert-RegularAsset $existing }
      if ($existing.PSIsContainer -or $existing.LinkType -eq 'HardLink' -or !$Force) {
        throw "Destination exists (use -Force only for regular files): $Path"
      }
      if ($sourceIds.Contains((Get-AssetIdentity $existing))) {
        throw "Destination is a listed source: $Path"
      }
    }
  }

  $IsUnixHost = [IO.Path]::DirectorySeparatorChar -eq '/'
  $sourceIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  $source = Get-RootDirectory $SourceRoot
  $destination = Get-RootDirectory $DestinationRoot
  if (Test-SameFilesystemPath -Left $source -Right $destination) { throw 'Source and destination roots must be distinct.' }
  $seenComparer = Get-RenameTargetComparer $destination
  $seen = [Collections.Generic.Dictionary[string,string]]::new($seenComparer)
  Assert-LiteralRenamePath $FileList
  $plan = @(foreach ($line in Get-Content -LiteralPath $FileList -Encoding UTF8) {
    $name = $line.Trim()
    if (!$name) { continue }
    if ($name -match '^[\\/]{2}') { throw "UNC paths are not allowed: $name" }
    $parts = $name.TrimStart('/','\') -split '[\\/]'
    foreach ($part in $parts) {
      if (!$part -or $part -match '[<>:"|?*\x00-\x1f]|[ .]$|^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') {
        throw "Asset path not allowed: $name"
      }
    }
    if (!(Test-FilenameTextFilter $filenameFilter $parts[-1])) { continue }
    $src = Resolve-AssetPath $source $parts
    $dst = Resolve-AssetPath $destination $parts
    if (!(Test-Path -LiteralPath $src -PathType Leaf)) { Write-Warning "Source file not found, skipping: $src"; continue }
    $sourceItem = Get-Item -LiteralPath $src -Force
    Assert-RegularAsset $sourceItem
    if ($seen.ContainsKey($dst)) {
      if (![string]::Equals($seen[$dst], $dst, [StringComparison]::Ordinal)) { throw "Ambiguous destination spelling: $dst" }
      continue
    }
    $seen.Add($dst, $dst)
    if ($Force) { $null = $sourceIds.Add((Get-AssetIdentity $sourceItem)) }
    [pscustomobject]@{ Source = $src; Destination = $dst; Parts = $parts }
  })
  foreach ($entry in $plan) {
    Assert-CopyDestination $entry.Destination
    for ($parent = [IO.Path]::GetDirectoryName($entry.Destination); $parent -and $parent -ine $destination; $parent = [IO.Path]::GetDirectoryName($parent)) {
      if ($seen.ContainsKey($parent)) { throw "Destination needed as both file and directory: $parent" }
    }
  }
  foreach ($entry in $plan) {
    $message = "$($entry.Source) -> $($entry.Destination)"
    if ($WhatIfPreference) {
      Write-BatchChange -Preview -Message $message
    } elseif ($PSCmdlet.ShouldProcess($entry.Destination, "Copy from $($entry.Source)")) {
      # Confirmation may leave time for a previously checked directory or file to change.
      $src = Resolve-AssetPath (Get-RootDirectory $source) $entry.Parts
      $dst = Resolve-AssetPath (Get-RootDirectory $destination) $entry.Parts
      Assert-RegularAsset (Get-Item -LiteralPath $src -Force)
      Assert-CopyDestination $dst
      try {
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst))
        [IO.File]::Copy($src, $dst, $Force.IsPresent)
      } catch { throw "Copy failed: '$src' -> '$dst'. $($_.Exception.Message)" }
      Write-BatchChange 'COPIED' $message
    }
  }
} finally {
  Write-ElapsedTime $elapsedTimer.Elapsed
}
