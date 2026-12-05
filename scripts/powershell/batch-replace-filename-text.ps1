# PowerShell
# Replace literal text combinations in file or directory names for a target path.
#
# Example:
# my_file_name.md -> my-file-name.md
# -Replace="_=-"
# -Replace="*=-" -Replace="abc=xyz"
# -Replace ".=" -ExcludeExtension  # Remove periods from the filename stem only.
#
# Windows GitBash
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-replace-filename-text.ps1" -Path "E:\NOTES" -Replace="_=-"
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-replace-filename-text.ps1" -Path "/path/to/files" -Replace="_=-"
#
# Preview only
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-replace-filename-text.ps1" -Path "/path/to/files" -Replace="_=-" -WhatIf

[CmdletBinding(SupportsShouldProcess = $true, PositionalBinding = $false)]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [ValidateSet("File", "Directory")]
  [string]$TargetType = "File",

  [ValidateSet("All", "Video", "Image", "Audio")]
  [string]$FileType = "All",

  [switch]$ExcludeExtension,

  [switch]$Recurse,

  [string[]]$ExcludeNames,

  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$RemainingArguments
)

[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function New-TemporaryFileName {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Directory
  )

  do {
    $name = "__tmp_replace_{0}.tmp" -f ([guid]::NewGuid().ToString('N'))
    $fullPath = Join-Path $Directory $name
  } while (Test-Path -LiteralPath $fullPath)

  return $name
}

function Convert-ReplacementTextToRule {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Value
  )

  $separatorIndex = $Value.IndexOf("=")
  if ($separatorIndex -lt 1) {
    throw "Invalid replacement value '$Value'. Expected format: from=to"
  }

  return [pscustomobject]@{
    From = $Value.Substring(0, $separatorIndex)
    To   = $Value.Substring($separatorIndex + 1)
  }
}

function Get-ReplacementRules {
  param(
    [string[]]$Arguments
  )

  $rules = @()
  for ($i = 0; $i -lt $Arguments.Count; $i++) {
    $argument = $Arguments[$i]

    if ($argument -match '^-Replace[:=](.*)$') {
      $rules += Convert-ReplacementTextToRule -Value $Matches[1]
      continue
    }

    if ($argument -ieq "-Replace") {
      if ($i + 1 -ge $Arguments.Count) {
        throw "Missing replacement value after -Replace. Expected format: -Replace=""from=to"""
      }

      $rules += Convert-ReplacementTextToRule -Value $Arguments[$i + 1]
      $i++
      continue
    }

    throw "Unknown argument: $argument"
  }

  if ($rules.Count -eq 0) {
    throw "At least one replacement is required. Example: -Replace=""_=-"""
  }

  return $rules
}

function Convert-NameWithReplacementRules {
  param(
    [Parameter(Mandatory = $true)]
    [AllowEmptyString()]
    [string]$Name,

    [Parameter(Mandatory = $true)]
    [object[]]$Rules
  )

  $newName = $Name
  foreach ($rule in $Rules) {
    $newName = $newName.Replace($rule.From, $rule.To)
  }

  return $newName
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

$hasExclusions = $PSBoundParameters.ContainsKey("ExcludeNames")
if ($hasExclusions) {
  $excludedNamesSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  if ($TargetType -ne "Directory") {
    throw "-ExcludeNames requires -TargetType Directory."
  }
  if ($ExcludeNames.Count -eq 0) {
    throw "-ExcludeNames requires at least one directory name."
  }
  foreach ($name in $ExcludeNames) {
    if ([string]::IsNullOrWhiteSpace($name) -or $name -in ".", ".." -or $name -match '[/\\\x00]|^[a-zA-Z]:') {
      throw "Invalid -ExcludeNames value '$name'. Supply a directory name, not a path."
    }
    $null = $excludedNamesSet.Add($name)
  }
}

if (!(Test-Path -LiteralPath $Path -PathType Container)) {
  throw "Path not found or not a directory: $Path"
}

$replacementRules = Get-ReplacementRules -Arguments $RemainingArguments

$root = (Resolve-Path -LiteralPath $Path).Path
if ($TargetType -eq "File") {
  $items = Get-ChildItem -LiteralPath $root -File -Recurse:$Recurse |
    Sort-Object FullName
  if ($FileType -ne "All") {
    $presetExtensions = switch ($FileType) {
      "Video" { "mp4", "mov", "mkv", "avi", "wmv", "flv", "webm", "m4v", "mpeg", "mpg", "3gp", "ts", "m2ts", "mts", "ogv" }
      "Image" { "jpg", "jpeg", "png", "gif", "webp", "bmp", "tif", "tiff", "heic", "heif", "svg", "avif" }
      "Audio" { "mp3", "ogg", "oga", "opus", "flac", "wav", "wave", "m4a", "aac", "wma", "aif", "aiff", "aifc", "ape", "alac", "wv", "dsf", "dff" }
    }
    $items = $items | Where-Object { $presetExtensions -icontains $_.Extension.TrimStart(".") }
  }
} else {
  $items = Get-ChildItem -LiteralPath $root -Directory -Recurse:$Recurse |
    Sort-Object FullName -Descending
}

$renamePlan = @()
foreach ($item in $items) {
  if ($hasExclusions -and $excludedNamesSet.Contains($item.Name)) {
    continue
  }

  $newName = if ($TargetType -eq "File" -and $ExcludeExtension) {
    (Convert-NameWithReplacementRules -Name $item.BaseName -Rules $replacementRules) + $item.Extension
  } else {
    Convert-NameWithReplacementRules -Name $item.Name -Rules $replacementRules
  }
  if ([string]::Equals($newName, $item.Name, [System.StringComparison]::Ordinal)) {
    continue
  }
  if ($newName -cin "", ".", ".." -or $newName.Contains('\') -or
      $newName.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0) {
    throw "Invalid replacement result for '$($item.FullName)': '$newName'. No items were renamed."
  }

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
  Write-Error "Rename collision detected after applying replacements. No files were renamed."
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
