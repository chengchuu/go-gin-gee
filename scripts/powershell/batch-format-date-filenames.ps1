# PowerShell
# Convert leading YY-MMDD or YY_MMDD date strings in file or directory names to YYYYMMDD.
#
# Example:
# 26-0802-project-topic.md -> 20260802-project-topic.md
# 25-0330_Video.md -> 20250330_Video.md
# 25-0714 -> 20250714
# 25_0714.md -> 20250714.md
#
# Windows GitBash
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-format-date-filenames.ps1" -Path "E:\NOTES"
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-format-date-filenames.ps1" -Path "/path/to/files"
#
# Preview only
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-format-date-filenames.ps1" -Path "/path/to/files" -WhatIf

[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [int]$Century = 2000,

  [ValidateSet("File", "Directory")]
  [string]$TargetType = "File",

  [switch]$Recurse,
  [string[]]$ExcludeNames,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
$exclusions = New-DirectoryExclusionSet $PSBoundParameters

[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Convert-LeadingDateString {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Name,

    [Parameter(Mandatory = $true)]
    [int]$Century
  )

  $match = [regex]::Match($Name, '^(?<year>\d{2})[-_](?<month>\d{2})(?<day>\d{2})(?<rest>(?:[-_].+|\..+)?)$')
  if (!$match.Success) {
    return $Name
  }

  $year = $Century + [int]$match.Groups["year"].Value
  $month = [int]$match.Groups["month"].Value
  $day = [int]$match.Groups["day"].Value

  try {
    $null = [datetime]::new($year, $month, $day)
  } catch {
    Write-Warning ("Invalid date in file name, skipping: {0}" -f $Name)
    return $Name
  }

  return "{0:D4}{1}{2}{3}" -f $year, $match.Groups["month"].Value, $match.Groups["day"].Value, $match.Groups["rest"].Value
}

function New-TemporaryFileName {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Directory
  )

  do {
    $name = "__tmp_dateformat_{0}.tmp" -f ([guid]::NewGuid().ToString('N'))
    $fullPath = Join-Path $Directory $name
  } while (Test-Path -LiteralPath $fullPath)

  return $name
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

function Test-SameFilesystemPath {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Left,

    [Parameter(Mandatory = $true)]
    [string]$Right
  )

  if ($IsWindows -or $env:OS -eq "Windows_NT") {
    return [string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)
  }

  if ([string]::Equals($Left, $Right, [System.StringComparison]::Ordinal)) {
    return $true
  }

  if (![string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)) {
    return $false
  }

  $leftIdentity = if ($IsMacOS) {
    & stat -f "%d:%i" -- $Left 2>$null
  } else {
    & stat -c "%d:%i" -- $Left 2>$null
  }

  $rightIdentity = if ($IsMacOS) {
    & stat -f "%d:%i" -- $Right 2>$null
  } else {
    & stat -c "%d:%i" -- $Right 2>$null
  }

  return ($LASTEXITCODE -eq 0 -and $leftIdentity -eq $rightIdentity)
}

if (!(Test-Path -LiteralPath $Path -PathType Container)) {
  throw "Path not found or not a directory: $Path"
}

$root = (Resolve-Path -LiteralPath $Path).Path
Assert-IncludedDirectory (Get-Item -LiteralPath $root -Force) $exclusions
if ($TargetType -eq "File") {
  $items = Get-IncludedRenameItems $root $exclusions 'File' $Recurse |
    Sort-Object FullName
} else {
  $items = Get-IncludedRenameItems $root $exclusions 'Directory' $Recurse |
    Sort-Object FullName -Descending
}

$renamePlan = @()
foreach ($item in $items) {
  $newName = Convert-LeadingDateString -Name $item.Name -Century $Century
  if ($newName -ceq $item.Name) {
    continue
  }

  if ($TargetType -eq 'Directory' -and (Test-ProtectedDescendant $item $exclusions)) { continue }

  $parentPath = if ($TargetType -eq "File") { $item.DirectoryName } else { $item.Parent.FullName }
  $targetPath = Join-Path $parentPath $newName
  $renamePlan += [pscustomobject]@{
    Item       = $item
    ParentPath = $parentPath
    TempPath   = $null
    NewName    = $newName
    TargetPath = $targetPath
  }
}

if ($renamePlan.Count -eq 0) {
  Write-Host "No file names need changes." -ForegroundColor Yellow
  return
}

$collisions = $renamePlan |
  Group-Object { "{0}`0{1}" -f $_.ParentPath, $_.NewName.ToUpperInvariant() } |
  Where-Object { $_.Count -gt 1 }

if ($collisions.Count -gt 0) {
  Write-Error "Rename collision detected after date formatting. No files were renamed."
  foreach ($collision in $collisions) {
    Write-Error ("Target collision: {0}" -f $collision.Group[0].TargetPath)
    foreach ($item in $collision.Group) {
      Write-Error ("  Source: {0}" -f $item.Item.FullName)
    }
  }
  exit 1
}

foreach ($item in $renamePlan) {
  $existingTarget = Get-Item -LiteralPath $item.TargetPath -Force -ErrorAction SilentlyContinue
  if ($null -ne $existingTarget -and !(Test-SameFilesystemPath -Left $existingTarget.FullName -Right $item.Item.FullName)) {
    Write-Error ("Target already exists, skipping all renames: {0}" -f $item.TargetPath)
    exit 1
  }
}

$approved = @(
  foreach ($item in $renamePlan) {
    if ($PSCmdlet.ShouldProcess($item.Item.FullName, "Rename to $($item.NewName)")) {
      $item
    }
  }
)

if ($WhatIfPreference) {
  Write-Host ("Preview Complete! Would rename {0} {1}(s)." -f $renamePlan.Count, $TargetType.ToLowerInvariant()) -ForegroundColor Yellow
  return
}

# Stage files before finalizing them. Finalize directories deepest first so
# renaming a parent cannot invalidate the original paths of its descendants.
try {
  foreach ($item in $approved) {
    $tempName = New-TemporaryFileName -Directory $item.ParentPath
    $tempPath = Join-Path $item.ParentPath $tempName
    Invoke-RenameStep -Entry $item -Source $item.Item.FullName -Destination $tempName
    $item.TempPath = $tempPath
    if ($TargetType -eq "Directory") {
      Complete-PlannedRename -Entry $item
    }
  }
  if ($TargetType -eq "File") {
    foreach ($item in $approved) {
      Complete-PlannedRename -Entry $item
    }
  }
} catch {
  foreach ($item in $approved) {
    if ($null -eq $item.TempPath) {
      continue
    }

    try {
      Invoke-RenameStep -Entry $item -Source $item.TempPath -Destination $item.Item.Name
    } catch {
      Write-Warning "Could not restore temporary item: $($_.Exception.Message)" -WarningAction Continue
    }
  }
  throw
}

Write-Host ("Task Complete! Renamed {0} {1}(s)." -f $approved.Count, $TargetType.ToLowerInvariant()) -ForegroundColor Green
