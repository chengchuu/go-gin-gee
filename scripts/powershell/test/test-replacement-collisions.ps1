# Isolated collision plans for batch-replace-name-text.ps1.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'rename-test-helpers.ps1')
$base = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $base 'batch-replace-name-text.ps1'
$manifest = Join-Path $base 'directory-manifest.ps1'
$fixture = [IO.Directory]::CreateDirectory((Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())))

function New-Case($Name, $Files) {
  $folder = [IO.Directory]::CreateDirectory((Join-Path $fixture.FullName $Name)).FullName
  foreach ($file in $Files.GetEnumerator()) {
    [IO.File]::WriteAllText((Join-Path $folder $file.Key), $file.Value)
  }
  return $folder
}

function Assert-Files($Path, $Expected) {
  $names = @(Get-ChildItem -LiteralPath $Path -Force -File | ForEach-Object Name)
  if ($names.Count -ne $Expected.Count) { throw "Unexpected file count in '$Path': $names" }
  foreach ($file in $Expected.GetEnumerator()) {
    if ([Array]::IndexOf($names, $file.Key) -lt 0 -or
        ![IO.File]::ReadAllText((Join-Path $Path $file.Key)).Equals($file.Value)) {
      throw "Missing or changed file '$($file.Key)' in '$Path': $names"
    }
  }
}

try {
  $title = "$([char]0x94B1)$([char]0x7A0B)_$([char]0x5065)$([char]0x5EB7)$([char]0x627F)$([char]0x8BFA)$([char]0x4E66)"
  $inputs = @{
    "$title.docx"=('x' * 153689); "_$title.docx"=('y' * 145752)
    'A_B.jpg'='same'; 'A__B.jpg'='same'; 'A___B.jpg'='same'
    'Report__.JPG'='largest'; '_Report.JPG'='aa'; '__Report.JPG'='aa'; 'Report_.JPG'='bb'
    'Report_ALT_01.JPG'='reserved'; 'Report_ALT_02_DUP_01.JPG'='orphan'
    '_Report_ALT_03.JPG'='planned'; 'Skip__.txt'='skip'
  }
  $folder = New-Case $title $inputs
  $expected = @{
    "$title.docx"=$inputs["$title.docx"]; "${title}_ALT_01.docx"=$inputs["_$title.docx"]
    'A_B.jpg'='same'; 'A_B_DUP_01.jpg'='same'; 'A_B_DUP_02.jpg'='same'
    'Report.JPG'='largest'; 'Report_ALT_01.JPG'='reserved'; 'Report_ALT_02.JPG'='bb'
    'Report_ALT_02_DUP_01.JPG'='orphan'; 'Report_ALT_03.JPG'='planned'
    'Report_ALT_04.JPG'='aa'; 'Report_ALT_04_DUP_01.JPG'='aa'; 'Skip__.txt'='skip'
  }
  $options = @{ Path=$folder; FormatName=$true; ExcludeExtension=$true; ExcludeText='Skip' }
  Assert-ExclusionError { & $tool @options -WhatIf } '*Rename collision*'
  $options.OnCollision = 'SuffixBySize'
  $baseline = Join-Path $fixture.FullName 'baseline.json'
  & $manifest -Path $folder -Mode Create -ManifestPath $baseline
  if ($LASTEXITCODE) { throw 'Baseline creation failed.' }
  $preview = @(& $tool @options -WhatIf 6>&1 | ForEach-Object { "$_" })
  Assert-Files $folder $inputs
  foreach ($change in @(" _$title.docx -> ${title}_ALT_01.docx", ' A__B.jpg -> A_B_DUP_01.jpg',
      ' A___B.jpg -> A_B_DUP_02.jpg', ' _Report.JPG -> Report_ALT_04.JPG')) {
    if ($preview -cnotcontains "[PREVIEW]$change") { throw "Missing preview '$change': $preview" }
  }
  & $tool @options
  Assert-Files $folder $expected
  foreach ($file in $expected.GetEnumerator()) {
    if ((Get-Item -LiteralPath (Join-Path $folder $file.Key)).Length -ne [Text.Encoding]::UTF8.GetByteCount($file.Value)) {
      throw "Unexpected file size for '$($file.Key)'."
    }
  }
  & $manifest -Path $folder -Mode Verify -ManifestPath $baseline -Strict
  if ($LASTEXITCODE) { throw 'Strict verification failed.' }
  $again = (& $tool @options 6>&1) -join ' '
  if ($again -notlike '*No file names need changes.*') { throw "Not idempotent: $again" }
  [IO.File]::WriteAllText((Join-Path $folder '___Report.JPG'), 'aa')
  & $tool @options
  $expected['Report_ALT_04_DUP_02.JPG'] = 'aa'
  Assert-Files $folder $expected

  # Changing the extension with a rule must also change the suffix destination.
  $literal = New-Case 'literal' @{'x-one.txt'='abc'; 'x-two.txt'='def'; 'x-three.txt'='def'}
  & $tool -Path $literal -OnCollision SuffixBySize -Replace '-one=' -Replace '-two=' -Replace '-three=' -Replace 'txt=Md'
  Assert-Files $literal @{'x.Md'='abc'; 'x_ALT_01.Md'='def'; 'x_ALT_01_DUP_01.Md'='def'}
  & $tool -Path $literal -OnCollision SuffixBySize -Replace '_=-'
  Assert-Files $literal @{'x.Md'='abc'; 'x_ALT_01.Md'='def'; 'x_ALT_01_DUP_01.Md'='def'}

  $case = New-Case 'case' @{'Report.Doc'='first'; '_report.dOC'='second'; 'REPORT_alt_01.doc'='reserved'}
  & $tool -Path $case -OnCollision SuffixBySize -FormatName
  Assert-Files $case @{'Report.Doc'='first'; 'report_ALT_02.dOC'='second'; 'REPORT_alt_01.doc'='reserved'}

  $blockedFiles = @{'_README.md'='file'; 'README.md'='protected'; '_other'='untouched'}
  $filtered = New-Case 'filtered' $blockedFiles
  Assert-ExclusionError { & $tool -Path $filtered -FormatName -OnCollision SuffixBySize } '*ineligible occupant*'
  Assert-Files $filtered $blockedFiles
  & $tool -Path $filtered -FormatName -OnCollision SuffixBySize -SkipCommonFiles:$false
  Assert-Files $filtered @{'README_ALT_01.md'='file'; 'README.md'='protected'; 'other'='untouched'}

  $mixed = New-Case 'mixed' @{}
  $null = New-Case 'mixed/__dir-one' @{'B C.jpg'='larger'; 'B-C.jpg'='a'; 'B_C.txt'='untouched'}
  $null = New-Case 'mixed/Protected' @{'B C.jpg'='excluded'}
  & $tool -Path $mixed -TargetType All -FileType Image -Recurse -ExcludeNames Protected -Replace ' =_' -Replace '-=_' -FormatName -OnCollision SuffixBySize
  Assert-Files (Join-Path $mixed 'dir_one') @{'B_C.jpg'='larger'; 'B_C_ALT_01.jpg'='a'; 'B_C.txt'='untouched'}
  Assert-Files (Join-Path $mixed 'Protected') @{'B C.jpg'='excluded'}

  $confirm = New-Case 'confirm' @{'X.txt'='base'; '1X.txt'='aaaaa'; '2X.txt'='bbb'}
  Assert-RenameConfirmation -Arguments @($tool,'-Path',$confirm,'-Replace','1=','-Replace','2=','-OnCollision','SuffixBySize') -Directory $confirm -ExpectedNames @('X.txt','1X.txt','X_ALT_02.txt')

  & {
    function Get-FileHash { throw 'Simulated hash failure' }
    $unique = New-Case 'unique' @{'_x'='1234'; 'x'='123'; '_xx'='123'}
    & $tool -Path $unique -FormatName -OnCollision SuffixBySize
    Assert-Files $unique @{'x_ALT_01'='1234'; 'x'='123'; 'xx'='123'}
    $equal = @{'_x'='111'; 'x'='222'; '_other'='third'}
    $blocked = New-Case 'hash' $equal
    Assert-ExclusionError { & $tool -Path $blocked -FormatName -OnCollision SuffixBySize } '*Simulated hash failure*'
    Assert-Files $blocked $equal
  }

  foreach ($kind in 'DirectoryDirectory','DirectoryFile','FileDirectory') {
    $path = New-Case $kind @{'__other.txt'='unchanged'}
    foreach ($name in '_target','target') {
      $entry = Join-Path $path $name
      $directory = if ($name -eq '_target') { $kind.StartsWith('Directory') } else { $kind.EndsWith('Directory') }
      if ($directory) { $null = [IO.Directory]::CreateDirectory($entry) } else { [IO.File]::WriteAllText($entry,'file') }
    }
    foreach ($preview in $true,$false) {
      Assert-ExclusionError { & $tool -Path $path -TargetType All -FormatName -OnCollision SuffixBySize -WhatIf:$preview } '*collision*'
      foreach ($name in '_target','target','__other.txt') {
        if (!(Test-Path -LiteralPath (Join-Path $path $name))) { throw "Changed '$name' despite $kind collision." }
      }
    }
  }
  $planned = New-Case 'planned' @{'A__B'='file'; '_other'='untouched'}
  $null = [IO.Directory]::CreateDirectory((Join-Path $planned 'A___B'))
  Assert-ExclusionError { & $tool -Path $planned -TargetType All -FormatName -OnCollision SuffixBySize } '*regular file collisions*'
  Assert-Files $planned @{'A__B'='file'; '_other'='untouched'}
  Write-Host 'Replacement collision regressions passed.'
} finally { $fixture.Delete($true) }
