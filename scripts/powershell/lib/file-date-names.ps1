. (Join-Path $PSScriptRoot 'name-date-tokens.ps1')

function Get-GeneratedFileDateSuffix([string]$Stem, [string]$Separator) {
  $number = '(?:0[1-9]|[1-9][0-9]+)'
  # A lookahead also finds the shorter DUP suffix if ALT is part of the actual body.
  $candidates = [regex]::Matches($Stem, "(?=(?<suffix>(?:_ALT_$number)?_DUP_$number$|_ALT_$number$))")
  if (!$candidates.Count) { return '' }
  $first = Get-FileDateTokens $Stem | Select-Object -First 1
  if (!$first.Value -or $first.Match.Index -ne 0) { return '' }
  $end = $first.Match.Length
  foreach ($candidate in $candidates) {
    if ($candidate.Index -eq $end -or
        ($candidate.Index -gt $end + 1 -and $Stem[$end] -ceq $Separator)) {
      return $candidate.Groups['suffix'].Value
    }
  }
  return ''
}

function Get-FileSystemDate($Item, [datetime]$CutoffUtc) {
  $winner = $null
  foreach ($field in 'CreationTimeUtc', 'LastWriteTimeUtc') {
    $stamp = $Item.$field
    if ($null -eq $stamp -or $stamp -gt $CutoffUtc -or $stamp -in @(
      [datetime]::MinValue, [datetime]::FromFileTimeUtc(0), [datetime]::new(1970, 1, 1)
    )) { continue }
    # Reject dates that would produce an unsupported local prefix as well.
    if (!(Test-SupportedNameDate $stamp) -or !(Test-SupportedNameDate $stamp.ToLocalTime())) {
      Write-Warning "$field in '$($Item.FullName)' is before $minimumNameDateText in UTC or local time; ignoring it."
      continue
    }
    # Compare full UTC ticks before dropping fractions. Creation wins ties.
    if (!$winner -or $stamp -lt $winner.Date) {
      $winner = New-FileDate $stamp $true $field
    }
  }
  if (!$winner) {
    Write-Warning "No usable filesystem timestamp for '$($Item.FullName)'; skipping."
    return
  }
  $winner.Date = $winner.Date.ToLocalTime()
  return $winner
}

function Get-FileDateSourceLabels([switch]$FileSystem) {
  $labels = @{ Metadata = 'MET'; Filename = 'NAM' }
  if ($FileSystem) {
    $labels.CreationTimeUtc = 'CRE'
    $labels.LastWriteTimeUtc = 'MOD'
  }
  return $labels
}

function Get-ExistingFileDateSourceLabel([string]$Stem, [string]$Separator, $FirstToken, $Labels) {
  if (!$FirstToken.Value -or $FirstToken.Match.Index -ne 0) { return }
  $start = $FirstToken.Match.Length
  $length = $Labels.Filename.Length
  $end = $start + 1 + $length
  if ($Stem.Length -lt $end -or $Stem[$start] -cne $Separator -or
      ($Stem.Length -gt $end -and $Stem[$end] -cne $Separator)) { return }
  $label = $Stem.Substring($start + 1, $length)
  if ($Labels.ContainsValue($label)) {
    [pscustomobject]@{
      Label = $label
      Prefix = $FirstToken.Match.Value
      Rest = if ($Stem.Length -gt $end) { $Stem.Substring($end + 1) } else { '' }
    }
  }
}

function Get-DatePrefixedName($Item, $Metadata, [string]$Separator, [switch]$SuffixBySize,
    [switch]$DateSourceLabel, [Nullable[datetime]]$FileSystemCutoffUtc) {
  $stem = $Item.Name.Substring(0, $Item.Name.Length - $Item.Extension.Length)
  $suffix = ''
  if ($SuffixBySize) {
    $suffix = Get-GeneratedFileDateSuffix $stem $Separator
    if ($suffix) { $stem = $stem.Substring(0, $stem.Length - $suffix.Length) }
  }
  $tokens = @(Get-FileDateTokens $stem)
  $existingLabel = $null
  if ($DateSourceLabel) {
    $labels = Get-FileDateSourceLabels -FileSystem:($null -ne $FileSystemCutoffUtc)
    $existingLabel = Get-ExistingFileDateSourceLabel $stem $Separator $tokens[0] $labels
  }
  foreach ($token in $tokens) {
    if (!$token.Value) { Write-Warning "Invalid date '$($token.Match.Value)' in '$($Item.FullName)' (minimum $minimumNameDateText); leaving it in the name." }
  }
  $valid = @($tokens | Where-Object Value)
  $winner = $Metadata.Priority
  if (!$winner) {
    $winner = Select-EarliestFileDate (@($valid | ForEach-Object { $_.Value }) + @($Metadata.Fallback))
  }
  if (!$winner -and $null -ne $FileSystemCutoffUtc) {
    # Do not add an estimate alongside a separated date the normal parser cannot read.
    if ($stem -match '(?<!\d)[0-9]{4}(?<sep>[-_.])[0-9]{1,2}\k<sep>[0-9]{1,2}(?!\d)' -or
        $stem -match '(?<!\d)[0-9]{4}\u5e74[0-9]{1,2}\u6708[0-9]{1,2}\u65e5' -or
        $stem -match '(?<!\d)(?:[0-9]{4}_[0-9]{4}|[0-9]{6}_[0-9]{2})(?!\d)' -or
        $stem -match '^[0-9]{2}[-_][0-9]{4}(?:$|[-_.].)' -or
        @([regex]::Matches($stem, '(?<![0-9])[0-9]{14,}') | Where-Object {
          (Test-NameDateDigitBoundaries $stem $_) -and
            (ConvertTo-SupportedNameDate $_.Value.Substring(0, 14) 'yyyyMMddHHmmss')
        }).Count) {
      Write-Warning "Unsupported date format in '$($Item.FullName)'; skipping filesystem fallback."
      return
    }
    # Enumeration can cache timestamps for a file that has since disappeared.
    if ($Item -is [IO.FileInfo]) {
      $Item.Refresh()
      if (!$Item.Exists -or ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "File unavailable or changed during filesystem date lookup: '$($Item.FullName)'."
      }
    }
    $winner = Get-FileSystemDate $Item $FileSystemCutoffUtc
  }
  if (!$winner) { return }

  $format = if ($winner.HasTime) { 'yyyyMMdd_HHmmss' } else { 'yyyyMMdd' }
  $prefix = $winner.Date.ToString($format, [Globalization.CultureInfo]::InvariantCulture)
  if ($existingLabel -and $valid.Count -eq 1) {
    # Replacing a canonical date and label must not trim the existing body.
    $rest = $existingLabel.Rest
  } elseif ($valid.Count -eq 1 -and $valid[0].Match.Index -eq 0 -and $valid[0].Match.Value -ceq $prefix -and
      ($stem.Length -eq $prefix.Length -or $stem[$prefix.Length] -ceq $Separator)) {
    # Preserve an already canonical boundary, including punctuation in the body.
    $rest = if ($stem.Length -gt $prefix.Length) { $stem.Substring($prefix.Length + 1) } else { '' }
  } elseif (!$valid.Count) {
    $rest = $stem
  } else {
    $offset = 0
    $rest = ''
    foreach ($token in $valid) {
      $part = $stem.Substring($offset, $token.Match.Index - $offset)
      if ($offset -eq 0) { $rest = $part } else { $rest = Join-FileDateFragments $rest $part $Separator }
      $offset = $token.Match.Index + $token.Match.Length
      if ($existingLabel -and $token.Match.Index -eq 0) {
        $offset += 1 + $existingLabel.Label.Length
      }
    }
    $rest = Join-FileDateFragments $rest ($stem.Substring($offset)) $Separator
  }

  $label = $null
  $labelKept = $false
  $namePrefix = $prefix
  if ($DateSourceLabel) {
    $label = if ($winner.Source -ceq 'filename') { $labels.Filename }
      elseif ($labels.ContainsKey($winner.Source)) { $labels[$winner.Source] }
      else { $labels.Metadata }
    if ($existingLabel.Prefix -ceq $prefix -and $existingLabel.Label -cne $labels.Filename -and $label -ceq $labels.Filename) {
      $label = $existingLabel.Label
      $labelKept = $true
    }
    $namePrefix += "$Separator$label"
  }
  $newStem = if ($rest) { "$namePrefix$Separator$rest" } else { $namePrefix }
  $newTokens = @(Get-FileDateTokens $newStem)
  if ($newTokens[0].Match.Value -cne $prefix -or @($newTokens | Where-Object Value).Count -ne 1) {
    throw "Cannot prefix '$($Item.FullName)' without creating an ambiguous date token. Try -Separator '-'."
  }
  if ($SuffixBySize -and !$suffix -and (Get-GeneratedFileDateSuffix $newStem $Separator)) {
    throw "Cannot prefix '$($Item.FullName)' because '$newStem' would look like a generated collision name. Rename the suffix-like text or use -OnCollision Stop."
  }
  if ($DateSourceLabel) {
    $parsed = Get-ExistingFileDateSourceLabel $newStem $Separator $newTokens[0] $labels
    if ($parsed.Label -cne $label -or ![string]::Equals($parsed.Rest, $rest, [StringComparison]::Ordinal)) {
      throw "Cannot prefix '$($Item.FullName)' without creating an ambiguous date source label."
    }
  }
  [pscustomobject]@{
    Name = $newStem + $suffix + $Item.Extension
    CleanName = $newStem + $Item.Extension
    Suffix = $suffix
    Source = $winner.Source
    Label = $label
    LabelKept = $labelKept
  }
}
