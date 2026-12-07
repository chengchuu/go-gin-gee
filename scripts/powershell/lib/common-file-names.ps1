$commonFileNames = [Collections.Generic.HashSet[string]]::new(
  [string[]]@(
    '.git', '.gitignore', '.gitattributes', '.gitmodules', '.mailmap', '.git-blame-ignore-revs', '.gitkeep',
    '.editorconfig', '.dockerignore', '.npmignore',
    '.DS_Store', 'Thumbs.db', 'desktop.ini'
  ),
  [StringComparer]::OrdinalIgnoreCase
)
