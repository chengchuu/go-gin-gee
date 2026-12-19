$ErrorActionPreference = 'Stop'
$scripts = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $scripts 'batch-correct-file-extensions.ps1'
$manifestTool = Join-Path $scripts 'directory-manifest.ps1'
. (Join-Path $scripts 'lib/file-extension-detection.ps1')

# Small real images, embedded so the test needs no encoders or downloads.
$png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC'
$jpeg = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAAAP/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AP//Z'
$webp = 'UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA'
$wave = 'UklGRiYAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YQIAAACAgA=='
$fixture = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())))

function New-TestFile([string]$Directory, [string]$Name, [string]$Base64) {
  [IO.File]::WriteAllBytes((Join-Path $Directory $Name), [Convert]::FromBase64String($Base64))
}

function Assert-Fails([scriptblock]$Call, [string]$Message) {
  try { $null = & $Call } catch {
    if ($_.Exception.Message -notlike "*$Message*") { throw }
    return
  }
  throw "Expected failure containing '$Message'."
}

function Get-Fingerprint([string]$Directory, [string]$Name) {
  $path = Join-Path $Directory $Name
  $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
  "$hash $((Get-Item -LiteralPath $path -Force).Length)"
}

function Assert-SameLines([string[]]$Actual, [string[]]$Expected) {
  if (![StringComparer]::Ordinal.Equals(($Actual -join "`n"), ($Expected -join "`n"))) {
    throw "Expected: $($Expected -join '; '); actual: $($Actual -join '; ')"
  }
}

try {
  $root = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName "Album-$([char]0x00E9)")).FullName
  $exifTool = Get-Command exiftool -CommandType Application -ErrorAction SilentlyContinue
  $originalPath = $env:PATH
  try {
    $env:PATH = $fixture.FullName
    Assert-Fails { & $tool -Path $root -WhatIf } 'ExifTool is not on PATH'
  } finally { $env:PATH = $originalPath }

  # Exercise the diagnostic boundary without depending on native error wording.
  & {
    $file = Join-Path $root 'input.png'
    $jsonPath = ConvertTo-Json $file -Compress
    $json = '[{"SourceFile":' + $jsonPath + ',"File:FileType":"PNG","File:MIMEType":"image/png"}]'
    $mock = [pscustomobject]@{ ExitCode=0; ErrorText=''; Json=$json }
    function Invoke-ExifToolRead { $mock }
    $records = Read-ExifToolFormats 'mock' @($file)
    if ($records[$file].'File:FileType' -cne 'PNG') { throw 'Valid format record rejected.' }
    $mock.Json = $json.Replace('}]', ',"ExifTool:Copy1:Warning":"unexpected"}]')
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'unexpected'
    $mock.Json = $json.Replace('}]', ',"File:FileType":"JPEG"}]')
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'duplicate JSON field'
    $mock.Json = '[]'
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'no result'
    $mock.Json = $json.Replace('input.png', 'extra.png')
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'unexpected or duplicate result'
    $mock.Json = '[{}]'
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'expected an absolute SourceFile'
    $mock.Json = $json
    $mock.ErrorText = 'unexpected stderr'
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'unexpected stderr'
    $mock.ErrorText = ''
    $mock.ExitCode = 1
    Assert-Fails { Read-ExifToolFormats 'mock' @($file) } 'exit 1'
  }
  if (!$exifTool) {
    Write-Host 'PASS: missing dependency and format protocol; SKIP: real image tests (ExifTool not on PATH).'
    return
  }

  $unicode = "Caf$([char]0x00E9) [1]"
  $nested = [IO.Directory]::CreateDirectory((Join-Path $root 'Nested.jpeg')).FullName
  $excluded = [IO.Directory]::CreateDirectory((Join-Path $root 'Protected')).FullName
  $defaultExcluded = [IO.Directory]::CreateDirectory((Join-Path $root 'node_modules')).FullName
  New-TestFile $root "$unicode.jpeg" $png
  New-TestFile $root 'JPEG.png' $jpeg
  New-TestFile $root 'Web.jpg' $webp
  New-TestFile $root 'Alias.jpeg' $jpeg
  New-TestFile $root 'Alias.jpe' $jpeg
  New-TestFile $root 'Case.JPG' $jpeg
  New-TestFile $root 'Case.PNG' $png
  $oddExtension = "NonAlias.jp$([char]0x00AD)g"
  New-TestFile $root $oddExtension $jpeg
  New-TestFile $root 'typeless' $png
  New-TestFile $root 'Unknown.jpg' 'dGV4dA=='
  New-TestFile $root 'Empty.jpg' ''
  New-TestFile $root 'Ambiguous.jpg' $wave
  New-TestFile $root 'original-filter.txt' $png
  New-TestFile $root 'icon.ico' $png
  New-TestFile $nested 'child.jpeg' $png
  New-TestFile $excluded 'custom.jpeg' $png
  New-TestFile $defaultExcluded 'default.jpeg' $png
  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    New-TestFile $root '.hidden.jpeg' $png
    $null = New-Item -ItemType SymbolicLink -Path (Join-Path $root 'symlink.jpeg') -Target (Join-Path $root 'Case.PNG')
  }

  $baseline = Join-Path $fixture.FullName 'original.manifest.json'
  $null = & $manifestTool -Path $root -Mode Create -ManifestPath $baseline
  if ($LASTEXITCODE -ne 0) { throw 'Manifest creation failed.' }
  $originalBaseline = Get-Fingerprint $fixture.FullName 'original.manifest.json'
  $null = & $manifestTool -Path $root -Mode Verify -ManifestPath $baseline -Strict
  if ($LASTEXITCODE -ne 0) { throw 'Initial strict manifest verification failed.' }

  $expected = [ordered]@{ "$unicode.jpeg" = "$unicode.png"; 'JPEG.png' = 'JPEG.jpg'; 'Web.jpg' = 'Web.webp' }
  $before = @{}
  foreach ($name in $expected.Keys) { $before[$name] = Get-Fingerprint $root $name }
  $names = @(Get-ChildItem -LiteralPath $root -Force -Name | Sort-Object)
  $preview = @(& $tool -Path $root -FileType Image -WhatIf *>&1 | ForEach-Object { "$_" })
  $previewChanges = @($preview -clike '[[]PREVIEW[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object)
  $expectedChanges = @($expected.GetEnumerator() | ForEach-Object { "$($_.Key) -> $($_.Value)" } | Sort-Object)
  Assert-SameLines $previewChanges $expectedChanges
  if (@($preview -clike 'Elapsed: *').Count -ne 1) { throw 'Expected one preview elapsed-time line.' }
  Assert-SameLines @(Get-ChildItem -LiteralPath $root -Force -Name | Sort-Object) $names
  if (($preview -join ' ') -notlike '*Ambiguous.jpg*unknown, unsupported, or ambiguous*') { throw 'Missing ambiguous-format warning.' }
  if (($preview -join ' ') -notlike '*Unknown.jpg*unknown, unsupported, or ambiguous*') { throw 'Missing unknown-format warning.' }
  foreach ($name in $expected.Keys) {
    if ((Get-Fingerprint $root $name) -cne $before[$name]) { throw "Preview modified '$name'." }
  }
  $apply = @(& $tool -Path $root -FileType Image *>&1 | ForEach-Object { "$_" })
  $appliedChanges = @($apply -clike '[[]RENAMED[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object)
  Assert-SameLines $appliedChanges $previewChanges
  if (@($apply -clike 'Elapsed: *').Count -ne 1) { throw 'Expected one apply elapsed-time line.' }
  foreach ($name in $expected.Keys) {
    if ([IO.File]::Exists((Join-Path $root $name)) -or (Get-Fingerprint $root $expected[$name]) -cne $before[$name]) {
      throw "Rename did not preserve the SHA-256 and size of '$name'."
    }
  }
  $null = & $tool -Path $root -Recurse -ExcludeNames Protected -WarningAction SilentlyContinue
  $again = @(& $tool -Path $root -Recurse -ExcludeNames Protected -WarningAction SilentlyContinue *>&1)
  if (($again -join ' ') -notlike '*No file extensions need changes.*') { throw 'Repeated run was not a no-op.' }
  $currentFiles = @(Get-ChildItem -LiteralPath $root -Force -File -Name)
  foreach ($name in 'Alias.jpeg','Alias.jpe','Case.JPG','Case.PNG','typeless','Unknown.jpg','Empty.jpg','Ambiguous.jpg','icon.ico','original-filter.png','NonAlias.jpg') {
    if ([Array]::IndexOf($currentFiles, $name) -lt 0) {
      throw "Expected '$name' with exact spelling."
    }
  }
  if (![IO.File]::Exists((Join-Path $nested 'child.png')) -or
      ![IO.File]::Exists((Join-Path $excluded 'custom.jpeg')) -or
      ![IO.File]::Exists((Join-Path $defaultExcluded 'default.jpeg'))) { throw 'Recursive or excluded directory scope was incorrect.' }
  if ([IO.Path]::DirectorySeparatorChar -eq '/' -and
      (![IO.File]::Exists((Join-Path $root '.hidden.jpeg')) -or ![IO.File]::Exists((Join-Path $root 'symlink.jpeg')))) {
    throw 'Hidden file or symlink was renamed.'
  }
  $optOut = @(& $tool -Path $root -Recurse -NoDefaultExclusions -SkipCommonFiles:$false -ExcludeNames Protected -WhatIf *>&1) -join ' '
  if ($optOut -notlike '*icon.ico -> icon.png*' -or $optOut -notlike '*default.jpeg*default.png*' -or $optOut -like '*custom.jpeg ->*') {
    throw 'Exclusion opt-outs did not preserve the explicit exclusion.'
  }
  $null = & $manifestTool -Path $root -Mode Verify -ManifestPath $baseline -Strict
  if ($LASTEXITCODE -ne 0 -or (Get-Fingerprint $fixture.FullName 'original.manifest.json') -cne $originalBaseline) {
    throw 'Strict verification did not preserve the original baseline and content inventory.'
  }

  $collision = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Collisions')).FullName
  $collisionExpected = [ordered]@{ 'PHOTO.jpe'='PHOTO_4.png'; 'PHOTO.jpeg'='PHOTO_5.png'; 'PHOTO_3.jpg'='PHOTO_3.png'; 'Other.jpeg'='Other.png' }
  foreach ($name in $collisionExpected.Keys) { New-TestFile $collision $name $png }
  # Different embedded text makes the colliding image copies distinguishable.
  New-TestFile $collision 'PHOTO.jpe' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAACnRFWHROYW1lAGZpcnN0+w4HNAAAAAxJREFUeJxj+M/AAAADAQEAyf6S7wAAAABJRU5ErkJggg=='
  New-TestFile $collision 'PHOTO.jpeg' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAAC3RFWHROYW1lAHNlY29uZGLNXmIAAAAMSURBVHicY/jPwAAAAwEBAMn+ku8AAAAASUVORK5CYII='
  New-TestFile $collision 'photo.PNG' $png
  New-TestFile $collision 'PHOTO_2.PNG' $png
  $before = @{}
  foreach ($name in (Get-ChildItem -LiteralPath $collision -Name)) { $before[$name] = Get-Fingerprint $collision $name }
  Assert-Fails { & $tool -Path $collision } 'Rename collision detected'
  Assert-SameLines @(Get-ChildItem -LiteralPath $collision -Name | Sort-Object) @($before.Keys | Sort-Object)
  $preview = @(& $tool -Path $collision -OnCollision SuffixByNumber -WhatIf *>&1 | ForEach-Object { "$_" })
  $apply = @(& $tool -Path $collision -OnCollision SuffixByNumber *>&1 | ForEach-Object { "$_" })
  $changes = @($collisionExpected.GetEnumerator() | ForEach-Object { "$($_.Key) -> $($_.Value)" } | Sort-Object)
  Assert-SameLines @($preview -clike '[[]PREVIEW[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object) $changes
  Assert-SameLines @($apply -clike '[[]RENAMED[]]*' | ForEach-Object { $_.Substring(10) } | Sort-Object) $changes
  foreach ($name in $before.Keys) {
    $final = if ($collisionExpected.Contains($name)) { $collisionExpected[$name] } else { $name }
    if ((Get-Fingerprint $collision $final) -cne $before[$name]) { throw "Collision handling lost or modified '$name'." }
  }
  if (@(Get-ChildItem -LiteralPath $collision -Name).Count -ne $before.Count) { throw 'Collision handling changed the copy count.' }
  $again = @(& $tool -Path $collision -OnCollision SuffixByNumber *>&1) -join ' '
  if ($again -notlike '*No file extensions need changes.*') { throw 'Collision rerun was not a no-op.' }

  # A JPEG header followed by a truncated APP1 segment is identifiable but
  # produces an actual ExifTool diagnostic. One bad read invalidates the plan.
  $diagnostic = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName 'Diagnostics')).FullName
  New-TestFile $diagnostic 'ready.jpeg' $png
  [IO.File]::WriteAllBytes((Join-Path $diagnostic 'bad.png'), [byte[]](0xFF,0xD8,0xFF,0xE1,0,250,0x45,0x78,0x69,0x66,0,0,0,0,0))
  $badBefore = Get-Fingerprint $diagnostic 'bad.png'
  $readyBefore = Get-Fingerprint $diagnostic 'ready.jpeg'
  Assert-Fails { & $tool -Path $diagnostic } 'ExifTool format read failed'
  Assert-SameLines @(Get-ChildItem -LiteralPath $diagnostic -Force -Name | Sort-Object) @('bad.png','ready.jpeg')
  if ((Get-Fingerprint $diagnostic 'bad.png') -cne $badBefore -or (Get-Fingerprint $diagnostic 'ready.jpeg') -cne $readyBefore) {
    throw 'Unexpected diagnostics modified a source file.'
  }
  Write-Host 'PASS: batch extension correction with real JPEG, PNG, WebP, and RIFF/WAVE fixtures.'
} finally {
  Remove-Item -LiteralPath $fixture.FullName -Recurse -Force
}
