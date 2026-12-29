. (Join-Path $PSScriptRoot 'name-date-policy.ps1')

function New-FileDate($Date, [bool]$HasTime, [string]$Source) {
  [pscustomobject]@{ Date = $Date; HasTime = $HasTime; Source = $Source }
}

function ConvertTo-FileDate([string]$Text, [string]$Format, [string]$Source) {
  $date = ConvertTo-SupportedNameDate $Text $Format
  if ($date) {
    New-FileDate $date ($Format.Contains('HH')) $Source
  }
}

function Select-EarliestFileDate($Candidates) {
  $winner = $null
  foreach ($candidate in $Candidates) {
    if ($null -eq $candidate) { continue }
    if ($null -eq $winner -or $candidate.Date.Date -lt $winner.Date.Date -or
        ($candidate.Date.Date -eq $winner.Date.Date -and $candidate.HasTime -and
          (!$winner.HasTime -or $candidate.Date -lt $winner.Date))) {
      $winner = $candidate
    }
  }
  return $winner
}

function Get-FileDateCharacterCategory([string]$Text, [int]$Index) {
  # A preceding character can occupy two UTF-16 code units.
  if ($Index -gt 0 -and [char]::IsSurrogatePair($Text, $Index - 1)) { $Index-- }
  return [Globalization.CharUnicodeInfo]::GetUnicodeCategory($Text, $Index)
}

function Test-NameDateDigitBoundaries([string]$Text, [Text.RegularExpressions.Match]$Match) {
  # Regex digit classes inspect UTF-16 code units, not supplementary digits.
  $end = $Match.Index + $Match.Length
  return ($Match.Index -eq 0 -or (Get-FileDateCharacterCategory $Text ($Match.Index - 1)) -ne 'DecimalDigitNumber') -and
    ($end -eq $Text.Length -or (Get-FileDateCharacterCategory $Text $end) -ne 'DecimalDigitNumber')
}

function Get-FileDateTokens([string]$Stem) {
  # Check the whole clock token, even if its clock fields turn out to be invalid.
  foreach ($match in [regex]::Matches($Stem, '(?<![0-9])[0-9]{8}(?:_[0-9]{6})?(?![0-9])')) {
    if (!(Test-NameDateDigitBoundaries $Stem $match)) { continue }
    $format = if ($match.Length -eq 8) { 'yyyyMMdd' } else { 'yyyyMMdd_HHmmss' }
    [pscustomobject]@{ Match = $match; Value = ConvertTo-FileDate $match.Value $format 'filename' }
  }
}

function Join-FileDateFragments([string]$Left, [string]$Right, [string]$Separator) {
  $boundaries = [char[]]'_- '
  if (!$Left) { return $Right.TrimStart($boundaries) }
  if (!$Right) { return $Left.TrimEnd($boundaries) }
  $leftText = $Left.TrimEnd($boundaries)
  $rightText = $Right.TrimStart($boundaries)
  if (!$leftText) { return $rightText }
  if (!$rightText) { return $leftText }
  $join = if ($Left.Length -gt $leftText.Length) { $Left[$leftText.Length] }
    elseif ($Right.Length -gt $rightText.Length) { $Right[$Right.Length - $rightText.Length - 1] }
    elseif ((Get-FileDateCharacterCategory $leftText ($leftText.Length - 1)) -match '(Letter|Mark|Number)$' -and
        (Get-FileDateCharacterCategory $rightText 0) -match '(Letter|Mark|Number)$') { $Separator }
    else { '' }
  return "$leftText$join$rightText"
}
