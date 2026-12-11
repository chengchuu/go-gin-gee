# Script playground

Use the [CLI reference](./README.md) to build a command. Use this playground to record what worked. The examples below assume the repository root unless noted.

After a successful run, append a case under a heading that names the goal and link it in the table of contents. Include the situation, OS and shell, command you ran, and result you observed. Redact credentials and private paths. If you ran only a preview, record what it showed, not what an actual run would change.

For new PowerShell runs, [directory exclusions](./README.md#exclude-directory-names) are on by default in all 10 utilities. Use `-NoDefaultExclusions` to disable the built-in directory list. File renamers and new manifests also [skip common filenames](./README.md#skip-common-files) by default. To include those files, call the script from a PowerShell session with `-SkipCommonFiles:$false`. Manifest verification uses the directory and filename exclusions saved in the baseline, even if it was created before the defaults changed.

The current utilities print an `Elapsed:` line after previews, no-op runs, and ordinary failures or successful runs. The recorded commands and output below reflect the versions used for those runs.

<!-- omit from toc -->
## Table of contents

- [Normalize directory names recursively](#normalize-directory-names-recursively)
  - [Set the directory normalization paths](#set-the-directory-normalization-paths)
  - [Convert directory names to uppercase](#convert-directory-names-to-uppercase)
  - [Normalize directory name separators](#normalize-directory-name-separators)
  - [Verify consecutive underscores in directory names](#verify-consecutive-underscores-in-directory-names)
  - [Verify integrity after directory normalization](#verify-integrity-after-directory-normalization)
  - [Directory normalization results](#directory-normalization-results)
  - [Directory normalization notes](#directory-normalization-notes)
- [Prefix image filenames with metadata dates](#prefix-image-filenames-with-metadata-dates)
  - [Set the target directory and manifest path](#set-the-target-directory-and-manifest-path)
  - [Check ExifTool availability](#check-exiftool-availability)
  - [Handle recoverable metadata warnings](#handle-recoverable-metadata-warnings)
  - [Detect and resolve filename collisions](#detect-and-resolve-filename-collisions)
  - [Prefix image filenames](#prefix-image-filenames)
  - [Verify consecutive underscores](#verify-consecutive-underscores)
  - [Verify file integrity](#verify-file-integrity)
  - [Date prefix results](#date-prefix-results)
  - [Date prefix notes](#date-prefix-notes)
- [Normalize dates and Unix timestamps in image filenames](#normalize-dates-and-unix-timestamps-in-image-filenames)
  - [Set the target directory and manifest path](#set-the-target-directory-and-manifest-path-1)
  - [Normalize image filename dates](#normalize-image-filename-dates)
  - [Verify file integrity against the existing manifest](#verify-file-integrity-against-the-existing-manifest)
  - [Date normalization results](#date-normalization-results)
  - [Date normalization notes](#date-normalization-notes)
- [Create and strictly verify a content-based directory manifest](#create-and-strictly-verify-a-content-based-directory-manifest)
  - [Set the paths](#set-the-paths)
  - [Create the manifest](#create-the-manifest)
  - [Verify the manifest in strict mode](#verify-the-manifest-in-strict-mode)
  - [Content-based verification results](#content-based-verification-results)
  - [Content-based verification notes](#content-based-verification-notes)
- [Normalize image filenames recursively](#normalize-image-filenames-recursively)
  - [Set the image directory](#set-the-image-directory)
  - [Convert image filename stems to uppercase](#convert-image-filename-stems-to-uppercase)
  - [Normalize separators and abbreviate common names](#normalize-separators-and-abbreviate-common-names)
  - [Verify consecutive underscores](#verify-consecutive-underscores-1)
  - [Image normalization results](#image-normalization-results)
  - [Image normalization notes](#image-normalization-notes)
- [Normalize audio filenames recursively](#normalize-audio-filenames-recursively)
  - [Set the target directory](#set-the-target-directory)
  - [Convert filename stems to uppercase](#convert-filename-stems-to-uppercase)
  - [Replace hyphens, spaces, and parentheses](#replace-hyphens-spaces-and-parentheses)
  - [Collapse consecutive underscores](#collapse-consecutive-underscores)
  - [Results](#results)
  - [Notes](#notes)
- [Create and verify a directory manifest](#create-and-verify-a-directory-manifest)
  - [Set the paths](#set-the-paths-1)
  - [Create the manifest](#create-the-manifest-1)
  - [Verify the directory](#verify-the-directory)
  - [Results](#results-1)
  - [Notes](#notes-1)
- [Replace hyphens in immediate directory names](#replace-hyphens-in-immediate-directory-names)
- [Normalize video filenames recursively](#normalize-video-filenames-recursively)
  - [Set the target directory](#set-the-target-directory-1)
  - [Convert filename stems to uppercase](#convert-filename-stems-to-uppercase-1)
  - [Replace hyphens and spaces](#replace-hyphens-and-spaces)
  - [Results](#results-2)
  - [Notes](#notes-2)
- [Extract missing assets since a timestamp](#extract-missing-assets-since-a-timestamp)
- [Normalize names in a sample directory](#normalize-names-in-a-sample-directory)
- [Pad track numbers](#pad-track-numbers)
- [Preview a music library cleanup](#preview-a-music-library-cleanup)
- [Find empty directory trees](#find-empty-directory-trees)
- [Restore assets from an access-log path list](#restore-assets-from-an-access-log-path-list)
- [Save a deployed site's link report](#save-a-deployed-sites-link-report)

## Normalize directory names recursively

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

### Set the directory normalization paths

```powershell
$path = "C:\Example\Directory"
$manifestPath = "C:\Example\Manifests\Directory-XYZ.manifest.json"
```

The manifest must already exist and contain a valid version 4 baseline
created before filename and directory normalization.

Reuse the original manifest rather than creating a new one after
renaming directories.

### Convert directory names to uppercase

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

### Normalize directory name separators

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

### Verify consecutive underscores in directory names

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

### Verify integrity after directory normalization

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

### Directory normalization results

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

### Directory normalization notes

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

## Prefix image filenames with metadata dates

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

### Set the target directory and manifest path

```powershell
$path = "C:\Example\Images"
$manifestPath = "C:\Example\Manifests\Images-XYZ.manifest.json"
```

The manifest must already exist and contain a valid version 4 baseline
created before filename normalization.

Reuse the original manifest rather than creating a new one after renaming.

### Check ExifTool availability

```powershell
exiftool -ver
```

Observed output:

```text
13.66
```

ExifTool must be available on PATH before using the ExifTool metadata reader.

### Handle recoverable metadata warnings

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

### Detect and resolve filename collisions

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

### Prefix image filenames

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

### Verify consecutive underscores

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

### Verify file integrity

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

### Date prefix results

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

### Date prefix notes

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

## Normalize dates and Unix timestamps in image filenames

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

### Set the target directory and manifest path

```powershell
$path = "C:\Example\Images"
$manifestPath = "C:\Example\Manifests\Images-XYZ.manifest.json"
```

The manifest must already exist and contain a valid version 4 baseline created before filename normalization.

Reuse the original manifest rather than creating a new one after renaming.

### Normalize image filename dates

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

### Verify file integrity against the existing manifest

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

### Date normalization results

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

### Date normalization notes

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

## Create and strictly verify a content-based directory manifest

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

### Set the paths

```powershell
$path = "C:\Example\Directory"
$manifestDir = "C:\Example\Manifests"
$manifestPath = Join-Path $manifestDir "Directory-$(Get-Date -Format 'yyyyMMdd-HHmmss').manifest.json"
```

The manifest directory must already exist and should be outside the target directory.

The `yyyyMMdd-HHmmss` timestamp format reduces filename conflicts when creating multiple manifests on the same day.

### Create the manifest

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

### Verify the manifest in strict mode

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

### Content-based verification results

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

### Content-based verification notes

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

## Normalize image filenames recursively

Use Windows PowerShell on Windows 10 to normalize image filenames in a directory and its subdirectories.

The following operations were successfully applied:

- Convert filename stems to uppercase.
- Replace hyphens (`-`) with underscores (`_`).
- Replace spaces (` `) with underscores (`_`).
- Replace opening parentheses (`(`) with underscores (`_`).
- Replace closing parentheses (`)`) with underscores (`_`).
- Abbreviate selected filename substrings.
- Verify that no consecutive underscores remain.
- Preserve original file extensions and directory names.
- Leave non-image files unchanged.
- Respect the default directory exclusion policy.

Run the commands from the repository root.

### Set the image directory

```powershell
$path = "C:\Example\Images"
```

### Convert image filename stems to uppercase

Preview:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -Mode Upper `
    -FileType Image `
    -Recurse `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -Mode Upper `
    -FileType Image `
    -Recurse
```

### Normalize separators and abbreviate common names

Preview:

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

Apply:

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
    -Replace "BETA=B"
```

Replacement rules are applied sequentially in the specified order.

### Verify consecutive underscores

Preview:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Image `
    -Recurse `
    -ExcludeExtension `
    -Replace "__=_" `
    -WhatIf
```

If the preview identifies remaining consecutive underscores, apply the replacement:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Image `
    -Recurse `
    -ExcludeExtension `
    -Replace "__=_"
```

Repeat the preview and apply commands as necessary until the preview reports:

```text
No file names need changes.
```

In the verified case, the final preview reported no remaining consecutive underscores, so no additional cleanup execution was necessary at that stage.

### Image normalization results

The uppercase conversion and text replacement operations completed successfully on Windows 10.

The original text replacement batch renamed 967 files. That execution included additional project-specific abbreviation rules that have been omitted from this reusable example.

Actual execution output:

```text
Task Complete! Renamed 967 file(s).
```

Final underscore verification output:

```text
No file names need changes.
```

| Operation | Result |
|:----------|:-------|
| Uppercase conversion | Successful |
| Separator normalization | Successful |
| Custom abbreviation rules | Successful |
| Original text replacement batch | 967 files renamed |
| Final underscore preview | 0 files requiring changes |

Example transformations using synthetic filenames:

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

### Image normalization notes

- `-FileType Image` selects files by their supported image extensions, case-insensitively.
- Supported extensions include `jpg`, `jpeg`, `png`, `gif`, `webp`, `bmp`, `tif`, `tiff`, `heic`, `heif`, `svg`, and `avif`.
- `-Recurse` includes files in non-excluded subdirectories.
- `-WhatIf` previews changes without renaming files.
- `-ExcludeExtension` preserves the original file extension, including its period and case.
- Case conversion affects English letters without modifying Chinese characters.
- Uppercase conversion must precede the abbreviation rules because text replacement is case-sensitive.
- Text replacement is literal substring matching, not whole-word or regular expression matching.
- Review abbreviation rules carefully because they may also modify parts of longer words.
- Internal periods remain unchanged.
- Leading and trailing underscores are not removed.
- Consecutive underscores may require multiple replacement passes.
- Stop after any unexpected result before proceeding to the next operation.
- The default directory exclusion policy protects excluded subtrees automatically. See [Exclude directory names](./README.md#exclude-directory-names).
- The scripts check for destination collisions before renaming, including during previews.
- The scripts attempt to restore unfinished renames after a caught error. Completed renames are not undone.
- Current content-based verification accepts renames and moves within the scanned scope when file bytes and copy counts are unchanged.
- Preserve previous manifests and create a new timestamped baseline after completing filename normalization if needed.

The original filename normalization commands and final underscore verification were confirmed successful. The examples above retain a reduced set of replacement rules for general reuse. This reduced command has not been independently executed. File-content integrity verification was not part of this verified case.

## Normalize audio filenames recursively

Use Windows PowerShell on Windows 10 to normalize audio filenames in a directory and its subdirectories.

The following operations were successfully applied:

- Convert filename stems to uppercase.
- Replace hyphens (`-`) with underscores (`_`).
- Replace spaces (` `) with underscores (`_`).
- Replace opening parentheses (`(`) with underscores (`_`).
- Replace closing parentheses (`)`) with underscores (`_`).
- Collapse consecutive underscores into a single underscore.
- Preserve original file extensions and directory names.
- Leave non-audio files unchanged.
- Respect the default directory exclusion policy.

Run the commands from the repository root.

### Set the target directory

```powershell
$path = "C:\Example\Audios"
```

### Convert filename stems to uppercase

Preview:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -Mode Upper `
    -FileType Audio `
    -Recurse `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -Mode Upper `
    -FileType Audio `
    -Recurse
```

### Replace hyphens, spaces, and parentheses

Preview:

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

Apply:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Audio `
    -Recurse `
    -ExcludeExtension `
    -Replace "-=_" `
    -Replace " =_" `
    -Replace "(=_" `
    -Replace ")=_"
```

### Collapse consecutive underscores

Preview:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Audio `
    -Recurse `
    -ExcludeExtension `
    -Replace "__=_" `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Audio `
    -Recurse `
    -ExcludeExtension `
    -Replace "__=_"
```

Repeat the preview and apply commands as necessary until the preview reports:

```text
No file names need changes.
```

A single literal replacement pass does not necessarily collapse all consecutive underscores.

For example:

```text
A_____B
A___B
A__B
A_B
```

### Results

All three normalization operations completed successfully on Windows 10.

Example transformations using synthetic filenames:

| Before | After |
|:-------|:------|
| `sample_20220903_44kHz_VBR_v01.aac` | `SAMPLE_20220903_44KHZ_VBR_V01.aac` |
| `sample-recording_20180530(1)(00-23-54).mp3` | `SAMPLE_RECORDING_20180530_1_00_23_54_.mp3` |
| `20240113-1328-Voice 005-test.audio.m4a` | `20240113_1328_VOICE_005_TEST.AUDIO.m4a` |
| `sample___audio.mp3` | `SAMPLE_AUDIO.mp3` |
| `sample____audio.wav` | `SAMPLE_AUDIO.wav` |
| `sample-image.jpg` | Unchanged |

The underscore cleanup required three execution passes.

| Pass | Files renamed |
|:-----|--------------:|
| First pass | Not recorded |
| Second pass | 7 |
| Third pass | 1 |
| Final preview | 0 |

Final verification output:

```text
No file names need changes.
```

The final preview confirmed that no consecutive underscores remained in eligible audio filename stems.

### Notes

- `-FileType Audio` selects files by their supported audio extensions, case-insensitively.
- `-Recurse` includes files in non-excluded subdirectories.
- `-WhatIf` previews changes without renaming files.
- `-ExcludeExtension` preserves the original file extension, including its period and case.
- Case conversion affects English letters without modifying Chinese characters.
- Internal periods remain unchanged.
- Leading and trailing underscores are not removed.
- Multiple replacement rules are applied sequentially in the specified order.
- Text replacement is literal and case-sensitive, not a regular expression.
- Consecutive underscores may require multiple replacement passes.
- Stop after any unexpected result before proceeding to the next operation.
- The default directory exclusion policy protects excluded subtrees automatically. See [Exclude directory names](./README.md#exclude-directory-names).
- The scripts check for destination collisions before renaming.
- The scripts attempt to restore unfinished renames after a caught error. Completed renames are not undone.
- Current content-based verification accepts renames and moves within the scanned scope when file bytes and copy counts are unchanged.
- Create a new timestamped directory manifest after completing filename normalization if a new integrity baseline is needed.

The filename normalization commands and final underscore cleanup preview were confirmed successful. File-content integrity verification was not part of this verified case.

## Create and verify a directory manifest

Use Windows PowerShell on Windows 10 to create a recursive directory manifest and verify file integrity against the saved baseline.

Run the commands from the repository root.

### Set the paths

```powershell
$path = "C:\Example\Directory"
$manifestPath = "C:\Example\Directory-$(Get-Date -Format 'yyyyMMdd-HHmmss').manifest.json"
```

The timestamp includes the date, hours, minutes, and seconds to reduce filename conflicts when creating multiple manifests on the same day.

### Create the manifest

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Create `
    -Path $path `
    -ManifestPath $manifestPath

$LASTEXITCODE
```

### Verify the directory

```powershell
./scripts/powershell/directory-manifest.ps1 `
    -Mode Verify `
    -Path $path `
    -ManifestPath $manifestPath

$LASTEXITCODE
```

Reuse the original `$manifestPath` when verifying the directory.

### Results

Both manifest creation and verification completed successfully on Windows 10 with the earlier path-based manifest. The output below records that run, not the current content-based output.

| Metric                 | Result |
|:-----------------------|-------:|
| Files inventoried      | 3424   |
| Excluded directories   | 2      |
| Skipped items          | 0      |
| Missing files          | 0      |
| Unexpected files       | 0      |
| Changed files          | 0      |
| Timestamp-only changes | 0      |
| Create exit code       | 0      |
| Verify exit code       | 0      |

Verification output:

```text
Summary: files=3424 missing=0 unexpected=0 changed=0 timestampOnly=0 skipped=0 excludedDirectories=2
OK: regular file paths and contents match.
```

### Notes

- Scanning is always recursive.
- The default directory exclusion policy applies automatically.
- Excluded directory subtrees are not scanned or hashed.
- The current manifest records original relative and absolute paths, file sizes, UTC modification timestamps, SHA-256 hashes, total file size, and effective exclusions. Verification matches by content and counts identical copies; paths and timestamps are informational.
- Verification reuses the exclusions recorded in the manifest.
- New baselines [skip common files by default](./README.md#skip-common-files). Use `-SkipCommonFiles:$false` to include them. The recorded run predates this default.
- Existing manifests are never overwritten.
- Store the manifest outside the target directory.
- Verification is read-only and does not repair files.
- Keep the directory contents stable during scanning.
- Both creation and verification read every in-scope regular file in full.
- See [Exclude directory names](./README.md#exclude-directory-names) for default exclusions and customization options.

The successful run used the `yyyyMMdd` timestamp format. The examples above use the improved `yyyyMMdd-HHmmss` format, which has not yet been verified in a subsequent run.

## Replace hyphens in immediate directory names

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

## Normalize video filenames recursively

Use Windows PowerShell on Windows 10 to normalize video filenames in a directory and its subdirectories.

The following operations were successfully applied:

- Convert filename stems to uppercase.
- Replace hyphens (`-`) with underscores (`_`).
- Replace spaces with underscores (`_`).
- Preserve file extensions and directory names.
- Leave non-video files unchanged.

Run the commands from the repository root.

### Set the target directory

```powershell
$path = "C:\Example\Videos"
```

### Convert filename stems to uppercase

Preview:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -Mode Upper `
    -FileType Video `
    -Recurse `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-convert-name-case.ps1 `
    -Path $path `
    -Mode Upper `
    -FileType Video `
    -Recurse
```

The current script uses temporary filenames when applying changes, but `-WhatIf` shows only the original path and final name for each item.

### Replace hyphens and spaces

Preview:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Video `
    -Recurse `
    -Replace "-=_" `
    -Replace " =_" `
    -WhatIf
```

Apply:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path $path `
    -FileType Video `
    -Recurse `
    -Replace "-=_" `
    -Replace " =_"
```

### Results

Both rename operations completed successfully on Windows 10.

Example transformations:

| Before | After |
|:-------|:------|
| `sample-video.mp4` | `SAMPLE_VIDEO.mp4` |
| `sample video.mkv` | `SAMPLE_VIDEO.mkv` |
| `sample-video 1080p.mp4` | `SAMPLE_VIDEO_1080P.mp4` |
| `sample.video-test.mov` | `SAMPLE.VIDEO_TEST.mov` |
| `sample-image.jpg` | Unchanged |

### Notes

- `-FileType Video` limits processing to supported video extensions.
- `-Recurse` includes files in subdirectories.
- `-WhatIf` previews changes without renaming files.
- Multiple replacement rules are applied in the specified order.
- Consecutive spaces produce consecutive underscores.
- Stop after any unexpected result before proceeding to the next operation.
- The current scripts try to restore unfinished renames after a caught error. Completed renames are not undone; see the [recovery limits](./README.md#powershell).
- For a separate preview that removes periods from stems without changing extensions, see `-ExcludeExtension` in the [CLI reference](./README.md#powershell). That operation was not part of this Windows 10 run.

The current text replacement script applies rules to the entire filename,
including the extension. Do not use `-Replace ".="` to remove periods,
because it would also remove the extension separator.

The `-ExcludeExtension` parameter is not currently supported.
Removing periods from filename stems remains outside this verified case.

## Extract missing assets since a timestamp

Use Bash or zsh. This sample reads Nginx error lines from standard input and writes the result to the terminal; it does not need a live server or a log file.

```bash
printf '%s\n' \
  '2025/09/08 12:00:00 [error] open() "/assets/old.png" failed (2: No such file or directory)' \
  '2025/09/09 09:00:00 [error] open() "/assets/icon-10.png" failed (2: No such file or directory)' \
  '2025/09/09 10:00:00 [error] open() "/assets/icon-2.png" failed (2: No such file or directory)' |
  go run ./scripts/extract-nginx-missing-files -sort -since="2025/09/09 09:00:00"
```

Expected output:

```text
/assets/icon-2.png
/assets/icon-10.png
```

The start time is inclusive and local. For a real error log, use `-in nginx-error.log` instead of the pipeline. Add `-out missing-files.log` only if you intend to write or replace that file.

## Normalize names in a sample directory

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

## Pad track numbers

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

## Preview a music library cleanup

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

## Find empty directory trees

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

The scan finishes before any deletion. The script rechecks each candidate before
deleting it. A scan or deletion error returns status `1`. Deletions completed
before an error remain in effect. Keep the directory tree stable during cleanup.

## Restore assets from an access-log path list

Use this workflow for **request paths** from an access log, not the absolute filesystem paths produced by the error-log recipe. Work on a copy of the log. In VS Code, capture the part after `/asset` or `/assets` with this expression; keep only the first capture from matching lines, one path per line, in `log/in-asset.log`:

```regex
^.*?"(?:GET|POST|PUT|DELETE|HEAD|OPTIONS|PATCH)\s+//?assets?([^"\s]+)\s+HTTP/[\d.]+" .*$
```

Decode and deduplicate the paths. This writes or replaces `log/out-asset.log`:

```bash
go run ./scripts/dedupe-decode -in log/in-asset.log -out log/out-asset.log
```

Inspect the list before copying. Choose existing source and destination directories and preview the relative paths with [batch-copy-listed-files.ps1](./powershell/batch-copy-listed-files.ps1). If a target exists, leave it untouched unless you intend to replace it; preview again with `-Force` for that case. Remove `-WhatIf` only after reviewing the preview, then compare the copied paths with your list.

```powershell
powershell.exe -NoProfile -File ".\scripts\powershell\batch-copy-listed-files.ps1" -SourceRoot "<source>" -DestinationRoot "<destination>" -FileList ".\log\out-asset.log" -WhatIf
```

## Save a deployed site's link report

From Bash or zsh, use a site you maintain. This example assumes `log/` already exists. The command prints results while checking and replaces the named report after the crawl:

```bash
go run ./scripts/check-web-links \
  -url="https://blog.mazey.net/" \
  -reportPath="log/MAZEY_LINKS_09.log"
```

Read the final summary in the report and inspect any failed URLs. See the [link checker reference](./check-web-links/README.md) to filter reported resource types or include skipped URLs.
