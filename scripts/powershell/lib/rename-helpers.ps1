function Invoke-RenameStep {
  param($Entry, [string]$Source, [string]$Destination)

  try {
    Rename-Item -LiteralPath $Source -NewName $Destination -ErrorAction Stop -Confirm:$false -WhatIf:$false
  } catch {
    $destinationPath = Join-Path $Entry.ParentPath $Destination
    throw "Rename failed: '$Source' -> '$destinationPath' (original: '$($Entry.Item.FullName)', final: '$($Entry.TargetPath)'). $($_.Exception.Message)"
  }
}

function Complete-PlannedRename {
  param($Entry)

  Invoke-RenameStep -Entry $Entry -Source $Entry.TempPath -Destination $Entry.NewName
  $Entry.TempPath = $null
  Write-Host ("Renamed: {0} -> {1}" -f $Entry.Item.Name, $Entry.NewName)
}

function Invoke-ApprovedRenamePlan {
  param(
    [object[]]$Entries,
    [string]$TemporaryPrefix,
    [switch]$FinalizeEach
  )

  # The caller supplies the approved order. Directories finish individually
  # so moving a parent cannot invalidate a child's temporary path.
  try {
    foreach ($entry in $Entries) {
      do {
        $tempName = '{0}{1}.tmp' -f $TemporaryPrefix, [guid]::NewGuid().ToString('N')
        $tempPath = Join-Path $entry.ParentPath $tempName
      } while (Test-Path -LiteralPath $tempPath)
      Invoke-RenameStep -Entry $entry -Source $entry.Item.FullName -Destination $tempName
      $entry.TempPath = $tempPath
      if ($FinalizeEach) { Complete-PlannedRename -Entry $entry }
    }
    if (!$FinalizeEach) {
      foreach ($entry in $Entries) { Complete-PlannedRename -Entry $entry }
    }
  } catch {
    foreach ($entry in $Entries) {
      if ($null -eq $entry.TempPath) { continue }
      try {
        Invoke-RenameStep -Entry $entry -Source $entry.TempPath -Destination $entry.Item.Name
      } catch {
        Write-Warning "Could not restore temporary item: $($_.Exception.Message)" -WarningAction Continue
      }
    }
    throw
  }
}

function Test-SameFilesystemPath {
  param(
    [Parameter(Mandatory = $true)]
    [string]$Left,

    [Parameter(Mandatory = $true)]
    [string]$Right
  )

  if ($IsWindows -or $env:OS -eq "Windows_NT") {
    return [string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)
  }

  if ([string]::Equals($Left, $Right, [System.StringComparison]::Ordinal)) {
    return $true
  }

  if (![string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)) {
    return $false
  }

  $leftIdentity = if ($IsMacOS) {
    & stat -f "%d:%i" -- $Left 2>$null
  } else {
    & stat -c "%d:%i" -- $Left 2>$null
  }

  $rightIdentity = if ($IsMacOS) {
    & stat -f "%d:%i" -- $Right 2>$null
  } else {
    & stat -c "%d:%i" -- $Right 2>$null
  }

  return ($LASTEXITCODE -eq 0 -and $leftIdentity -eq $rightIdentity)
}
