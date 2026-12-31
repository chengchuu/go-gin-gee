# Script playground

Use the [CLI reference](./README.md) to build a command. Use this playground to record what worked. The examples below assume the repository root unless noted.

After a successful run, append a case under a heading that names the goal and link it in the table of contents. Include the situation, OS and shell, command you ran, and result you observed. Redact credentials and private paths. If you ran only a preview, record what it showed, not what an actual run would change.

For new PowerShell runs, [directory exclusions](./README.md#exclude-directory-names) are on by default in all 14 utilities. Use `-NoDefaultExclusions` to disable the built-in directory list. File renamers and new manifests also [skip common filenames](./README.md#skip-common-files) by default. To include those files, call the script from a PowerShell session with `-SkipCommonFiles:$false`. Manifest verification uses the directory and filename exclusions saved in the baseline, even if it was created before the defaults changed.

The current utilities print an `Elapsed:` line after previews, no-op runs, and ordinary failures or successful runs. The recorded commands and output below reflect the versions used for those runs.

<!-- omit from toc -->
## Table of contents

- [New directories: Standard normalization workflow](#new-directories-standard-normalization-workflow)

**1. Create a baseline**

- [Directory manifests: Create and verify in strict mode](#directory-manifests-create-and-verify-in-strict-mode)

**2. Normalize directory names**

- [Directory names: Normalize recursively](#directory-names-normalize-recursively)
- [Directory names: Replace hyphens in immediate children](#directory-names-replace-hyphens-in-immediate-children)

**3. Normalize filenames**

- [File and directory names: Format underscores and CJK boundaries](#file-and-directory-names-format-underscores-and-cjk-boundaries)
- [File collisions: Keep alternatives and duplicates](#file-collisions-keep-alternatives-and-duplicates)
- [Document extensions: Correct mismatches](#document-extensions-correct-mismatches)
  - [Invalid cross-reference table: PDF regression](#invalid-cross-reference-table-pdf-regression)
- [Image extensions: Correct mismatches](#image-extensions-correct-mismatches)
  - [IPTCDigest warnings: JPEG regression](#iptcdigest-warnings-jpeg-regression)
  - [UserComment warnings: JPEG regression](#usercomment-warnings-jpeg-regression)
  - [GPSProcessingMethod warnings: JPEG regression](#gpsprocessingmethod-warnings-jpeg-regression)
  - [ICC profile length warnings: JPEG regression](#icc-profile-length-warnings-jpeg-regression)
  - [Malformed APP1 EXIF segments: JPEG regression](#malformed-app1-exif-segments-jpeg-regression)
  - [Photoshop IRB warning: JPEG regression](#photoshop-irb-warning-jpeg-regression)
  - [Improper EXIF header: Extended WebP regression](#improper-exif-header-extended-webp-regression)
  - [DocumentAncestors limit: PNG regression](#documentancestors-limit-png-regression)
  - [Real-world run: Correct image extensions recursively](#real-world-run-correct-image-extensions-recursively)
- [Media filenames: Normalize recursively](#media-filenames-normalize-recursively)
- [Sample filenames: Normalize names](#sample-filenames-normalize-names)
- [Image filenames: Normalize dates and Unix timestamps](#image-filenames-normalize-dates-and-unix-timestamps)
- [Files and directories: Normalize dotted dates](#files-and-directories-normalize-dotted-dates)
- [Files and directories: Normalize non-leading two-digit years](#files-and-directories-normalize-non-leading-two-digit-years)
- [Image filenames: Resolve same-second timestamp collisions](#image-filenames-resolve-same-second-timestamp-collisions)
- [Image filenames: Prefix with metadata dates](#image-filenames-prefix-with-metadata-dates)
- [MotionPhoto JPEGs: Preserve capture dates](#motionphoto-jpegs-preserve-capture-dates)
- [JPEG capture dates: Photoshop IRB warning](#jpeg-capture-dates-photoshop-irb-warning)
- [JPEG capture dates: ICC length and UserComment warnings](#jpeg-capture-dates-icc-length-and-usercomment-warnings)
- [Track numbers: Add leading zeros](#track-numbers-add-leading-zeros)

**4. Review cleanup candidates**

- [Empty directories: Find empty subtrees](#empty-directories-find-empty-subtrees)
- [Music libraries: Preview orphan LRC cleanup](#music-libraries-preview-orphan-lrc-cleanup)

**Finder customization**

- [Finder: Apply Windows folder icons](#finder-apply-windows-folder-icons)

**Web maintenance**

- [Nginx error logs: Extract missing assets since a timestamp](#nginx-error-logs-extract-missing-assets-since-a-timestamp)
- [Website assets: Restore from access-log paths](#website-assets-restore-from-access-log-paths)
- [Website links: Check and save a report](#website-links-check-and-save-a-report)

## New directories: Standard normalization workflow

This is a reusable checklist, not a recorded run. Start at the repository root in
Windows PowerShell 5.1 or PowerShell 7. Run **one block at a time** in the same
session. Review each preview before applying it, then preview the next step
against the updated names. Stop on errors or unresolved collisions.

**1. Create a baseline**

Set both paths once. Choose an existing manifest directory outside the tree
and keep the same baseline through verification. Check that ExifTool is on
your PATH before making changes.

```powershell
$path = "C:\Example\Directory"
$manifestPath = Join-Path "C:\Example\Manifests" "Directory-$(Get-Date -Format 'yyyyMMdd-HHmmss').manifest.json"
exiftool -ver
```

```powershell
./scripts/powershell/directory-manifest.ps1 -Mode Create -Path $path -ManifestPath $manifestPath
$LASTEXITCODE
```

Continue only if creation returns `0`. Keep the default directory exclusions
and common filename exclusions throughout. The root directory stays in place.

**2. Verify the original baseline**

```powershell
./scripts/powershell/directory-manifest.ps1 -Mode Verify -Path $path -ManifestPath $manifestPath -Strict
$LASTEXITCODE
```

Continue only if strict verification returns `0`. Use this same manifest in step 10.

**3. Remove empty directories**

Include parents that become empty after their children are removed. Deletion
is permanent. Files such as `.gitkeep` and `.DS_Store` keep a directory nonempty.
Review [skipped directories](./README.md#find-empty-directories) and their reasons.
The preview cannot guarantee that permissions, locks or contents will stay the same.

Preview:

```powershell
./scripts/powershell/batch-remove-empty-directories.ps1 `
    -Path $path -Recurse -IncludeEmptySubtrees -Delete -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-remove-empty-directories.ps1 `
    -Path $path -Recurse -IncludeEmptySubtrees -Delete
```

**4. Correct file extensions**

Use [extension correction](./README.md#correct-file-extensions) before any
filename normalization or metadata-based date prefixing. `All` finds mislabeled
images and supported documents even when their extensions fall outside the
`Image` and `Document` presets. Unknown formats keep their current names.
Resolve collisions before applying and keep the original manifest.

Preview:

```powershell
./scripts/powershell/batch-correct-file-extensions.ps1 `
    -Path $path -Recurse -FileType All -OnCollision Stop -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-correct-file-extensions.ps1 `
    -Path $path -Recurse -FileType All -OnCollision Stop
```

**5. Uppercase file and directory names**

Convert English letters in file stems and directory names. Leave file extensions unchanged.

Preview:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path -Recurse -TargetType All -Mode Upper -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path -Recurse -TargetType All -Mode Upper
```

**6. Replace separators and format names**

After uppercasing, replace hyphens, spaces and opening parentheses with underscores,
remove closing parentheses, then replace both square brackets, semicolons and commas
with underscores. `-FormatName` then separates adjacent CJK and non-CJK letters or
decimal digits, collapses underscore runs and trims outer underscores. For example,
`REPORT (A)[B];上海,2026.JPG` becomes `REPORT_A_B_上海_2026.JPG`.

These renames preserve extensions, other Unicode characters, file contents and
embedded metadata. `SuffixBySize` keeps distinct alternatives (`_ALT_nn`) and
identical copies (`_DUP_nn`) without overwriting, merging or deleting files.
Directory, cross-type and unresolved file collisions still block the batch.

Preview:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType All `
    -FileType All `
    -ExcludeExtension `
    -Replace "-=_" `
    -Replace " =_" `
    -Replace "(=_" `
    -Replace ")=" `
    -Replace "[=_" `
    -Replace "]=_" `
    -Replace ";=_" `
    -Replace ",=_" `
    -FormatName `
    -OnCollision SuffixBySize `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType All `
    -FileType All `
    -ExcludeExtension `
    -Replace "-=_" `
    -Replace " =_" `
    -Replace "(=_" `
    -Replace ")=" `
    -Replace "[=_" `
    -Replace "]=_" `
    -Replace ";=_" `
    -Replace ",=_" `
    -FormatName `
    -OnCollision SuffixBySize `
    -SkipCommonFiles `
    -Recurse
```

**7. Normalize dates and Unix milliseconds**

Normalize files and directories together, children before parents. Steps 7 and 8
share the same minimum date: **2005-01-01, inclusive**. Both steps warn about earlier
dates and impossible calendar dates such as `20250230`, leave those tokens
unchanged, and continue checking other dates in the same name.

For example, `2004_12_31_trip_2005_01_01.JPG` becomes `2004_12_31_trip_20050101.JPG`.

[Dotted dates](#files-and-directories-normalize-dotted-dates) normalize by default.
Check the preview for version numbers that look like dates.

Check 13-digit numbers carefully: an ID can
look like a Unix timestamp. Only timestamps from January 1, 2005, through yesterday in UTC are converted
to `YYYYMMDD_HHMMSS`. Milliseconds are dropped, so check for collisions.

Preview:

```powershell
./scripts/powershell/batch-normalize-dates-in-names.ps1 `
    -Path $path -Recurse -TargetType All -ConvertUnixMilliseconds -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-normalize-dates-in-names.ps1 `
    -Path $path -Recurse -TargetType All -ConvertUnixMilliseconds
```

**8. Prefix filenames with dates**

Check the selected sources: `MET` indicates metadata and `NAM` a filename date.
Invalid dates cannot supply the prefix, even from metadata. Without a valid
metadata date, the file from step 7 becomes `20050101_NAM_2004_12_31_trip.JPG`.
If neither source provides a valid date, this step leaves the filename unchanged.

Filesystem fallback stays off. `SuffixBySize` preserves separate copies instead
of merging them. Investigate fatal metadata errors before retrying the preview.

Preview:

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 `
    -Path $path -Recurse -FileType All `
    -MetadataSource ExifTool -DateSourceLabel -OnCollision SuffixBySize -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 `
    -Path $path -Recurse -FileType All `
    -MetadataSource ExifTool -DateSourceLabel -OnCollision SuffixBySize
```

**9. Check formatting again**

Preview formatting alone. If changes remain, review them and rerun this command
without `-WhatIf` before verification.

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType All `
    -FileType All `
    -ExcludeExtension `
    -FormatName `
    -OnCollision SuffixBySize `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

**10. Verify against the original baseline**

```powershell
./scripts/powershell/directory-manifest.ps1 -Mode Verify -Path $path -ManifestPath $manifestPath -Strict
$LASTEXITCODE
```

Expect `0`. Strict verification compares hashes, sizes and copy counts within
the saved scope, independent of names. Investigate missing or unexpected
content (`1`) or incomplete verification (`2`) before creating another baseline.
It does not verify directory names or empty directories.

## Directory names: Normalize recursively

Use Windows PowerShell on Windows 10 to normalize directory names recursively
while preserving filenames, file contents, and existing content copies.

The following operations were successfully completed on December 11, 2026:

- Convert English letters in directory names to uppercase.
- Replace hyphens (`-`) with underscores (`_`).
- Replace spaces (` `) with underscores (`_`).
- Replace opening parentheses (`(`) with underscores (`_`).
- Replace closing parentheses (`)`) with underscores (`_`).
- Collapse consecutive underscores into a single underscore.
- Preserve Chinese characters and other unaffected characters.
- Preserve the target root directory name.
- Preserve filenames and file contents.
- Respect the default directory exclusion policy.
- Verify file integrity against the existing content-based directory
  manifest using `-Strict`.

Environment:

- OS: Windows 10
- Architecture: x64
- CPU: AMD Ryzen 7 1700X
- Shell: Windows PowerShell

Run the commands from the repository root.

**Set the paths**

```powershell
$path = "C:\Example\Directory"
$manifestPath = "C:\Example\Manifests\Directory-XYZ.manifest.json"
```

The manifest must already exist and contain a valid version 4 baseline
created before filename and directory normalization.

Reuse the original manifest rather than creating a new one after
renaming directories.

**Uppercase directory names**

Preview:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -TargetType Directory `
    -Mode Upper `
    -Recurse `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -TargetType Directory `
    -Mode Upper `
    -Recurse
```

The uppercase conversion completed successfully.

Only English letters in eligible directory names are converted.
Chinese characters and filenames remain unchanged.

The target root directory itself is not renamed.

**Normalize separators**

Preview:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType Directory `
    -Recurse `
    -Replace "-=_" `
    -Replace " =_" `
    -Replace "(=_" `
    -Replace ")=_" `
    -Replace "__=_" `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType Directory `
    -Recurse `
    -Replace "-=_" `
    -Replace " =_" `
    -Replace "(=_" `
    -Replace ")=_" `
    -Replace "__=_"
```

The separator normalization completed successfully.

Replacement rules are applied sequentially in the specified order.

The final replacement rule collapses consecutive underscores introduced
by the preceding rules. Additional passes may be necessary when a name
contains more than two consecutive underscores.

**Check for repeated underscores**

Preview:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType Directory `
    -Recurse `
    -Replace "__=_" `
    -WhatIf
```

If the preview identifies remaining consecutive underscores, apply
the replacement:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType Directory `
    -Recurse `
    -Replace "__=_"
```

Repeat the preview and apply commands as necessary until no eligible
directory names require changes.

For example, collapsing five consecutive underscores may require
three replacement passes:

```text
A_____B
A___B
A__B
A_B
```

The underscore cleanup workflow was reported successful.

The number of replacement passes, renamed directory count, and final
preview elapsed time were not recorded.

**Verify file integrity**

After completing directory normalization, verify the directory against
the original version 4 manifest:

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify `
    -Path $path `
    -ManifestPath $manifestPath `
    -Strict

$LASTEXITCODE
```

Expected verification output based on the existing baseline:

```text
Summary: files=3416 missing=0 unexpected=0 skipped=0 excludedDirectories=2 excludedFiles=8
OK: all baseline file content copies are present.
```

Expected exit code:

```text
0
```

Strict manifest verification was reported successful.

The complete verification output and elapsed time were not recorded
for this run.

Verification automatically reuses the directory and filename exclusions
recorded in the manifest. There is no need to repeat `-SkipCommonFiles`.

The version 4 manifest matches files by SHA-256 hash and byte size,
counting identical content copies.

Directory renames change file paths but do not cause strict verification
to fail when file contents and copy counts remain unchanged within
the scanned scope.

No new manifest was required.

**Results**

All directory normalization commands and strict manifest verification
were reported successful on Windows 10.

| Operation | Result |
|:----------|:-------|
| Recursive directory scanning | Successful |
| Uppercase conversion | Successful |
| Hyphen replacement | Successful |
| Space replacement | Successful |
| Parenthesis replacement | Successful |
| Consecutive underscore cleanup | Successful |
| Destination collision handling | No blocking collision reported |
| Default directory exclusions | Enabled |
| Root directory name | Preserved by design |
| Filenames | Preserved by design |
| Strict manifest verification | Reported successful |
| Renamed directory count | Not recorded |
| Normalization elapsed time | Not recorded |
| Verification elapsed time | Not recorded |
| New manifest required | No |

Example transformations using synthetic directory names:

| Before | Expected after |
|:-------|:---------------|
| `Group Photos` | `GROUP_PHOTOS` |
| `personal-images` | `PERSONAL_IMAGES` |
| `Images (2025)` | `IMAGES_2025_` |
| `Sample - Photos` | `SAMPLE_PHOTOS` |
| `sample___images` | `SAMPLE_IMAGES` |
| `Photo (Original)` | `PHOTO_ORIGINAL_` |
| `旅行 Photos` | `旅行_PHOTOS` |
| `2025年07月` | Unchanged |
| `ALREADY_NORMALIZED` | Unchanged |
| `.git` | Excluded |
| `.vscode` | Excluded |
| `node_modules` | Excluded |

The examples illustrate the expected final results after completing
all normalization passes. They are not a complete record of the
actual renamed directories.

**Notes**

- `-TargetType Directory` limits processing to directory names.
- `-Recurse` includes eligible directories at every scanned depth.
- `-Mode Upper` converts English letters to uppercase.
- Chinese characters and other unaffected characters are preserved.
- Uppercase conversion precedes separator normalization.
- Text replacement is literal and case-sensitive.
- Multiple replacement rules are applied sequentially in the
  specified order.
- The first `=` separates the source text from its replacement.
- Hyphens, spaces, and parentheses are replaced with underscores.
- A single replacement pass may not collapse all consecutive
  underscores.
- Repeat underscore replacement only when the preview identifies
  remaining changes.
- Leading and trailing underscores are not removed by this workflow.
- Internal periods remain unchanged.
- Calendar date normalization is outside the scope of this case.
- The root directory itself is not renamed.
- Directory renames change descendant paths without changing
  descendant filenames.
- `-FileType` is unnecessary because directory mode ignores media
  type filters.
- `-ExcludeExtension` is unnecessary because directory mode processes
  the entire directory name.
- `-SkipCommonFiles` is unnecessary because the common filename
  preset applies to file candidates, not directory names.
- The default directory exclusion policy remains enabled.
- Excluded directory subtrees are protected automatically.
- Ancestors of protected directories are preserved by the directory
  rename utilities.
- Destination collisions are checked before renaming, including
  during previews.
- `-WhatIf` previews changes without renaming directories.
- Review the preview before each actual rename operation.
- Stop after any unexpected result before proceeding to the
  next operation.
- The scripts attempt to restore unfinished renames after a
  caught runtime error.
- Completed renames are not automatically rolled back.
- Keep the directory tree stable throughout preview, execution,
  and verification.
- Preserve the original manifest for subsequent integrity verification.
- Strict manifest verification compares file contents and copy
  counts rather than original paths.
- Empty directories, directory names, file permissions, and
  excluded contents are outside content-based verification.
- Successful strict verification does not independently validate
  the correctness of every directory rename.
- See [Convert name case](./README.md#convert-name-case),
  [Replace text in names](./README.md#replace-text-in-names),
  [Exclude directory names](./README.md#exclude-directory-names),
  and [Create or verify a directory manifest](./README.md#create-or-verify-a-directory-manifest).

The original directory normalization commands and strict manifest
verification were reported successful on Windows 10.

Private paths and selected directory names have been replaced with
generic examples.

The exact rename counts, underscore replacement pass count,
execution elapsed times, and final verification output were
not recorded.

## Directory names: Replace hyphens in immediate children

Use Windows PowerShell on Windows 10 to replace hyphens (`-`) with underscores (`_`) in immediate child directory names while preserving their original letter case.

Run the command from the repository root.

Preview:

```powershell
$path = "C:\Example\Directories"

./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType Directory `
    -Replace "-=_" `
    -WhatIf
```

The preview completed successfully on Windows 10.

Expected transformations:

| Before     | After       |
|:-----------|:------------|
| `AA-BB`    | `AA_BB`     |
| `aa-bb`    | `aa_bb`     |
| `AA-BB-CC` | `AA_BB_CC`  |
| `AA_BB`    | Unchanged   |
| `.git`     | Unchanged   |
| `.vscode`  | Unchanged   |

Remove `-WhatIf` to apply the changes after reviewing the preview.

- `-TargetType Directory` limits processing to directories.
- Omitting `-Recurse` limits processing to immediate children.
- The replacement preserves the original letter case.
- `.git` and `.vscode` remain unchanged because neither name contains a hyphen.
- The target directory itself, nested directory names, and filenames remain unchanged.

Only the preview was confirmed successful. Actual renaming has not been verified.

This Windows 10 preview predates default subtree protection and did not use `-ExcludeNames`. For new runs, see [Exclude directory names](./README.md#exclude-directory-names) for the current defaults and overrides.

## Finder: Apply Windows folder icons

The [folder icon utility](./README.md#set-finder-folder-icons) applied local
Windows ICO files to two temporary folders on Intel macOS 12.7.6 with Bash 3.2.57.
The root name included spaces, brackets and Chinese characters. The child name
included a newline.

```bash
LC_ALL=en_US.UTF-8 /bin/bash scripts/bash/test/test-batch-set-folder-icons.sh
```

Preview proposed two updates without creating icon files. Apply updated both
folders. A second apply skipped both, and `--apply --overwrite` refreshed both.
The ICO files and `Desktop.ini` retained their SHA-256 hashes. An invalid ICO
produced a failure. The test simulated conflicting case variants because the
volume was case-insensitive.

To refresh existing icons in another tree, review the preview before running
the second command. These paths are illustrative:

```bash
bash scripts/bash/batch-set-folder-icons.sh --path "/Volumes/Photos" --overwrite
bash scripts/bash/batch-set-folder-icons.sh --path "/Volumes/Photos" --overwrite --apply
```

## Empty directories: Find empty subtrees

`batch-remove-empty-directories.ps1` lists eligible directories by default. It
checks immediate child directories and always preserves the directory passed to
`-Path`.

Replace `<directory>` with the path to scan.

Preview in Windows PowerShell on Windows 10.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\scripts\powershell\batch-remove-empty-directories.ps1" -Path "<directory>" -Recurse -IncludeEmptySubtrees -IncludePlaceholderFiles
```

Preview on macOS or Linux.

```bash
pwsh -NoProfile -File ./scripts/powershell/batch-remove-empty-directories.ps1 -Path "<directory>" -Recurse -IncludeEmptySubtrees -IncludePlaceholderFiles
```

- `-Recurse` checks all descendants.
- `-IncludeEmptySubtrees` requires `-Recurse`. It includes parents that become
  empty after eligible child directories are removed. The script processes
  the deepest directories first.
- `-IncludePlaceholderFiles` treats files named exactly `.gitkeep` or
  `.DS_Store` as removable when the directory otherwise qualifies. All other
  files count as contents, including hidden files. Symlinks and junctions count
  as contents and are skipped during traversal.
- `-Delete` permanently removes the listed files and directories, bypassing
  Trash and Recycle Bin. Use `-Delete -WhatIf` to preview that invocation.

Review `[PREVIEW]` and `[SKIPPED]` before adding `-Delete`. Read-only directories
stay in place, as do ancestors of skipped children. Preview checks access without
changing permissions. It cannot predict every lock or subsequent change.

The script rechecks each candidate before deletion. If access or deletion
fails, it reports the path and reason, continues with independent candidates
and returns status `1` after processing. Check the directory totals: failures
are included in skips. Completed `[DELETED]` operations remain in effect.

## Directory manifests: Create and verify in strict mode

Use Windows PowerShell on Windows 10 to create a version 4 content-based directory manifest and verify file integrity in strict mode.

The following operations were successfully completed on December 8, 2026:

- Create a recursive directory manifest.
- Store the manifest outside the target directory.
- Use a timestamped manifest filename.
- Apply the default directory exclusion policy.
- Exclude common filenames with `-SkipCommonFiles`.
- Verify file contents and copy counts with `-Strict`.
- Automatically reuse the exclusion policy recorded in the manifest.

Environment:

- OS: Windows 10
- Architecture: x64
- CPU: AMD Ryzen 7 1700X
- Shell: Windows PowerShell

Run the commands from the repository root.

**Set the paths**

```powershell
$path = "C:\Example\Directory"
$manifestDir = "C:\Example\Manifests"
$manifestPath = Join-Path $manifestDir "Directory-$(Get-Date -Format 'yyyyMMdd-HHmmss').manifest.json"
```

The manifest directory must already exist and should be outside the target directory.

The `yyyyMMdd-HHmmss` timestamp format reduces filename conflicts when creating multiple manifests on the same day.

**Create the manifest**

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Create `
    -Path $path `
    -ManifestPath $manifestPath `
    -SkipCommonFiles

$LASTEXITCODE
```

Observed output with the private manifest path replaced:

```text
Created: C:\Example\Manifests\Directory-XYZ.manifest.json (files=3416 skipped=0 excludedDirectories=2 excludedFiles=8)
```

Exit code:

```text
0
```

The `-SkipCommonFiles` switch excludes common filenames such as `.gitignore`, `.gitattributes`, `.DS_Store`, and `Thumbs.db` before hashing.

The effective directory and filename exclusions are recorded in the manifest.

**Verify in strict mode**

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify `
    -Path $path `
    -ManifestPath $manifestPath `
    -Strict

$LASTEXITCODE
```

Reuse the original `$manifestPath` when verifying the directory.

There is no need to repeat `-SkipCommonFiles` because verification automatically reuses the exclusions recorded in the baseline.

Actual verification output:

```text
Summary: files=3416 missing=0 unexpected=0 skipped=0 excludedDirectories=2 excludedFiles=8
OK: all baseline file content copies are present.
```

Exit code:

```text
0
```

**Results**

Both manifest creation and strict verification completed successfully.

| Metric               | Result |
|:---------------------|-------:|
| Files inventoried    | 3416   |
| Missing copies       | 0      |
| Unexpected copies    | 0      |
| Skipped items        | 0      |
| Excluded directories | 2      |
| Excluded files       | 8      |
| Create exit code     | 0      |
| Verify exit code     | 0      |

The successful strict verification confirms that all in-scope baseline file content copies are present and that no unexpected content copies exist.

**Notes**

- The current manifest uses schema version 4.
- Scanning is always recursive.
- The default directory exclusion policy applies automatically.
- Manifest creation now skips common filenames by default using exact, case-insensitive matching at every scanned depth. The recorded command passes `-SkipCommonFiles` explicitly.
- Excluded files and directory subtrees are not hashed or included in `totalSizeBytes`.
- Verification matches files by SHA-256 hash and byte size, counting identical content copies.
- File paths, filenames, and modification timestamps are informational.
- Default verification permits additional content copies as long as all baseline copies remain present.
- `-Strict` requires exact content counts and rejects both missing and unexpected copies.
- Renaming files or moving them within the scanned scope does not fail strict verification when file contents and copy counts remain unchanged.
- Verification automatically reuses the directory and filename exclusions recorded in the manifest.
- Existing manifests are never overwritten.
- Verification is read-only and does not repair files.
- Both creation and verification read every in-scope regular file in full.
- Empty directories, file permissions, excluded contents, links, and special files are outside content verification.
- Keep the directory contents stable during scanning.
- Preserve the original manifest for subsequent integrity verification after filename normalization, directory reorganization, or backup restoration.
- See [Skip common files](./README.md#skip-common-files) and [Exclude directory names](./README.md#exclude-directory-names) for the exclusion policies.

The original creation and strict verification commands were confirmed successful. Private paths and the manifest filename prefix have been replaced with generic examples. The modified example commands have not been independently executed.

Verification after subsequent filename normalization or directory reorganization was not part of this verified case.

<a id="create-and-verify-a-directory-manifest"></a>

**Earlier run: path-based verification**

This earlier Windows 10 run used Windows PowerShell, a date-only filename, and the old path-based verifier. Both commands exited with code `0`. Use the [version 4 workflow above](#directory-manifests-create-and-verify-in-strict-mode) for new baselines. The earlier counts are not a comparison against the later baseline.

```powershell
$path = "C:\Example\Directory"
$manifestPath = "C:\Example\Directory-$(Get-Date -Format 'yyyyMMdd').manifest.json"
./scripts/powershell/directory-manifest.ps1 `
    -Mode Create `
    -Path $path `
    -ManifestPath $manifestPath

$LASTEXITCODE
./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify `
    -Path $path `
    -ManifestPath $manifestPath

$LASTEXITCODE
```

```text
Summary: files=3424 missing=0 unexpected=0 changed=0 timestampOnly=0 skipped=0 excludedDirectories=2
OK: regular file paths and contents match.
```

## File and directory names: Format underscores and CJK boundaries

On macOS 12.7.6 with PowerShell 7.4.18, the [name replacement](./README.md#replace-text-in-names) regression tested formatting on temporary files. Run it from the repository root in Zsh:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-batch-replace-name-text.ps1
```

The test previewed and applied formatting with these options (replace the example path):

```powershell
$options = @{
    Path = "<directory>"
    TargetType = "All"
    ExcludeExtension = $true
    FormatName = $true
    SkipCommonFiles = $true
    Recurse = $true
}
./scripts/powershell/batch-replace-name-text.ps1 @options -WhatIf
```

After reviewing the preview, apply the same options:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 @options
```

The preview left the tree unchanged. Applying the plan renamed 16 files and one directory. Examples:

```text
__Album你好__ -> Album_你好
A〇2.jpg -> A_〇_2.jpg
上海20261222照片.jpg -> 上海_20261222_照片.jpg
東京Tokyo.jpg -> 東京_Tokyo.jpg
서울Seoul.jpg -> 서울_Seoul.jpg
___A___B___.JPG -> A_B.JPG
```

All 20 file sizes and SHA-256 hashes matched. Strict verification against the original manifest reported zero missing and zero unexpected copies. A second formatting run found nothing to rename.

In a separate fixture, sequential replacements changed `NEW` to `OLD`, then `OLD` to `你好`. Formatting ran last: `__keep-  (NEW)[1]__.JPG` became `keep_你好_1.JPG`. Empty names and collisions stopped both preview and apply without changing any files.

## File collisions: Keep alternatives and duplicates

On macOS 12.7.6 with PowerShell 7.4.18, this regression used temporary files to test [name replacement and formatting](./README.md#replace-text-in-names). Run it in Zsh from the repository root:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-replacement-collisions.ps1
```

The default preview stopped on collisions. With `SuffixBySize`, preview left all 13 files intact and apply renamed eight. The existing 153,689-byte document kept its name. The incoming 145,752-byte document had different contents. Two identical JPEG copies kept separate names:

```text
_钱程_健康承诺书.docx -> 钱程_健康承诺书_ALT_01.docx
A__B.jpg -> A_B_DUP_01.jpg
A___B.jpg -> A_B_DUP_02.jpg
```

Strict verification against the original manifest returned exit code 0. All sizes matched, and a second formatting run found no changes.

```text
Summary: files=13 missing=0 unexpected=0 skipped=0 excludedDirectories=0 excludedFiles=0
OK: all baseline file content copies are present.
```

To preview a similar batch, replace the example paths. Use a manifest created before renaming and stored outside the directory. The fixture excluded names containing `Skip` from renaming.

```powershell
$path = "<directory>"
$baseline = "<original-manifest-path>"
$options = @{
    Path = $path
    ExcludeExtension = $true
    ExcludeText = 'Skip'
    FormatName = $true
    OnCollision = 'SuffixBySize'
}
./scripts/powershell/batch-replace-name-text.ps1 @options -WhatIf
```

After reviewing the final destinations, apply the same plan and verify the original baseline:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 @options
./scripts/powershell/directory-manifest.ps1 -Mode Verify -Path $path -ManifestPath $baseline -Strict
$LASTEXITCODE
```

A separate mixed-mode fixture replaced spaces and hyphens before formatting. The larger `B C.jpg` became `B_C.jpg`, the smaller `B-C.jpg` became `B_C_ALT_01.jpg`, and the parent directory changed from `__dir-one` to `dir_one`. Preview this variant with:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path "<directory>" -TargetType All -Recurse -FileType Image -ExcludeNames Protected `
    -Replace " =_" -Replace "-=_" -FormatName -OnCollision SuffixBySize -WhatIf
```

## Document extensions: Correct mismatches

The [extension correction](./README.md#correct-file-extensions) regression ran
on temporary files with PowerShell 7.4.18, ExifTool 13.66, and macOS 12.7.6.
Run it from the repository root in Zsh:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

The document preview left the files untouched. Applying the plan made the
same four changes in a Unicode directory:

```text
Report.doc -> Report.pdf
Letter-天空.pdf -> Letter-天空.docx
Data.xls -> Data.xlsx
Slides.ppt -> Slides.pptx
```

Correct extensions kept their case. SHA-256 hashes and file sizes stayed
the same. Strict verification against the original manifest returned exit
code 0:

```text
Summary: files=14 missing=0 unexpected=0 skipped=0 excludedDirectories=1 excludedFiles=1
OK: all baseline file content copies are present.
```

The `Document` preset skipped `Scan.jpg`. A separate `Image` run identified it
as a PDF and renamed it to `Scan.pdf`. Ordinary ZIPs, unsupported variants,
and conflicting packages kept their names. In a separate collision test,
`Stop` blocked all renames and `SuffixByNumber` preserved three identical
copies as `Copy.pdf`, `Copy_2.pdf`, and `Copy_3.pdf`.

To repeat the document workflow, replace the paths below. Use a manifest
created **before** renaming and stored outside the directory. The example
excludes a subdirectory named `Protected`, as in the fixture.

```powershell
$path = "<directory>"
$manifestPath = "<original-manifest-path>"
./scripts/powershell/batch-correct-file-extensions.ps1 `
    -Path $path -FileType Document -Recurse -SkipCommonFiles `
    -ExcludeNames Protected -OnCollision Stop -WhatIf
```

Review warnings and resolve collisions before applying. Verify against the
same baseline afterward:

```powershell
./scripts/powershell/batch-correct-file-extensions.ps1 `
    -Path $path -FileType Document -Recurse -SkipCommonFiles `
    -ExcludeNames Protected -OnCollision Stop

./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify -Path $path -ManifestPath $manifestPath -Strict
$LASTEXITCODE
```

### Invalid cross-reference table: PDF regression

In the reported incident, the `%PDF-1.3` header agreed with ExifTool's `PDF`
and `application/pdf` fields. ExifTool exited with code 0 but reported
`Invalid xref table`. The cause remains unknown. The separate filename encoding
warning from the manual check is still fatal if the script encounters it.

To test the [skip policy](./README.md#correct-file-extensions), the regression
used two temporary PDFs with invalid flags after the first cross-reference
entry. Commands run from the repository root in Zsh on macOS 12.7.6 with
PowerShell 7.4.18 and ExifTool 13.66:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-batch-correct-file-extensions.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-exiftool-warnings.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-batch-prefix-file-dates.ps1
```

Preview reported both skips without changing any files. Apply kept
`Broken.pdf` and `Broken-天空.doc` unchanged and renamed the valid
`Report.doc` to `Report.pdf` in the same directory. SHA-256, file size and
strict manifest checks passed. These checks establish that the bytes stayed
the same, not that the PDFs were structurally sound.

## Image extensions: Correct mismatches

Recorded fixture run: PowerShell 7.4.18 on macOS with ExifTool 13.66. The test
created temporary files, previewed and applied the correction, then verified
the original manifest in strict mode. No personal files were used.

```powershell
./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

Preview and apply agreed on the new names. For example, the Extended WebP fixture
`Extended.jpg` became `Extended.webp`, and the HEIC fixture `天空.jpeg` became
`天空.heic`. Correctly named `.webp`, `.WEBP`, `.heic`, and `.HEIC` fixtures
kept their names. The script warned about the mislabeled MP4, ambiguous container
headers, and unknown signatures without renaming those files. SHA-256 hashes and
file sizes stayed the same, strict verification passed against the original
manifest, and a repeat run found nothing else to rename.

### IPTCDigest warnings: JPEG regression

On macOS 26.6.2 with PowerShell 7.6.4 and ExifTool 13.55, the regression
suite tested whether a stale IPTC digest blocked an otherwise valid JPEG
identification. It used two identical temporary JPEGs, not archive files.

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

The suite exited with code `0`. ExifTool reported `IPTCDigest is not current. XMP may be out of sync`
for both copies during preview and execution. Preview left both names intact.
Execution kept `Digest.JPG` and renamed `Mismatch.png` to `Mismatch.jpg`
as previewed. Strict verification against the original manifest passed,
including hashes, sizes, and copy counts. Mocked responses also confirmed
that `[x2]` was accepted and an accompanying error or unknown warning still
stopped the read.

### UserComment warnings: JPEG regression

On macOS 26.6.2 with PowerShell 7.6.4 and ExifTool 13.55, this test checked
whether an invalid EXIF comment encoding blocked a JPEG extension correction:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

The suite exited with code `0`. Preview and execution both reported
`Invalid EXIF text encoding for UserComment` on a temporary JPEG. ExifTool
succeeded and its file type and MIME type agreed with the signature. Preview
left `Comment.png` intact; execution renamed it to `Comment.jpg`. SHA-256,
size, and strict manifest checks passed. Mocked reads accepted both allowlisted
warnings together with `[x2]` but rejected other encoding warnings, errors,
stderr, nonzero exits, and incomplete format fields.

### GPSProcessingMethod warnings: JPEG regression

On macOS 26.6.2 with PowerShell 7.6.4 and ExifTool 13.55, this regression
checked whether a GPS text encoding warning blocked a valid extension correction:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

The suite exited with code `0`. ExifTool reported `Invalid EXIF text encoding for GPSProcessingMethod`
but returned `JPEG` and `image/jpeg`, matching the temporary file's signature.
Preview kept `GPS.png` intact. Execution reported the same warning and renamed
it to `GPS.jpg` as previewed. SHA-256, size, and strict manifest checks passed.

Mocked reads reported all three approved warnings together with `[x2]`.
Conflicting format evidence still prevented correction. An unapproved field
(`GPSAreaInformation`), explicit errors, stderr, nonzero exits, and missing
format fields still stopped the read.

### ICC profile length warnings: JPEG regression

On macOS 26.6.2 with PowerShell 7.6.4 and ExifTool 13.55, this suite checked
two temporary JPEGs whose 132-byte ICC profiles declared a length of 548 bytes:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

The suite exited with code `0`. Preview and execution both reported
`Bad length ICC_Profile (length 548)`. ExifTool succeeded, and `JPEG` and
`image/jpeg` agreed with the signatures. Preview changed nothing. Execution
kept `Profile.JPG` and renamed `ProfileMismatch.png` to `ProfileMismatch.jpg`.
SHA-256, size, and strict manifest checks passed. Neither profile was repaired.

Mocked reads accepted `Bad length ICC_Profile (length 132) [x2]` but stopped
on an additional `Bad ICC_Profile table (0 entries)` warning. Only the
[listed diagnostics](./README.md#correct-file-extensions) are recoverable.

### Malformed APP1 EXIF segments: JPEG regression

On macOS 26.6.2 with PowerShell 7.6.4 and ExifTool 13.55, this suite checked
extension correction on two temporary JPEGs with malformed EXIF headers:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

The suite exited with code `0`. ExifTool reported `Malformed APP1 EXIF segment`
but returned `JPEG` and `image/jpeg` consistent with both signatures. Preview
reported the warnings without renaming either file. Execution kept `Segment.jpeg`
and renamed `SegmentMismatch.png` to `SegmentMismatch.jpg` as previewed.
SHA-256, size, and strict manifest checks passed. The malformed metadata
remained intact. Format identification does not validate EXIF dates.

Mocked reads accepted the warning with `[x2]` alongside the other approved
warnings. An additional unknown warning or an explicit error with the same
text still stopped preflight.

### Photoshop IRB warning: JPEG regression

On macOS 12.7.6 with PowerShell 7.4.18 and ExifTool 13.66, all three
regressions passed. Commands run from the repository root in Zsh:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-exiftool-warnings.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-batch-prefix-file-dates.ps1
```

Two temporary JPEGs contained the same malformed Photoshop Image Resource
Block (IRB) in an APP13 segment. ExifTool reported
`Bad Photoshop IRB resource "BIM\x04"` and exited with code 0. Its `JPEG`
and `image/jpeg` fields agreed with both file signatures.

Preview reported both warnings without changing files. Apply kept
`Resource.jpg` and renamed `ResourceMismatch.png` to `ResourceMismatch.jpg`.
SHA-256, size, and strict manifest checks passed. The script did not repair
the IRB or validate the entire JPEG.

Mocked format reads accepted the exact warning with `[x2]` alongside other
approved warnings. A different resource, invalid count, unknown warning,
explicit error, or incomplete result still blocked preflight. The date
reader now applies a [separate eligibility check](#jpeg-capture-dates-photoshop-irb-warning).

### Improper EXIF header: Extended WebP regression

All three suites passed on macOS 12.7.6 with PowerShell 7.4.18 and ExifTool
13.66. Commands run from the repository root in Zsh:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-batch-correct-file-extensions.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-exiftool-warnings.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-batch-prefix-file-dates.ps1
```

Three temporary copies of an Extended WebP contained a JPEG-style prefix in
the EXIF chunk. ExifTool reported `[minor] Improper EXIF header` and exited
with code 0. Its `Extended WEBP` and `image/webp` fields agreed with the
RIFF/WEBP/VP8X signature.

Preview reported all three warnings without changing files. Apply kept
`Header.webp` and `Header-upper.WEBP` and renamed `HeaderMismatch.jpg` to
`HeaderMismatch.webp`. SHA-256, size and strict manifest checks passed.
The rename preserved the original bytes, including the improper header.
It did not establish that the metadata or the entire file was valid.

Mocked format reads accepted the warning with `[x2]` alongside other approved
warnings. Invalid counts, additional fatal diagnostics and incomplete results
still blocked preflight. The date reader rejected the same header warning.

### DocumentAncestors limit: PNG regression

In the reported incident, ExifTool returned `PNG`, `image/png` and exit code
`0` alongside the [Photoshop DocumentAncestors warning](./README.md#correct-file-extensions).
The signature matched PNG. That identifies the format without validating every chunk.

To test whether extension correction could continue, the regression used two
temporary copies of a PNG with 1,001 DocumentAncestors entries. All three suites
passed on macOS 12.7.6 with PowerShell 7.4.18 and ExifTool 13.66. Commands run
from the repository root in Zsh:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-batch-correct-file-extensions.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-exiftool-warnings.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File scripts/powershell/test/test-batch-prefix-file-dates.ps1
```

Preview reported both warnings without changing files. Apply kept `Ancestors.png`,
renamed `AncestorsMismatch.jpg` to `AncestorsMismatch.png` and processed the other
images. SHA-256, size and strict manifest checks passed. Mocked reads accepted
the exact warning with `[x2]` but rejected conflicting format evidence, unknown
warnings, explicit errors and nonzero exit codes.

### Real-world run: Correct image extensions recursively

Recorded on December 19, 2026, using Windows PowerShell on Windows 10. The directory
contained 1,637 files, including JPEG, PNG, WebP, HEIC, and video files. Some
image extensions did not match their contents. The original directory manifest
had already passed strict verification.

#### Set paths

Run the commands from the repository root. Use the manifest created before
filename normalization. Do not create a new baseline.

```powershell
$path = "C:\Example\Photos"
$manifestPath = "C:\Example\Manifests\photos-XYZ.manifest.json"
```

#### Preview extension correction

```powershell
./scripts/powershell/batch-correct-file-extensions.ps1 `
    -Path $path `
    -FileType All `
    -OnCollision Stop `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

Review the proposed corrections and warnings before applying. Stop on unexpected
errors or unresolved collisions.

#### Apply extension correction

```powershell
./scripts/powershell/batch-correct-file-extensions.ps1 `
    -Path $path `
    -FileType All `
    -OnCollision Stop `
    -SkipCommonFiles `
    -Recurse
```

The original run corrected two PNG images that had JPEG extensions. Observed
changes, with parent paths omitted:

```text
FA031082.jpeg -> FA031082.png
934B1DA1.jpeg -> 934B1DA1.png
```

Actual completion output:

```text
Task Complete! Renamed 2 file(s).
Elapsed: 11.5 s
```

The script warned about unsupported formats and conflicting identifications and
left those files unchanged.

#### Investigate format-identification warnings

Read-only diagnostics with ExifTool and `Format-Hex` identified three
representative cases:

| Original extension | File signature   | ExifTool FileType | MIMEType     |
|:-------------------|:-----------------|:------------------|:-------------|
| `.jpeg`            | `ftypheic`       | `HEIC`            | `image/heic` |
| `.jpg`             | `RIFF/WEBP/VP8X` | `Extended WEBP`   | `image/webp` |
| `.webp`            | `RIFF/WEBP/VP8X` | `Extended WEBP`   | `image/webp` |

The original implementation did not support HEIC and treated `Extended WEBP` as
a disagreement even when the signature and MIME type identified WebP.

Manual ExifTool diagnostics also produced filename encoding warnings. Passing
Unicode paths directly with `-charset filename=UTF8` subsequently caused
file-not-found errors on Windows. The script passes filenames through a UTF-8
argument stream instead of relying on native command-line filename encoding.

The updated utility recognizes `WEBP`, `WEBP (lossless)`, and `Extended WEBP`
as WebP and supports conservative HEIC identification. It preserves valid
extensions and their case, distinguishes unsupported formats from unknown
signatures, ambiguous evidence, and genuine disagreements, and still requires
agreement between the signature, ExifTool format, and MIME type. See
[Correct file extensions](./README.md#correct-file-extensions) for the current
rules.

#### Verify file contents against the original manifest

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify `
    -Path $path `
    -ManifestPath $manifestPath `
    -Strict

$LASTEXITCODE
```

Actual verification output after the original extension correction:

```text
Summary: files=1637 missing=0 unexpected=0 skipped=0 excludedDirectories=0 excludedFiles=0
OK: all baseline file content copies are present.
Elapsed: 11.6 s
0
```

#### Execution results

Strict verification confirmed that all baseline content copies remained present
and that there were no unexpected copies.

| Check                          | Observed result |
|:-------------------------------|:----------------|
| Original manifest file count   | 1,637           |
| Files renamed                  | 2               |
| Extension correction elapsed   | 11.5 s          |
| Missing content copies         | 0               |
| Unexpected content copies      | 0               |
| Strict verification elapsed    | 11.6 s          |
| Verification exit code         | 0               |

#### Repeat with the updated utility

The updated utility passed the [fixture checks](#image-extensions-correct-mismatches),
but no run against this real-world directory has been recorded. To check for HEIC
and Extended WebP files the original run left unchanged, preview again:

```powershell
./scripts/powershell/batch-correct-file-extensions.ps1 `
    -Path $path `
    -FileType All `
    -OnCollision Stop `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

If there are collisions, review them before choosing `-OnCollision SuffixByNumber`,
then preview with that policy. After reviewing the selected preview, rerun the
command without `-WhatIf` and verify against the same original manifest with
`-Strict`.

#### Notes

- Use `-FileType All` because this filter uses original extensions, not file contents.
- An unsupported format is not necessarily damaged. Format identification does not verify the entire file structure.
- Extension correction does not convert files or rewrite metadata.
- Correct extensions before metadata-based date prefixing, and keep the original manifest throughout normalization.
- The original apply and strict verification succeeded. The examples use generic paths; neither those commands nor the reusable preview examples were independently run with the substituted paths.

## Media filenames: Normalize recursively

These three Windows 10 runs used Windows PowerShell. Each run uppercased filename stems first, then applied different replacement rules. The commands preserved directory names and extension case. None of these runs verified file contents against a manifest.

**Choose one row** and set both variables for that run. Replace the example path with your own.

| Run | PowerShell setup |
|:----|:-----------------|
| [Images](#normalize-image-filenames-recursively) | `$path = "C:\Example\Images"; $type = "Image"` |
| [Audio](#normalize-audio-filenames-recursively) | `$path = "C:\Example\Audios"; $type = "Audio"` |
| [Video](#normalize-video-filenames-recursively) | `$path = "C:\Example\Videos"; $type = "Video"` |

Preview the uppercase conversion, then use only the replacement section for your selected type. **For each step, review the preview and rerun that command without `-WhatIf` before continuing.** Stop on unexpected results or collisions. Completed renames are not rolled back. See [PowerShell defaults and recovery limits](./README.md#powershell).

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -Mode Upper `
    -FileType $type `
    -Recurse `
    -WhatIf
```

Replacement rules run in order and match literal, case-sensitive substrings, including parts of longer words. Uppercasing first makes the image abbreviations match. Internal periods and leading or trailing underscores remain.

<a id="normalize-image-filenames-recursively"></a>

**Images: normalize separators and abbreviate names**

Replace hyphens, spaces, and parentheses with underscores, then abbreviate selected words. Review the abbreviations before applying them. This reusable example omits project-specific rules and was not independently run.

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Image `
    -Recurse `
    -ExcludeExtension `
    -Replace "-=_" `
    -Replace " =_" `
    -Replace "(=_" `
    -Replace ")=_" `
    -Replace "SCREENSHOT=S" `
    -Replace "PHOTO=P" `
    -Replace "ALPHA=A" `
    -Replace "BETA=B" `
    -WhatIf
```

**Observed:** Uppercase conversion succeeded. The original replacement batch renamed **967 files**. The [underscore preview](#collapse-consecutive-underscores) found no further changes.

Synthetic examples after normalization:

| Before | Expected after |
|:-------|:---------------|
| `alpha-20240708-0936-61.jpg` | `A_20240708_0936_61.jpg` |
| `2021-03-01 015043.jpg` | `2021_03_01_015043.jpg` |
| `screenshot 001.png` | `S_001.png` |
| `photo_123456_Y.jpg` | `P_123456_Y.jpg` |
| `beta-001.webp` | `B_001.webp` |
| `sample(1).png` | `SAMPLE_1_.png` |
| `sample___image.jpg` | `SAMPLE_IMAGE.jpg` |
| `sample-audio.mp3` | Unchanged |

<a id="normalize-audio-filenames-recursively"></a>

**Audio: normalize separators and parentheses**

Replace hyphens, spaces, and parentheses without abbreviating words.

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Audio `
    -Recurse `
    -ExcludeExtension `
    -Replace "-=_" `
    -Replace " =_" `
    -Replace "(=_" `
    -Replace ")=_" `
    -WhatIf
```

**Observed:** Both steps succeeded. [Underscore cleanup](#collapse-consecutive-underscores) took three passes. The first count was not recorded. The next two passes renamed 7 files and 1 file, respectively. The final preview found no further changes.

Synthetic examples after cleanup:

| Before | After |
|:-------|:------|
| `sample_20220903_44kHz_VBR_v01.aac` | `SAMPLE_20220903_44KHZ_VBR_V01.aac` |
| `sample-recording_20180530(1)(00-23-54).mp3` | `SAMPLE_RECORDING_20180530_1_00_23_54_.mp3` |
| `20240113-1328-Voice 005-test.audio.m4a` | `20240113_1328_VOICE_005_TEST.AUDIO.m4a` |
| `sample___audio.mp3` | `SAMPLE_AUDIO.mp3` |
| `sample____audio.wav` | `SAMPLE_AUDIO.wav` |
| `sample-image.jpg` | Unchanged |

<a id="normalize-video-filenames-recursively"></a>

**Video: replace hyphens and spaces**

Replace only hyphens and spaces. The recorded command applied these rules to the entire filename. Neither rule changes a supported video extension. To remove periods from stems in a different workflow, use [`-ExcludeExtension`](./README.md#replace-text-in-names) to protect the extension separator.

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Video `
    -Recurse `
    -Replace "-=_" `
    -Replace " =_" `
    -WhatIf
```

**Observed:** Both steps succeeded. Consecutive spaces produce consecutive underscores. This run did not include an underscore cleanup pass.

| Before | After |
|:-------|:------|
| `sample-video.mp4` | `SAMPLE_VIDEO.mp4` |
| `sample video.mkv` | `SAMPLE_VIDEO.mkv` |
| `sample-video 1080p.mp4` | `SAMPLE_VIDEO_1080P.mp4` |
| `sample.video-test.mov` | `SAMPLE.VIDEO_TEST.mov` |
| `sample-image.jpg` | Unchanged |

<a id="collapse-consecutive-underscores"></a>

**Collapse repeated underscores**

For images or audio, keep the same `$path` and `$type` from the [media setup](#media-filenames-normalize-recursively). Preview first:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType $type `
    -Recurse `
    -ExcludeExtension `
    -Replace "__=_" `
    -WhatIf
```

If the preview lists changes, rerun without `-WhatIf`, then preview again. A long run can take several passes: `A_____B` becomes `A___B`, then `A__B`, then `A_B`. Stop when the preview reports:

```text
No file names need changes.
```

## Image filenames: Prefix with metadata dates

Use Windows PowerShell on Windows 10 to prefix image filenames with their
selected dates recursively, resolve filename collisions without removing
content copies, and verify filename normalization.

The following operations were completed on December 9, 2026:

- Read image capture dates using ExifTool.
- Resolve Unicode filename and directory path encoding issues.
- Handle allowlisted, recoverable metadata warnings.
- Preserve valid metadata dates despite unrelated metadata warnings.
- Remove redundant valid date tokens from filename stems.
- Prefix filenames with the winning date.
- Insert `MET` or `NAM` date-source labels.
- Resolve eligible filename collisions using `SuffixBySize`.
- Preserve original file extensions and directory names.
- Preserve distinct files and identical content copies.
- Verify that no consecutive underscores remain in eligible image filenames.

Environment:

- OS: Windows 10
- Architecture: x64
- CPU: AMD Ryzen 7 1700X
- Shell: Windows PowerShell
- ExifTool: 13.66

Run the commands from the repository root.

**Set the paths**

```powershell
$path = "C:\Example\Images"
$manifestPath = "C:\Example\Manifests\Images-XYZ.manifest.json"
```

The manifest must already exist and contain a valid version 4 baseline
created before filename normalization.

Reuse the original manifest rather than creating a new one after renaming.

**Check ExifTool availability**

```powershell
exiftool -ver
```

Observed output:

```text
13.66
```

ExifTool must be available on PATH before using the ExifTool metadata reader.

**Handle recoverable metadata warnings**

The initial recursive preview failed when ExifTool returned the following
warning:

```text
Invalid EXIF text encoding for UserComment
```

A separate read-only metadata diagnostic confirmed that ExifTool could
still extract a valid EXIF capture date and returned exit code `0`.

The metadata reader was subsequently improved to use UTF-8 argument
streaming for Unicode filename handling and to distinguish recoverable
warnings from fatal diagnostics.

A subsequent preview encountered another warning:

```text
[minor] Unrecognized MakerNotes
```

A read-only diagnostic again confirmed that the required EXIF capture
date remained readable and that ExifTool returned exit code `0`.

The recoverable warning allowlist was extended accordingly.

The updated metadata reader accepts the following specific warnings:

| Warning | Behavior |
|:--------|:---------|
| `Invalid EXIF text encoding for UserComment` | Report warning and continue |
| `IPTCDigest is not current. XMP may be out of sync` | Report warning and continue |
| `[minor] Unrecognized MakerNotes` | Report warning and continue |

The reader also accepts the supported repetition-count suffixes, such
as `[x2]`, for these warnings.

All three warning types were observed and successfully handled during
the subsequent recursive preview.

The reader preserves usable date metadata instead of discarding it
because of an unrelated, allowlisted warning.

Other warnings, explicit errors, unexpected diagnostics, malformed
metadata responses, and nonzero ExifTool exit codes remain fatal.

The utility does not repair or rewrite embedded metadata.

**Resolve filename collisions**

The initial collision-detection preview used the default `Stop` policy:

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 `
    -Path $path `
    -FileType Image `
    -MetadataSource ExifTool `
    -DateSourceLabel `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

Metadata scanning completed, but two images produced the same
destination filename because they shared the same winning EXIF
capture timestamp.

Representative collision output with private paths replaced:

```text
Target collision: C:\Example\Images\20200606_150505_MET.jpg
  Source: C:\Example\Images\20200606_150504.jpg [EXIF:DateTimeOriginal]
  Source: C:\Example\Images\20200606_15050401.jpg [EXIF:DateTimeOriginal]
  Distinct content groups: 2
Elapsed: 26.8 s
Date prefix collision detected. No files were renamed.
```

The collision detector identified two distinct content groups.

Neither file was removed or overwritten.

Use `-OnCollision SuffixBySize` to resolve eligible filename collisions
while preserving all file contents and content copies.

| Suffix | Meaning |
|:-------|:--------|
| No suffix | Representative of a content group |
| `_ALT_01` | Representative of another distinct content group |
| `_ALT_02` | Representative of another distinct content group |
| `_DUP_01` | An identical content copy |
| `_DUP_02` | Another identical content copy |

For a collision group without an existing representative, the expected
result may include:

```text
20200606_150505_MET.jpg
20200606_150505_MET_ALT_01.jpg
```

These names illustrate the collision-resolution policy. The exact source
file assignments must be checked in the preview.

**Prefix image filenames**

Preview:

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 `
    -Path $path `
    -FileType Image `
    -MetadataSource ExifTool `
    -DateSourceLabel `
    -OnCollision SuffixBySize `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

Review the proposed filenames, selected date sources, metadata warnings,
and collision suffix assignments before applying the changes.

Apply:

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 `
    -Path $path `
    -FileType Image `
    -MetadataSource ExifTool `
    -DateSourceLabel `
    -OnCollision SuffixBySize `
    -SkipCommonFiles `
    -Recurse
```

The image date-prefix operation was reported successful after enabling
the `SuffixBySize` collision policy.

The total number of renamed files and the final execution elapsed time
were not recorded.

Example transformations based on observed metadata and synthetic filenames:

| Before | Expected after | Winning source |
|:-------|:---------------|:---------------|
| `20230415_0132_8.jpg` | `20191215_133921_MET_0132_8.jpg` | EXIF DateTimeOriginal |
| `SAMPLE.jpg` | `20160910_182118_MET_SAMPLE.jpg` | EXIF DateTimeOriginal |
| `20200812_015512_20200812_A_20200812_B.jpg` | `20200812_015512_NAM_A_B.jpg` | Filename |
| `PHOTO_20250714.jpg` | `20250714_NAM_PHOTO.jpg` | Filename |
| `20250714_NAM_PHOTO.jpg` | Unchanged | Filename |
| `20250714_MET_PHOTO.jpg` | Unchanged | Existing metadata label |

The filename-based examples assume that no higher-priority metadata
date changes the selected date.

These examples illustrate the expected behavior and are not a complete
record of the actual renamed files.

**Check for repeated underscores**

After the successful date-prefix operation, preview the replacement
of consecutive underscores in image filename stems:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType File `
    -FileType Image `
    -ExcludeExtension `
    -Replace "__=_" `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

Actual verification output:

```text
No file names need changes.
Elapsed: 982 ms
```

The preview confirmed that no eligible image filename stems contained
consecutive underscores requiring replacement.

No additional rename operation was necessary.

If a future preview identifies consecutive underscores, review the
proposed changes and apply the replacement:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -TargetType File `
    -FileType Image `
    -ExcludeExtension `
    -Replace "__=_" `
    -SkipCommonFiles `
    -Recurse
```

Repeat the preview and apply commands as necessary until no filenames
require changes.

The apply command was not executed in this recorded underscore
verification because the preview found no changes.

**Verify file integrity**

After completing filename normalization, verify the directory against
the original version 4 manifest:

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify `
    -Path $path `
    -ManifestPath $manifestPath `
    -Strict

$LASTEXITCODE
```

Expected verification output:

```text
Summary: files=3416 missing=0 unexpected=0 skipped=0 excludedDirectories=2 excludedFiles=8
OK: all baseline file content copies are present.
```

Expected exit code:

```text
0
```

Verification automatically reuses the directory and filename exclusions
recorded in the manifest.

There is no need to repeat `-SkipCommonFiles`.

Strict verification matches files by SHA-256 hash and byte size,
counting identical content copies.

The original baseline and the preceding image date normalization were
already verified successfully. Strict verification after this date-prefix
operation has not yet been recorded.

**Results**

The metadata-reader improvements, collision detection, collision
resolution, and final underscore verification were confirmed through
the real-world workflow.

| Operation | Result |
|:----------|:-------|
| ExifTool version | 13.66 |
| Unicode path handling | Successful |
| UserComment warning handling | Successful |
| IPTC digest warning handling | Successful |
| MakerNotes warning handling | Successful |
| Metadata scanning | Successful |
| Invalid date validation | Successful |
| Default collision detection | Successfully blocked conflicting targets |
| Collision-detection preview elapsed time | 26.8 s |
| Collision-resolution policy | `SuffixBySize` |
| Image date prefixing | Reported successful |
| Date-prefix renamed file count | Not recorded |
| Date-prefix execution elapsed time | Not recorded |
| Final underscore verification | Successful |
| Files requiring underscore replacement | 0 |
| Final underscore preview elapsed time | 982 ms |
| Additional underscore cleanup | Not required |
| Post-operation strict manifest verification | Not yet recorded |

**Notes**

- `batch-prefix-file-dates.ps1` operates on files only.
- `-FileType Image` selects supported image extensions case-insensitively.
- `-Recurse` includes files in non-excluded subdirectories.
- `-MetadataSource ExifTool` selects the ExifTool metadata reader.
- ExifTool is the default metadata reader.
- ExifTool receives paths through a UTF-8 argument stream.
- Unicode filenames and directory names are preserved.
- Valid EXIF DateTimeOriginal metadata takes priority for supported
  image formats.
- Without a priority metadata date, eligible metadata dates and
  filename dates follow the existing comparison rules.
- The script preserves the clock fields returned by metadata readers.
- Metadata timestamps are not implicitly converted to UTC.
- Every valid `YYYYMMDD` or `YYYYMMDD_HHMMSS` date token is removed
  from the original filename stem before adding the selected prefix.
- Invalid calendar dates remain unchanged and produce a warning.
- Numeric identifiers may resemble dates. Review the preview carefully.
- `-DateSourceLabel` inserts `MET` for metadata dates or `NAM` for
  filename dates.
- An existing `MET` label remains when the date prefix is unchanged,
  including during a filename-only run.
- The default separator is `_`.
- The date and time are separated by an underscore.
- `-OnCollision Stop` is the default collision policy.
- `-OnCollision SuffixBySize` resolves eligible naming collisions
  using `_ALT_nn` and `_DUP_nn`.
- Collision suffixes do not indicate that any file has been deleted.
- The collision policy preserves distinct content and identical
  content copies.
- Existing representatives are not unnecessarily renumbered.
- Unresolved destination collisions remain fatal.
- A fatal metadata error stops preflight before any file is renamed.
- `-WhatIf` previews changes without renaming files.
- Recoverable metadata warnings do not prevent successful processing.
- Do not globally suppress ExifTool warnings with `-m`.
- Do not repair embedded metadata as part of filename normalization.
- The script preserves the original file extension, including its
  period and case.
- `-SkipCommonFiles` is enabled by default and is specified explicitly
  for clarity.
- The default directory exclusion policy protects excluded subtrees.
- The underscore replacement command uses `-ExcludeExtension` to
  preserve the original extension.
- A single underscore replacement pass may not collapse all consecutive
  underscores.
- If the preview reports no changes, do not execute an unnecessary
  replacement operation.
- Stop after any unexpected result before proceeding to the next operation.
- Completed renames are not automatically rolled back after a runtime
  failure.
- Preserve the original manifest for subsequent integrity verification.
- Strict manifest verification checks content copies rather than
  original filenames.
- See [Prefix files with their dates](./README.md#prefix-files-with-their-dates),
  [Replace text in names](./README.md#replace-text-in-names),
  [Skip common files](./README.md#skip-common-files),
  [Exclude directory names](./README.md#exclude-directory-names), and
  [Create or verify a directory manifest](./README.md#create-or-verify-a-directory-manifest).

The original metadata diagnostics, collision-detection preview,
successful date-prefix operation, and final underscore verification
were recorded on Windows 10.

Private paths and selected filenames have been replaced with generic
examples.

The recorded collision-preview elapsed time and final underscore
verification output are preserved from the actual executions.

The final rename count, successful date-prefix execution elapsed time,
and post-operation strict manifest verification remain unrecorded.

## MotionPhoto JPEGs: Preserve capture dates

On macOS 26.6.2 with PowerShell 7.6.4 and ExifTool 13.55, this regression
checked whether a trailer warning blocked a valid image capture date:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-prefix-file-dates.ps1
```

The suite exited with code `0`. A synthetic JPEG declared a longer video than
its trailer contained. ExifTool reported `[minor] Error reading MotionPhoto video/mp4 from trailer`
and returned `DateTimeOriginal` of `2024:07:24 23:51:22`. Preview left
`photo_20230101.jpg` unchanged. Execution renamed it to
`20240724_235122_MET_photo.jpg`. Strict manifest checks passed after both runs,
confirming unchanged hashes, sizes, and copy counts, not video integrity.

Mocked reads also confirmed filename fallback (`NAM`) without an eligible
metadata date. The exact warning, including `[x2]`, was recoverable only on
successful reads without a blocking diagnostic.

## JPEG capture dates: Photoshop IRB warning

On macOS 12.7.6 with PowerShell 7.4.18 and ExifTool 13.66, all three
regressions exited with code 0. Commands run from the repository root in Zsh:

```zsh
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-batch-prefix-file-dates.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-exiftool-warnings.ps1
LC_ALL=en_US.UTF-8 pwsh -NoProfile -File ./scripts/powershell/test/test-batch-correct-file-extensions.ps1
```

The date suite used the same malformed APP13 resource as the extension
test, with EXIF `DateTimeOriginal` set to `2025:07:05 15:57:26`. Preview
reported `Bad Photoshop IRB resource "BIM\x04"` without renaming the file.
Apply kept the capture date. SHA-256, size, and strict manifest checks
passed after both runs. The resource remained unchanged, not repaired.

A separate run used two temporary JPEGs, one with that EXIF timestamp
and one without an embedded date. With `-MetadataSource ExifTool`,
`-DateSourceLabel`, `-OnCollision SuffixBySize`, and `-Recurse`, preview
and apply agreed:

```text
P2_01.jpg -> 20250705_155726_MET_P2_01.jpg [EXIF:DateTimeOriginal]
album_20250706.jpg -> 20250706_NAM_album.jpg [filename]
```

Mocked reads confirmed that valid EXIF took priority over earlier IPTC
and XMP dates. Without valid EXIF, either eligible fallback date blocked
the batch. The exact warning with `[x2]` was accepted, but an invalid count,
another resource identifier, or an additional fatal diagnostic still stopped
preflight.

## JPEG capture dates: ICC length and UserComment warnings

On macOS 26.6.2 with PowerShell 7.6.4 and ExifTool 13.55, this regression
checked whether two warnings prevented use of a valid capture date:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-prefix-file-dates.ps1
```

The suite exited with code `0`. For a temporary JPEG, ExifTool returned
`DateTimeOriginal` of `2021:07:09 12:15:41` alongside both warnings:

- `Invalid EXIF text encoding for UserComment`
- `Bad length ICC_Profile (length 548)`

Preview reported both warnings and kept `portrait_20200101.jpg` intact.
Execution reported both again and renamed it to `20210709_121541_MET_portrait.jpg`.
Strict manifest verification passed after each run: SHA-256 hashes, byte sizes,
and copy counts were unchanged. The rename neither validated nor repaired the profile.

Mocked reads covered a different length, the `[x2]` suffix, and filename fallback
(`NAM`) without an eligible date. An additional `Bad ICC_Profile table (0 entries)`
warning still blocked the read.

## Image filenames: Normalize dates and Unix timestamps

Use Windows PowerShell on Windows 10 to normalize calendar dates and Unix millisecond timestamps in image filenames recursively, then verify file integrity against an existing content-based directory manifest.

The following operations were successfully completed on December 8, 2026:

- Normalize supported calendar date formats to `YYYYMMDD`.
- Convert eligible 13-digit Unix millisecond timestamps to UTC `YYYYMMDD_HHMMSS`.
- Process image files recursively.
- Preserve original file extensions and directory names.
- Leave non-image files unchanged.
- Respect the default directory and common filename exclusion policies.
- Verify file contents and copy counts against the existing manifest using `-Strict`.

Environment:

- OS: Windows 10
- Architecture: x64
- CPU: AMD Ryzen 7 1700X
- Shell: Windows PowerShell

Run the commands from the repository root.

**Set the paths**

```powershell
$path = "C:\Example\Images"
$manifestPath = "C:\Example\Manifests\Images-XYZ.manifest.json"
```

The manifest must already exist and contain a valid version 4 baseline created before filename normalization.

Reuse the original manifest rather than creating a new one after renaming.

**Normalize dates and timestamps**

Preview:

```powershell
./scripts/powershell/batch-normalize-dates-in-names.ps1 `
    -Path $path `
    -TargetType File `
    -FileType Image `
    -ConvertUnixMilliseconds `
    -SkipCommonFiles `
    -Recurse `
    -WhatIf
```

Review the proposed transformations before applying them.

Apply:

```powershell
./scripts/powershell/batch-normalize-dates-in-names.ps1 `
    -Path $path `
    -TargetType File `
    -FileType Image `
    -ConvertUnixMilliseconds `
    -SkipCommonFiles `
    -Recurse
```

Observed execution output:

```text
Task Complete! Renamed 207 file(s).
Elapsed: 4.4 s
```

Example transformations using anonymized or synthetic filenames:

| Before | After |
|:-------|:------|
| `2022_10_27_201509.jpg` | `20221027_201509.jpg` |
| `SAMPLE_1682870037150.jpg` | `SAMPLE_20230430_155357.jpg` |
| `SAMPLE_1683191319138.jpg` | `SAMPLE_20230504_090839.jpg` |
| `SAMPLE_2023_07_17_20_50_50_XYZ_20231208_224012.702.jpg` | `SAMPLE_20230717_20_50_50_XYZ_20231208_224012.702.jpg` |
| `2020_08_12_015512_2020_08_12_A_2020_08_12_B.jpg` | `20200812_015512_20200812_A_20200812_B.jpg` |
| `25_0714.PNG` | `20250714.PNG` |
| `2025_0714.jpg` | `20250714.jpg` |
| `202507_14.jpg` | `20250714.jpg` |
| `1682870037150.mp3` | Unchanged |

**Verify against the existing manifest**

After filename normalization, verify the directory against the original manifest:

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify `
    -Path $path `
    -ManifestPath $manifestPath `
    -Strict

$LASTEXITCODE
```

Actual verification output:

```text
Summary: files=3416 missing=0 unexpected=0 skipped=0 excludedDirectories=2 excludedFiles=8
OK: all baseline file content copies are present.
Elapsed: 2 min 25 s
0
```

Verification automatically reuses the directory and filename exclusions recorded in the manifest. There is no need to repeat `-SkipCommonFiles`.

Strict verification confirms that all baseline content copies remain present and that no unexpected content copies exist within the scanned scope.

**Results**

Both filename normalization and strict content-based integrity verification completed successfully.

| Metric                     |        Result |
|:---------------------------|--------------:|
| Image files renamed        |           207 |
| Normalization elapsed time |         4.4 s |
| Files verified             |          3416 |
| Missing copies             |             0 |
| Unexpected copies          |             0 |
| Skipped items              |             0 |
| Excluded directories       |             2 |
| Excluded files             |             8 |
| Verification elapsed time  | 2 min 25 s    |
| Verification exit code     |             0 |

The successful verification confirms that filename normalization preserved all in-scope file contents and copy counts.

No new manifest was required.

**Notes**

- `-TargetType File` limits processing to files and is the default target type.
- `-FileType Image` selects supported image extensions case-insensitively.
- Media type selection uses the final file extension rather than intermediate periods or embedded extensions in the filename.
- `-Recurse` includes files in non-excluded subdirectories.
- `-WhatIf` previews changes without renaming files.
- `-SkipCommonFiles` is enabled by default and is specified explicitly for clarity.
- The default directory exclusion policy protects excluded subtrees automatically.
- The script preserves the original file extension, including its period and case.
- Leading `YY-MMDD` and `YY_MMDD` dates normalize to `YYYYMMDD`.
- Supported four-digit-year date formats include `YYYY_MM_DD`, `YYYY_MMDD`, and `YYYYMM_DD`.
- Multiple eligible calendar date occurrences in a filename can be normalized in a single execution.
- Invalid calendar dates remain unchanged with a warning.
- `-ConvertUnixMilliseconds` converts runs of exactly 13 consecutive ASCII digits to UTC `YYYYMMDD_HHMMSS`.
- Milliseconds are discarded during Unix timestamp conversion.
- Unix timestamps from the current UTC day or later remain unchanged with a warning.
- A 13-digit numeric identifier may resemble a Unix timestamp. Review the preview carefully.
- Different Unix timestamps within the same second may produce identical destination names.
- Hyphen-separated four-digit-year dates such as `YYYY-MM-DD` are not supported by the implementation used in this case.
- Date normalization does not remove redundant date tokens or move a selected date to the beginning of a filename.
- Use `batch-prefix-file-dates.ps1` for date prefixing and redundant date token removal.
- Destination collisions must be resolved before applying changes.
- Stop after any unexpected result before proceeding to the next operation.
- Completed renames are not automatically rolled back after a runtime failure.
- The existing version 4 manifest matches files by SHA-256 hash and byte size, counting identical content copies.
- Filename changes and directory reorganizations within the scanned scope do not cause strict verification to fail when file contents and copy counts remain unchanged.
- Verification is read-only and does not repair files.
- Excluded files, excluded directory contents, empty directories, and file permissions are outside content verification.
- Preserve the original manifest for subsequent integrity verification.
- See [Normalize dates in names](./README.md#normalize-dates-in-names), [Skip common files](./README.md#skip-common-files), [Exclude directory names](./README.md#exclude-directory-names), and [Create or verify a directory manifest](./README.md#create-or-verify-a-directory-manifest).

The original preview, normalization, and strict verification commands were confirmed successful. Private paths, filename prefixes, and selected example filenames have been replaced with generic examples.

The execution counts, elapsed times, verification output, and verification exit code are preserved from the actual run. Synthetic examples illustrate supported transformations but were not independently executed.

## Files and directories: Normalize dotted dates

The normalizer accepts `YYYY.M.D`, `YYYY.MM.D`, `YYYY.M.DD`, and `YYYY.MM.DD`
without a switch. Only the date changes. Invalid dates and dates before
`2005-01-01` stay in place with a warning.

On macOS 26.6.2 with PowerShell 7.6.4, I ran the regression suite on temporary
fixtures to compare preview and execution:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-normalize-dates-in-names.ps1
```

The suite exited with code `0`. With `-TargetType All -FileType Image -Recurse`,
preview and execution agreed: `party.2023.1.2.JPG` became `party.20230102.JPG`
and its parent `2023.12.2_婚礼` became `20231202_婚礼`. The text file kept its
name, the image fixture kept its size and SHA-256 hash, and a rerun found no changes.

## Files and directories: Normalize non-leading two-digit years

Ran the PowerShell regression suite on macOS with temporary fixtures to check that two-digit-year dates normalize in place:

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/test-batch-normalize-dates-in-names.ps1
```

The suite exited with code `0`. Preview left the fixtures untouched. On apply, `gee-26-0721.md` became `gee-20260721.md`, `gee_26_0721.MD` became `gee_20260721.MD`, and `archive-05_0101` became `archive-21050101` with `-Century 2100`. The checks confirmed unchanged file contents, no overwrites on collision, and no renames on a repeat run.

## Image filenames: Resolve same-second timestamp collisions

Two synthetic `.jpg` files had different Unix millisecond timestamps in their names that both convert to `20250828_162629` UTC. The default `-OnCollision Stop` would stop the batch. With PowerShell 7.4.18 on macOS Monterey 12.7.6, `-OnCollision SuffixByNumber` kept both files in an isolated fixture directory.

Set `$sample` to the fixture directory, then preview and review the names before applying:

```powershell
./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path $sample -FileType Image -ConvertUnixMilliseconds -OnCollision SuffixByNumber -WhatIf
./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path $sample -FileType Image -ConvertUnixMilliseconds -OnCollision SuffixByNumber
```

| Original                     | Preview and applied name        |
|:-----------------------------|:--------------------------------|
| `PROMPHOTO_1756398389206.jpg` | `PROMPHOTO_20250828_162629.jpg`   |
| `PROMPHOTO_1756398389282.jpg` | `PROMPHOTO_20250828_162629_2.jpg` |

The earlier timestamp kept the unsuffixed name, and the later one took `_2` before `.jpg`. A second preview found no changes. The allocator skips occupied names instead of overwriting them; see [Normalize dates in names](./README.md#normalize-dates-in-names) for the full rules.

## Sample filenames: Normalize names

Use Windows PowerShell or PowerShell 7. This recipe creates a uniquely named temporary directory and an empty sample file. Only apply the changes to that directory. Stop after any unexpected result: each pass operates on the names left by the preceding pass.

```powershell
$sample = New-Item -ItemType Directory -Path (Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
New-Item -ItemType File -Path (Join-Path $sample.FullName '25_0714-notes draft.md') | Out-Null
```

1. Preview the case conversion. After checking the preview, apply it to the sample:

   ```powershell
   ./scripts/powershell/batch-convert-name-case.ps1 -Path $sample.FullName -Mode Upper -WhatIf
   ./scripts/powershell/batch-convert-name-case.ps1 -Path $sample.FullName -Mode Upper
   ```

2. Replace the space in the resulting name with a hyphen:

   ```powershell
   ./scripts/powershell/batch-replace-name-text.ps1 -Path $sample.FullName -Replace " =-" -WhatIf
   ./scripts/powershell/batch-replace-name-text.ps1 -Path $sample.FullName -Replace " =-"
   ```

3. Expand the leading date, then list the result. The final name should be `20250714-NOTES-DRAFT.md`; the extension stays lowercase.

   ```powershell
   ./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path $sample.FullName -WhatIf
   ./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path $sample.FullName
   Get-ChildItem -LiteralPath $sample.FullName -Name
   ```

For directory names use `-TargetType Directory` on each pass. Omit `-Recurse` for immediate children. Other literal rules include `-Replace "_=-"` (underscore to hyphen) and `-Replace "PLACEHOLDER="` (remove that word). For an en dash between underscores, build the rule with `'_{0}_=_' -f [char]0x2013`.

## Track numbers: Add leading zeros

Use `batch-pad-numeric-filename-prefixes.ps1` to left-pad ASCII digits before the first literal,
case-sensitive separator. For example, `1S_A.mp3` becomes `001S_A.mp3` with
`-Separator S -Length 3`. Non-numeric prefixes are skipped. Longer prefixes,
extensions, and the remaining filename are preserved. Only files are renamed.

Windows PowerShell preview:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\scripts\powershell\batch-pad-numeric-filename-prefixes.ps1" -Path "E:\Music" -Separator S -Length 3 -Recurse -WhatIf
```

macOS preview:

```bash
pwsh -NoProfile -File "./scripts/powershell/batch-pad-numeric-filename-prefixes.ps1" -Path "/path/to/music" -Separator S -Length 3 -Recurse -WhatIf
```

Remove `-WhatIf` to rename files. `-PadChar` defaults to `0` and accepts one
filename-safe character. Omit `-Recurse` to process immediate files only.
Before any rename, the script checks the entire batch for duplicate targets
(case-insensitively) and existing targets. A conflict reports the paths and exits
with status `1`, including during previews. Runtime failures also exit with `1`;
renames completed before a runtime failure are not rolled back.

## Music libraries: Preview orphan LRC cleanup

`batch-remove-orphan-lrc-files.ps1` permanently deletes LRC files without a matching
audio filename in the same directory. Matching ignores case and the final
extension, but preserves spaces and punctuation. Audio contents are not inspected.
Supported extensions: `mp3`, `ogg`, `oga`, `opus`, `flac`, `wav`, `wave`, `m4a`,
`aac`, `wma`, `aif`, `aiff`, `aifc`, `ape`, `alac`, `wv`, `dsf`, and `dff`.

Preview in Windows PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\scripts\powershell\batch-remove-orphan-lrc-files.ps1" -Path "E:\Musics" -Recurse -WhatIf
```

Preview on macOS:

```bash
pwsh -NoProfile -File "./scripts/powershell/batch-remove-orphan-lrc-files.ps1" -Path "/path/to/music" -Recurse -WhatIf
```

Remove `-WhatIf` to permanently delete the listed files, bypassing Trash/Recycle Bin.
Omit `-Recurse` to inspect only immediate files. Hidden files are included.
Each directory is matched independently; audio in another directory does not keep
an LRC file. Directory links are not traversed, a linked root is rejected, and LRC
symbolic links are left untouched. Audio files and directories are never deleted.

The full scan finishes before deletion begins. Each deleted path and a final count
are logged. Success (including no orphans) returns `0`; scanning or deletion errors
return `1`. Deletion is not atomic: runtime failures can leave partial progress.
Do not change the directory contents while cleanup is running.

## Nginx error logs: Extract missing assets since a timestamp

Use Bash or zsh. This sample reads Nginx error lines from standard input and writes the result to the terminal; it does not need a live server or a log file.

```bash
printf '%s\n' \
  '2025/09/08 12:00:00 [error] open() "/assets/old.png" failed (2: No such file or directory)' \
  '2025/09/09 09:00:00 [error] open() "/assets/icon-10.png" failed (2: No such file or directory)' \
  '2025/09/09 10:00:00 [error] open() "/assets/icon-2.png" failed (2: No such file or directory)' |
  go -C scripts/go run ./extract-nginx-missing-files -sort -since="2025/09/09 09:00:00"
```

Expected output:

```text
/assets/icon-2.png
/assets/icon-10.png
```

The start time is inclusive and local. For a real error log, use `-in ../../nginx-error.log` instead of the pipeline. Add `-out ../../missing-files.log` only if you intend to write or replace that file.

## Website assets: Restore from access-log paths

Use this workflow for **request paths** from an access log, not the absolute filesystem paths produced by the error-log recipe. Work on a copy of the log. In VS Code, capture the part after `/asset` or `/assets` with this expression; keep only the first capture from matching lines, one path per line, in `log/in-asset.log`:

```regex
^.*?"(?:GET|POST|PUT|DELETE|HEAD|OPTIONS|PATCH)\s+//?assets?([^"\s]+)\s+HTTP/[\d.]+" .*$
```

Decode and deduplicate the paths. This writes or replaces `log/out-asset.log`:

```bash
go -C scripts/go run ./dedupe-decode -in ../../log/in-asset.log -out ../../log/out-asset.log
```

Inspect the list before copying. Choose existing source and destination directories and preview the relative paths with [batch-copy-listed-files.ps1](./powershell/batch-copy-listed-files.ps1). If a target exists, leave it untouched unless you intend to replace it; preview again with `-Force` for that case. Remove `-WhatIf` only after reviewing the preview, then compare the copied paths with your list.

```powershell
powershell.exe -NoProfile -File ".\scripts\powershell\batch-copy-listed-files.ps1" -SourceRoot "<source>" -DestinationRoot "<destination>" -FileList ".\log\out-asset.log" -WhatIf
```

## Website links: Check and save a report

From Bash or zsh, use a site you maintain. This example assumes `log/` already exists. The command prints results while checking and replaces the named report after the crawl:

```bash
go -C scripts/go run ./check-web-links \
  -url="https://blog.mazey.net/" \
  -reportPath="../../log/MAZEY_LINKS_09.log"
```

Read the final summary in the report and inspect any failed URLs. See the [link checker reference](./go/check-web-links/README.md) to filter reported resource types or include skipped URLs.
