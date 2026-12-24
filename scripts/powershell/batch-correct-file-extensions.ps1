# Correct confidently identified image and document extensions without changing file contents.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [Parameter(Mandatory = $true)][string]$Path,
  [ValidateNotNullOrEmpty()][string[]]$FileType = 'All',
  [ValidateSet('Stop', 'SuffixByNumber')][string]$OnCollision = 'Stop',
  [switch]$Recurse,
  [switch]$SkipCommonFiles = $true,
  [string[]]$ExcludeNames,
  [switch]$NoDefaultExclusions
)

. (Join-Path $PSScriptRoot 'lib/elapsed-time.ps1')
$elapsedTimer = [Diagnostics.Stopwatch]::StartNew()
try {
  $ErrorActionPreference = 'Stop'
  . (Join-Path $PSScriptRoot 'lib/directory-exclusions.ps1')
  . (Join-Path $PSScriptRoot 'lib/common-file-names.ps1')
  . (Join-Path $PSScriptRoot 'lib/media-extensions.ps1')
  . (Join-Path $PSScriptRoot 'lib/rename-helpers.ps1')
  . (Join-Path $PSScriptRoot 'lib/numeric-rename-suffixes.ps1')
  . (Join-Path $PSScriptRoot 'lib/file-extension-detection.ps1')
  $exclusions = New-DirectoryExclusionSet $PSBoundParameters
  $extensions = Get-MediaExtensionSet $FileType
  $application = Get-Command exiftool -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (!$application) { throw 'ExifTool is not on PATH. Install ExifTool before correcting file extensions.' }
  Assert-LiteralRenamePath $Path
  $root = Get-Item -LiteralPath $Path -Force
  if ($root -isnot [IO.DirectoryInfo]) { throw "Expected a filesystem directory: '$Path'." }
  Assert-LiteralRenamePath $root.FullName
  Assert-IncludedDirectory $root $exclusions

  $formats = @{
    JPEG = @{ Extension='.jpg'; Aliases=@('.jpg', '.jpeg', '.jpe'); MimeType='image/jpeg' }
    PNG = @{ Extension='.png'; Aliases=@('.png'); MimeType='image/png' }
    WEBP = @{ Extension='.webp'; Aliases=@('.webp'); MimeType='image/webp' }
    HEIC = @{ Extension='.heic'; Aliases=@('.heic'); MimeType='image/heic' }
    PDF = @{ Extension='.pdf'; Aliases=@('.pdf'); MimeType='application/pdf' }
  } + $officeFormats
  $candidates = @(foreach ($item in (Get-IncludedRenameItems $root.FullName $exclusions File $Recurse -RequireLiteralDirectories)) {
    if (!(Test-RegularDateFile $item) -or ($SkipCommonFiles -and $commonFileNames.Contains($item.Name)) -or
        ($extensions.Count -and !$extensions.Contains($item.Extension.TrimStart('.')))) { continue }
    if (!$item.Extension -or $item.Name.Length -eq $item.Extension.Length) {
      Write-Warning "Leaving '$($item.FullName)' unchanged: no extension or no filename stem."
      continue
    }
    Assert-LiteralRenamePath $item.FullName
    $signature = Get-ExtensionSignature $item.FullName
    if (!$signature.Format) {
      Write-Warning "Leaving '$($item.FullName)' unchanged: $($signature.Reason)."
      continue
    }
    [pscustomobject]@{ Item = $item; Signature = $signature.Format }
  })

  $entries = @(
    if ($candidates.Count) {
      $records = Read-ExifToolFormats $application.Source @($candidates | ForEach-Object { $_.Item.FullName })
      foreach ($candidate in $candidates) {
        $item = $candidate.Item
        $record = $records[$item.FullName]
        $format = $formats[$candidate.Signature]
        if (!(Test-ExtensionIdentification $candidate.Signature $format.MimeType $record)) {
          Write-Warning "Leaving '$($item.FullName)' unchanged: $($candidate.Signature) signature expects $($format.MimeType); ExifTool reported $($record.'File:FileType') ($($record.'File:MIMEType'))."
          continue
        }
        if ($record.SkipReason) {
          Write-Warning "[SKIPPED] File: $($item.FullName) ($($record.SkipReason))"
          continue
        }
        if ([Array]::IndexOf([string[]]$format.Aliases, $item.Extension.ToLowerInvariant()) -ge 0) { continue }
        $newName = $item.Name.Substring(0, $item.Name.Length - $item.Extension.Length) + $format.Extension
        [pscustomobject]@{
          Item=$item; ParentPath=$item.DirectoryName; TempPath=$null; NewName=$newName; Extension=$format.Extension
          TargetPath=[IO.Path]::Combine($item.DirectoryName, $newName)
        }
      }
    }
  )
  if (!$entries.Count) {
    Write-Host 'No file extensions need changes.'
    return
  }

  if ($OnCollision -eq 'SuffixByNumber') {
    Set-NumericRenameSuffixes $entries -OrdinalSourceOrder
  } else {
    foreach ($parent in (Group-DateParents $entries).GetEnumerator()) {
      $directory = New-DateDirectoryIndex $parent.Key -CaseInsensitive
      foreach ($group in (Group-DateTargets $parent.Value $directory).Values) {
        if ($group.Count -gt 1 -or (Find-DateTarget $directory $group[0].NewName)) {
          throw "Rename collision detected at '$($group[0].TargetPath)'. No files were renamed."
        }
      }
    }
  }

  $approved = @(Get-ApprovedRenames $entries $PSCmdlet $root.FullName -Preview:$WhatIfPreference)
  if ($WhatIfPreference) {
    Write-Host "Preview Complete! Would rename $($entries.Count) file(s)."
    return
  }
  Invoke-ApprovedRenamePlan -Entries $approved -TemporaryPrefix '__tmp_extension_' -NoOverwrite
  Write-Host "Task Complete! Renamed $($approved.Count) file(s)."
} finally {
  Write-ElapsedTime $elapsedTimer.Elapsed
}
