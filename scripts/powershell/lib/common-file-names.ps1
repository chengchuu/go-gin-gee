$commonFileNames = [Collections.Generic.HashSet[string]]::new(
  [string[]]@(
    '.git', '.gitignore', '.gitattributes', '.gitmodules', '.mailmap', '.git-blame-ignore-revs', '.gitkeep',
    '.editorconfig', '.dockerignore', '.npmignore',
    'README.md',
    '.DS_Store', 'Thumbs.db', 'desktop.ini', 'icon.ico', "Icon`r"
  ),
  [StringComparer]::OrdinalIgnoreCase
)
