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
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-replace-name-text.ps1" -Path "E:\NOTES" -Replace="_=-"
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-replace-name-text.ps1" -Path "/path/to/files" -Replace="_=-"
#
# Preview only
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-replace-name-text.ps1" -Path "/path/to/files" -Replace="_=-" -WhatIf

[CmdletBinding(SupportsShouldProcess = $true, PositionalBinding = $false)]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [ValidateSet("File", "Directory", "All")]
  [string]$TargetType = "File",

  [ValidateNotNullOrEmpty()][string[]]$FileType = "All",

  [switch]$ExcludeExtension,

  [switch]$Recurse,

  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions,
  [switch]$SkipCommonFiles = $true,

  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$RemainingArguments
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
$originalInputEncoding = [Console]::InputEncoding
$originalOutputEncoding = [Console]::OutputEncoding
try {
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/media-extensions.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $presetExtensions = Get-MediaExtensionSet $FileType
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters

  [Console]::InputEncoding  = [System.Text.Encoding]::UTF8
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8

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

  Assert-LiteralRenamePath $Path
  if (!(Test-Path -LiteralPath $Path -PathType Container)) {
    throw "Path not found or not a directory: $Path"
  }

  $replacementRules = Get-ReplacementRules -Arguments $RemainingArguments

  $root = (Resolve-Path -LiteralPath $Path).Path
  $rootDirectory = Get-Item -LiteralPath $root -Force
  Assert-IncludedDirectory $rootDirectory $exclusions
  $hasDirectories = $TargetType -ne 'File'
  $targetLabel = if ($TargetType -eq 'All') { 'item' } else { $TargetType.ToLowerInvariant() }
  # Descending paths put children before their parents in the same plan.
  $items = Get-IncludedRenameItems $root $exclusions $TargetType $Recurse -RequireLiteralDirectories |
    Sort-Object FullName -Descending:$hasDirectories

  $renamePlan = @()
  if ($SkipCommonFiles) { . (Join-Path $PSScriptRoot 'lib/common-file-names.ps1') }
  foreach ($item in $items) {
    $isDirectory = $item.PSIsContainer
    if (!$isDirectory) {
      if ($SkipCommonFiles -and $commonFileNames.Contains($item.Name)) { continue }
      if ($presetExtensions.Count -and !$presetExtensions.Contains($item.Extension.TrimStart('.'))) { continue }
    }
    if (!(Test-FilenameTextFilter $filenameFilter $item.Name -Directory:$isDirectory)) { continue }
    $newName = if (!$isDirectory -and $ExcludeExtension) {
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

    Assert-LiteralRenamePath $item.FullName
    if ($isDirectory -and (Test-ProtectedDescendant $item $exclusions)) { continue }

    $parentPath = if ($isDirectory) { $item.Parent.FullName } else { $item.DirectoryName }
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
    Write-Host "No $targetLabel names need changes." -ForegroundColor Yellow
    return
  }

  $collisions = @(Get-RenameCollisionGroups $renamePlan)

  if ($collisions.Count -gt 0) {
    Write-Error "Rename collision detected after applying replacements. No files were renamed."
    foreach ($collision in $collisions) {
      Write-Error ("Target collision: {0}" -f $collision[0].TargetPath)
      foreach ($item in $collision) {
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

  $approved = @(Get-ApprovedRenames $renamePlan $PSCmdlet $rootDirectory.FullName -Preview:$WhatIfPreference)

  if ($WhatIfPreference) {
    Write-Host ("Preview Complete! Would rename {0} {1}(s)." -f $renamePlan.Count, $targetLabel) -ForegroundColor Yellow
    return
  }

  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_replace_' -FinalizeEach:$hasDirectories

  Write-Host ("Task Complete! Renamed {0} {1}(s)." -f $approved.Count, $targetLabel) -ForegroundColor Green
} finally {
  [Console]::InputEncoding = $originalInputEncoding
  [Console]::OutputEncoding = $originalOutputEncoding
  Write-ElapsedTime $elapsedTimer.Elapsed
}
