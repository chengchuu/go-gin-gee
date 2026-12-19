function Get-MediaExtensions {
  param(
    [Parameter(Mandatory = $true)]
    [string[]]$FileType
  )

  # Literal keys reject invisible characters that PowerShell's -in can ignore.
  $presets = @{
    All = @()
    Document = 'md', 'markdown', 'txt', 'rtf', 'pdf', 'doc', 'docx', 'docm', 'xls', 'xlsx', 'xlsm', 'xlsb', 'csv', 'tsv', 'ppt', 'pptx', 'pptm', 'pps', 'ppsx', 'odt', 'ods', 'odp'
    Video = 'mp4', 'mov', 'mkv', 'avi', 'wmv', 'flv', 'webm', 'm4v', 'mpeg', 'mpg', '3gp', 'ts', 'm2ts', 'mts', 'ogv'
    Image = 'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'tif', 'tiff', 'heic', 'heif', 'svg', 'avif'
    Audio = 'mp3', 'ogg', 'oga', 'opus', 'flac', 'wav', 'wave', 'm4a', 'aac', 'wma', 'aif', 'aiff', 'aifc', 'ape', 'alac', 'wv', 'dsf', 'dff'
  }
  $types = @()
  foreach ($value in ($FileType -split ',')) {
    $type = $value.Trim()
    if (!$presets.ContainsKey($type)) {
      throw "Invalid -FileType '$type'. Choose All, Video, Image, Audio, or Document."
    }
    if ($type -notin $types) { $types += $type }
  }
  if ($types -contains 'All' -and $types.Count -gt 1) {
    throw '-FileType All cannot be combined with other presets.'
  }

  # Entries omit the leading period. All intentionally returns no filter.
  foreach ($type in $types) { $presets[$type] }
}

function Get-MediaExtensionSet([string[]]$FileType) {
  return ,[Collections.Generic.HashSet[string]]::new(
    [string[]]@(Get-MediaExtensions -FileType $FileType), [StringComparer]::OrdinalIgnoreCase)
}
