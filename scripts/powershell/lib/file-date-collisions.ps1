function Test-RegularDateFile($Item) {
  return ($Item -is [IO.FileInfo] -and !($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
    ([IO.Path]::DirectorySeparatorChar -eq '\' -or $Item.UnixStat.ItemType -eq 'File'))
}

function Get-DateDirectoryComparer([string]$Path, $Items) {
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

function New-DateDirectoryIndex([string]$Path) {
  $items = @(Get-ChildItem -LiteralPath $Path -Force)
  # A real opposite-case spelling can be a directory or a link, not just a file.
  $comparer = Get-DateDirectoryComparer $Path $items
  $foldApfs = $IsMacOS -and $comparer -eq [StringComparer]::OrdinalIgnoreCase -and ([IO.DriveInfo]::new($Path)).DriveFormat -eq 'apfs'
  if ($foldApfs) { $comparer = [StringComparer]::Ordinal }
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

function Group-DateTargets($Entries, $Directory) {
  $groups = [Collections.Generic.Dictionary[string,object]]::new($Directory.Comparer)
  foreach ($entry in $Entries) {
    $key = Get-DateTargetKey $Directory $entry.NewName
    if (!$groups.ContainsKey($key)) { $groups[$key] = [Collections.Generic.List[object]]::new() }
    $groups[$key].Add($entry)
  }
  return ,$groups
}

function Group-DateParents($Entries) {
  $parents = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
  foreach ($entry in $Entries) {
    if (!$parents.ContainsKey($entry.ParentPath)) { $parents[$entry.ParentPath] = [Collections.Generic.List[object]]::new() }
    $parents[$entry.ParentPath].Add($entry)
  }
  return ,$parents
}

function Get-DateContentHash($Entry) {
  if (!$Entry.Hash) {
    $item = if ([IO.Path]::DirectorySeparatorChar -eq '/' -and $Entry.Item.Name.Contains('\')) {
      # PowerShell treats backslashes as separators even with -LiteralPath.
      Get-ChildItem -LiteralPath $Entry.ParentPath -Force | Where-Object {
        [string]::Equals($_.Name, $Entry.Item.Name, [StringComparison]::Ordinal)
      }
    } else { Get-Item -LiteralPath $Entry.Item.FullName -Force }
    $size = $item.Length
    $modified = $item.LastWriteTimeUtc
    if (!(Test-RegularDateFile $item) -or $size -ne $Entry.Item.Length -or $modified -ne $Entry.Item.LastWriteTimeUtc) {
      throw "File changed during collision preflight: '$($Entry.Item.FullName)'."
    }
    $stream = [IO.File]::OpenRead($item.FullName)
    try { $hash = (Get-FileHash -Algorithm SHA256 -InputStream $stream).Hash }
    finally { $stream.Dispose() }
    $item.Refresh()
    if (!$item.Exists -or $item.Length -ne $size -or $item.LastWriteTimeUtc -ne $modified) {
      throw "File changed during collision preflight: '$($item.FullName)'."
    }
    $Entry.Hash = $hash
  }
  return $Entry.Hash
}

function Write-DateCollision($Group, $Occupant, $Eligible) {
  Write-Host "Target collision: $($Group[0].TargetPath)"
  foreach ($entry in $Group) { Write-Host "  Source: $($entry.Item.FullName) [$($entry.Source)]" }
  $participants = @($Group | ForEach-Object { $_ })
  if ($null -ne $Occupant) {
    if ($Eligible) {
      Write-Host "  Occupied: $($Occupant.FullName) [$($Eligible.Source)]"
      $participants += $Eligible
    } else { Write-Host "  Blocker: $($Occupant.FullName)" }
  }
  if ($participants.Count -gt 1) {
    $sizes = @($participants | Group-Object { $_.Item.Length })
    $distinct = $sizes.Count
    foreach ($size in $sizes) {
      if ($size.Count -lt 2) { continue }
      $hashes = @($size.Group | Group-Object { Get-DateContentHash $_ })
      $distinct += $hashes.Count - 1
      foreach ($hash in $hashes) {
        if ($hash.Count -gt 1) {
          $paths = $hash.Group | ForEach-Object { $_.Item.FullName }
          Write-Host "  Identical content (SHA-256 $($hash.Name)): $($paths -join ', ')"
        }
      }
    }
    if ($distinct -gt 1) { Write-Host "  Distinct content groups: $distinct" }
  }
}

function Assert-DateTargets($Entries, $Directories, $Unchanged) {
  $blocked = $false
  foreach ($parent in (Group-DateParents $Entries).GetEnumerator()) {
    $directory = $Directories[$parent.Key]
    $groups = Group-DateTargets $parent.Value $directory
    foreach ($group in $groups.Values) {
      $occupant = Find-DateTarget $directory $group[0].NewName
      if ($occupant -and [string]::Equals($occupant.FullName, $group[0].Item.FullName, [StringComparison]::Ordinal)) {
        $occupant = $null
      }
      if ($group.Count -gt 1 -or $occupant) {
        $eligible = if ($occupant) { $Unchanged[$occupant.FullName] }
        Write-DateCollision $group $occupant $eligible
        $blocked = $true
      }
    }
  }
  if ($blocked) { throw 'Date prefix collision detected. No files were renamed.' }
}

function Get-OrderedDateRepresentatives($Unchanged, $Directory) {
  $families = [Collections.Generic.Dictionary[string,object]]::new($Directory.Comparer)
  foreach ($entry in $Unchanged) {
    if ($entry.Suffix.Contains('_DUP_')) { continue }
    $key = Get-DateTargetKey $Directory $entry.CleanName
    if (!$families.ContainsKey($key)) { $families[$key] = [Collections.Generic.List[object]]::new() }
    $families[$key].Add($entry)
  }
  foreach ($key in @($families.Keys)) {
    # Generated numbers have no extra leading zeros; length then ordinal digits is numeric order.
    $families[$key] = @($families[$key] | Sort-Object { $_.Suffix.Length }, { $_.Suffix })
  }
  return ,$families
}

function Get-DateContentGroups($Group) {
  foreach ($size in ($Group | Group-Object { $_.Item.Length } | Sort-Object { [long]$_.Name } -Descending)) {
    $byName = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($entry in $size.Group) { $byName.Add($entry.Item.Name, $entry) }
    [string[]]$ordered = @($byName.Keys)
    [Array]::Sort($ordered, [StringComparer]::Ordinal)
    $byContent = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $orderedGroups = [Collections.Generic.List[object]]::new()
    foreach ($name in $ordered) {
      $entry = $byName[$name]
      $hash = if ($ordered.Length -gt 1) { Get-DateContentHash $entry } else { '' }
      if (!$byContent.ContainsKey($hash)) {
        $byContent[$hash] = [Collections.Generic.List[object]]::new()
        $orderedGroups.Add($byContent[$hash])
      }
      $byContent[$hash].Add($entry)
    }
    foreach ($content in $orderedGroups) { ,$content }
  }
}

function Set-DateSuffixTarget($Entry, [string]$Stem, [string]$Label, $Directory, $Reserved) {
  for ($number = 1; ; $number++) {
    $suffix = $number.ToString('D2', [Globalization.CultureInfo]::InvariantCulture)
    $name = "${Stem}_${Label}_${suffix}$($Entry.Item.Extension)"
    $key = Get-DateTargetKey $Directory $name
    if (!$Reserved.Contains($key) -and !(Find-DateTarget $Directory $name)) {
      $null = $Reserved.Add($key)
      $Entry.NewName = $name
      $Entry.TargetPath = [IO.Path]::Combine($Entry.ParentPath, $name)
      return
    }
  }
}

function Set-DateCollisionSuffixes($Entries, $Directories, $Unchanged) {
  $blocked = $false
  $stableParents = Group-DateParents $Unchanged.Values
  foreach ($parent in (Group-DateParents $Entries).GetEnumerator()) {
    $directory = $Directories[$parent.Key]
    $groups = Group-DateTargets $parent.Value $directory
    $families = Get-OrderedDateRepresentatives $stableParents[$parent.Key] $directory
    $reserved = [Collections.Generic.HashSet[string]]::new($groups.Keys, $directory.Comparer)
    $keys = [string[]]@($groups.Keys)
    [Array]::Sort($keys, [StringComparer]::Ordinal)
    foreach ($key in $keys) {
      $group = $groups[$key]
      $occupant = Find-DateTarget $directory $group[0].NewName
      $clean = if ($occupant) { $Unchanged[$occupant.FullName] }
      if ($occupant -and (!$clean -or $clean.Suffix)) {
        Write-DateCollision $group $occupant $null
        $blocked = $true
        continue
      }
      $representatives = $families[$key]
      if ($group.Count -eq 1 -and !$occupant -and !$representatives) { continue }
      $hasClean = $null -ne $occupant
      # Keep a single content group as one result, not a list of separate files.
      foreach ($content in @(Get-DateContentGroups $group)) {
        $first = $content[0]
        $representative = $null
        foreach ($candidate in $representatives) {
          if ($candidate.Item.Length -eq $first.Item.Length -and (Get-DateContentHash $candidate) -ceq (Get-DateContentHash $first)) {
            $representative = $candidate
            break
          }
        }
        $duplicatesStart = 0
        if (!$representative) {
          if ($hasClean) {
            $cleanStem = [IO.Path]::GetFileNameWithoutExtension($first.NewName)
            Set-DateSuffixTarget $first $cleanStem 'ALT' $directory $reserved
          } else { $hasClean = $true }
          $representative = $first
          $duplicatesStart = 1
        }
        $stem = [IO.Path]::GetFileNameWithoutExtension($representative.NewName)
        for ($i = $duplicatesStart; $i -lt $content.Count; $i++) {
          Set-DateSuffixTarget $content[$i] $stem 'DUP' $directory $reserved
        }
      }
    }
  }
  if ($blocked) { throw 'Date prefix collision with an ineligible occupant. No files were renamed.' }
}
