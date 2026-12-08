function Format-ElapsedTime([TimeSpan]$Duration) {
  $culture = [Globalization.CultureInfo]::InvariantCulture
  if ($Duration.TotalSeconds -lt 1) {
    return "$([Math]::Floor($Duration.TotalMilliseconds)) ms"
  }
  if ($Duration.TotalSeconds -lt 60) {
    $seconds = [Math]::Floor($Duration.Ticks / ([TimeSpan]::TicksPerSecond / 10)) / 10
    return "$($seconds.ToString('0.0', $culture)) s"
  }
  if ($Duration.TotalHours -lt 1) {
    return "$($Duration.Minutes) min $($Duration.Seconds) s"
  }
  $hours = [Math]::Floor($Duration.TotalHours)
  return "$hours h $($Duration.Minutes) min $($Duration.Seconds) s"
}

function Write-ElapsedTime([TimeSpan]$Duration) {
  Write-Host "Elapsed: $(Format-ElapsedTime $Duration)"
}
