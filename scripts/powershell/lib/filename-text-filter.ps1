# Shared filename stem filtering for the PowerShell filesystem utilities.
function New-FilenameTextFilter($Arguments) {
  $include = [Collections.Generic.List[string]]::new()
  $exclude = [Collections.Generic.List[string]]::new()

  foreach ($entry in @(
    @{ Name='IncludeText'; Values=$include },
    @{ Name='ExcludeText'; Values=$exclude }
  )) {
    if (!$Arguments.ContainsKey($entry.Name)) { continue }
    foreach ($value in @($Arguments[$entry.Name])) {
      if ($null -eq $value) { continue }
      if ($value -isnot [string]) {
        throw "-$($entry.Name) requires text values."
      }
      if ([string]::IsNullOrWhiteSpace($value)) {
        throw "-$($entry.Name) requires nonempty text values."
      }
      $entry.Values.Add($value)
    }
  }

  [pscustomobject]@{ IncludeText=$include; ExcludeText=$exclude }
}

function Test-FilenameTextFilter($Filter, [string]$Name, [switch]$Directory) {
  $text = if ($Directory) { $Name }
    elseif ($Name.Length -gt 0 -and $Name[0] -eq '.' -and $Name.IndexOf('.', 1) -lt 0) { $Name }
    else { [IO.Path]::GetFileNameWithoutExtension($Name) }
  foreach ($value in $Filter.ExcludeText) {
    if ($text.IndexOf($value, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $false }
  }
  if ($Filter.IncludeText.Count -eq 0) { return $true }
  foreach ($value in $Filter.IncludeText) {
    if ($text.IndexOf($value, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
  }
  return $false
}
