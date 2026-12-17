. (Join-Path $PSScriptRoot 'name-date-tokens.ps1')

function Get-DirectoryDateTokens([string]$Name) {
  $clocks = @{}
  foreach ($token in Get-FileDateTokens $Name) {
    # Reserve even invalid clocks: a six-digit time is not a separate month.
    if ($token.Match.Length -eq 15) { $clocks[$token.Match.Index + 9] = $true }
    $token
  }
  foreach ($match in [regex]::Matches($Name, '(?:\A|(?<=[_ -]))[0-9]{6}(?=[_ -]|\z)')) {
    if ($clocks.ContainsKey($match.Index)) { continue }
    [pscustomobject]@{ Match = $match; Value = ConvertTo-SupportedNameDate $match.Value 'yyyyMM' }
  }
}

function Get-DirectoryDateProposal([string]$Name, [string]$Separator, [string]$Path) {
  $tokens = @(Get-DirectoryDateTokens $Name | Sort-Object { $_.Match.Index })
  $months = @()
  $days = @()
  foreach ($token in $tokens) {
    $match = $token.Match
    if (!$token.Value) {
      if ($match.Length -eq 6) {
        $year = [int]$match.Value.Substring(0, 4)
        if ($year -lt 1800 -or $year -gt 2199) { continue }
      }
      Write-Warning "Invalid date '$($match.Value)' in '$Path' (minimum $minimumNameDateText); leaving it in the name."
    } elseif ($match.Length -eq 6) {
      $months += $token
    } else {
      $days += $token
    }
  }

  # A leading month can establish ownership for the monthly organizer.
  if ($months.Count -and $months[0].Match.Index -eq 0) { return }
  if ($days.Count) {
    $winner = Select-EarliestFileDate $days.Value
    $prefix = ($days | Where-Object { $_.Value -eq $winner } | Select-Object -First 1).Match.Value
  } elseif ($months.Count) {
    $prefix = ($months | Sort-Object Value | Select-Object -First 1).Match.Value
  } else { return }

  $remove = @($tokens | Where-Object { $_.Match.Value -ceq $prefix })
  $body = $Name
  # For a reversed range, exchange the endpoints without moving the topic.
  $first = $tokens[0].Match
  $swap = $first.Index -eq 0 -and $tokens[0].Value -and $first.Value -cne $prefix -and
    $remove[0] -eq $tokens[1] -and $Name[$first.Length] -in '_','-',' '
  # Work from the right so match offsets remain valid. Keep the body of
  # an existing prefix intact, including any additional leading separators.
  for ($i = $remove.Count - 1; $i -ge 0; $i--) {
    $match = $remove[$i].Match
    $right = $body.Substring($match.Index + $match.Length)
    if ($swap -and $i -eq 0) {
      $body = $body.Remove($match.Index, $match.Length).Insert($match.Index, $first.Value)
      $body = $body.Substring($first.Length + 1)
    } elseif ($match.Index -eq 0 -and $right.StartsWith($Separator)) {
      $body = $right.Substring(1)
    } else {
      $body = Join-FileDateFragments $body.Substring(0, $match.Index) $right $Separator
    }
  }
  $result = if ($body) { "$prefix$Separator$body" } else { $prefix }
  if ([string]::Equals($Name, $result, [StringComparison]::Ordinal)) { return }
  $expected = @($prefix) + @(foreach ($token in $tokens) {
    if ($token.Match.Value -cne $prefix) { $token.Match.Value }
  })
  [pscustomobject]@{ Name = $result; Tokens = $expected }
}

function Assert-DirectoryDateProposal($Proposal, [string]$Separator, [string]$Path) {
  $result = $Proposal.Name
  if ($result -match '[. ]\z') {
    throw "Unsafe directory name: '$Path' -> '$result' ends in a dot or space."
  }
  # A new underscore can turn an unrelated ID into the clock of a date.
  $actual = @(Get-DirectoryDateTokens $result | Sort-Object { $_.Match.Index } | ForEach-Object { $_.Match.Value })
  if (($actual -join '|') -cne ($Proposal.Tokens -join '|')) {
    $hint = if ($Separator -eq '_') { " Try -Separator '-'." }
    throw "Ambiguous date tokens: '$Path' -> '$result'.$hint"
  }
}
