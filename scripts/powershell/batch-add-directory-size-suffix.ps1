# Preview: ./scripts/powershell/batch-add-directory-size-suffix.ps1 -Path ./Albums -WhatIf
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory)][string]$Path,
  [string[]]$ExcludeNames,
  [switch]$NoDefaultExclusions,
  [switch]$SkipCommonFiles = $true,
  [string[]]$IncludeText,
  [string[]]$ExcludeText
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$timer = [Diagnostics.Stopwatch]::StartNew()
try {
  $ErrorActionPreference = 'Stop'
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/common-file-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')

  function Format-DirectorySize([decimal]$Bytes) {
    $units = 'B', 'K', 'M', 'G', 'T', 'P'
    $index = 0
    while ($Bytes -ge 1000 -and $index -lt $units.Count - 1) {
      $Bytes /= 1000
      $index++
    }
    $rounded = [Math]::Round($Bytes, 0, [MidpointRounding]::AwayFromZero)
    if ($rounded -eq 1000 -and $index -lt $units.Count - 1) {
      $rounded = 1
      $index++
    }
    return "$rounded$($units[$index])"
  }

  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $filter = New-FilenameTextFilter $PSBoundParameters
  $unix = [IO.Path]::DirectorySeparatorChar -eq '/'
  if ($unix -and $Path.Contains('\')) { throw 'Use a root path without literal backslashes on Unix.' }
  $root = Get-Item -LiteralPath $Path -Force
  if ($root -isnot [IO.DirectoryInfo]) { throw "Expected a filesystem directory: '$Path'." }
  for ($parent = $root; $null -ne $parent; $parent = $parent.Parent) {
    if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) {
      throw "Use a directory path without links: $($parent.FullName)"
    }
  }
  Assert-IncludedDirectory $root $exclusions

  $plan = [Collections.Generic.List[object]]::new()
  $skipped = 0
  $unchanged = 0
  foreach ($dir in Get-ChildItem -LiteralPath $root.FullName -Directory -Force | Sort-Object Name) {
    $reason = if ($exclusions.Contains($dir.Name)) { 'excluded directory' }
      elseif ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { 'directory link' }
      elseif (!(Test-FilenameTextFilter $filter $dir.Name -Directory)) { 'name filter' }
    if ($reason) {
      Write-Host "Skipped: $($dir.Name) ($reason)"
      $skipped++
      continue
    }
    if ($unix -and $dir.Name.Contains('\')) { throw "Unsupported backslash in directory name: '$($dir.FullName)'." }

    [decimal]$bytes = 0
    $count = 0
    # Any subdirectory blocks the parent, even if hidden, excluded, or linked.
    foreach ($item in Get-ChildItem -LiteralPath $dir.FullName -Force) {
      if ($item.PSIsContainer) {
        $reason = "contains directory $($item.Name)"
        break
      }
      if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
      if ($unix -and $item.UnixStat.ItemType -ne 'File') { continue }
      if ($SkipCommonFiles -and $commonFileNames.Contains($item.Name)) { continue }
      $bytes += $item.Length
      $count++
    }
    if ($reason) {
      Write-Host "Skipped: $($dir.Name) ($reason)"
      $skipped++
      continue
    }

    $base = $dir.Name -creplace '(?<=[\s\S])_[0-9]+[BKMGTP]_[0-9]+F\z', ''
    $newName = '{0}_{1}_{2}F' -f $base, (Format-DirectorySize $bytes), $count
    if ($dir.Name.Equals($newName)) {
      Write-Host "Unchanged: $newName"
      $unchanged++
      continue
    }
    $plan.Add([pscustomobject]@{
      Item = $dir
      ParentPath = $root.FullName
      TempPath = $null
      NewName = $newName
      TargetPath = [IO.Path]::Combine($root.FullName, $newName)
    })
  }

  foreach ($group in Get-RenameCollisionGroups $plan) {
    $sources = ($group | ForEach-Object { $_.Item.Name }) -join ', '
    throw "Target collision: $($group[0].TargetPath). Sources: $sources. No directories renamed."
  }
  foreach ($entry in $plan) {
    if (Test-RenameDestinationExists $entry.TargetPath) {
      throw "Target already exists: $($entry.TargetPath). No directories renamed."
    }
  }

  $approved = @(
    foreach ($entry in $plan) {
      if ($PSCmdlet.ShouldProcess($entry.Item.FullName, "Rename to $($entry.NewName)")) { $entry }
    }
  )
  if ($WhatIfPreference) {
    Write-Host "Preview: Would rename $($plan.Count) directory(s), $unchanged unchanged, $skipped skipped."
    return
  }
  $skipped += $plan.Count - $approved.Count
  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_size_'
  Write-Host "Summary: $($approved.Count) renamed, $unchanged unchanged, $skipped skipped."
} finally {
  Write-ElapsedTime $timer.Elapsed
}
