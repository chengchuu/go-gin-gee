. (Join-Path $PSScriptRoot 'directory-index.ps1')

function Set-NumericRenameSuffixes($Entries, [switch]$OrdinalSourceOrder, [scriptblock]$SkipName) {
  $culture = [Globalization.CultureInfo]::InvariantCulture
  foreach ($parent in (Group-DateParents $Entries).GetEnumerator()) {
    $directory = New-DateDirectoryIndex $parent.Key -CaseInsensitive
    $groups = Group-DateTargets $parent.Value $directory
    # Reserve every natural target before assigning any suffixes.
    $reserved = [Collections.Generic.HashSet[string]]::new($groups.Keys, $directory.Comparer)
    foreach ($group in $groups.Values) {
      if ($group.Count -eq 1 -and !(Find-DateTarget $directory $group[0].NewName)) { continue }
      $byPriority = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
      foreach ($entry in $group) {
        # Pad to the width of Int64.MaxValue, the priority for names without a converted timestamp.
        $key = if ($OrdinalSourceOrder) { $entry.Item.FullName }
          else { $entry.FirstUnixMilliseconds.ToString('D19', $culture) + $entry.Item.FullName }
        $byPriority.Add($key, $entry)
      }
      [string[]]$keys = @($byPriority.Keys)
      [Array]::Sort($keys, [StringComparer]::Ordinal)

      $first = $byPriority[$keys[0]]
      $start = if (Find-DateTarget $directory $first.NewName) { 0 } else { 1 }
      $number = 2
      for ($i = $start; $i -lt $keys.Length; $i++) {
        $entry = $byPriority[$keys[$i]]
        $stem = $entry.NewName.Substring(0, $entry.NewName.Length - $entry.Extension.Length)
        do {
          $name = $stem + '_' + $number.ToString($culture) + $entry.Extension
          $number++
          $key = Get-DateTargetKey $directory $name
        } while ($reserved.Contains($key) -or (Find-DateTarget $directory $name) -or
            ($SkipName -and (& $SkipName $name $entry.Extension)))
        $null = $reserved.Add($key)
        $entry.NewName = $name
        $entry.TargetPath = [IO.Path]::Combine($entry.ParentPath, $name)
      }
    }
  }
}
