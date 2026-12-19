# PowerShell
# Convert English characters in file or directory names to uppercase or lowercase for a target path.
#
# Windows GitBash
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-convert-name-case.ps1" -Path "E:\VIDEO"
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-convert-name-case.ps1" -Path "E:\VIDEO" -Mode Lower
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-convert-name-case.ps1" -Path "E:\VIDEO" -Mode Lower -FileType Video
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-convert-name-case.ps1" -Path "E:\VIDEO" -Mode Lower -IncludeExtension
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-convert-name-case.ps1" -Path "/path/to/files"
#
# Preview only
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-convert-name-case.ps1" -Path "/path/to/files" -WhatIf

[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [ValidateSet("Upper", "Lower")]
  [string]$Mode = "Upper",

  [ValidateSet("File", "Directory", "All")]
  [string]$TargetType = "File",

  [ValidateNotNullOrEmpty()][string[]]$FileType = "All",

  [switch]$IncludeExtension,

  [switch]$Recurse,
  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions,
  [switch]$SkipCommonFiles = $true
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

  function Convert-EnglishCase {
    param(
      [Parameter(Mandatory = $true)]
      [string]$Value,

      [Parameter(Mandatory = $true)]
      [ValidateSet("Upper", "Lower")]
      [string]$Mode
    )

    if ($Mode -eq "Upper") {
      return [regex]::Replace($Value, '[a-z]', {
        param($match)
        return $match.Value.ToUpperInvariant()
      })
    }

    return [regex]::Replace($Value, '[A-Z]', {
      param($match)
      return $match.Value.ToLowerInvariant()
    })
  }

  function Convert-FileNameCase {
    param(
      [Parameter(Mandatory = $true)]
      [System.IO.FileInfo]$Item,

      [Parameter(Mandatory = $true)]
      [ValidateSet("Upper", "Lower")]
      [string]$Mode,

      [switch]$IncludeExtension
    )

    if ($IncludeExtension) {
      return Convert-EnglishCase -Value $Item.Name -Mode $Mode
    }

    return ("{0}{1}" -f (Convert-EnglishCase -Value $Item.BaseName -Mode $Mode), $Item.Extension)
  }

  Assert-LiteralRenamePath $Path
  if (!(Test-Path -LiteralPath $Path -PathType Container)) {
    throw "Path not found or not a directory: $Path"
  }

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
    $newName = if (!$isDirectory) {
      Convert-FileNameCase -Item $item -Mode $Mode -IncludeExtension:$IncludeExtension
    } else {
      Convert-EnglishCase -Value $item.Name -Mode $Mode
    }
    if ([string]::Equals($newName, $item.Name, [System.StringComparison]::Ordinal)) {
      continue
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
    Write-Error "Rename collision detected after case conversion. No files were renamed."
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
    Write-Host ("Preview Complete! Would rename {0} {1}(s) to {2}case." -f $renamePlan.Count, $targetLabel, $Mode.ToLowerInvariant()) -ForegroundColor Yellow
    return
  }

  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_uppercase_' -FinalizeEach:$hasDirectories

  Write-Host ("Task Complete! Renamed {0} {1}(s) to {2}case." -f $approved.Count, $targetLabel, $Mode.ToLowerInvariant()) -ForegroundColor Green
} finally {
  [Console]::InputEncoding = $originalInputEncoding
  [Console]::OutputEncoding = $originalOutputEncoding
  Write-ElapsedTime $elapsedTimer.Elapsed
}
