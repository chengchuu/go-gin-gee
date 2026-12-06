# Number immediate video files by modification time, then name.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)][string]$Path,
  [string[]]$ExcludeNames,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
$exclusions = New-DirectoryExclusionSet $PSBoundParameters

$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $Path -PathType Container)) { throw "Expected directory: $Path" }
Assert-IncludedDirectory (Get-Item -LiteralPath $Path -Force) $exclusions
$extensions = '.mp4','.mov','.mkv','.avi','.wmv','.flv','.webm','.m4v','.mpeg','.mpg','.3gp','.ts'
$files = @(Get-ChildItem -LiteralPath $Path -File | Where-Object { $extensions -contains $_.Extension } |
  Sort-Object LastWriteTime, Name)
$plan = @(for ($i = 0; $i -lt $files.Count; $i++) {
  $file = $files[$i]
  $name = 'VID{0:D4}{1}' -f ($i + 1), $file.Extension
  if (![string]::Equals($file.Name, $name, [StringComparison]::Ordinal)) {
    [pscustomobject]@{ Item = $file; NewName = $name; ParentPath = $file.DirectoryName
      TargetPath = Join-Path $file.DirectoryName $name; TempPath = $null }
  }
})

function Assert-TargetsAvailable($Entries, $Occupants) {
  $moving = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach ($entry in $Entries) { $null = $moving.Add($entry.Item.Name) }
  foreach ($entry in $Entries) {
    foreach ($name in $Occupants[$entry.NewName]) {
      if (!$moving.Contains($name)) {
        throw "Target already occupied: $($entry.TargetPath)"
      }
    }
  }
}

function Invoke-RenameStep {
  param($Entry, [string]$Source, [string]$Destination)

  try {
    Rename-Item -LiteralPath $Source -NewName $Destination -ErrorAction Stop -Confirm:$false -WhatIf:$false
  } catch {
    $destinationPath = Join-Path $Entry.ParentPath $Destination
    throw "Rename failed: '$Source' -> '$destinationPath' (original: '$($Entry.Item.FullName)', final: '$($Entry.TargetPath)'). $($_.Exception.Message)"
  }
}

function Complete-PlannedRename {
  param($Entry)

  Invoke-RenameStep -Entry $Entry -Source $Entry.TempPath -Destination $Entry.NewName
  $Entry.TempPath = $null
  Write-Host ("Renamed: {0} -> {1}" -f $Entry.Item.Name, $Entry.NewName)
}

$occupants = @{}
foreach ($item in Get-ChildItem -LiteralPath $Path -Force) {
  if (!$occupants.ContainsKey($item.Name)) { $occupants[$item.Name] = @() }
  $occupants[$item.Name] += $item.Name
}
Assert-TargetsAvailable $plan $occupants
$approved = @(foreach ($entry in $plan) {
  if ($PSCmdlet.ShouldProcess($entry.Item.FullName, "Rename to $($entry.NewName)")) { $entry }
})
if ($WhatIfPreference) {
  Write-Host "Preview Complete! Would rename $($plan.Count) file(s)."
  return
}
Assert-TargetsAvailable $approved $occupants
try {
  foreach ($entry in $approved) {
    $temp = "__tmp_rename_{0}.tmp" -f [guid]::NewGuid().ToString('N')
    Invoke-RenameStep $entry $entry.Item.FullName $temp
    $entry.TempPath = Join-Path $entry.ParentPath $temp
  }
  foreach ($entry in $approved) { Complete-PlannedRename $entry }
} catch {
  foreach ($entry in $approved) {
    if ($entry.TempPath) {
      try { Invoke-RenameStep $entry $entry.TempPath $entry.Item.Name }
      catch { Write-Warning "Could not restore temporary item: $($_.Exception.Message)" -WarningAction Continue }
    }
  }
  throw
}
Write-Host "Task Complete! Renamed $($approved.Count) file(s)."
