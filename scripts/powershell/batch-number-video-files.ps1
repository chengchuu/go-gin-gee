# Number immediate video files by modification time, then name.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)][string]$Path,
  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions,
  [switch]$SkipCommonFiles = $true
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
try {
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/common-file-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters

  $ErrorActionPreference = 'Stop'
  Assert-LiteralRenamePath $Path
  if (!(Test-Path -LiteralPath $Path -PathType Container)) { throw "Expected directory: $Path" }
  Assert-IncludedDirectory (Get-Item -LiteralPath $Path -Force) $exclusions
  $extensions = [Collections.Generic.HashSet[string]]::new(
    [string[]]@('.mp4','.mov','.mkv','.avi','.wmv','.flv','.webm','.m4v','.mpeg','.mpg','.3gp','.ts'),
    [StringComparer]::OrdinalIgnoreCase)
  $files = @(Get-ChildItem -LiteralPath $Path -File | Where-Object {
    (!$SkipCommonFiles -or !$commonFileNames.Contains($_.Name)) -and $extensions.Contains($_.Extension) -and
    (Test-FilenameTextFilter $filenameFilter $_.Name)
  } |
    Sort-Object LastWriteTime, Name)
  $plan = @(for ($i = 0; $i -lt $files.Count; $i++) {
    $file = $files[$i]
    $name = 'VID{0:D4}{1}' -f ($i + 1), $file.Extension
    if (![string]::Equals($file.Name, $name, [StringComparison]::Ordinal)) {
      Assert-LiteralRenamePath $file.FullName
      [pscustomobject]@{ Item = $file; NewName = $name; ParentPath = $file.DirectoryName
        TargetPath = Join-Path $file.DirectoryName $name; TempPath = $null }
    }
  })

  function Assert-TargetsAvailable($Entries, $Occupants) {
    $comparer = Get-RenameTargetComparer $Path
    $moving = [Collections.Generic.HashSet[string]]::new($comparer)
    foreach ($entry in $Entries) { $null = $moving.Add($entry.Item.Name) }
    foreach ($entry in $Entries) {
      foreach ($name in $Occupants[$entry.NewName]) {
        if (!$moving.Contains($name)) {
          throw "Target already occupied: $($entry.TargetPath)"
        }
      }
    }
  }

  $occupants = [Collections.Generic.Dictionary[string,object]]::new((Get-RenameTargetComparer $Path))
  foreach ($item in Get-ChildItem -LiteralPath $Path -Force) {
    if (!$occupants.ContainsKey($item.Name)) { $occupants[$item.Name] = @() }
    $occupants[$item.Name] += $item.Name
  }
  Assert-TargetsAvailable $plan $occupants
  $approved = @(Get-ApprovedRenames $plan $PSCmdlet (Get-Item -LiteralPath $Path -Force).FullName -Preview:$WhatIfPreference)
  if ($WhatIfPreference) {
    Write-Host "Preview Complete! Would rename $($plan.Count) file(s)."
    return
  }
  Assert-TargetsAvailable $approved $occupants
  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_rename_'

  Write-Host "Task Complete! Renamed $($approved.Count) file(s)."
} finally {
  Write-ElapsedTime $elapsedTimer.Elapsed
}
