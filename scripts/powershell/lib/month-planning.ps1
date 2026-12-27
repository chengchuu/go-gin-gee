. (Join-Path $PSScriptRoot 'name-date-policy.ps1')

function Get-MonthRoot([string]$Path, $Exclusions) {
  Assert-LiteralRenamePath $Path
  $root = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
  if ($root -isnot [IO.DirectoryInfo] -or ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Expected an existing, non-linked filesystem directory: '$Path'."
  }
  Assert-IncludedDirectory $root $Exclusions
  return $root
}

function Test-MonthRoots($Source, $Destination) {
  $sourceId = Get-MonthIdentity $Source
  $destinationId = Get-MonthIdentity $Destination
  foreach ($root in $Source, $Destination) {
    for ($parent = $root.Parent; $parent; $parent = $parent.Parent) {
      $item = Get-Item -LiteralPath $parent.FullName -Force -ErrorAction Stop
      if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        # macOS temporary directories live below the system /var alias.
        if ($IsMacOS -and $item.FullName -cin '/var','/tmp','/etc') { continue }
        throw "Ambiguous linked ancestor: '$($item.FullName)'."
      }
      if ((Get-MonthIdentity $item) -in $sourceId, $destinationId) {
        throw 'Source and destination must not be nested.'
      }
    }
  }
  return $sourceId -eq $destinationId
}

function Get-DirectoryMonth([string]$Name) {
  if ($Name -cmatch '(?s)\A([0-9]{6})(?:_.+)?\z') {
    $month = $Matches[1]
    if (ConvertTo-SupportedNameDate $month 'yyyyMM') { return $month }
    Write-Warning "Invalid month in '$Name' (minimum $minimumNameDateText); ignoring it as a monthly directory."
  }
}

function Get-FilenameMonth([string]$Name, [datetime]$Today) {
  if ($Name -cnotmatch '\A([0-9]{8})(?=[_.-]|\z)') { return }
  $date = ConvertTo-SupportedNameDate $Matches[1] 'yyyyMMdd'
  if (!$date) {
    Write-Warning "Invalid date in '$Name' (minimum $minimumNameDateText); skipping."
    return
  }
  if ($date -gt $Today) { Write-Warning "Unusual date in '$Name'." }
  return $Name.Substring(0, 6)
}

function Test-MonthStage($Item) {
  if (!$Item.PSIsContainer -and $Item.Name -cmatch '\A\.__month_[0-9a-fA-F]{32}\.tmp\z') {
    Write-Warning "Inspect stale staging path manually: '$($Item.FullName)'."
    return $true
  }
  return $false
}

function Get-MonthCandidates($Root, $SameRoot, $Today, $Stats) {
  $pending = [Collections.Generic.Stack[object]]::new()
  $pending.Push(@{ Path = $Root.FullName; Top = $true; Owner = $null })
  while ($pending.Count) {
    $folder = $pending.Pop()
    foreach ($item in Get-ChildItem -LiteralPath $folder.Path -Force -ErrorAction Stop) {
      if (Test-MonthStage $item) { continue }
      if ($item.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::ReparsePoint)) { continue }
      if ($item.PSIsContainer) {
        if ($exclusions.Contains($item.Name)) { continue }
        $owner = $folder.Owner
        if ($SameRoot -and $folder.Top) { $owner = Get-DirectoryMonth $item.Name }
        if ($SameRoot -and !$owner -and !$IncludeUnassigned) { continue }
        if ($Recurse -or ($folder.Top -and $owner)) {
          Assert-LiteralRenamePath $item.FullName
          $pending.Push(@{ Path = $item.FullName; Top = $false; Owner = $owner })
        }
        continue
      }
      if ($SameRoot -and !$folder.Owner -and !$IncludeUnassigned) { continue }
      if (!(Test-RegularDateFile $item)) { continue }
      $reason = if ($SkipCommonFiles -and $commonFileNames.Contains($item.Name)) { 'common file' }
        elseif ($extensions.Count -and !$extensions.Contains($item.Extension.TrimStart('.'))) { 'file type' }
        elseif (!(Test-FilenameTextFilter $filter $item.Name)) { 'text filter' }
      if (!$reason) {
        $month = Get-FilenameMonth $item.Name $Today
        if (!$month) { $reason = 'no valid leading date' }
        elseif ($folder.Owner -and $month -ge $folder.Owner) { $reason = 'not earlier than containing month' }
      }
      if ($reason) {
        $Stats.Skipped++
        Write-Host "SKIP $($item.FullName) ($reason)"
        continue
      }
      Assert-LiteralRenamePath $item.FullName
      [pscustomobject]@{
        Item = $item; Month = $month; Owner = $folder.Owner; NewName = $item.Name
        Snapshot = Get-MonthSnapshot $item
        Target = $null; Stage = $null; Folder = $null
      }
    }
  }
}

function Get-MonthFolder($Root, $RootIndex, $Months, $Month, $Exclusions) {
  $options = $Months[$Month]
  if ($options.Count -gt 1) { throw "Ambiguous month $Month - $($options.FullName -join ', ')" }
  if ($options) {
    $dir = $options[0]
    if ($Exclusions.Contains($dir.Name) -or
        ($dir.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::ReparsePoint))) {
      throw "Blocked month directory: '$($dir.FullName)'."
    }
    Assert-LiteralRenamePath $dir.FullName
    $path = $dir.FullName
    $index = New-DateDirectoryIndex $path -InferFromParent
    # Same-root scans already checked these entries during source enumeration.
    if (!$sameRoot) {
      foreach ($item in $index.Names.Values) { $null = Test-MonthStage $item }
    }
  } else {
    $path = [IO.Path]::Combine($Root.FullName, $Month)
    if ($Exclusions.Contains($Month) -or (Find-DateTarget $RootIndex $Month)) {
      throw "Blocked month directory: '$path'."
    }
    $dir = $Root
    $index = $RootIndex
  }
  [pscustomobject]@{
    Path = $path; New = !$options; Index = $index; Existing = $dir
    Identity = Get-MonthIdentity $dir
  }
}

function Test-MonthTransfer($Entry, $Cache) {
  $folder = $Entry.Folder
  $file = Get-StableMonthFile $Entry.Snapshot
  $reader = [IO.File]::OpenRead($file.FullName)
  $reader.Dispose()
  if ($Mode -eq 'Move') { Assert-MonthVolume $file $folder.Existing }
  if ($PSVersionTable.PSVersion.Major -eq 5) {
    Assert-MonthPathLength $folder.Path $true
    Assert-MonthPathLength $Entry.Target $false
  }
  if (!$folder.New) {
    $target = Find-DateTarget $folder.Index $file.Name
    if ($target) {
      if ($OnCollision -eq 'SkipIdentical' -and (Test-RegularDateFile $target) -and
          !($target.Attributes -band [IO.FileAttributes]::Hidden) -and $target.Length -eq $file.Length) {
        $other = Get-MonthSnapshot $target
        if ((Get-MonthHash $Entry.Snapshot $Cache) -eq (Get-MonthHash $other $Cache)) {
          $null = Get-StableMonthFile $Entry.Snapshot
          return $false
        }
      }
      throw "Occupied destination: '$($Entry.Target)'."
    }
  }
  if ($Mode -eq 'Copy') {
    $Entry.Stage = [IO.Path]::Combine($folder.Path, ('.__month_{0}.tmp' -f [guid]::NewGuid().ToString('N')))
    if ($PSVersionTable.PSVersion.Major -eq 5) { Assert-MonthPathLength $Entry.Stage $false }
  }
  return $true
}
