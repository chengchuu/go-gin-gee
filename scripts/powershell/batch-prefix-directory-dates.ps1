# Preview: ./scripts/powershell/batch-prefix-directory-dates.ps1 -Path ./Photos -Recurse -WhatIf
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory)][string]$Path,
  [switch]$Recurse,
  [ValidateSet('_','-')][string]$Separator = '_',
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [string[]]$ExcludeNames,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$timer = [Diagnostics.Stopwatch]::StartNew()
try {
  $ErrorActionPreference = 'Stop'
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  . (Join-Path $PSScriptRoot 'lib/directory-date-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/directory-index.ps1')

  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $filter = New-FilenameTextFilter $PSBoundParameters
  Assert-LiteralRenamePath $Path
  $root = Get-Item -LiteralPath $Path -Force
  if ($root -isnot [IO.DirectoryInfo] -or ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Expected a non-linked filesystem directory: '$Path'."
  }
  Assert-IncludedDirectory $root $exclusions

  $skipped = 0
  $directories = Get-IncludedRenameItems $root.FullName $exclusions Directory $Recurse -RequireLiteralDirectories |
    Sort-Object FullName -Descending
  $plan = @(foreach ($item in $directories) {
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
    if (!(Test-FilenameTextFilter $filter $item.Name -Directory)) { continue }
    $proposal = Get-DirectoryDateProposal $item.Name $Separator $item.FullName
    if (!$proposal) { continue }
    Assert-LiteralRenamePath $item.FullName
    if (Test-ProtectedDescendant $item $exclusions) {
      $relative = Get-BatchDisplayPath $root.FullName $item.FullName
      Write-BatchChange SKIPPED "$relative (contains a protected descendant)"
      $skipped++
      continue
    }
    Assert-DirectoryDateProposal $proposal $Separator $item.FullName
    $name = $proposal.Name
    [pscustomobject]@{
      Item = $item; ParentPath = $item.Parent.FullName; TempPath = $null
      NewName = $name; TargetPath = [IO.Path]::Combine($item.Parent.FullName, $name)
    }
  })

  $conflicts = @(foreach ($parent in (Group-DateParents $plan).GetEnumerator()) {
    $index = New-DateDirectoryIndex $parent.Key -InferFromParent
    foreach ($group in (Group-DateTargets $parent.Value $index).Values) {
      $sources = foreach ($entry in $group) { $entry.Item.FullName }
      if ($group.Count -gt 1) {
        "Target collision: '$($group[0].TargetPath)' from $($sources -join ', ')"
      }
      $occupied = Find-DateTarget $index $group[0].NewName
      if ($occupied) {
        "Target already exists: '$($sources -join ', ')' -> '$($occupied.FullName)'"
      }
    }
  })
  if ($conflicts.Count) { throw ($conflicts -join [Environment]::NewLine) }

  $approved = @(Get-ApprovedRenames $plan $PSCmdlet $root.FullName -Preview:$WhatIfPreference)
  if ($WhatIfPreference) {
    Write-Host "Preview Complete! Would rename $($plan.Count) directory(s). Skipped: $skipped." -ForegroundColor Yellow
    return
  }
  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_dirdate_' -FinalizeEach
  Write-Host "Task Complete! Renamed $($approved.Count) directory(s). Skipped: $skipped. Declined: $($plan.Count - $approved.Count)." -ForegroundColor Green
} finally {
  Write-ElapsedTime $timer.Elapsed
}
