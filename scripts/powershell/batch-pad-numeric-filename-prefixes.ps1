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
  $presetExtensions = @(Get-MediaExtensions -FileType $FileType)
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters

  $ErrorActionPreference = 'Stop'

  try {
    if (!(Test-Path -LiteralPath $Path -PathType Container)) {
      throw "Path not found or not a directory: $Path"
    }

    $root = Get-Item -LiteralPath $Path -Force
    Assert-IncludedDirectory $root $exclusions
    $files = @(Get-IncludedRenameItems $Path $exclusions 'File' $Recurse |
      Where-Object { !$SkipCommonFiles -or !$commonFileNames.Contains($_.Name) } |
      Sort-Object FullName)
    if ($presetExtensions.Count -gt 0) {
      $files = @($files | Where-Object { $presetExtensions -icontains $_.Extension.TrimStart('.') })
    }
    $plan = @(
      foreach ($file in $files) {
        if (!(Test-FilenameTextFilter $filenameFilter $file.Name)) { continue }
        $index = $file.BaseName.IndexOf($Separator, [System.StringComparison]::Ordinal)
        if ($index -le 0) { continue }
        $prefix = $file.BaseName.Substring(0, $index)
        if ($prefix -notmatch '\A[0-9]+\z' -or $prefix.Length -ge $Length) { continue }

        $newName = $prefix.PadLeft($Length, $PadChar) + $file.Name.Substring($index)
        [pscustomobject]@{
          Source = $file.FullName
          NewName = $newName
          Target = Join-Path $file.DirectoryName $newName
          Parent = $file.DirectoryName
        }
      }
    )

    # Preflight the entire batch before changing any files, including recursive results.
    $targetsByParent = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($item in $plan) {
      if (!$targetsByParent.ContainsKey($item.Parent)) {
        $targetsByParent[$item.Parent] = [Collections.Generic.Dictionary[string,string]]::new((Get-RenameTargetComparer $item.Parent))
      }
      $targets = $targetsByParent[$item.Parent]
      if ($targets.ContainsKey($item.NewName)) {
        throw "Target collision: '$($targets[$item.NewName])' and '$($item.Source)' -> '$($item.Target)'. No files were renamed."
      }
      $targets.Add($item.NewName, $item.Source)
      if (Test-Path -LiteralPath $item.Target) {
        throw "Target already exists: '$($item.Source)' -> '$($item.Target)'. No files were renamed."
      }
    }

    if ($plan.Count -eq 0) {
      Write-Host 'No file names need changes.'
      return
    }

    $renamed = 0
    foreach ($item in $plan) {
      $message = "$(Get-BatchDisplayPath $root.FullName $item.Source) -> $(Get-BatchDisplayPath $root.FullName $item.Target)"
      if ($WhatIfPreference) {
        Write-BatchChange -Preview -Message $message
      } elseif ($PSCmdlet.ShouldProcess($item.Source, "Rename to $($item.NewName)")) {
        Rename-Item -LiteralPath $item.Source -NewName $item.NewName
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
