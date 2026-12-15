. (Join-Path $PSScriptRoot 'directory-index.ps1')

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
