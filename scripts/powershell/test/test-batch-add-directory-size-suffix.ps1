$ErrorActionPreference = 'Stop'
$subject = Join-Path (Split-Path -Parent $PSScriptRoot) 'batch-add-directory-size-suffix.ps1'
. (Join-Path $PSScriptRoot 'rename-test-helpers.ps1')
$tempRoot = [IO.Path]::GetTempPath()
if ([IO.Path]::DirectorySeparatorChar -eq '/') {
  $tempRoot = & /bin/sh -c 'cd "$1" && pwd -P' sh $tempRoot
  if ($LASTEXITCODE -ne 0) { throw 'Could not resolve the temporary directory.' }
}
$temp = Join-Path $tempRoot ([guid]::NewGuid().ToString('N'))

function Folder($Name) {
  [IO.Directory]::CreateDirectory((Join-Path $temp $Name)).FullName
}

function Add-File($Name, $Size) {
  [IO.File]::WriteAllBytes((Join-Path $temp $Name), [byte[]]::new($Size))
}

function Assert-Names($Path, [string[]]$Expected) {
  $actual = @(Get-ChildItem -LiteralPath $Path -Force | ForEach-Object Name)
  if (Compare-Object $Expected $actual -CaseSensitive) { throw "Unexpected entries in $Path : $actual" }
}

try {
  $root = Folder 'sample'
  foreach ($name in 'Empty','Notes_1K_1F','Photos','Video_2M_1F','Music/Albums','Project/.git','node_modules') {
    $null = Folder "sample/$name"
  }
  Add-File 'sample/Notes_1K_1F/draft.md' 1200
  Add-File 'sample/Notes_1K_1F/.index' 400
  if ($env:OS -eq 'Windows_NT') {
    foreach ($name in 'Notes_1K_1F/.index','Project/.git') {
      [IO.File]::SetAttributes((Join-Path $root $name), [IO.FileAttributes]::Hidden)
    }
  }
  Add-File 'sample/Photos/beach.jpg' 100000
  Add-File 'sample/Photos/sunset.jpg' 44000
  Add-File 'sample/Photos/Icon.ico' 6000
  Add-File 'sample/Photos/readme.md' 2000
  Add-File 'sample/Video_2M_1F/clip.mp4' 2000000
  Add-File 'sample/Music/track.mp3' 800000
  Add-File 'sample/notes.txt' 5000
  $original = 'Empty','Notes_1K_1F','Photos'
  $final = 'Empty_0B_0F','Notes_2K_2F','Photos_144K_2F'
  $fixed = 'Video_2M_1F','Music','Project','node_modules','notes.txt'
  Assert-RenamePreview -Arguments @($subject,'-Path',$root) -OriginalNames $original -FinalNames $final -TargetType Directory
  Assert-Names $root ($original + $fixed)
  & $subject -Path $root
  Assert-Names $root ($final + $fixed)
  Assert-Names (Join-Path $root 'Music') @('Albums','track.mp3')
  Assert-Names (Join-Path $root 'Photos_144K_2F') @('beach.jpg','sunset.jpg','Icon.ico','readme.md')
  $log = & $subject -Path $root -WhatIf 6>&1
  if ("$log" -notmatch 'Would rename 0 directory.*4 unchanged, 3 skipped') { throw "Unexpected repeat: $log" }
  & $subject -Path $root -IncludeText 'photo' -SkipCommonFiles:$false
  Assert-Names $root (@('Empty_0B_0F','Notes_2K_2F','Photos_152K_4F') + $fixed)
  Assert-ExclusionError { & $subject -Path $root -Recurse } '*Recurse*'
  Assert-ExclusionError { & $subject -Path (Join-Path $root 'node_modules') } '*Excluded directory*'

  $filters = Folder 'filters'
  foreach ($name in 'node_modules','Album.old','Album.keep','Album.other','Album.skip','Else','Album.nested/sub') {
    $null = Folder "filters/$name"
  }
  Add-File 'filters/Album.old/icon.ico' 100
  Add-File 'filters/Album.other/other.ico' 999
  & {
    function Get-ChildItem {
      [CmdletBinding()]
      param($LiteralPath, [switch]$Directory, [switch]$Force)
      if ($LiteralPath -ne $filters -and (Split-Path -Parent $LiteralPath) -ne $filters) {
        throw "Unexpected nested scan: $LiteralPath"
      }
      if ((Split-Path -Leaf $LiteralPath) -in 'Album.keep','Album.skip','Else') {
        throw "Unexpected filtered scan: $LiteralPath"
      }
      Microsoft.PowerShell.Management\Get-ChildItem @PSBoundParameters
    }
    & $subject -Path $filters -NoDefaultExclusions -ExcludeNames 'album.KEEP' -IncludeText 'ALBUM.','node_' -ExcludeText 'skip'
  }
  Assert-Names $filters @('node_modules_0B_0F','Album.old_0B_0F','Album.keep','Album.other_999B_1F','Album.skip','Else','Album.nested')

  $sizes = Folder 'sizes'
  foreach ($n in 1000,1499,1500,999499,999500) {
    $null = Folder "sizes/$n"
    Add-File "sizes/$n/f" $n
  }
  & $subject -Path $sizes
  Assert-Names $sizes @('1000_1K_1F','1499_1K_1F','1500_2K_1F','999499_999K_1F','999500_1M_1F')
  Add-File 'sizes/1000_1K_1F/extra' 500
  & $subject -Path $sizes -IncludeText '1000_'
  Assert-Names (Join-Path $sizes '1000_2K_2F') @('f','extra')

  $blocked = Folder 'blocked'
  foreach ($name in 'Empty','Photos','Photos_1K_1F') { $null = Folder "blocked/$name" }
  foreach ($preview in $true,$false) {
    Assert-ExclusionError { & $subject -Path $blocked -WhatIf:$preview } '*Target collision*Photos_0B_0F*'
    Assert-Names $blocked @('Empty','Photos','Photos_1K_1F')
  }
  Add-File 'blocked/Photos_0B_0F' 0
  Assert-ExclusionError { & $subject -Path $blocked -ExcludeNames 'Photos_1K_1F' } '*Target already exists*'
  Assert-Names $blocked @('Empty','Photos','Photos_1K_1F','Photos_0B_0F')

  $pair = Folder 'pair'
  $null = Folder 'pair/A'
  $null = Folder 'pair/B'
  & {
    function Get-ChildItem {
      [CmdletBinding()]
      param($LiteralPath, [switch]$Directory, [switch]$Force)
      if ($LiteralPath -eq (Join-Path $pair 'B')) { throw 'Injected scan failure' }
      Microsoft.PowerShell.Management\Get-ChildItem @PSBoundParameters
    }
    Assert-ExclusionError { & $subject -Path $pair } '*Injected scan failure*'
  }
  Assert-Names $pair @('A','B')
  Assert-RenameFailure -Directory $pair -Original @('A','B') -Final @('A_0B_0F','B_0B_0F') -Invoke { & $subject -Path $pair } -FailAt 4 -Expected @('A_0B_0F','B')
  Add-File 'pair/A_0B_0F/new' 1
  $engine = (Get-Process -Id $PID).Path
  $null = 'n','y' | & $engine -NoProfile -File $subject -Path $pair -Confirm
  if ($LASTEXITCODE -ne 0) { throw 'Confirmation failed' }
  Assert-Names $pair @('A_0B_0F','B_0B_0F')

  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    $links = Folder 'links'
    $nested = Folder 'links/nested'
    $files = Folder 'links/files'
    $null = New-Item -ItemType SymbolicLink -Path (Join-Path $links 'alias') -Target $pair
    $null = New-Item -ItemType SymbolicLink -Path (Join-Path $nested 'alias') -Target $pair
    $null = New-Item -ItemType SymbolicLink -Path (Join-Path $files 'link') -Target (Join-Path $root 'notes.txt')
    & $subject -Path $links
    Assert-Names $links @('alias','nested','files_0B_0F')
    Assert-Names $pair @('A_0B_0F','B_0B_0F')
    $null = Folder 'pair/B_0B_0F/untouched'
    foreach ($preview in $true,$false) {
      Assert-ExclusionError {
        & $subject -Path (Join-Path $links 'alias/B_0B_0F') -NoDefaultExclusions -WhatIf:$preview
      } '*without links*'
    }
    Assert-Names (Join-Path $pair 'B_0B_0F') @('untouched')
  }
  Write-Host 'Directory size suffix regressions passed.'
} finally {
  Remove-Item -LiteralPath $temp -Recurse -Force
}
