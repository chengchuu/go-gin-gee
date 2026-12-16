# Preview: ./scripts/powershell/batch-organize-files-by-month.ps1 -SourcePath ./Inbox -DestinationPath ./Photos -Recurse -WhatIf
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory)][string]$SourcePath,
  [Parameter(Mandatory)][string]$DestinationPath,
  [ValidateSet('Copy','Move')][string]$Mode = 'Copy',
  [ValidateSet('Stop','SkipIdentical')][string]$OnCollision = 'Stop',
  [switch]$Recurse,
  [switch]$IncludeUnassigned,
  [ValidateNotNullOrEmpty()][string[]]$FileType = 'All',
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$SkipCommonFiles = $true,
  [string[]]$ExcludeNames,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$timer = [Diagnostics.Stopwatch]::StartNew()
try {
  $ErrorActionPreference = 'Stop'
  $today = [datetime]::Today
  foreach ($helper in 'directory-exclusions','common-file-names','media-extensions','filename-text-filter',
      'rename-helpers','directory-index','month-transfer','month-planning') {
    . (Join-Path $PSScriptRoot "lib/$helper.ps1")
  }
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $extensions = @(Get-MediaExtensions -FileType $FileType)
  $filter = New-FilenameTextFilter $PSBoundParameters
  $source = Get-MonthRoot $SourcePath $exclusions
  $destination = Get-MonthRoot $DestinationPath $exclusions
  $sameRoot = Test-MonthRoots $source $destination
  if ($sameRoot -and $Mode -ne 'Move') { throw 'Same-root organization requires explicit -Mode Move.' }
  if ($Mode -eq 'Move' -and $OnCollision -ne 'Stop') { throw 'SkipIdentical is only available for Copy.' }
  if (!$sameRoot -and $IncludeUnassigned) { Write-Warning '-IncludeUnassigned has no effect with different roots.' }

  # Keep protected month names in the index without entering their directories.
  $rootIndex = New-DateDirectoryIndex $destination.FullName -InferFromParent
  $months = @{}
  foreach ($child in $rootIndex.Names.Values) {
    if (!$child.PSIsContainer -and !($child.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
    $month = Get-DirectoryMonth $child.Name
    if ($month) {
      if (!$months.ContainsKey($month)) { $months[$month] = [Collections.Generic.List[object]]::new() }
      $months[$month].Add($child)
    }
  }

  $stats = @{ Skipped = 0 }
  $cache = @{}
  $plan = [Collections.Generic.List[object]]::new()
  $conflicts = [Collections.Generic.List[string]]::new()
  $identical = 0
  $newFolders = 0
  $entries = Get-MonthCandidates $source $sameRoot $today $stats | Sort-Object Month, @{ Expression = { $_.Item.FullName } }
  foreach ($batch in $entries | Group-Object Month) {
    try {
      $folder = Get-MonthFolder $destination $rootIndex $months $batch.Name $exclusions
    } catch {
      $conflicts.Add("$($_.Exception.Message) Sources: $($batch.Group.Snapshot.Path -join ', ')")
      continue
    }
    $before = $plan.Count
    $targets = Group-DateTargets $batch.Group $folder.Index
    foreach ($entry in $batch.Group) {
      $entry.Folder = $folder
      $entry.Target = [IO.Path]::Combine($folder.Path, $entry.NewName)
      $mapping = "$($entry.Snapshot.Path) -> $($entry.Target)"
      $key = Get-DateTargetKey $folder.Index $entry.NewName
      if ($targets[$key].Count -gt 1) {
        $conflicts.Add("Duplicate target: $mapping")
        continue
      }
      try {
        if (!(Test-MonthTransfer $entry $cache)) {
          Write-Host "SKIP $mapping (verified identical)"
          $identical++
          continue
        }
      } catch {
        $conflicts.Add("$mapping - $($_.Exception.Message)")
        continue
      }
      if ($sameRoot) {
        $mapping = "$(Get-BatchDisplayPath $source.FullName $entry.Snapshot.Path) -> $(Get-BatchDisplayPath $destination.FullName $entry.Target)"
      }
      $entry | Add-Member -NotePropertyName DisplayChange -NotePropertyValue $mapping
      $plan.Add($entry)
    }
    if ($folder.New -and $plan.Count -gt $before) { $newFolders++ }
  }

  Write-Host "Plan: $($plan.Count) $Mode transfer(s), $newFolders new directory(s), $($stats.Skipped) skipped, $identical identical."
  if ($WhatIfPreference -or $conflicts.Count) {
    $shown = @{}
    foreach ($entry in $plan) {
      if ($entry.Folder.New -and !$shown[$entry.Month]) {
        Write-BatchChange -Preview -Message "Directory: $($entry.Folder.Path)"
        $shown[$entry.Month] = $true
      }
      Write-BatchChange -Preview -Message $entry.DisplayChange
    }
  }
  if ($conflicts.Count) {
    foreach ($problem in $conflicts) { Write-Host "CONFLICT $problem" }
    throw "Preflight failed: $($conflicts.Count) conflict(s). Nothing transferred."
  }
  if ($WhatIfPreference) { return }
  $approved = @(
    foreach ($entry in $plan) {
      $action = "$Mode to '$($entry.Target)'"
      if ($entry.Folder.New) { $action += " (create '$($entry.Folder.Path)' if approved)" }
      if ($PSCmdlet.ShouldProcess($entry.Snapshot.Path, $action)) { $entry }
    }
  )
  $status = if ($Mode -eq 'Move') { 'MOVED' } else { 'COPIED' }
  $completed = 0
  $failed = 0
  try {
    foreach ($entry in $approved) {
      $folder = $entry.Folder
      $dir = Get-MonthRoot $folder.Existing.FullName $exclusions
      if ((Get-MonthIdentity $dir) -ne $folder.Identity) { throw "Destination changed: '$($dir.FullName)'." }
      if ($folder.New) {
        if (Test-RenameDestinationExists $folder.Path) { throw "Directory path now occupied: '$($folder.Path)'." }
        $null = [IO.Directory]::CreateDirectory($folder.Path)
        Write-BatchChange 'CREATED' "Directory: $($folder.Path)"
        $dir = Get-MonthRoot $folder.Path $exclusions
        $folder.Identity = Get-MonthIdentity $dir
        $folder.Existing = $dir
        $folder.New = $false
      }
      if ($Mode -eq 'Move') {
        $file = Get-StableMonthFile $entry.Snapshot
        Assert-MonthVolume $file $dir
        Move-MonthFile $file.FullName $entry.Target
      } else {
        Copy-MonthFile $entry $cache
      }
      $completed++
      Write-BatchChange $status $entry.DisplayChange
    }
  } catch {
    $failed = 1
    $detail = "Transfer failed: '$($entry.Snapshot.Path)' -> '$($entry.Target)'. $($_.Exception.Message)"
    if ($_.ScriptStackTrace) { $detail += "`n$($_.ScriptStackTrace)" }
    throw [System.IO.IOException]::new($detail, $_.Exception)
  } finally {
    Write-Host "Completed: $completed; declined: $($plan.Count - $approved.Count); failed: $failed; pending: $($approved.Count - $completed - $failed)."
  }
} finally {
  Write-ElapsedTime $timer.Elapsed
}
