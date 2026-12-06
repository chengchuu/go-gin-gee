$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $PSScriptRoot
$temp = [IO.Path]::GetTempPath()
# Copy requires a physical root; macOS exposes its temporary directory via /var.
if ($IsMacOS) { $temp = & /bin/sh -c 'cd "$1" && pwd -P' sh $temp }
$fixture = [IO.Directory]::CreateDirectory((Join-Path $temp ([guid]::NewGuid().ToString()))).FullName

function New-FixtureDirectory($Relative) {
  return [IO.Directory]::CreateDirectory((Join-Path $fixture $Relative)).FullName
}
function Assert-File($Path, [bool]$Present) {
  if ([IO.File]::Exists($Path) -ne $Present) { throw "Unexpected file state: $Path (expected present=$Present)" }
}
function Assert-Rejected($Script, $Arguments) {
  $ErrorActionPreference = 'Continue' # Windows PowerShell wraps redirected native stderr in error records.
  $engine = (Get-Process -Id $PID).Path
  $log = & $engine -NoProfile -File (Join-Path $tools $Script) @Arguments 2>&1
  if (!$LASTEXITCODE -or ($log -join ' ') -notmatch 'Excluded directory') { throw "Expected exclusion from ${Script}: $log" }
}

try {
  $root = New-FixtureDirectory 'sample'
  $defaults = '.git','.svn','.hg','.bzr','.jj','.sl','.vscode','.idea','.vs','NODE_MODULES'
  foreach ($name in $defaults) {
    $dir = New-FixtureDirectory "sample/parent-dir/$name/inner"
    [IO.File]::WriteAllText((Join-Path $dir '1S-clip.mp4'), 'protected')
  }
  $near = New-FixtureDirectory 'sample/parent-dir/node_modules-extra'
  $custom = New-FixtureDirectory 'sample/build'
  foreach ($dir in $near,$custom) { [IO.File]::WriteAllText((Join-Path $dir '1S-clip.mp4'), 'a') }
  $pad = Join-Path $tools 'batch-pad-filenames.ps1'
  $argsPad = @{ Path=$root; Separator='S'; Length=2; Recurse=$true; ExcludeNames=@('BUILD','build') }
  & $pad @argsPad -WhatIf
  Assert-File (Join-Path $near '1S-clip.mp4') $true
  & $pad @argsPad
  Assert-File (Join-Path $near '01S-clip.mp4') $true
  Assert-File (Join-Path $custom '1S-clip.mp4') $true
  foreach ($name in $defaults) { Assert-File (Join-Path $root "parent-dir/$name/inner/1S-clip.mp4") $true }

  $protected = Join-Path $root 'parent-dir/NODE_MODULES/inner'
  $renamer = Join-Path $tools 'batch-replace-filename-text.ps1'
  foreach ($recursive in $false,$true) {
    & $renamer -Path $root -TargetType Directory -Recurse:$recursive -Replace '-=_'
    Assert-File (Join-Path $protected '1S-clip.mp4') $true
  }
  $cleanup = Join-Path $tools 'batch-remove-empty-directories.ps1'
  $empty = New-FixtureDirectory 'empty/parent/node_modules'
  $other = New-FixtureDirectory 'empty/remove'
  & $cleanup -Path (Join-Path $fixture 'empty') -Recurse -IncludeEmptySubtrees -Delete
  if (![IO.Directory]::Exists($empty) -or [IO.Directory]::Exists($other)) { throw 'Incorrect empty subtree plan.' }
  $orphan = Join-Path $protected 'orphan.lrc'
  [IO.File]::WriteAllText($orphan,'')
  [IO.File]::WriteAllText((Join-Path $root 'orphan.lrc'),'')
  & (Join-Path $tools 'batch-remove-orphan-lrc.ps1') -Path $root -Recurse
  Assert-File $orphan $true
  Assert-File (Join-Path $root 'orphan.lrc') $false

  foreach ($script in 'batch-convert-filename-case','batch-format-date-filenames','batch-number-video-files','batch-remove-orphan-lrc','batch-remove-empty-directories') {
    Assert-Rejected "$script.ps1" @('-Path',$protected,'-WhatIf')
  }
  Assert-Rejected 'batch-pad-filenames.ps1' @('-Path',$protected,'-Separator','S','-Length','2')
  Assert-Rejected 'batch-replace-filename-text.ps1' @('-Path',$protected,'-Replace','-=_')
  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    $alias = New-Item -ItemType SymbolicLink -Path (Join-Path $fixture 'alias') -Target $protected
    Assert-Rejected 'batch-number-video-files.ps1' @('-Path',$alias.FullName,'-WhatIf')
  }
  & (Join-Path $tools 'batch-number-video-files.ps1') -Path $protected -NoDefaultExclusions -ExcludeNames 'build'
  Assert-File (Join-Path $protected 'VID0001.mp4') $true

  $dest = New-FixtureDirectory 'dest'
  $list = Join-Path $fixture 'list.txt'
  [IO.File]::WriteAllLines($list,@('build/1S-clip.mp4','parent-dir/NODE_MODULES/inner/VID0001.mp4'))
  Assert-Rejected 'batch-copy-files.ps1' @('-SourceRoot',$root,'-DestinationRoot',$dest,'-FileList',$list)
  if (@(Get-ChildItem -LiteralPath $dest -Force).Count) { throw 'Rejected list partially copied.' }
  Assert-Rejected 'batch-copy-files.ps1' @('-SourceRoot',$protected,'-DestinationRoot',$dest,'-FileList',$list)
  Assert-Rejected 'batch-copy-files.ps1' @('-SourceRoot',$root,'-DestinationRoot',$protected,'-FileList',$list)
  [IO.File]::WriteAllText($list,'parent-dir/NODE_MODULES')
  Assert-Rejected 'batch-copy-files.ps1' @('-SourceRoot',$root,'-DestinationRoot',$dest,'-FileList',$list)

  $manifest = Join-Path $tools 'directory-manifest.ps1'
  $baseline = Join-Path $fixture 'baseline.json'
  $scope = @{ Path=$root; ManifestPath=$baseline }
  # A regular file with a protected directory name is still inventoried.
  [IO.File]::WriteAllText((Join-Path $root '.idea'),'included')
  $log = & $manifest @scope -Mode Create -ExcludeNames 'build','BUILD'
  if ($LASTEXITCODE -or "$log" -notmatch 'files=2 skipped=0 excludedDirectories=11') { throw "Wrong create scope: $log" }
  $doc = ConvertFrom-Json ([IO.File]::ReadAllText($baseline))
  if ($doc.version -ne 2 -or $doc.excludeNames.Count -ne 11 -or $doc.totalSizeBytes -ne 9 -or
      $doc.files.path -notcontains './.idea') { throw 'Incorrect scoped manifest.' }
  [IO.File]::WriteAllText($orphan,'changed')
  $log = & $manifest @scope -Mode Verify
  if ($LASTEXITCODE -or "$log" -notmatch 'excludedDirectories=11') { throw "Wrong verify scope: $log" }
  $null = & $manifest @scope -Mode Verify -ExcludeNames 'BUILD'
  if ($LASTEXITCODE) { throw 'Equivalent explicit scope rejected.' }
  $null = & $manifest @scope -Mode Verify -NoDefaultExclusions
  if ($LASTEXITCODE -ne 2) { throw 'Conflicting scope accepted.' }
  [IO.File]::WriteAllText((Join-Path $root '.idea'),'changed')
  $null = & $manifest @scope -Mode Verify
  if ($LASTEXITCODE -ne 1) { throw 'Included difference missed.' }
  Assert-Rejected 'directory-manifest.ps1' @('-Mode','Create','-Path',$protected,'-ManifestPath',(Join-Path $fixture 'blocked.json'))

  $legacy = Join-Path $fixture 'legacy.json'
  $null = & $manifest -Path $root -Mode Create -NoDefaultExclusions -ManifestPath $legacy
  if ($LASTEXITCODE) { throw 'Unfiltered creation failed.' }
  $doc = ConvertFrom-Json ([IO.File]::ReadAllText($legacy))
  if ($doc.excludeNames -isnot [array] -or $doc.excludeNames.Count) { throw 'Expected an explicit empty scope.' }
  $doc.version = 1
  $doc.PSObject.Properties.Remove('excludeNames')
  [IO.File]::WriteAllText($legacy,($doc | ConvertTo-Json -Depth 4))
  $null = & $manifest -Path $root -Mode Verify -ManifestPath $legacy
  if ($LASTEXITCODE) { throw 'Version 1 unfiltered verification failed.' }
  [IO.File]::WriteAllText($orphan,'legacy change')
  $null = & $manifest -Path $root -Mode Verify -ManifestPath $legacy
  if ($LASTEXITCODE -ne 1) { throw 'Version 1 scope was narrowed.' }
  $dated = Join-Path $fixture 'dated.json'
  $datedArgs = @{ Path=$root; ManifestPath=$dated; ExcludeNames='2026-12-06T01:02:03.000Z' }
  $null = & $manifest @datedArgs -Mode Create
  if ($LASTEXITCODE) { throw 'Could not create baseline with timestamp-shaped exclusion.' }
  $null = & $manifest @datedArgs -Mode Verify
  if ($LASTEXITCODE) { throw 'Timestamp-shaped exclusion did not round-trip.' }
  Write-Host 'Directory exclusion regressions passed.'
} finally { Remove-Item -LiteralPath $fixture -Recurse -Force }
