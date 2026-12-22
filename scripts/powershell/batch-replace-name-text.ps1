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
  [switch]$FormatName,
  [ValidateSet('Stop', 'SuffixBySize')]
  [string]$OnCollision = 'Stop',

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
  $suffixBySize = $OnCollision -eq 'SuffixBySize'
  if ($suffixBySize) {
    . (Join-Path $PSScriptRoot 'lib/file-date-collisions.ps1')
    $unchanged = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
  }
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

    if (!$FormatName -and $rules.Count -eq 0) {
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
      [AllowEmptyCollection()]
      [object[]]$Rules
    )

    $newName = $Name
    foreach ($rule in $Rules) {
      $newName = $newName.Replace($rule.From, $rule.To)
    }

    return $newName
  }

  function Test-CjkLetter([int]$Code) {
    # Called only for letters: punctuation and symbols in these blocks stay neutral.
    return ($Code -ge 0x3400 -and $Code -le 0x4DBF) -or
      ($Code -ge 0x4E00 -and $Code -le 0x9FFF) -or
      ($Code -ge 0xF900 -and $Code -le 0xFAFF) -or
      ($Code -ge 0x20000 -and $Code -le 0x2FA1F) -or
      ($Code -ge 0x30000 -and $Code -le 0x33FFF) -or
      ($Code -in 0x3005,0x3006,0x303B,0x303C) -or
      ($Code -ge 0x3040 -and $Code -le 0x312F) -or
      ($Code -ge 0x31A0 -and $Code -le 0x31BF) -or
      ($Code -ge 0x31F0 -and $Code -le 0x31FF) -or
      ($Code -ge 0x1AFF0 -and $Code -le 0x1B16F) -or
      ($Code -ge 0xFF66 -and $Code -le 0xFFDC) -or
      ($Code -ge 0x1100 -and $Code -le 0x11FF) -or
      ($Code -ge 0x3130 -and $Code -le 0x318F) -or
      ($Code -ge 0xA960 -and $Code -le 0xA97F) -or
      ($Code -ge 0xAC00 -and $Code -le 0xD7FF)
  }

  function Format-ItemName([string]$Text) {
    $result = [Text.StringBuilder]::new()
    $elements = [Globalization.StringInfo]::GetTextElementEnumerator($Text)
    $previous = 0
    $separator = $false
    while ($elements.MoveNext()) {
      $element = $elements.GetTextElement()
      # Defer literal underscores until another element needs them.
      if ($element.Equals('_')) {
        $separator = $true
        continue
      }
      $group = 0
      # Ideographic zero is Han but has Unicode category LetterNumber.
      if ($element[0] -eq [char]0x3007) {
        $group = 1
      } elseif ([char]::IsLetter($element, 0)) {
        $group = if (Test-CjkLetter ([char]::ConvertToUtf32($element, 0))) { 1 } else { 2 }
      } elseif ([char]::IsDigit($element, 0) -and !$element.Contains([char]0x20E3)) {
        $group = 2
      }
      if ($result.Length -and ($separator -or ($previous -and $group -and $previous -ne $group))) {
        $null = $result.Append('_')
      }
      $null = $result.Append($element)
      $previous = $group
      $separator = $false
    }
    return $result.ToString()
  }

  function Set-ReplacementCollisionSuffixes($Entries, $Unchanged) {
    $ErrorActionPreference = 'Stop'
    $stableParents = Group-DateParents $Unchanged.Values
    foreach ($parent in (Group-DateParents $Entries).GetEnumerator()) {
      $directory = New-DateDirectoryIndex $parent.Key -CaseInsensitive
      $groups = Group-DateTargets $parent.Value $directory
      $families = Get-OrderedDateRepresentatives $stableParents[$parent.Key] $directory
      $reserved = [Collections.Generic.HashSet[string]]::new($groups.Keys, $directory.Comparer)
      $keys = [string[]]@($groups.Keys)
      [Array]::Sort($keys, [StringComparer]::Ordinal)
      foreach ($key in $keys) {
        $group = $groups[$key]
        $first = $group[0]
        $occupant = Find-DateTarget $directory $first.NewName
        if ($group.Count -eq 1) {
          if ($occupant -and $occupant.FullName.Equals($first.Item.FullName)) { continue }
          if (!$occupant -and (!$families[$key] -or $first.Item.PSIsContainer)) { continue }
        }
        foreach ($entry in $group) {
          if (!(Test-RegularDateFile $entry.Item)) {
            throw "Only regular file collisions can be resolved: '$($entry.TargetPath)'. No items were renamed."
          }
        }
        if ($occupant -and (!$Unchanged.ContainsKey($occupant.FullName) -or $Unchanged[$occupant.FullName].Suffix)) {
          throw "Collision with an ineligible occupant: '$($occupant.FullName)'. No items were renamed."
        }
        Set-FileGroupSuffixes $group $families[$key] ($null -ne $occupant) $directory $reserved
      }
    }
  }

  Assert-LiteralRenamePath $Path
  if (!(Test-Path -LiteralPath $Path -PathType Container)) {
    throw "Path not found or not a directory: $Path"
  }

  $replacementRules = @(Get-ReplacementRules -Arguments $RemainingArguments)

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
    $suffix = ''
    $inputName = $item.Name
    $inputStem = $item.BaseName
    if ($suffixBySize -and !$isDirectory) {
      # Keep terminal generated numbers outside literal rules and formatting.
      $number = '(?:0[1-9]|[1-9][0-9]+)'
      $suffix = [regex]::Match($inputStem, "(?<=.)(?:(?:_ALT_$number)?_DUP_$number|_ALT_$number)\z").Value
      if ($suffix) {
        $inputStem = $inputStem.Substring(0, $inputStem.Length - $suffix.Length)
        $inputName = $inputStem + $item.Extension
      }
    }
    $newName = if (!$isDirectory -and $ExcludeExtension) {
      (Convert-NameWithReplacementRules -Name $inputStem -Rules $replacementRules) + $item.Extension
    } else {
      Convert-NameWithReplacementRules -Name $inputName -Rules $replacementRules
    }
    if ($FormatName -or $suffix) {
      $extension = if ($isDirectory) { '' } else { [IO.Path]::GetExtension($newName) }
      $stem = $newName.Substring(0, $newName.Length - $extension.Length)
      if ($FormatName) { $stem = Format-ItemName $stem }
      if (!$stem) {
        throw "Invalid replacement result for '$($item.FullName)': empty formatted name. No items were renamed."
      }
      $newName = $stem + $suffix + $extension
    }
    if ([string]::Equals($newName, $item.Name, [System.StringComparison]::Ordinal)) {
      if ($suffixBySize -and (Test-RegularDateFile $item)) {
        $unchanged.Add($item.FullName, [pscustomobject]@{
          Item=$item; ParentPath=$item.DirectoryName; NewName=$item.Name
          CleanName=$inputName; Suffix=$suffix; Hash=$null
        })
      }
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
      Extension  = [IO.Path]::GetExtension($newName)
      Hash       = $null
      TargetPath = $targetPath
    }
  }

  if ($renamePlan.Count -eq 0) {
    Write-Host "No $targetLabel names need changes." -ForegroundColor Yellow
    return
  }

  if ($suffixBySize) { Set-ReplacementCollisionSuffixes $renamePlan $unchanged }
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
    # Formatting can expand a valid name beyond the filesystem limit.
    # Get-Item with SilentlyContinue would treat that error as an absent target.
    if (($FormatName -or $suffixBySize) -and !(Test-RenameDestinationExists $item.TargetPath)) { continue }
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

  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_replace_' -FinalizeEach:$hasDirectories -NoOverwrite:($FormatName -or $suffixBySize)

  Write-Host ("Task Complete! Renamed {0} {1}(s)." -f $approved.Count, $targetLabel) -ForegroundColor Green
} finally {
  [Console]::InputEncoding = $originalInputEncoding
  [Console]::OutputEncoding = $originalOutputEncoding
  Write-ElapsedTime $elapsedTimer.Elapsed
}
