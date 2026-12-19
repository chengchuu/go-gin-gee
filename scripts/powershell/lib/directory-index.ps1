function Test-RegularDateFile($Item) {
  return ($Item -is [IO.FileInfo] -and !($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
    ([IO.Path]::DirectorySeparatorChar -eq '\' -or $Item.UnixStat.ItemType -eq 'File'))
}

function Get-DateDirectoryComparer([string]$Path, $Items, [switch]$InferFromParent) {
  $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach ($item in $Items) { $null = $names.Add($item.Name) }
  foreach ($item in $Items) {
    $letter = [regex]::Match($item.Name, '[A-Za-z]')
    if (!$letter.Success) { continue }
    $flipped = if ($letter.Value -cmatch '[A-Z]') { $letter.Value.ToLowerInvariant() } else { $letter.Value.ToUpperInvariant() }
    $other = $item.Name.Substring(0, $letter.Index) + $flipped + $item.Name.Substring($letter.Index + 1)
    if ($names.Contains($other)) { return [StringComparer]::Ordinal }
    if (Test-RenameDestinationExists ([IO.Path]::Combine($Path, $other))) {
      return [StringComparer]::OrdinalIgnoreCase
    }
    return [StringComparer]::Ordinal
  }
  # Empty monthly folders often have no letters to probe. Use an existing
  # ancestor spelling on the same device rather than creating a probe file.
  if ($InferFromParent -and [IO.Path]::DirectorySeparatorChar -eq '/') {
    $dir = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    while ($dir.Parent) {
      $parent = Get-Item -LiteralPath $dir.Parent.FullName -Force -ErrorAction Stop
      if ($dir.UnixStat.DeviceId -ne $parent.UnixStat.DeviceId) { break }
      if ($dir.Name -cmatch '[A-Za-z]') {
        return Get-DateDirectoryComparer $parent.FullName @($dir)
      }
      $dir = $parent
    }
    if ($IsLinux) { return [StringComparer]::Ordinal }
  }
  return [StringComparer]::OrdinalIgnoreCase
}

function ConvertTo-ApfsCaseFold([string]$Name) {
  if ($Name -cmatch '^[\x00-\x7F]*$') { return $Name.ToLowerInvariant() }
  if (!('GeeScripts.ApfsCaseFold' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

namespace GeeScripts {
    public static class ApfsCaseFold {
        private const string CoreFoundation = "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation";

        [StructLayout(LayoutKind.Sequential)]
        private struct Range { public IntPtr Location; public IntPtr Length; }

        [DllImport(CoreFoundation)]
        private static extern IntPtr CFStringCreateMutable(IntPtr allocator, IntPtr maxLength);
        [DllImport(CoreFoundation, CharSet = CharSet.Unicode)]
        private static extern void CFStringAppendCharacters(IntPtr value, string characters, IntPtr length);
        [DllImport(CoreFoundation)]
        private static extern void CFStringFold(IntPtr value, UIntPtr flags, IntPtr locale);
        [DllImport(CoreFoundation)]
        private static extern IntPtr CFStringGetLength(IntPtr value);
        [DllImport(CoreFoundation)]
        private static extern void CFStringGetCharacters(IntPtr value, Range range,
            [Out, MarshalAs(UnmanagedType.LPArray, ArraySubType = UnmanagedType.U2)] char[] characters);
        [DllImport(CoreFoundation)]
        private static extern void CFRelease(IntPtr value);

        public static string Fold(string name) {
            IntPtr value = CFStringCreateMutable(IntPtr.Zero, IntPtr.Zero);
            if (value == IntPtr.Zero) throw new OutOfMemoryException("Cannot allocate a filename for case folding.");
            try {
                CFStringAppendCharacters(value, name, new IntPtr(name.Length));
                CFStringFold(value, new UIntPtr(1), IntPtr.Zero); // kCFCompareCaseInsensitive, nonlocalized
                IntPtr length = CFStringGetLength(value);
                char[] characters = new char[length.ToInt32()];
                CFStringGetCharacters(value, new Range { Location = IntPtr.Zero, Length = length }, characters);
                return new string(characters);
            } finally { CFRelease(value); }
        }
    }
}
'@
  }
  return [GeeScripts.ApfsCaseFold]::Fold($Name)
}

function Get-DateTargetKey($Directory, [string]$Name) {
  # OrdinalIgnoreCase misses full case folds as used by case-insensitive APFS (e.g. sharp s and ss).
  if ($Directory.FoldApfsCase) {
    $Name = ConvertTo-ApfsCaseFold ($Name.Normalize([Text.NormalizationForm]::FormD))
  }
  if ($IsMacOS) { return $Name.Normalize([Text.NormalizationForm]::FormC) }
  return $Name
}

function New-DateDirectoryIndex([string]$Path, [switch]$InferFromParent, [switch]$CaseInsensitive) {
  $items = @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)
  # A real opposite-case spelling can be a directory or a link, not just a file.
  $comparer = Get-DateDirectoryComparer $Path $items -InferFromParent:$InferFromParent
  $foldApfs = $IsMacOS -and $comparer -eq [StringComparer]::OrdinalIgnoreCase -and ([IO.DriveInfo]::new($Path)).DriveFormat -eq 'apfs'
  if ($foldApfs) { $comparer = [StringComparer]::Ordinal }
  elseif ($CaseInsensitive) { $comparer = [StringComparer]::OrdinalIgnoreCase }
  $directory = [pscustomobject]@{
    Names = [Collections.Generic.Dictionary[string,object]]::new($comparer)
    Comparer = $comparer; Path = $Path; FoldApfsCase = $foldApfs
  }
  foreach ($item in $items) { $directory.Names[(Get-DateTargetKey $directory $item.Name)] = $item }
  return $directory
}

function Find-DateTarget($Directory, [string]$Name) {
  $item = $Directory.Names[(Get-DateTargetKey $Directory $Name)]
  if ($null -ne $item) { return $item }
  # Also check aliases that aren't captured by ordinal comparison.
  $path = [IO.Path]::Combine($Directory.Path, $Name)
  if (Test-RenameDestinationExists $path) { [pscustomobject]@{ FullName = $path } }
}

function Group-DateParents($Entries) {
  $parents = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
  foreach ($entry in $Entries) {
    if (!$parents.ContainsKey($entry.ParentPath)) { $parents[$entry.ParentPath] = [Collections.Generic.List[object]]::new() }
    $parents[$entry.ParentPath].Add($entry)
  }
  return ,$parents
}

function Group-DateTargets($Entries, $Directory) {
  $groups = [Collections.Generic.Dictionary[string,object]]::new($Directory.Comparer)
  foreach ($entry in $Entries) {
    $key = Get-DateTargetKey $Directory $entry.NewName
    if (!$groups.ContainsKey($key)) { $groups[$key] = [Collections.Generic.List[object]]::new() }
    $groups[$key].Add($entry)
  }
  return ,$groups
}
