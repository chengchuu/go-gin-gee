# PowerShell
# Normalize calendar dates and optionally convert Unix milliseconds in file or directory names.
#
# Example:
# 26-0802-project-topic.md -> 20260802-project-topic.md
# 25-0330_Video.md -> 20250330_Video.md
# 25-0714 -> 20250714
# gee_25_0714.md -> gee_20250714.md
# A2025_07_14_B.md -> A20250714_B.md
# PHOTO_2023.1.2.jpg -> PHOTO_20230102.jpg
# QQ_20141227204205AbC.jpg -> QQ_20141227_204205_AbC.jpg
# QQ_20141010084845123.png -> QQ_20141010_084845_123.png
# With -ConvertUnixMilliseconds, 1796630061100 -> 20261207_075421 (after Dec 7 UTC).
#
# Windows GitBash
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\powershell\batch-normalize-dates-in-names.ps1" -Path "E:\NOTES"
#
# PowerShell 7/macOS/Linux
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-normalize-dates-in-names.ps1" -Path "/path/to/files"
#
# Preview only
# pwsh -NoProfile -ExecutionPolicy Bypass -File "scripts/powershell/batch-normalize-dates-in-names.ps1" -Path "/path/to/files" -WhatIf

[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)]
  [string]$Path,

  [int]$Century = 2000,

  [ValidateSet("File", "Directory", "All")]
  [string]$TargetType = "File",

  [switch]$Recurse,
  [string[]]$ExcludeNames,
  [string[]]$IncludeText,
  [string[]]$ExcludeText,
  [switch]$NoDefaultExclusions,
  [switch]$SkipCommonFiles = $true,
  [switch]$ConvertUnixMilliseconds,

  [ValidateSet('Stop', 'SuffixByNumber')]
  [string]$OnCollision = 'Stop',

  [ValidateNotNullOrEmpty()][string[]]$FileType = 'All'
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
$originalInputEncoding = [Console]::InputEncoding
$originalOutputEncoding = [Console]::OutputEncoding
try {
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/common-file-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/media-extensions.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/filename-text-filter.ps1')
  . (Join-Path $PSScriptRoot 'lib/name-date-tokens.ps1')
  if ($OnCollision -eq 'SuffixByNumber') { . (Join-Path $PSScriptRoot 'lib/numeric-rename-suffixes.ps1') }
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $presetExtensions = Get-MediaExtensionSet $FileType
  $filenameFilter = New-FilenameTextFilter $PSBoundParameters
  $utcCutoff = if ($ConvertUnixMilliseconds) { (Get-Date).ToUniversalTime().Date }

  [Console]::InputEncoding  = [System.Text.Encoding]::UTF8
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8

  function Test-NameLetter([string]$Text, [int]$Index) {
    if ($Index -lt 0 -or $Index -ge $Text.Length) { return $false }
    return (Get-FileDateCharacterCategory $Text $Index) -match '(Letter|Mark)$'
  }

  function Convert-DateName {
    [CmdletBinding()]
    param([string]$Name, [string]$Extension, [int]$Century, $UtcCutoff, $ConvertedTimestamps)

    $stem = $Name.Substring(0, $Name.Length - $Extension.Length)
    $culture = [Globalization.CultureInfo]::InvariantCulture
    $chineseMonth = [regex]'(?<![0-9])[0-9]{4}\u5E74[0-9]{1,2}\u6708(?=$|[^0-9]|[0-9]{4}\u5E74)'
    $chineseResult = [Text.StringBuilder]::new()
    $chineseEnd = 0
    for ($candidate = $chineseMonth.Match($stem); $candidate.Success; $candidate = $chineseMonth.Match($stem, $next)) {
      $parts = [regex]::Match($candidate.Value, '^(?<year>[0-9]{4})\u5E74(?<month>[0-9]{1,2})\u6708$')
      $compact = '{0}{1:D2}' -f $parts.Groups['year'].Value, [int]$parts.Groups['month'].Value
      if (!(ConvertTo-SupportedNameDate $compact 'yyyyMM')) {
        Write-Warning "Invalid Chinese year/month '$($candidate.Value)' in '$Name' (minimum $minimumNameDateText), skipping."
        $next = $candidate.Index + 1
        continue
      }
      $null = $chineseResult.Append($stem, $chineseEnd, $candidate.Index - $chineseEnd).Append($compact)
      $chineseEnd = $next = $candidate.Index + $candidate.Length
    }
    $stem = $chineseResult.Append($stem, $chineseEnd, $stem.Length - $chineseEnd).ToString()

    # Normalize timestamps before scanning calendar dates so their clocks and counters are protected.
    $compactSource = $stem
    $stem = [regex]::Replace($stem, '(?<![0-9])(?<date>[0-9]{8})(?<time>[0-9]{6})(?<ms>[0-9]{3})?(?![0-9])', {
      param($match)
      if (!(Test-NameDateDigitBoundaries $compactSource $match)) { return $match.Value }
      if (!(ConvertTo-SupportedNameDate $match.Value.Substring(0, 14) 'yyyyMMddHHmmss')) {
        $year = [int]$match.Value.Substring(0, 4)
        if ($year -ge 2005 -and $year -le 2039) {
          Write-Warning "Invalid timestamp '$($match.Value)' in '$Name' (minimum $minimumNameDateText), skipping."
        }
        return $match.Value
      }
      $text = $match.Groups['date'].Value + '_' + $match.Groups['time'].Value
      if ($match.Groups['ms'].Success) { $text += '_' + $match.Groups['ms'].Value }
      if (Test-NameLetter $compactSource ($match.Index - 1)) { $text = '_' + $text }
      if (Test-NameLetter $compactSource ($match.Index + $match.Length)) { $text += '_' }
      return $text
    })
    if ($null -ne $UtcCutoff) {
      $stem = [regex]::Replace($stem, '(?<![0-9])[0-9]{13}(?![0-9])', {
        param($match)
        $milliseconds = [long]$match.Value
        $date = [DateTimeOffset]::FromUnixTimeMilliseconds($milliseconds).UtcDateTime
        if (!(Test-SupportedNameDate $date)) {
          Write-Warning "Timestamp '$($match.Value)' in '$Name' predates the supported range, skipping."
          return $match.Value
        }
        if ($date -ge $UtcCutoff) {
          Write-Warning "Timestamp '$($match.Value)' in '$Name' is not before today in UTC, skipping."
          return $match.Value
        }
        if ($null -ne $ConvertedTimestamps) { $ConvertedTimestamps.Add($milliseconds) }
        return $date.ToString('yyyyMMdd_HHmmss', $culture)
      })
    }

    # A normalized clock followed by a counter can also look like YYYYMM_DD.
    $clockStarts = @{}
    if ($stem -match '[0-9]{8}_[0-9]{6}_[0-9]{2}') {
      foreach ($token in Get-FileDateTokens $stem) {
        if ($token.Value.HasTime) { $clockStarts[$token.Match.Index + 9] = $true }
      }
    }

    $calendar = [regex]'(?<![0-9])(?:[0-9]{4}\.[0-9]{1,2}\.[0-9]{1,2}|[0-9]{4}_[0-9]{2}_?[0-9]{2}|[0-9]{6}_?[0-9]{2}|(?<year>[0-9]{2})[-_](?<monthDay>[0-9]{4}))(?![0-9])'
    $followingClock = [regex]'\G_(?<time>[0-9]{6})_[0-9]{2}'
    $result = [Text.StringBuilder]::new()
    $end = 0
    $shortYearProtectedUntil = 0
    for ($candidate = $calendar.Match($stem); $candidate.Success; $candidate = $calendar.Match($stem, $next)) {
      $candidateEnd = $candidate.Index + $candidate.Length
      if ($clockStarts.ContainsKey($candidate.Index)) {
        $next = $candidateEnd
        continue
      }
      $shortYear = $candidate.Groups['year']
      if ($shortYear.Success -and ($candidate.Index -lt $shortYearProtectedUntil -or
          !(Test-NameDateDigitBoundaries $stem $candidate))) {
        $next = $candidate.Index + 1
        continue
      }
      $dateText = $candidate.Value
      $date = if ($shortYear.Success) {
        $year = [long]$Century + [int]$shortYear.Value
        $dateText = '{0:D4}{1}' -f $year, $candidate.Groups['monthDay'].Value
        ConvertTo-SupportedNameDate $dateText 'yyyyMMdd'
      } elseif ($dateText.Contains('.')) {
        ConvertTo-SupportedNameDate $dateText 'yyyy.M.d'
      } else {
        ConvertTo-SupportedNameDate $dateText.Replace('_', '') 'yyyyMMdd'
      }
      if (!$date) {
        Write-Warning "Invalid date '$dateText' in '$Name' (minimum $minimumNameDateText), skipping."
        # Still look for overlapping four-digit dates, but do not reuse their fields as short years.
        if (!$shortYear.Success) { $shortYearProtectedUntil = [Math]::Max($shortYearProtectedUntil, $candidateEnd) }
        $next = $candidate.Index + 1
        continue
      }
      $compact = $date.ToString('yyyyMMdd', $culture)
      $null = $result.Append($stem, $end, $candidate.Index - $end).Append($compact)
      $end = $next = $candidateEnd
      if ($compact -cne $candidate.Value) {
        # A separated calendar date can become the date portion of a normalized clock.
        $clock = $followingClock.Match($stem, $next)
        if ($clock.Success -and (Test-NameDateDigitBoundaries $stem $candidate) -and
            (ConvertTo-SupportedNameDate ($compact + $clock.Groups['time'].Value) 'yyyyMMddHHmmss')) {
          $clockStarts[$next + 1] = $true
        }
      }
    }
    return $result.Append($stem, $end, $stem.Length - $end).ToString() + $Extension
  }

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
  foreach ($item in $items) {
    $isDirectory = $item.PSIsContainer
    if (!$isDirectory) {
      if ($SkipCommonFiles -and $commonFileNames.Contains($item.Name)) { continue }
      if ($presetExtensions.Count -and !$presetExtensions.Contains($item.Extension.TrimStart('.'))) { continue }
    }
    if (!(Test-FilenameTextFilter $filenameFilter $item.Name -Directory:$isDirectory)) { continue }
    $extension = if ($isDirectory) { '' } else { $item.Extension }
    $convertedTimestamps = [Collections.Generic.List[long]]::new()
    $newName = Convert-DateName -Name $item.Name -Extension $extension -Century $Century -UtcCutoff $utcCutoff -ConvertedTimestamps $convertedTimestamps
    if ($newName -ceq $item.Name) {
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
      Extension  = $extension
      FirstUnixMilliseconds = if ($convertedTimestamps.Count) { $convertedTimestamps[0] } else { [long]::MaxValue }
    }
  }

  if ($renamePlan.Count -eq 0) {
    Write-Host "No $targetLabel names need changes." -ForegroundColor Yellow
    return
  }

  if ($OnCollision -eq 'SuffixByNumber') {
    Set-NumericRenameSuffixes $renamePlan -SkipName {
      param($Name, $Extension)
      $Name -cne (Convert-DateName -Name $Name -Extension $Extension -Century $Century -UtcCutoff $utcCutoff -WarningAction SilentlyContinue)
    }
  }
  $collisions = @(Get-RenameCollisionGroups $renamePlan)

  if ($collisions.Count -gt 0) {
    Write-Error "Rename collision detected after date formatting. No items were renamed."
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

  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_dateformat_' -FinalizeEach:$hasDirectories -NoOverwrite

  Write-Host ("Task Complete! Renamed {0} {1}(s)." -f $approved.Count, $targetLabel) -ForegroundColor Green
} finally {
  [Console]::InputEncoding = $originalInputEncoding
  [Console]::OutputEncoding = $originalOutputEncoding
  Write-ElapsedTime $elapsedTimer.Elapsed
}
