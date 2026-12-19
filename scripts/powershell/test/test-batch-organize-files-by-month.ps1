$ErrorActionPreference = 'Stop'
$base = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $base 'batch-organize-files-by-month.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$engine = (Get-Process -Id $PID).Path

function Folder($Name) {
  [IO.Directory]::CreateDirectory((Join-Path $root $Name)).FullName
}

function Put($Directory, $Name, $Body = 'abc') {
  $path = Join-Path $Directory $Name
  $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
  [IO.File]::WriteAllText($path, $Body)
  [IO.File]::SetLastWriteTimeUtc($path, [datetime]'2020-01-01T12:00:00Z')
}

function Check($Value, $Message) {
  if (!$Value) { throw $Message }
}

function Expect-Failure([scriptblock]$Action, $Pattern) {
  try { & $Action *> $null } catch {
    if ($_.Exception.Message -notmatch $Pattern) { throw }
    return
  }
  throw "Expected failure: $Pattern"
}

function Tree($Path) {
  $items = foreach ($item in Get-ChildItem -LiteralPath $Path -Recurse -Force | Sort-Object FullName) {
    $hash = if (!$item.PSIsContainer) { (Get-FileHash -LiteralPath $item.FullName).Hash }
    "$($item.FullName.Substring($Path.Length))=$hash"
  }
  $items -join '|'
}

function Preview($Arguments, $Count, [switch]$Apply) {
  $before = Tree $root
  $log = @(& $tool @Arguments -WhatIf 6>&1 3>&1)
  Check (($log -join ' ') -match "Plan: $Count ") "Unexpected preview: $log"
  Check (@($log -match '^Elapsed:').Count -eq 1) 'Expected one elapsed line'
  Check ((Tree $root) -ceq $before) 'Preview modified the tree'
  if ($Apply) {
    $actual = @(& $tool @Arguments 6>&1)
    $status = if ($Arguments.Mode -eq 'Move') { 'MOVED' } else { 'COPIED' }
    $expectedRows = @($log -match '^\[PREVIEW\] ' -replace '^\[PREVIEW\] ', '')
    $actualRows = @($actual -match "^\[(CREATED|$status)\] " -replace '^\[\w+\] ', '')
    Check (@($expectedRows -match ' -> ').Count -eq $Count) 'Unexpected number of preview mappings'
    Check (($expectedRows -join "`n") -ceq ($actualRows -join "`n")) "Different execution rows: $actual"
    Check (!(($actual -join ' ') -match '\[PREVIEW\]|PLAN (Copy|Move) ')) 'Duplicate plan during execution'
  }
}

try {
  $inbox = Folder 'boundary-in'
  $archive = Folder 'boundary-out'
  $old = Folder 'boundary-out/200412_OLD'
  Put $inbox '20041231_old.jpg'
  Put $inbox '01371108_id.jpg'
  Put $inbox '20050101_valid.jpg'
  Preview @{SourcePath=$inbox; DestinationPath=$archive; Mode='Move'} 1 -Apply
  Check ([IO.File]::Exists("$archive/200501/20050101_valid.jpg")) 'Minimum month missing'
  Check ([IO.File]::Exists("$inbox/20041231_old.jpg") -and [IO.File]::Exists("$inbox/01371108_id.jpg")) 'Old file moved'
  Check (!(Tree $old) -and ![IO.Directory]::Exists("$archive/013711")) 'Invalid destination used'

  $src = Folder 'Photos'
  $dst = Folder 'Photos2'
  $null = Folder 'Photos2/202203_TRAVEL'
  $null = Folder 'Photos2/202204_SKY'
  $null = Folder 'Photos2/202304_DIARY'
  foreach ($name in '20220301_FILENAME.jpg','20220510_PHOTO.jpg','README.md',
      'DIR_SKY/20220315_FILENAME.jpg','DIR_SKY/20220512_CLIP.MP4') { Put $src $name $name }
  $original = Tree $src
  $params = @{ SourcePath = $src; DestinationPath = $dst }
  Preview $params 2
  $params.Recurse = $true
  Preview $params 4
  & $tool @params -IncludeText 'filename' 6>$null
  Expect-Failure { & $tool @params } 'Preflight'
  Check (![IO.Directory]::Exists("$dst/202205")) 'Strict retry created a folder'
  $params.OnCollision = 'SkipIdentical'
  Preview $params 2 -Apply
  Preview $params 0
  $stale = '202205/.__month_0123456789abcdef0123456789abcdef.tmp'
  Put $dst $stale 'unfinished'
  $warnings = @(& $tool @params -WhatIf 3>&1 6>$null)
  Check (@($warnings -match 'Inspect stale staging path').Count -eq 1) 'Missing destination stage warning'
  Check ([IO.File]::ReadAllText("$dst/$stale") -eq 'unfinished') 'Removed stale destination stage'
  Check ((Tree $src) -ceq $original) 'Copy modified sources'
  foreach ($item in Get-ChildItem -LiteralPath $src -Recurse -File | Where-Object Name -ne 'README.md') {
    $month = if ($item.Name.StartsWith('202203')) { '202203_TRAVEL' } else { '202205' }
    $copy = Get-Item -LiteralPath "$dst/$month/$($item.Name)"
    Check ($item.LastWriteTimeUtc -eq $copy.LastWriteTimeUtc) 'Modified time lost'
    Check ((Get-FileHash -LiteralPath $item.FullName).Hash -eq (Get-FileHash -LiteralPath $copy.FullName).Hash) 'Hash mismatch'
  }
  Put $dst '202205/20220510_PHOTO.jpg' '20220510_PHOTO.JPG'
  Expect-Failure { & $tool @params -WhatIf } 'Preflight'
  Expect-Failure { & $tool @params -Mode Move } 'SkipIdentical'
  Expect-Failure { & $tool $src "$src/DIR_SKY" } 'nested'
  Expect-Failure { & $tool "$src/DIR_SKY" $src } 'nested'
  Expect-Failure { & $tool "$src/missing" $dst } 'not exist|cannot find'
  Expect-Failure { & $tool $src "$src/." } 'explicit'
  Expect-Failure { & $tool $src $src -Mode Copy } 'explicit'

  $same = Folder 'Diary'
  foreach ($name in '20220101_A.jpg','UNSORTED/20220201_B.jpg','202203_TRAVEL/20220315_C.jpg',
      '202203_TRAVEL/20220501_D.jpg','202305_DIARY/20220401_E.jpg',
      '202305_DIARY/202201_HISTORY/20220301_F.jpg') { Put $same $name }
  $move = @{ SourcePath = $same; DestinationPath = "$same/"; Mode = 'Move' }
  Preview $move 1
  Preview ($move + @{ IncludeUnassigned = $true }) 2
  $move.Recurse = $true
  Preview $move 2
  $move.IncludeUnassigned = $true
  Preview $move 4 -Apply
  foreach ($name in '202201/20220101_A.jpg','202202/20220201_B.jpg','202203_TRAVEL/20220315_C.jpg',
      '202203_TRAVEL/20220501_D.jpg','202204/20220401_E.jpg','202203_TRAVEL/20220301_F.jpg') {
    Check ([IO.File]::ReadAllText("$same/$name") -ceq 'abc') "Wrong move: $name"
  }
  Check ((Tree "$same/202305_DIARY/202201_HISTORY") -eq '') 'Expected empty nested directory'
  Preview $move 0
  if ([IO.Path]::DirectorySeparatorChar -eq '/') {
    $topic = "202112_TRAVEL" + [char]10 + 'SKY'
    $null = Folder "Diary/$topic"
    Put $same '202203_TRAVEL/20211201_X.jpg'
    & $tool @move 6>$null
    Check ([IO.File]::Exists("$same/$topic/20211201_X.jpg")) 'Missed multiline topic'
    Check (![IO.Directory]::Exists("$same/202112")) 'Created a duplicate month'
  }

  $inbox = Folder 'in'
  $archive = Folder 'out'
  $literal = "20240229_[$([char]0x65E5)] o'hara.JPG"
  Put $inbox $literal
  Put $inbox '20230101_CRE_note.md'
  Put $inbox '20230101_CREATIVE.md'
  Put $inbox '20230301_CRE.md'
  Put $inbox 'node_modules/20240101_file.MP4'
  Put $inbox 'Cache/20240102_file.MP4'
  Put $inbox 'icon.ico'
  $selection = @{ SourcePath = $inbox; DestinationPath = $archive; Recurse = $true; ExcludeNames = 'CACHE' }
  Preview ($selection + @{ FileType = 'Image','Video' }) 1
  Preview ($selection + @{ FileType = 'Image,Video'; NoDefaultExclusions = $true }) 2
  Preview ($selection + @{ IncludeText = 'cre','other'; ExcludeText = '_CRE_' }) 2
  Preview ($selection + @{ ExcludeText = '_CRE' }) 1
  Expect-Failure { & $tool $inbox $archive -ExcludeNames 'in' } 'Excluded directory'
  & $tool @selection -FileType Image 6>$null
  Check ([IO.File]::Exists("$archive/202402/$literal")) 'Literal name not copied'

  $a = Folder 'conflict'
  $b = Folder 'target'
  Put $a 'x/20220101_a'
  Put $a 'y/20220101_a'
  Put $a '20220201-b'
  Put $a '20220301.c'
  Put $a '20220401'
  $null = Folder 'target/202202_a'
  $null = Folder 'target/202202_b'
  $null = Folder 'target/202203_private'
  $before = Tree $root
  $arguments = @('-NoProfile','-File',$tool,'-SourcePath',$a,'-DestinationPath',$b,'-Recurse',
    '-ExcludeNames','202203_private','-OnCollision','SkipIdentical','-WhatIf')
  # Windows PowerShell 5.1 can promote expected native stderr to a terminating error.
  $previousErrorAction = $ErrorActionPreference
  try {
    $ErrorActionPreference = 'Continue'
    $output = & $engine @arguments 2>$null
    $previewExitCode = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $previousErrorAction
  }
  $log = $output -join ' '
  Check ($previewExitCode -ne 0) 'Conflict preview succeeded'
  foreach ($pattern in 'Duplicate target','Ambiguous month','20220201-b','Blocked month','20220301.c','[PREVIEW]','1 new directory(s)','Elapsed:') {
    Check ($log.Contains($pattern)) "Missing conflict report: $log"
  }
  Expect-Failure { & $tool $a $b -Recurse } 'Preflight'
  Check ((Tree $root) -ceq $before) 'Conflict mutated the tree'
  & $tool $a $b -IncludeText '202204' -Mode Move 6>$null
  Check ([IO.File]::Exists("$b/202204/20220401")) 'Unused ambiguity blocked move'

  $confirmSrc = Folder 'confirm'
  $confirmDst = Folder 'approved'
  Put $confirmSrc '20200101_A'
  Put $confirmSrc '20200101_B'
  $arguments = @('-NoProfile','-File',$tool,'-SourcePath',$confirmSrc,'-DestinationPath',$confirmDst,'-Confirm')
  # Use one response per child process so redirected input need not span multiple prompts.
  $previousErrorAction = $ErrorActionPreference
  try {
    $ErrorActionPreference = 'Continue'
    $declined = @('l' | & $engine @arguments 2>&1)
    $declineExitCode = $LASTEXITCODE
    Check ($declineExitCode -eq 0) "Declined run exited with status ${declineExitCode}: $($declined -join ' ')"
    Check (!(Tree $confirmDst)) 'Declined copies created directories'

    $accepted = @('y' | & $engine @arguments -IncludeText '20200101_B' 2>&1)
    $acceptExitCode = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $previousErrorAction
  }
  Check ($acceptExitCode -eq 0) "Accepted run exited with status ${acceptExitCode}: $($accepted -join ' ')"
  $copied = @(Get-ChildItem -LiteralPath $confirmDst -Recurse -Force -File | ForEach-Object FullName)
  $expectedCopy = [IO.Path]::Combine($confirmDst, '202001', '20200101_B')
  Check ($copied.Count -eq 1 -and $copied[0] -ceq $expectedCopy) "Expected only '$expectedCopy', found [$($copied -join ', ')]. Child output: $($accepted -join ' ')"

  # A competing writer can occupy a target after the initial scan.
  $race = Folder 'race'
  $raceDst = Folder 'published'
  Put $race '20201231_A'
  Put $race '20201231_B'
  Put $raceDst '202012/20201231_B' 'other'
  & {
    # Exercise the actual no-replace primitive independently of preflight.
    . (Join-Path $base 'lib/month-transfer.ps1')
    . (Join-Path $base 'lib/rename-helpers.ps1')
    Move-MonthFile "$race/20201231_A" "$raceDst/202012/20201231_A"
    Expect-Failure { Move-MonthFile "$race/20201231_B" "$raceDst/202012/20201231_B" } '.'
  }
  Check ([IO.File]::ReadAllText("$raceDst/202012/20201231_B") -eq 'other') 'Overwrote a competing file'
  Check ([IO.File]::Exists("$race/20201231_B")) 'Failed move lost its source'
  Expect-Failure { & $tool $race $raceDst -Mode Move } 'Preflight'
  Check ([IO.File]::Exists("$raceDst/202012/20201231_A")) 'Lost completed move'

  . (Join-Path $base 'lib/month-planning.ps1')
  . (Join-Path $base 'lib/month-transfer.ps1')
  . (Join-Path $base 'lib/rename-helpers.ps1')
  . (Join-Path $base 'lib/directory-index.ps1')
  $day = [datetime]'2024-03-01'
  foreach ($name in '20230229_bad','20240431.jpg','photo_20220301','2022-03-01','20220301123','20220301topic') {
    Check (!(Get-FilenameMonth $name $day 3>$null)) "Invalid prefix accepted: $name"
  }
  foreach ($name in '202213','202200_A','202203_','202203-TRAVEL','20220301') {
    Check (!(Get-DirectoryMonth $name)) "Invalid month accepted: $name"
  }
  foreach ($name in '20050101','20240229_123456_MET.jpg','20240301') {
    Check (@(Get-FilenameMonth $name $day 3>&1).Count -eq 1) "Unexpected warning: $name"
  }
  Check (!(Get-DirectoryMonth '200412_OLD' 3>$null)) 'Invalid owner month accepted'
  Check ((Get-DirectoryMonth '200501_NEW') -eq '200501') 'Minimum owner month rejected'
  $invalid = @(Get-FilenameMonth '20041231' $day 3>&1)
  Check ($invalid.Count -eq 1 -and "$invalid" -match 'Invalid date.*2005-01-01') 'Expected only a minimum date warning'
  Check (@(Get-FilenameMonth '20240302' $day 3>&1).Count -eq 2) 'Future date must warn but stay eligible'
  Assert-MonthPathLength ('a' * 247) $true
  Expect-Failure { Assert-MonthPathLength ('a' * 248) $true } 'too long'
  Expect-Failure { Assert-MonthPathLength ('a' * 215 + '/.__month_' + 'a' * 32 + '.tmp') $false } 'too long'
  $file = Get-Item -LiteralPath "$confirmSrc/20200101_A"
  $dir = Get-Item -LiteralPath $confirmDst
  & {
    function Get-MonthVolume($Item) { if ($Item.PSIsContainer) { '2' } else { '1' } }
    Expect-Failure { Assert-MonthVolume $file $dir } 'Cross-volume'
    function Get-MonthVolume($Item) { return $null }
    Expect-Failure { Assert-MonthVolume $file $dir } 'Unknown volume'
  }

  $snapshot = Get-MonthSnapshot $file
  $entry = @{ Snapshot = $snapshot; Stage = "$confirmDst/temp"; Target = "$confirmDst/final" }
  if ([IO.Path]::DirectorySeparatorChar -eq '\') {
    $stage = Join-Path $confirmDst 'identity.tmp'
    $stream = [IO.File]::Open($stage, 'CreateNew', 'Write', 'None')
    try {
      $openId = [GeeScripts.MonthFiles]::OpenFileIdentity($stream.SafeFileHandle)
      $stream.WriteByte(1)
    } finally {
      $stream.Dispose()
    }
    Check ($openId -eq (Get-MonthIdentity (Get-Item -LiteralPath $stage))) 'Open staging handle returned the wrong file identity'
    [IO.File]::Delete($stage)
  }
  $hashes = @{}
  & {
    function Get-FileHash($InputStream, $LiteralPath, $Algorithm, $ErrorAction) {
      if ($LiteralPath -or $InputStream -isnot [IO.FileStream]) {
        throw 'Hashing must bypass provider path lookup under confirmation.'
      }
      Microsoft.PowerShell.Utility\Get-FileHash -InputStream $InputStream -Algorithm $Algorithm -ErrorAction $ErrorAction
    }
    $expected = (Microsoft.PowerShell.Utility\Get-FileHash -LiteralPath $snapshot.Path -Algorithm SHA256).Hash
    Check ((Get-MonthHash $snapshot $null) -eq $expected) 'Stream hash did not match SHA-256'
  }
  $null = Get-MonthHash $snapshot $hashes
  & {
    function Get-FileHash { throw 'Unexpected rehash' }
    $null = Get-MonthHash $snapshot $hashes
  }
  & {
    function Set-MonthCopyTimes { throw 'Injected timestamp failure' }
    Expect-Failure { Copy-MonthFile $entry $hashes } 'timestamp failure'
    Check (![IO.File]::Exists($entry.Stage)) 'Stage leaked'
  }
  & {
    function Set-MonthCopyTimes($Snapshot, $Path) {
      [IO.File]::WriteAllText($Path, 'bad')
      [IO.File]::SetLastWriteTimeUtc($Path, $Snapshot.Modified)
    }
    Expect-Failure { Copy-MonthFile $entry $hashes } 'verification failed'
    Check (![IO.File]::Exists($entry.Target) -and ![IO.File]::Exists($entry.Stage)) 'Published corrupt copy or leaked stage'
  }
  & {
    function Get-FileHash { [pscustomobject]@{ Hash = 'wrong' } }
    Expect-Failure { Copy-MonthFile $entry $hashes } 'verification failed'
  }
  & {
    function Move-MonthFile { throw 'Injected publish failure' }
    Expect-Failure { Copy-MonthFile $entry $hashes } 'publish failure'
    Check (![IO.File]::Exists($entry.Stage)) 'Publish failure leaked stage'
  }
  & {
    function Move-MonthFile($Source, $Target) {
      [IO.File]::Move($Source, "$Source.saved")
      [IO.File]::WriteAllText($Source, 'unrelated')
      throw 'Injected path replacement'
    }
    Expect-Failure { Copy-MonthFile $entry $hashes } 'path replacement'
  }
  Expect-Failure { Copy-MonthFile $entry $hashes } 'exists'
  Check ([IO.File]::ReadAllText($entry.Stage) -eq 'unrelated') 'Removed unrelated stage'
  [IO.File]::AppendAllText($snapshot.Path, 'changed')
  Expect-Failure { Get-MonthHash $snapshot $hashes } 'changed'
  Write-Host 'Monthly organizer regressions passed.'
} finally {
  [IO.Directory]::Delete($root, $true)
}
