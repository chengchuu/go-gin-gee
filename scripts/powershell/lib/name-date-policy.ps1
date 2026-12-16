# Compare calendar fields as supplied, without changing the reader's timezone.
$minimumNameDate = [datetime]::new(1900, 1, 1)
$minimumNameDateText = $minimumNameDate.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)

function Test-SupportedNameDate([datetime]$Date) {
  return $Date -ge $minimumNameDate
}

function ConvertTo-SupportedNameDate([string]$Text, [string]$Format) {
  $date = [datetime]::MinValue
  if ([datetime]::TryParseExact($Text, $Format, [Globalization.CultureInfo]::InvariantCulture,
      [Globalization.DateTimeStyles]::None, [ref]$date) -and (Test-SupportedNameDate $date)) {
    return $date
  }
}
