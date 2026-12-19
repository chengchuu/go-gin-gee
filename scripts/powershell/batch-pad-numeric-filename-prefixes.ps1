# Left-pad numeric filename prefixes before a literal, case-sensitive separator.
# pwsh -NoProfile -File scripts/powershell/batch-pad-numeric-filename-prefixes.ps1 -Path ./files -Separator S -Length 3 -WhatIf
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts\powershell\batch-pad-numeric-filename-prefixes.ps1 -Path E:\Music -Separator S -Length 3

[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [Parameter(Mandatory = $true)]
  [ValidateNotNullOrEmpty()]
  [string]$Separator,

  [Parameter(Mandatory = $true)]
  [ValidateRange(1, 2147483647)]
  [int]$Length,

  [ValidateScript({ $_ -notmatch '[<>:"/\\|?*\x00-\x1f]' })]
  [char]$PadChar = '0',

  [switch]$Recurse,
  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions,
  [switch]$SkipCommonFiles = $true,

  [ValidateNotNullOrEmpty()][string[]]$FileType = 'All'
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
try {
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/common-file-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/media-extensions.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $presetExtensions = Get-MediaExtensionSet $FileType
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters

  $ErrorActionPreference = 'Stop'

  try {
    Assert-LiteralRenamePath $Path
    if (!(Test-Path -LiteralPath $Path -PathType Container)) {
      throw "Path not found or not a directory: $Path"
    }

    $root = Get-Item -LiteralPath $Path -Force
    Assert-IncludedDirectory $root $exclusions
    $files = @(Get-IncludedRenameItems $root.FullName $exclusions 'File' $Recurse -RequireLiteralDirectories |
      Where-Object { !$SkipCommonFiles -or !$commonFileNames.Contains($_.Name) } |
      Sort-Object FullName)
    if ($presetExtensions.Count -gt 0) {
      $files = @($files | Where-Object { $presetExtensions.Contains($_.Extension.TrimStart('.')) })
    }
    $plan = @(
      foreach ($file in $files) {
        if (!(Test-FilenameTextFilter $filenameFilter $file.Name)) { continue }
        $index = $file.BaseName.IndexOf($Separator, [System.StringComparison]::Ordinal)
        if ($index -le 0) { continue }
        $prefix = $file.BaseName.Substring(0, $index)
        if ($prefix -notmatch '\A[0-9]+\z' -or $prefix.Length -ge $Length) { continue }

        Assert-LiteralRenamePath $file.FullName
        $newName = $prefix.PadLeft($Length, $PadChar) + $file.Name.Substring($index)
        [pscustomobject]@{
          Item = $file
          NewName = $newName
          TargetPath = Join-Path $file.DirectoryName $newName
          ParentPath = $file.DirectoryName
        }
      }
    )

    # Preflight the entire batch before changing any files, including recursive results.
    foreach ($group in Get-RenameCollisionGroups $plan) {
      $sources = $group.Item.FullName -join "' and '"
      throw "Target collision: '$sources' -> '$($group[0].TargetPath)'. No files were renamed."
    }
    foreach ($item in $plan) {
      if (Test-RenameDestinationExists $item.TargetPath) {
        throw "Target already exists: '$($item.Item.FullName)' -> '$($item.TargetPath)'. No files were renamed."
      }
    }

    if ($plan.Count -eq 0) {
      Write-Host 'No file names need changes.'
      return
    }

    $renamed = 0
    foreach ($item in $plan) {
      $message = "$(Get-BatchDisplayPath $root.FullName $item.Item.FullName) -> $(Get-BatchDisplayPath $root.FullName $item.TargetPath)"
      if ($WhatIfPreference) {
        Write-BatchChange -Preview -Message $message
      } elseif ($PSCmdlet.ShouldProcess($item.Item.FullName, "Rename to $($item.NewName)")) {
        Rename-Item -LiteralPath $item.Item.FullName -NewName $item.NewName -Confirm:$false
        $renamed++
        Write-BatchChange 'RENAMED' $message
      }
    }

    if ($WhatIfPreference) {
      Write-Host ("Preview Complete! Would rename {0} file(s)." -f $plan.Count)
    } else {
      Write-Host ("Task Complete! Renamed {0} file(s)." -f $renamed)
    }
  } catch {
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
  }
} finally {
  Write-ElapsedTime $elapsedTimer.Elapsed
}
