$ErrorActionPreference = 'Stop'
$base = Split-Path -Parent $PSScriptRoot
$tool = Join-Path $base 'batch-prefix-directory-dates.ps1'
. (Join-Path $base 'lib/directory-date-names.ps1')
. (Join-Path $PSScriptRoot 'rename-test-helpers.ps1')
$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$engine = (Get-Process -Id $PID).Path

function Folder($Name) {
  [IO.Directory]::CreateDirectory((Join-Path $root $Name)).FullName
}

function Check($Value, $Message) {
  if (!$Value) { throw $Message }
}

function Get-DirectoryDateName($Name, $Separator, $Path) {
  $proposal = Get-DirectoryDateProposal $Name $Separator $Path
  if (!$proposal) { return $Name }
  Assert-DirectoryDateProposal $proposal $Separator $Path
  return $proposal.Name
}

function Snapshot($Path) {
  $entries = foreach ($item in Get-ChildItem -LiteralPath $Path -Recurse -Force | Sort-Object FullName) {
    $item.FullName
    if (!$item.PSIsContainer) { (Get-FileHash -LiteralPath $item.FullName).Hash }
  }
  $entries -join '|'
}

$cases = @{
  'TRAVEL_202305'='202305_TRAVEL'; 'TRAVEL 202305'='202305_TRAVEL'; 'TRAVEL-202305'='202305_TRAVEL'
  'TRAVEL20230515'='20230515_TRAVEL'; 'CASE20201231'='20201231_CASE'
  'PHOTO_20230515_123456'='20230515_123456_PHOTO'; 'TRAVEL_202305_202305'='202305_TRAVEL'
  'TRAVEL_20230507_20230501'='20230501_TRAVEL_20230507'
  '20230507_TRAVEL_20230501'='20230501_TRAVEL_20230507'
  'TRAVEL_202304_20230515'='20230515_TRAVEL_202304'
  'TRAVEL_20230515_20230515_123456'='20230515_123456_TRAVEL_20230515'
  'TRAVEL_20230515_202306'='20230515_202306_TRAVEL'
  'TRAVEL_20230515_120000_20230515_110000'='20230515_110000_TRAVEL_20230515_120000'
  'TRAVEL_202305_202304'='202304_TRAVEL_202305'
  'HISTORY_20041231_20050101'='20050101_HISTORY_20041231'
  'ARCHIVE_200501'='200501_ARCHIVE'; 'LEAP_20080229'='20080229_LEAP'
  'A_230512'='230512_A'; 'A.v2_202305'='202305_A.v2'
}
foreach ($key in $cases.Keys) {
  $result = Get-DirectoryDateName $key '_' $key 3>$null
  Check ($result -ceq $cases[$key]) "Unexpected result for $key -> $result"
  Check ((Get-DirectoryDateName $result '_' $result 3>$null) -ceq $result) "Not stable: $result"
}
foreach ($key in '202305_TRIP_20230520','202305_TRIP_20220401','202305_202305','202305-TRIP',
    '202305 TRIP','202306_20230515','202305','20230515','202305_TRAVEL','MUSIC','PROJECT202305',
    'ID_123202305456','TRAVEL_2023','TRAVEL_202305.v2','[202305]','(202305)',
    "$([char]0xff11)20230515","20230515$([char]0x0661)","X_20230$([char]0xff15)") {
  foreach ($sep in '_','-') {
    Check ((Get-DirectoryDateName $key $sep $key) -ceq $key) "Unexpected rename: $key"
  }
}
foreach ($token in '013711','123456','179912','180001','200412','202400','202413','219913','220013','230515',
    '19000229','20250230','20230515_250000','18991231_202305') {
  $log = @(Get-DirectoryDateName "A_$token" '_' "A_$token" 3>&1)
  $warn = $token -notin '013711','123456','179912','220013','230515'
  Check ($log[-1] -ceq "A_$token" -and $log.Count -eq (1 + [int]$warn)) "Incorrect warning: $log"
  if ($warn) { Check ("$($log[0])".Contains("A_$token")) "Missing warning path: $log" }
}
Assert-ExclusionError { Get-DirectoryDateName '123456_20230515' '_' 'id' } '*Ambiguous*20230515_123456*'
foreach ($key in '189912','202313') {
  $original = "${key}_TRAVEL_20230515"
  Assert-ExclusionError { Get-DirectoryDateName $original '_' $original 3>$null } '*Ambiguous*'
  Check ((Get-DirectoryDateName $original '-' $original 3>$null) -ceq "20230515-${key}_TRAVEL") 'Lost invalid month'
}
Check ((Get-DirectoryDateName '123456_20230515' '-' 'id') -eq '20230515-123456') 'Separator failed'
foreach ($key in 'TRIP._202305','20230515_TRIP ') {
  Assert-ExclusionError { Get-DirectoryDateName $key '-' $key } '*Unsafe*'
}

try {
  $tree = Folder 'tree'
  $child = Folder 'tree/TRAVEL_202305/BEIJING_20230515'
  foreach ($name in 'TRAVEL_202305/SHANGHAI_20230518','FAMILY_202306','DIARY_20230701_20230731',
      'MUSIC','202308_PHOTO','HISTORY_18991231','.git') { $null = Folder "tree/$name" }
  foreach ($file in 'PHOTO.JPG','COPY.JPG') { [IO.File]::WriteAllText((Join-Path $child $file), 'same') }
  $before = Snapshot $tree
  $hash = (Get-FileHash -LiteralPath "$child/PHOTO.JPG").Hash
  $shallow = & $tool -Path $tree -WhatIf 6>&1 3>&1
  Check ("$shallow" -match 'Would rename 3 directory') "Wrong shallow count: $shallow"
  $preview = @(& $tool -Path $tree -Recurse -WhatIf 6>&1 3>&1)
  Check ((Snapshot $tree) -ceq $before) 'Preview changed tree'
  Check ("$preview" -match 'Would rename 5 directory' -and @($preview -match 'Invalid date').Count -eq 1) "Wrong preview: $preview"
  $apply = @(& $tool -Path $tree -Recurse 6>&1 3>&1)
  $rows = @($preview -match '^\[PREVIEW\]' -replace '^\[PREVIEW\] ', '')
  $changed = @($apply -match '^\[RENAMED\]' -replace '^\[RENAMED\] ', '')
  Check ($rows.Count -eq 5 -and ($rows -join '|') -ceq ($changed -join '|')) 'Mappings differ'
  $display = ($rows -join '|').Replace('\','/')
  Check ($display -match 'TRAVEL_202305/BEIJING_20230515 -> TRAVEL_202305/20230515_BEIJING.*TRAVEL_202305 -> 202305_TRAVEL') $display
  $files = @(Get-ChildItem -LiteralPath "$tree/202305_TRAVEL/20230515_BEIJING" -File)
  Check ($files.Count -eq 2 -and $files.Name -ccontains 'PHOTO.JPG' -and $files.Name -ccontains 'COPY.JPG') 'Copies changed'
  foreach ($file in $files) { Check ((Get-FileHash -LiteralPath $file.FullName).Hash -eq $hash) 'Content changed' }
  Check ("$(& $tool -Path $tree -Recurse 6>&1 3>&1)" -match 'Renamed 0 directory') 'Not idempotent'

  $unicode = "[$([char]0x5317)$([char]0x4eac)]"
  foreach ($sep in '_','-') {
    $parent = Folder "guard$sep/202305_TRIP_20230520"
    $null = Folder "guard$sep/202305_TRIP_20230520/$unicode 202305"
    & $tool -Path (Split-Path $parent) -Recurse -Separator $sep
    Check ([IO.Directory]::Exists("$parent/202305$sep$unicode")) 'Guard blocked child or changed parent'
  }
  $protected = Folder 'protected'
  $guarded = Folder 'guarded'
  $null = Folder 'guarded/123456_20230515/.git'
  $null = Folder 'guarded/SAFE_202305'
  foreach ($previewOnly in $true,$false) {
    $log = & $tool -Path $guarded -Recurse -WhatIf:$previewOnly 6>&1
    Check ("$log" -match '\[SKIPPED\] 123456_20230515 .*protected descendant') "$log"
    Check ([IO.Directory]::Exists("$guarded/123456_20230515/.git")) 'Ambiguous protected parent moved'
    Check ([IO.Directory]::Exists("$guarded/SAFE_202305") -eq $previewOnly) 'Wrong sibling rename'
  }
  $null = Folder 'protected/PROJECT_20230515/.git'
  foreach ($recursive in $true,$false) {
    foreach ($previewOnly in $true,$false) {
      $log = & $tool -Path $protected -Recurse:$recursive -WhatIf:$previewOnly 6>&1
      Check ("$log" -match '\[SKIPPED\] PROJECT_20230515 .*protected descendant' -and "$log" -match 'Skipped: 1') "$log"
      Check ([IO.Directory]::Exists("$protected/PROJECT_20230515/.git")) 'Protected parent moved'
    }
  }
  $null = Folder 'protected/PROJECT_20230515/Keep'
  & $tool -Path $protected -NoDefaultExclusions -ExcludeNames KEEP
  & $tool -Path $protected -NoDefaultExclusions -IncludeText proj -ExcludeText ject
  Check ([IO.Directory]::Exists("$protected/PROJECT_20230515")) 'Filter failed'
  & $tool -Path $protected -NoDefaultExclusions -IncludeText proj
  Check ([IO.Directory]::Exists("$protected/20230515_PROJECT")) 'Opt-out failed'
  if ($IsMacOS -or $IsLinux) {
    $links = Folder 'links'
    $outside = Folder 'outside'
    $null = Folder 'outside/TOPIC_202304'
    $null = New-Item -ItemType SymbolicLink -Path "$links/LINK_202305" -Target $outside
    & $tool -Path $links -Recurse
    Check ([IO.Directory]::Exists("$links/LINK_202305/TOPIC_202304")) 'Link renamed or followed'
    Assert-ExclusionError { & $tool -Path "$links/LINK_202305" } '*non-linked*'
  }
  if ($IsMacOS) {
    $aliases = Folder 'aliases'
    $null = Folder "aliases/caf$([char]0xe9)_202305"
    if ([IO.Directory]::Exists("$aliases/cafe$([char]0x301)_202305")) {
      $null = Folder "aliases/cafe$([char]0x301)-202305"
      $null = Folder 'aliases/OTHER_202305'
      $before = Snapshot $aliases
      foreach ($previewOnly in $true,$false) {
        Assert-ExclusionError { & $tool -Path $aliases -WhatIf:$previewOnly } '*Target collision*'
        Check ((Snapshot $aliases) -ceq $before) 'Unicode collision allowed a partial rename'
      }
    }
  }
  foreach ($kind in 'duplicate','file','directory') {
    $path = Folder $kind
    $null = Folder "$kind/other/SAFE_202304"
    $null = Folder "$kind/TRAVEL_202305"
    if ($kind -eq 'file') { [IO.File]::WriteAllText("$path/202305_TRAVEL", 'block') }
    elseif ($kind -eq 'directory') { $null = Folder "$kind/202305_TRAVEL" }
    else { $null = Folder "$kind/TRAVEL-202305" }
    $before = Snapshot $path
    foreach ($previewOnly in $true,$false) {
      $arguments = @('-NoProfile','-ExecutionPolicy','Bypass','-File',$tool,'-Path',$path,'-Recurse')
      if ($previewOnly) { $arguments += '-WhatIf' }
      & {
        # Windows PowerShell redirects native stderr as error records.
        $ErrorActionPreference = 'Continue'
        $log = @(& $engine @arguments 2>&1)
        $status = $LASTEXITCODE
        $message = ($log -join '') -replace '\s',''
        Check ($status -ne 0 -and $message.Contains('TRAVEL_202305') -and $message.Contains('202305_TRAVEL')) "Missing conflict: $log"
        if ($kind -eq 'duplicate') { Check ($message.Contains('TRAVEL-202305')) "Missing second source: $log" }
      }
      Check ((Snapshot $path) -ceq $before) 'Conflict allowed changes'
    }
  }
  $confirm = Folder 'confirm'
  foreach ($n in 'A','B') { $null = Folder "confirm/${n}_202305" }
  $log = @('n','y' | & $engine -NoProfile -File $tool -Path $confirm -Confirm)
  Check ($LASTEXITCODE -eq 0 -and "$log" -match 'Renamed 1 directory.*Declined: 1') "$log"
  Check ([IO.Directory]::Exists("$confirm/B_202305") -and [IO.Directory]::Exists("$confirm/202305_A")) 'Wrong confirmation order'
  foreach ($block in $true,$false) {
    $fixture = Folder "recover$block"
    $null = Folder "recover$block/TRIP_202305"
    $expected = if (!$block) { 'TRIP_202305' }
    Assert-RenameFailure -Directory $fixture -Original 'TRIP_202305' -Final '202305_TRIP' -Expected $expected `
      -Invoke { & $tool -Path $fixture } -FailAt 2 -BlockRestore:$block
  }
  Write-Host 'Directory date prefix regressions passed.'
} finally {
  Remove-Item -LiteralPath $root -Force -Recurse
}
