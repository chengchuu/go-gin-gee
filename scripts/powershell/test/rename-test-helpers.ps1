function Assert-RenamePreview {
  param([string[]]$Arguments, [string[]]$OriginalNames, [string[]]$FinalNames, [string]$TargetType = "File", [string]$Command)

  $engine = (Get-Process -Id $PID).Path
  $output = if ($Command) {
    @(& $engine -NoProfile -Command "$Command -WhatIf")
  } else {
    @(& $engine -NoProfile -File @Arguments -WhatIf)
  }
  if ($LASTEXITCODE -ne 0) {
    throw "Preview exited with status ${LASTEXITCODE}: $($output -join ' ')"
  }
  $operations = @($output | Where-Object { $_.StartsWith('[PREVIEW] ') })
  if ($operations.Count -ne $OriginalNames.Count -or
      ($output -join ' ') -match '__tmp_|\[RENAMED\]|What if:' -or
      ($output -join ' ') -notmatch "Would rename $($OriginalNames.Count) $TargetType") {
    throw "Unexpected preview output: $($output -join ' ')"
  }
  for ($i = 0; $i -lt $OriginalNames.Count; $i++) {
    if (!($operations | Where-Object { $_.Contains("$($OriginalNames[$i]) -> ") -and $_.EndsWith($FinalNames[$i]) })) {
      throw "Missing preview for '$($OriginalNames[$i])' -> '$($FinalNames[$i])'."
    }
  }
}

function Assert-ExclusionError {
  param([scriptblock]$Invoke, [string]$Expected)

  try {
    & $Invoke
  } catch {
    if ($_.Exception.Message -like $Expected) { return }
    throw
  }
  throw "Expected error matching '$Expected'."
}

function Test-DirectoryExclusions {
  param([string]$Root, [string]$ScriptPath, [switch]$Replace)

  $fixture = Join-Path $Root "exclusions"
  $nested = Join-Path $fixture "keep-me"
  $originalNames = ".git", ".vscode", "keep-me", "hold-me", "rename-me", "wild-card", "literal[1]-name", "comma,name-here"
  foreach ($name in $originalNames) {
    $null = [IO.Directory]::CreateDirectory((Join-Path $fixture $name))
  }
  $null = [IO.Directory]::CreateDirectory((Join-Path $nested "child-name"))
  $hidden = Get-Item -LiteralPath (Join-Path $fixture ".git") -Force
  if ($env:OS -eq "Windows_NT") {
    $hidden.Attributes = $hidden.Attributes -bor [IO.FileAttributes]::Hidden
  }
  if (!($hidden.Attributes -band [IO.FileAttributes]::Hidden)) {
    throw "Expected a hidden fixture."
  }
  $exclusions = ".GIT", ".vscode", "KEEP-ME", "hold-me", "HOLD-ME", "wild*", "literal[1]-name", "comma,name-here"
  $expected = if ($Replace) { "rename_me", "wild_card" } else { "RENAME-ME", "WILD-CARD" }

  $quotedPath = $fixture.Replace("'", "''")
  $quotedScript = $ScriptPath.Replace("'", "''")
  $names = ($exclusions | ForEach-Object { "'$_'" }) -join ","
  $operation = if ($Replace) { "-Replace '-=_' -Replace '.=dot-'" } else { "-Mode Upper" }
  Assert-RenamePreview -Command "& '$quotedScript' -Path '$quotedPath' -TargetType Directory -ExcludeNames $names $operation" `
    -OriginalNames @("rename-me", "wild-card") -FinalNames $expected -TargetType Directory
  foreach ($name in $originalNames) { Assert-DirectoryHasName $fixture $name }
  Assert-DirectoryHasName $nested "child-name"
  if (@(Get-ChildItem -LiteralPath $fixture -Force).Count -ne $originalNames.Count) {
    throw "Preview changed the fixture directory contents."
  }
  if ($Replace) {
    & $ScriptPath -Path $fixture -TargetType Directory -ExcludeNames $exclusions -Replace "-=_" -Replace ".=dot-"
  } else {
    & $ScriptPath -Path $fixture -TargetType Directory -ExcludeNames $exclusions -Mode Upper
  }
  Assert-DirectoryHasName $nested "child-name"
  if ($Replace) {
    & $ScriptPath -Path $fixture -TargetType Directory -ExcludeNames $exclusions -Replace "-=_" -Recurse
  } else {
    & $ScriptPath -Path $fixture -TargetType Directory -ExcludeNames $exclusions -Mode Upper -Recurse
  }
  foreach ($name in (@(".git", ".vscode", "keep-me", "hold-me", "literal[1]-name", "comma,name-here") + $expected)) {
    Assert-DirectoryHasName $fixture $name
  }
  Assert-DirectoryHasName $nested "child-name"
  Assert-DirectoryHasName $Root "exclusions"

  Assert-ExclusionError { & $ScriptPath -Path $fixture -TargetType Directory -ExcludeNames @() } '*requires at least one*'
  foreach ($invalid in "", " ", ".", "..", "dir/child", "dir\child", "C:child") {
    Assert-ExclusionError { & $ScriptPath -Path $fixture -TargetType Directory -ExcludeNames @("keep-me", $invalid) } '*Invalid -ExcludeNames value*'
  }

  # A soft hyphen can compare equal to nothing in a linguistic comparison.
  $literalFixture = Join-Path $fixture "literal-comparison"
  $distinctName = "sample" + [char]0x00AD + "-dir"
  $null = [IO.Directory]::CreateDirectory((Join-Path $literalFixture $distinctName))
  if ($Replace) {
    & $ScriptPath -Path $literalFixture -TargetType Directory -ExcludeNames "sample-dir" -Replace "-=_"
    Assert-DirectoryHasName $literalFixture ($distinctName.Replace("-", "_"))
  } else {
    & $ScriptPath -Path $literalFixture -TargetType Directory -ExcludeNames "sample-dir" -Mode Upper
    Assert-DirectoryHasName $literalFixture ($distinctName.ToUpperInvariant())
  }
}

function Test-MixedRenameTargets {
  param([string]$Root, [string]$ScriptPath, [switch]$Replace)

  $path = Join-Path $Root 'mixed-targets'
  $nested = [IO.Directory]::CreateDirectory((Join-Path $path 'my_dir/sub_dir')).FullName
  $null = [IO.Directory]::CreateDirectory((Join-Path $path 'keep_dir/node_modules'))
  [IO.File]::WriteAllText((Join-Path $nested 'my_file.JpG'), 'photo')
  [IO.File]::WriteAllText((Join-Path $nested 'my_note.txt'), 'note')
  $options = @()
  if ($Replace) {
    $options = @('-Replace=_=-', '-Replace=JpG=jpg')
    $expected = 'my-dir','sub-dir','my-file.JpG'
  } else {
    $expected = 'MY_DIR','SUB_DIR','MY_FILE.JpG'
  }
  $preview = @($ScriptPath,'-Path',$path,'-TargetType','All','-FileType','Image')
  if ($Replace) { $preview += '-ExcludeExtension' }
  Assert-RenamePreview -Arguments ($preview + $options) -OriginalNames @('my_dir') -FinalNames @($expected[0]) -TargetType item
  Assert-RenamePreview -Arguments ($preview + '-Recurse' + $options) -OriginalNames @('my_dir','sub_dir','my_file.JpG') -FinalNames $expected -TargetType item
  Assert-DirectoryHasName $nested 'my_file.JpG'
  if ($Replace) {
    & $ScriptPath -Path $path -TargetType All -FileType Image -Recurse -ExcludeExtension @options
  } else {
    & $ScriptPath -Path $path -TargetType All -FileType Image -Recurse
  }
  Assert-DirectoryHasName $path 'keep_dir'
  Assert-DirectoryHasName $path $expected[0]
  $parent = Join-Path $path $expected[0]
  Assert-DirectoryHasName $parent $expected[1]
  $child = Join-Path $parent $expected[1]
  Assert-DirectoryHasName $child $expected[2]
  Assert-DirectoryHasName $child 'my_note.txt'

  $recovery = Join-Path $Root 'mixed-recovery'
  $folder = [IO.Directory]::CreateDirectory((Join-Path $recovery 'z_dir'))
  [IO.File]::WriteAllText((Join-Path $folder.FullName 'x_y'), 'child')
  [IO.File]::WriteAllText((Join-Path $recovery 'a_b'), 'sibling')
  $final = if ($Replace) { 'x-y','z-dir','a-b' } else { 'X_Y','Z_DIR','A_B' }
  Assert-RenameFailure -Directory $recovery -Original @('x_y','z_dir','a_b') -Final $final `
    -Invoke { & $ScriptPath -Path $recovery -TargetType All -Recurse @options } `
    -FailAt 6 -Expected @($final[1],'a_b') -NestedFinal $final[0]

  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    $aliasRoot = Join-Path $Root 'mixed-alias'
    $null = [IO.Directory]::CreateDirectory([IO.Path]::Combine($aliasRoot, 'ab\cd'))
    $protected = [IO.Directory]::CreateDirectory((Join-Path $aliasRoot 'ab/cd'))
    [IO.File]::WriteAllText((Join-Path $protected.FullName 'a_b'), 'protected')
    Assert-ExclusionError {
      & $ScriptPath -Path $aliasRoot -TargetType All -Recurse -ExcludeNames ab @options
    } '*backslash*'
    Assert-DirectoryHasName $protected.FullName 'a_b'
  }
}

function Test-CommonFileExclusions {
  param([string]$Root, [string]$ScriptPath, [switch]$Replace)

  . (Join-Path (Split-Path -Parent $PSScriptRoot) 'lib/common-file-names.ps1')
  [string[]]$expected = '.git', '.gitignore', '.gitattributes', '.gitmodules', '.mailmap', '.git-blame-ignore-revs',
    '.gitkeep', '.editorconfig', '.dockerignore', '.npmignore', 'README.md', '.DS_Store', 'Thumbs.db', 'desktop.ini', 'icon.ico', "Icon`r"
  if (!$commonFileNames.SetEquals($expected)) { throw 'Unexpected common-file preset.' }
  foreach ($name in 'README.md','readme.md','ReadMe.MD',"iCoN`r") {
    if (!$commonFileNames.Contains($name)) { throw "Expected common filename: $name" }
  }
  foreach ($name in 'README.txt','README_CN.md','README_20261222.md','Icon','Icon?','IconA','Icon\r',"Icon`n") {
    if ($commonFileNames.Contains($name)) { throw "Unexpected common filename: $name" }
  }

  $fixture = Join-Path $Root 'common-files'
  $nested = [IO.Directory]::CreateDirectory((Join-Path $fixture 'child')).FullName
  # These names do not depend on whether the platform treats dotfiles as hidden.
  $first = 'tHuMbS.db'
  $second = 'desktop.ini'
  $similar = 'desktop.ini.example'
  [IO.File]::WriteAllText((Join-Path $nested 'Icon.ico'), 'folder')
  [IO.File]::WriteAllText((Join-Path $nested 'ReadMe.MD'), 'documentation')
  [IO.File]::WriteAllText((Join-Path $nested 'other.ico'), 'other')
  [IO.File]::WriteAllText((Join-Path $fixture $first), 'first')
  [IO.File]::WriteAllText((Join-Path $nested $second), 'second')
  [IO.File]::WriteAllText((Join-Path $fixture $similar), 'similar')
  $options = @{}
  $arguments = @()
  if ($Replace) { $arguments = @('-Replace', '.db=.old', '-Replace', '.ini=.old', '-Replace', '.ico=.old', '-Replace', '.MD=.old') }
  else { $options = @{ Mode = 'Upper'; IncludeExtension = $true } }
  $firstFinal, $secondFinal, $similarFinal = if ($Replace) {
    'tHuMbS.old', 'desktop.old', 'desktop.old.example'
  } else {
    'THUMBS.DB', 'DESKTOP.INI', 'DESKTOP.INI.EXAMPLE'
  }

  & $ScriptPath -Path $fixture -Recurse -WhatIf @options @arguments
  Assert-DirectoryHasName $fixture $similar
  & $ScriptPath -Path $fixture -Recurse @options @arguments
  Assert-DirectoryHasName $fixture $first
  Assert-DirectoryHasName $nested $second
  Assert-DirectoryHasName $fixture $similarFinal
  Assert-DirectoryHasName $nested 'Icon.ico'
  Assert-DirectoryHasName $nested 'ReadMe.MD'
  Assert-DirectoryHasName $nested $(if ($Replace) { 'other.old' } else { 'OTHER.ICO' })

  if ($Replace) {
    [IO.File]::WriteAllText((Join-Path $nested 'notes.txt'), 'source')
    Assert-ExclusionError {
      & $ScriptPath -Path $nested -Replace 'notes.txt=desktop.ini' -WhatIf
    } '*Target already exists*'
    Assert-DirectoryHasName $nested 'notes.txt'
  }

  & $ScriptPath -Path $fixture -Recurse -SkipCommonFiles:$false @options @arguments
  Assert-DirectoryHasName $fixture $firstFinal
  Assert-DirectoryHasName $nested $secondFinal
  Assert-DirectoryHasName $nested $(if ($Replace) { 'Icon.old' } else { 'ICON.ICO' })
  Assert-DirectoryHasName $nested $(if ($Replace) { 'ReadMe.old' } else { 'README.MD' })

  $directoryMode = [IO.Directory]::CreateDirectory((Join-Path $Root 'common-directory-mode')).FullName
  $null = [IO.Directory]::CreateDirectory((Join-Path $directoryMode $first))
  & $ScriptPath -Path $directoryMode -TargetType Directory @options @arguments
  Assert-DirectoryHasName $directoryMode $firstFinal
}

function Assert-RenameFailure {
  param(
    [string]$Directory, [string[]]$Original, [string[]]$Final,
    [scriptblock]$Invoke, [int]$FailAt, [string[]]$Expected,
    [switch]$BlockRestore, [string]$NestedFinal
  )

  $state = @{ Calls = 0; Temporary = $null }
  $output = [System.Collections.Generic.List[object]]::new()
  function Rename-Item {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$LiteralPath, [string]$NewName)

    $state.Calls++
    if ($state.Calls -eq $FailAt) {
      $state.Temporary = $LiteralPath
      if ($BlockRestore) {
        Set-Content -LiteralPath (Join-Path $Directory $Original[-1]) -Value "Do not overwrite"
      }
      Write-Error "Injected rename failure"
      return
    }
    Microsoft.PowerShell.Management\Rename-Item @PSBoundParameters
  }

  $errorMessage = try {
    & $Invoke 3>&1 6>&1 | ForEach-Object { $output.Add($_) }
  } catch {
    $_.Exception.Message
  }

  $combined = $output -join ' '
  if ($errorMessage -notlike '*Injected rename failure*' -or
      $errorMessage -cnotlike "*$($Original[-1])*" -or
      $errorMessage -cnotlike "*$($Final[-1])*" -or
      $combined -like '*Task Complete!*' -or
      $combined.Contains("[RENAMED] $($Original[-1]) ->")) {
    throw "Unexpected failure diagnostics: $errorMessage $combined"
  }
  if ($BlockRestore) {
    if ($combined -notlike '*Could not restore temporary item:*' -or
        !$combined.Contains($state.Temporary) -or
        !$combined.Contains($Original[-1]) -or !$combined.Contains($Final[-1])) {
      throw "Missing restore failure diagnostics: $combined"
    }
    if ((Get-Content -LiteralPath (Join-Path $Directory $Original[-1])) -ne "Do not overwrite") {
      throw "Rollback overwrote the occupied original path."
    }
    $Expected += @($Original[-1], (Split-Path -Leaf $state.Temporary))
  }

  $names = @(Get-ChildItem -LiteralPath $Directory -Force | ForEach-Object Name)
  if ($names.Count -ne $Expected.Count -or (Compare-Object $Expected $names -CaseSensitive)) {
    throw "Unexpected entries after failure: $($names -join ', ')"
  }
  if ($NestedFinal) {
    $parent = Join-Path $Directory $Expected[0]
    Assert-DirectoryHasName -Directory $parent -Name $NestedFinal
  }
}

function Assert-RenameConfirmation {
  param([string[]]$Arguments, [string]$Directory, [string[]]$ExpectedNames)

  $engine = (Get-Process -Id $PID).Path
  $output = @("n", "y" | & $engine -NoProfile -File @Arguments -Confirm)
  if ($LASTEXITCODE -ne 0) {
    throw "Confirmation run exited with status ${LASTEXITCODE}: $($output -join ' ')"
  }
  # Windows PowerShell can display prompts without capturing them in $output.
  if (!($output -match '^Task Complete! Renamed 1 file\(s\)(?:\.| to )')) {
    throw "Expected exactly one reported rename: $($output -join ' ')"
  }
  [string[]]$names = @(Get-ChildItem -LiteralPath $Directory -Force | ForEach-Object Name)
  $expected = [System.Collections.Generic.HashSet[string]]::new($ExpectedNames, [StringComparer]::Ordinal)
  if ($names.Count -ne $ExpectedNames.Count -or !$expected.SetEquals($names)) {
    throw "Expected entries [$($ExpectedNames -join ', ')], found [$($names -join ', ')]."
  }
}
