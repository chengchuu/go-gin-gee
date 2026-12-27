# pwsh -NoProfile -File scripts/powershell/test/test-batch-remove-empty-directories.ps1
$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'batch-remove-empty-directories.ps1'
$engine = (Get-Process -Id $PID).Path
$root = Join-Path ([System.IO.Path]::GetTempPath()) ('empty-directory-test-' + [guid]::NewGuid().ToString('N'))

function New-FixtureDirectory {
  param([string]$RelativePath)
  return [System.IO.Directory]::CreateDirectory((Join-Path $root $RelativePath)).FullName
}

function Assert-Directory {
  param([string]$Path, [bool]$Exists = $true)
  if ([System.IO.Directory]::Exists($Path) -ne $Exists) { throw "Unexpected directory state: $Path" }
}

function Invoke-Cleanup {
  param([int]$Status, [string[]]$Arguments)
  $ErrorActionPreference = 'Continue'
  $PSNativeCommandUseErrorActionPreference = $false
  $output = & $engine -NoProfile -ExecutionPolicy Bypass -File $scriptPath @Arguments 2>&1
  if ($LASTEXITCODE -ne $Status) { throw "Expected status $Status, got ${LASTEXITCODE}: $output" }
  return ($output | Out-String)
}

try {
  $tree = New-FixtureDirectory 'tree [literal]'
  $empty = New-FixtureDirectory 'tree [literal]/empty'
  $child = New-FixtureDirectory 'tree [literal]/chain/middle/child'
  $middle = Split-Path -Parent $child
  $chain = Split-Path -Parent $middle
  $placeholderChild = New-FixtureDirectory 'tree [literal]/combined/child'
  $combined = Split-Path -Parent $placeholderChild
  $placeholder = New-FixtureDirectory 'tree [literal]/placeholder-only'
  $hidden = New-FixtureDirectory 'tree [literal]/keep-hidden'
  $mixed = New-FixtureDirectory 'tree [literal]/keep-mixed'
  $mixedEmpty = New-FixtureDirectory 'tree [literal]/keep-mixed/empty'
  [System.IO.File]::WriteAllText((Join-Path $tree '.gitkeep'), 'root')
  [System.IO.File]::WriteAllText((Join-Path $combined '.gitkeep'), '')
  [System.IO.File]::WriteAllText((Join-Path $placeholderChild '.DS_Store'), '')
  [System.IO.File]::WriteAllText((Join-Path $placeholder '.gitkeep'), '')
  [System.IO.File]::WriteAllText((Join-Path $hidden '.gitkeep'), '')
  [System.IO.File]::WriteAllText((Join-Path $hidden '.keep-me'), 'hidden')
  [System.IO.File]::WriteAllText((Join-Path $mixed 'keep.txt'), 'keep')

  $preview = Invoke-Cleanup 0 @('-Path', $tree)
  if (!$preview.Contains("[PREVIEW] Directory: $empty") -or $preview.Contains($child)) {
    throw "Unexpected nonrecursive preview: $preview"
  }
  Assert-Directory $empty
  $preview = Invoke-Cleanup 0 @('-Path', $tree, '-Recurse')
  if (!$preview.Contains("[PREVIEW] Directory: $child") -or
      ($preview -split '\r?\n') -ccontains "[PREVIEW] Directory: $middle") {
    throw "Unexpected recursive preview: $preview"
  }
  $null = Invoke-Cleanup 1 @('-Path', $tree, '-IncludeEmptySubtrees', '-Delete')
  Assert-Directory $empty
  $preview = Invoke-Cleanup 0 @('-Path', $tree, '-Recurse', '-IncludeEmptySubtrees')
  $lines = @($preview -split '\r?\n')
  $childIndex = [array]::IndexOf($lines, "[PREVIEW] Directory: $child")
  $middleIndex = [array]::IndexOf($lines, "[PREVIEW] Directory: $middle")
  $chainIndex = [array]::IndexOf($lines, "[PREVIEW] Directory: $chain")
  $emptyIndex = [array]::IndexOf($lines, "[PREVIEW] Directory: $empty")
  if ($childIndex -lt 0 -or $middleIndex -le $childIndex -or $chainIndex -le $middleIndex -or
      $emptyIndex -le $middleIndex -or $preview.Contains($combined)) {
    throw "Unexpected subtree preview: $preview"
  }

  $null = Invoke-Cleanup 0 @('-Path', $tree, '-IncludePlaceholderFiles', '-Delete')
  Assert-Directory $placeholder $false
  Assert-Directory $combined
  Assert-Directory $placeholderChild
  Assert-Directory $empty $false
  Assert-Directory $child

  $options = @('-Path', $tree, '-Recurse', '-IncludePlaceholderFiles', '-IncludeEmptySubtrees')
  $preview = Invoke-Cleanup 0 ($options + @('-Delete', '-WhatIf'))
  foreach ($file in @((Join-Path $combined '.gitkeep'), (Join-Path $placeholderChild '.DS_Store'))) {
    if (!$preview.Contains($file) -or ![System.IO.File]::Exists($file)) { throw "Incorrect placeholder preview: $file" }
  }
  Assert-Directory $chain
  $null = Invoke-Cleanup 0 ($options + '-Delete')
  foreach ($path in @($chain, $combined, $mixedEmpty)) { Assert-Directory $path $false }
  foreach ($path in @($tree, $hidden, $mixed)) { Assert-Directory $path }
  if ([System.IO.File]::ReadAllText((Join-Path $tree '.gitkeep')) -cne 'root' -or
      [System.IO.File]::ReadAllText((Join-Path $hidden '.keep-me')) -cne 'hidden' -or
      ![System.IO.File]::Exists((Join-Path $hidden '.gitkeep')) -or
      [System.IO.File]::ReadAllText((Join-Path $mixed 'keep.txt')) -cne 'keep') {
    throw 'Cleanup changed noncandidate contents.'
  }
  $emptyRoot = New-FixtureDirectory 'empty-root'
  $null = Invoke-Cleanup 0 @('-Path', $emptyRoot, '-Delete')
  Assert-Directory $emptyRoot
  $null = Invoke-Cleanup 1 @('-Path', (Join-Path $root 'missing'), '-Delete')
  $null = Invoke-Cleanup 1 @('-Path', (Join-Path $mixed 'keep.txt'), '-Delete')

  $protectedTree = New-FixtureDirectory 'protected-tree'
  $protectedChild = New-FixtureDirectory 'protected-tree/parent/readonly'
  $excluded = New-FixtureDirectory 'protected-tree/preserve/node_modules'
  $writable = New-FixtureDirectory 'protected-tree/parent/empty'
  $attributes = [IO.File]::GetAttributes($protectedChild)
  try {
    [IO.File]::SetAttributes($protectedChild, ($attributes -bor [IO.FileAttributes]::ReadOnly))
    $cleanupArgs = @('-Path', $protectedTree, '-Recurse', '-IncludeEmptySubtrees', '-Delete')
    foreach ($previewOnly in $true,$false) {
      $optionsForRun = if ($previewOnly) { $cleanupArgs + '-WhatIf' } else { $cleanupArgs }
      $result = Invoke-Cleanup 0 $optionsForRun
      $status = if ($previewOnly) { 'PREVIEW' } else { 'DELETED' }
      if (!$result.Contains("[$status] Directory: $writable") -or
          !$result.Contains("[SKIPPED] Directory: $protectedChild (Read-only attribute") -or
          !$result.Contains('1 directory(s). Skipped 1 directory(s) (0 failed).')) {
        throw "Incorrect protection check: $result"
      }
      Assert-Directory $writable $previewOnly
      Assert-Directory $protectedChild
      Assert-Directory $excluded
      if (!([IO.File]::GetAttributes($protectedChild) -band [IO.FileAttributes]::ReadOnly)) {
        throw 'Cleanup cleared the read-only attribute.'
      }
    }
  } finally {
    [IO.File]::SetAttributes($protectedChild, $attributes)
  }

  # Inject changes on the second listing, after planning but before deletion.
  & {
    $changing = New-FixtureDirectory 'changing'
    $busy = New-FixtureDirectory 'changing/parent/busy'
    $before = New-FixtureDirectory 'changing/parent/before'
    $after = New-FixtureDirectory 'changing/parent/after'
    $lateProtection = New-FixtureDirectory 'changing/parent/late-protection'
    $originalAttributes = [IO.File]::GetAttributes($lateProtection)
    $edited = New-FixtureDirectory 'changing/parent/edited'
    $editedFile = Join-Path $edited '.gitkeep'
    [IO.File]::WriteAllText($editedFile, '')
    $independent = New-FixtureDirectory 'changing/independent'
    $seen = @{}
    function Get-ChildItem([string]$LiteralPath, [switch]$Force) {
      $seen[$LiteralPath]++
      if ($seen[$LiteralPath] -eq 2) {
        if ($LiteralPath -eq $busy) {
          $code = if ($env:OS -eq 'Windows_NT') { -2147024864 } else { 16 }
          throw [IO.IOException]::new('Sharing violation', $code)
        }
        if ($LiteralPath -eq $before) { [IO.File]::WriteAllText((Join-Path $before '.new'), 'keep') }
        if ($LiteralPath -eq $edited) { [IO.File]::WriteAllText($editedFile, 'new data') }
      }
      Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $LiteralPath -Force:$Force
      if ($seen[$LiteralPath] -eq 2 -and $LiteralPath -eq $after) {
        [IO.File]::WriteAllText((Join-Path $after '.new'), 'keep')
      }
      if ($seen[$LiteralPath] -eq 2 -and $LiteralPath -eq $lateProtection) {
        [IO.File]::SetAttributes($lateProtection, ($originalAttributes -bor [IO.FileAttributes]::ReadOnly))
      }
    }
    try {
      $result = (& $scriptPath -Path $changing -Recurse -IncludeEmptySubtrees -IncludePlaceholderFiles -Delete 6>&1 | Out-String)
      Assert-Directory $lateProtection
      if ([IO.File]::ReadAllText($editedFile) -cne 'new data') { throw 'Deleted or changed an edited placeholder.' }
    } finally {
      if ([IO.Directory]::Exists($lateProtection)) { [IO.File]::SetAttributes($lateProtection, $originalAttributes) }
    }
    if ($LASTEXITCODE -ne 1 -or !$result.Contains('Sharing violation') -or
        !$result.Contains('Directory contents changed') -or !$result.Contains('Child directory retained') -or
        !$result.Contains('Deleted 1 directory(s). Skipped 6 directory(s) (2 failed).')) {
      throw "Incorrect runtime recovery: $result"
    }
    Assert-Directory $independent $false
    Assert-Directory $busy
    foreach ($dir in $before,$after) {
      if ([IO.File]::ReadAllText((Join-Path $dir '.new')) -cne 'keep') { throw 'Changed late file.' }
    }
  }

  if ($env:OS -ne 'Windows_NT') {
    $outside = New-FixtureDirectory 'outside/empty'
    $links = New-FixtureDirectory 'tree [literal]/keep-links'
    $symlink = Join-Path $links 'linked-directory'
    $null = [System.IO.Directory]::CreateSymbolicLink($symlink, (Split-Path -Parent $outside))
    $null = [System.IO.File]::CreateSymbolicLink((Join-Path $links '.gitkeep'), (Join-Path $tree '.gitkeep'))
    $null = Invoke-Cleanup 0 ($options + '-Delete')
    Assert-Directory $outside
    Assert-Directory $links
    Assert-Directory $symlink
    $null = Invoke-Cleanup 1 @('-Path', $symlink, '-Recurse', '-Delete')

    if ((& id -u) -ne '0') {
      $failure = New-FixtureDirectory 'scan-failure'
      $blocked = New-FixtureDirectory 'scan-failure/blocked'
      $safe = New-FixtureDirectory 'scan-failure/eligible'
      try {
        & chmod 000 $blocked
        if ($LASTEXITCODE -ne 0) { throw 'Could not restrict test fixture permissions.' }
        $result = Invoke-Cleanup 1 @('-Path', $failure, '-Recurse', '-Delete')
        if (!$result.Contains("[SKIPPED] Directory: $blocked")) { throw $result }
        Assert-Directory $safe $false
        Assert-Directory $blocked
      } finally {
        & chmod 700 $blocked
      }

      $deleteFailure = New-FixtureDirectory 'delete-failure'
      $mustStay = New-FixtureDirectory 'delete-failure/must-stay'
      try {
        & chmod 500 $deleteFailure
        if ($LASTEXITCODE -ne 0) { throw 'Could not restrict deletion permissions.' }
        $result = Invoke-Cleanup 1 @('-Path', $deleteFailure, '-Delete', '-WhatIf')
        if (!$result.Contains("[SKIPPED] Directory: $mustStay") -or !$result.Contains('Would delete 0')) { throw $result }
        $null = Invoke-Cleanup 1 @('-Path', $deleteFailure, '-Delete')
        Assert-Directory $mustStay
      } finally {
        & chmod 700 $deleteFailure
      }
    }
  }
  Write-Host 'All empty directory regression checks passed.'
} finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
