$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'batch-copy-listed-files.ps1'
. (Join-Path $PSScriptRoot 'rename-test-helpers.ps1')
$temp = [IO.Path]::GetTempPath()
# macOS exposes the temp directory through the /var symlink. Use its physical path.
if ($IsMacOS) { $temp = & (Get-Command /bin/sh) -c 'cd "$1" && pwd -P' sh $temp }
$root = [IO.Directory]::CreateDirectory((Join-Path $temp ([guid]::NewGuid().ToString())))
try {
  $src = [IO.Directory]::CreateDirectory((Join-Path $root.FullName 'src')).FullName
  $dst = [IO.Directory]::CreateDirectory((Join-Path $root.FullName 'dst')).FullName
  $list = Join-Path $root.FullName 'list.txt'
  $options = @{ SourceRoot=$src; DestinationRoot=$dst; FileList=$list }
  $null = [IO.Directory]::CreateDirectory((Join-Path $src 'nested'))
  [IO.File]::WriteAllText((Join-Path $src 'nested/new.txt'), 'new')
  [IO.File]::WriteAllText((Join-Path $src 'old.txt'), 'replacement')
  [IO.File]::WriteAllText((Join-Path $dst 'old.txt'), 'original')
  [IO.File]::WriteAllLines($list, [string[]]@('/nested/new.txt','', 'missing.txt','old.txt'))
  Assert-ExclusionError { & $scriptPath @options -WhatIf } '*Destination exists*'
  Assert-ExclusionError { & $scriptPath @options } '*Destination exists*'
  & $scriptPath @options -Force -WhatIf
  if ((Test-Path (Join-Path $dst 'nested')) -or [IO.File]::ReadAllText((Join-Path $dst 'old.txt')) -ne 'original') { throw 'Preflight or preview wrote files' }
  & $scriptPath @options -Force
  if ([IO.File]::ReadAllText((Join-Path $dst 'nested/new.txt')) -ne 'new' -or
      [IO.File]::ReadAllText((Join-Path $dst 'old.txt')) -ne 'replacement') { throw 'Wrong copied contents' }
  foreach ($bad in '../outside','C:/outside','//server/share','a/../../outside') {
    [IO.File]::WriteAllText($list, $bad)
    Assert-ExclusionError { & $scriptPath @options -Force } '*not allowed*:*'
  }
  [IO.File]::WriteAllText((Join-Path $src 'occupied'), 'file')
  $null = [IO.Directory]::CreateDirectory((Join-Path $dst 'occupied'))
  [IO.File]::WriteAllText($list, 'occupied')
  Assert-ExclusionError { & $scriptPath @options -Force } '*Destination exists*'
  Assert-ExclusionError { & $scriptPath -SourceRoot $src -DestinationRoot $src -FileList $list -Force } '*roots must be distinct*'
  # The first destination is the second source. On normalization-insensitive
  # volumes use two different spellings of the same on-disk name.
  $composed = [string][char]0xe9
  $nested = Join-Path $src 'nested'
  [IO.File]::WriteAllText((Join-Path $src $composed), 'replacement')
  $protected = Join-Path $nested $composed
  [IO.File]::WriteAllText($protected, 'keep original')
  $alias = $composed.Normalize([Text.NormalizationForm]::FormD)
  if (![IO.File]::Exists((Join-Path $nested $alias))) { $alias = $composed }
  [IO.File]::WriteAllLines($list, [string[]]@($composed, "nested/$alias"))
  Assert-ExclusionError { & $scriptPath -SourceRoot $src -DestinationRoot $nested -FileList $list -Force } '*Destination is a listed source*'
  if ([IO.File]::ReadAllText($protected) -ne 'keep original') { throw 'Preflight overwrote a listed source' }
  if ($env:OS -ne 'Windows_NT') {
    [IO.File]::WriteAllText($list, 'pipe')
    foreach ($base in $src,$dst) {
      $fifo = Join-Path $base 'pipe'
      & mkfifo $fifo
      if ($LASTEXITCODE -ne 0) { throw "Failed to create FIFO: $fifo" }
      Assert-ExclusionError { & $scriptPath @options -Force -WhatIf } '*regular asset file*'
      [IO.File]::Delete($fifo)
      if ($base -eq $src) { [IO.File]::WriteAllText($fifo, 'regular source') }
    }
    foreach ($base in $src,$dst) {
      $link = Join-Path $base 'linked'
      $null = New-Item -ItemType SymbolicLink -Path $link -Target $root.FullName
      [IO.File]::WriteAllText($list, 'linked/list.txt')
      Assert-ExclusionError { & $scriptPath @options -Force } '*Linked path not allowed*'
      [IO.Directory]::Delete($link)
    }
  }
} finally { Remove-Item -LiteralPath $root.FullName -Recurse -Force }
