function Write-BatchChange([string]$Status, [string]$Message, [switch]$Preview) {
  # A literal newline or terminal escape in a filename must not start another status row.
  if ($Message -match '[\p{Cc}\u2028\u2029]') {
    $Message = [regex]::Replace($Message, '[\p{Cc}\u2028\u2029]', {
      param($match)
      '\u{0:X4}' -f [int][char]$match.Value
    })
  }
  if ($Preview) {
    Write-Host "[PREVIEW] $Message" -ForegroundColor Yellow
  } else {
    Write-Host "[$Status] $Message" -ForegroundColor Green
  }
}

function Get-BatchDisplayPath([string]$Root, [string]$Path) {
  if ($Root) {
    $separator = [IO.Path]::DirectorySeparatorChar
    $prefix = $Root.TrimEnd($separator) + $separator
    if ($Path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
      return $Path.Substring($prefix.Length)
    }
  }
  return $Path
}
