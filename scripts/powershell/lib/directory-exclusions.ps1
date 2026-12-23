# Shared by the filesystem utilities. Only directory components are matched.
function New-DirectoryExclusionSet($Arguments) {
  $set = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  if (!$Arguments.NoDefaultExclusions) {
    foreach ($name in '.git','.svn','.hg','.bzr','.jj','.sl','.vscode','.idea','.vs','node_modules','.photo-dates') {
      $null = $set.Add($name)
    }
  }
  if ($Arguments.ContainsKey('ExcludeNames')) {
    if (!$Arguments.ExcludeNames.Count) { throw '-ExcludeNames requires at least one directory name.' }
    foreach ($name in $Arguments.ExcludeNames) {
      if ($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name) -or
          $name -in '.', '..' -or $name -match '[/\\\x00]|^[a-zA-Z]:') {
        throw "Invalid -ExcludeNames value '$name'. Supply a directory name, not a path."
      }
      $null = $set.Add($name)
    }
  }
  return ,$set
}

function Assert-IncludedDirectory($Directory, $Exclusions) {
  if (!$Exclusions.Count) { return }
  for ($dir = $Directory; $null -ne $dir; $dir = $dir.Parent) {
    if ($Exclusions.Contains($dir.Name)) { throw "Excluded directory: $($dir.FullName)" }
    if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) {
      # Check the target ancestry too: a caller may select an alias to a protected tree.
      $link = Get-Item -LiteralPath $dir.FullName -Force -ErrorAction Stop
      if (!$link.Target) { throw "Cannot check directory link target: $($dir.FullName)" }
      $target = [IO.Path]::Combine($dir.Parent.FullName, [string]$link.Target)
      Assert-IncludedDirectory (Get-Item -LiteralPath $target -Force -ErrorAction Stop) $Exclusions
    }
  }
}

function Get-IncludedRenameItems($Root, $Exclusions, $TargetType, [bool]$Recursive, [switch]$RequireLiteralDirectories) {
  $pending = [Collections.Generic.Stack[string]]::new()
  $pending.Push($Root)
  while ($pending.Count) {
    foreach ($item in Get-ChildItem -LiteralPath $pending.Pop() -ErrorAction Stop) {
      if ($item.PSIsContainer) {
        if ($Exclusions.Contains($item.Name)) { continue }
        if ($TargetType -in 'Directory', 'All') { $item }
        if ($Recursive -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
          if ($RequireLiteralDirectories -and [IO.Path]::DirectorySeparatorChar -eq '/' -and $item.Name.Contains('\')) {
            throw "PowerShell treats a backslash in this directory name as a path separator: '$($item.FullName)'."
          }
          $pending.Push($item.FullName)
        }
      } elseif ($TargetType -in 'File', 'All') { $item }
    }
  }
}

function Assert-LiteralRenamePath([string]$Path) {
  if ([IO.Path]::DirectorySeparatorChar -eq '/' -and $Path.Contains('\')) {
    throw "PowerShell treats a backslash in this path as a separator: '$Path'."
  }
}

# Moving a directory also moves its hidden descendants, even without -Recurse.
function Test-ProtectedDescendant($Directory, $Exclusions) {
  if (!$Exclusions.Count -or ($Directory.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
  $pending = [Collections.Generic.Stack[string]]::new()
  $pending.Push($Directory.FullName)
  while ($pending.Count) {
    foreach ($child in Get-ChildItem -LiteralPath $pending.Pop() -Directory -Force -ErrorAction Stop) {
      if ($Exclusions.Contains($child.Name)) { return $true }
      if (!($child.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Assert-LiteralRenamePath $child.FullName
        $pending.Push($child.FullName)
      }
    }
  }
  return $false
}
