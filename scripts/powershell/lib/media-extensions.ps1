function Get-MediaExtensions {
  param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('All', 'Video', 'Image', 'Audio')]
    [string]$FileType
  )

  # Entries omit the leading period. All intentionally returns no filter.
  switch ($FileType) {
    'Video' { 'mp4', 'mov', 'mkv', 'avi', 'wmv', 'flv', 'webm', 'm4v', 'mpeg', 'mpg', '3gp', 'ts', 'm2ts', 'mts', 'ogv' }
    'Image' { 'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'tif', 'tiff', 'heic', 'heif', 'svg', 'avif' }
    'Audio' { 'mp3', 'ogg', 'oga', 'opus', 'flac', 'wav', 'wave', 'm4a', 'aac', 'wma', 'aif', 'aiff', 'aifc', 'ape', 'alac', 'wv', 'dsf', 'dff' }
  }
}
