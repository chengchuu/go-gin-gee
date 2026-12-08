# PowerShell file date prefix plan

**Status:** Proposed. This plan does not authorize implementation or renaming files.

## Goal

Add `scripts/powershell/batch-prefix-file-dates.ps1` to select one date per file, put it at the start of the filename, and remove the other recognized date tokens from the stem. Keep the existing [date normalizer](../scripts/powershell/batch-normalize-dates-in-names.ps1) unchanged: it formats dates where they already appear.

The new command renames files only. It does not rename directories, rewrite metadata or contents, or use filesystem creation or modification times as a fallback.

## Date selection

1. **Use a valid priority date first.** Image Date Taken always wins: EXIF `DateTimeOriginal` in ExifTool or `System.Photo.DateTaken` in Windows Shell. In ExifTool mode, the first valid QuickTime date for a supported video or M4A file also wins, even if the filename has an earlier date. See [Metadata source](#metadata-source) for the tag order.
2. **Without a priority date, choose the earliest valid candidate.** Consider every valid date in the original filename stem. For ExifTool images, also consider [IPTC Date Created](https://www.iptc.org/std/photometadata/specification/IPTC-PhotoMetadata-2023.1.html#date-created). For Windows Shell videos, also consider `System.Media.DateEncoded`. Either the filename or the applicable metadata field can win. Initially recognize `YYYYMMDD` and `YYYYMMDD_HHMMSS` in stems, using digit boundaries and strict calendar and clock validation. Treat a full timestamp as one token. Compare calendar days first; for candidates on the same day, use the earliest valid timestamp if there is one. Otherwise use `YYYYMMDD`. Do not invent midnight for date-only values or fill in an unknown month or day.
3. If no source yields a valid date, leave the file unchanged. Report invalid tokens without removing them. Distinguish missing metadata from a failed metadata read; fail preflight on a read error instead of silently changing the source of truth.

Keep the date and clock fields reported by the reader, omit fractional seconds, and do not infer or apply a time-zone offset. `DateTimeOriginal` is a capture-time signal, not proof that the camera clock was correct. The [Windows Date Taken metadata policy](https://learn.microsoft.com/en-us/windows/win32/wic/-wic-photoprop-system-photo-datetaken) can consult other fields, and [DateEncoded](https://learn.microsoft.com/en-us/windows/win32/properties/props-system-media-dateencoded) describes encoding, not capture. The two readers may choose different dates for the same file.

## Name construction

- Preserve the final extension exactly. Remove all recognized valid date tokens from the stem, including the winner at its old position. For a removed token between two text fragments, keep one adjacent separator when present; insert the configured separator if two words would otherwise run together. Trim only separators exposed by removing a date, not unrelated punctuation.
- Prefix the winning date with no preceding text. Use `-Separator` between the date and remaining stem. Default to `_`; initially support `_` and `-`. The separator never changes the underscore inside `YYYYMMDD_HHMMSS`. If no stem remains, omit the suffix separator.
- A second run with the same inputs and options must propose no further changes.
- Optional `-DateSourceLabel` inserts `MET` for metadata or `NAM` for a filename date after the date prefix, using the configured separator. For an unchanged prefix, keep `MET` even when the filename wins, and upgrade `NAM` when metadata wins. If the prefix changes, use the new winner's label. The switch is off by default and does not change date selection. See [the label design](ADD_03.md).

Expected examples (illustrative, not execution results):

- `project_topic_20260802.jpg`, captured at `2026-08-01 01:02:03` → `20260801_010203_project_topic.jpg`.
- `project_topic_20260802.md`, no image metadata → `20260802_project_topic.md`.
- `project_20260702_topic_20260802.md`, no image metadata → `20260702_project_topic.md`.
- `project_topic_20260702.jpg`, no Date Taken and IPTC Date Created is `2026-08-01` → `20260702_project_topic.jpg`.
- `project_topic_20260802.jpg`, no Date Taken and IPTC Date Created is `2026-08-01` → `20260801_project_topic.jpg`.
- `trip_20260702.mp4`, Windows Shell DateEncoded is `2026-08-01 01:02:03` → `20260702_trip.mp4`.
- `trip_20260802.mp4`, Windows Shell DateEncoded is `2026-08-01 01:02:03` → `20260801_010203_trip.mp4`.

## Command and implementation

1. Keep the PowerShell entry point independent. Use `-Path` and optional `-Recurse` with the existing [directory exclusion helpers](../scripts/powershell/lib/directory-exclusions.ps1). Apply the existing traversal and hidden-item policy.
2. Support `-FileType` with `[ValidateSet('All', 'Video', 'Image', 'Audio')]`. Default to `All` so non-media files remain eligible. Apply the [shared media presets](../scripts/powershell/lib/media-extensions.ps1) to original file extensions, case-insensitively, before reading metadata or planning renames. This filters candidates only; it does not choose a metadata reader or imply that a reader supports every image format in the preset.
3. Validate `-MetadataSource` and check the [selected reader's prerequisites](#metadata-source) before enumerating files. Validate supported formats with real fixtures; use filename dates for selected formats that have no applicable reader rule.
4. Build the full rename plan and run [collision preflight](#collision-handling) before applying it. Show original and final names plus the exact winning tag, property, or `filename` in `-WhatIf`. Fix destination names before prompting with `-Confirm`; declining an item must not renumber the remaining items. Pass only approved entries to the [shared rename executor](../scripts/powershell/lib/rename-helpers.ps1).
5. Document the command, `-FileType`, and all `-MetadataSource` values in the [script CLI reference](../scripts/README.md) when implementation is approved. Do not present these examples as successful playground runs.

### Metadata source

Use one parameter, `-MetadataSource ExifTool|WindowsShell|Filename`. Reject unknown values during parameter validation.

- **`ExifTool` (default):** Resolve [ExifTool](https://github.com/exiftool/exiftool/blob/master/html/exiftool_pod.html) as a native application on PATH before scanning. Read structured results and match them by file path. If ExifTool is missing, exit nonzero and point to the setup instructions and alternatives. Do not install it automatically.
  - Images use EXIF `DateTimeOriginal`, with IPTC Date Created and its associated time as a fallback candidate. Do not substitute EXIF `CreateDate` or filesystem timestamps.
  - MP4 and MOV use `QuickTime:CreationDate`, then `QuickTime:CreateDate`; M4A uses `QuickTime:CreateDate`. Require a complete timestamp and reject zero values and the QuickTime epoch sentinel `1904-01-01 00:00:00`. Do not convert QuickTime integer timestamps to local time: the [QuickTime tag reference](https://exiftool.sourceforge.net/TagNames/QuickTime.html) notes that these are specified as UTC, but some cameras store local clock values. An export can replace the embedded date, and that date can still beat an earlier filename date.
- **`WindowsShell`:** On Windows 10, use the built-in [Windows Shell property API](https://learn.microsoft.com/en-us/windows/win32/shell/shellfolderitem-extendedproperty) with canonical property names, not localized Explorer column names. Images use `System.Photo.DateTaken`; MP4 and MOV use `System.Media.DateEncoded` as a candidate against filename dates. Audio uses the filename rule. Do not run a separate IPTC lookup, look up or invoke ExifTool, or require a third-party module. Reject this value off Windows and stop before scanning if the Shell reader cannot initialize.
- **`Filename`:** Use filename dates for every selected file. Do not initialize either reader or check its dependencies.

When the selected reader yields no usable metadata, fall back to filename dates. A reader error stops preflight; never switch readers silently or rename from an incomplete plan.

## Collision handling

Removing date tokens can give distinct files the same final name. Use [ADD_01.md](ADD_01.md) as the design reference; the rules below define how this command handles collisions.

### Default: report and stop

- Key targets by resolved parent directory and full destination filename, including the extension. Identical target names in different directories do not collide. Use the target directory's case behavior; if it cannot be determined reliably, treat case-only differences as collisions.
- Compare planned targets with one another and with existing entries, including unchanged, hidden, excluded, and filtered-out files, plus directories and links. An unchanged file is not a rename, but it still occupies its name. Reject a target that is another planned source's current name, even if that source would move. Do not use staging to allow chains or swaps.
- Without `-OnCollision`, report every collision group, exit nonzero, and change nothing. Include the target, each original path and winning date source, and the occupied path when applicable. For regular-file participants, use byte size and SHA-256 to report identical copies or distinct content. Hash only equal-size candidates in a collision group; report other occupants as blockers without reading their contents.

### Opt-in: `-OnCollision SuffixBySize`

Resolve file-to-file collisions by assigning distinct names. Never delete, merge, or overwrite a file. A chain, swap, or conflicting occupant outside the eligible family still fails preflight.

1. Group eligible colliding files by size and, for equal-size files, SHA-256. Stop before any changes if a required content read fails.
2. Sort distinct content groups by descending size, then by the ordinal original filename of each group's first member. Sort members within a group by ordinal original filename. If the clean target is free, the first file in the largest unmatched group takes it.
3. Assign the first file of each other unmatched group `_ALT_01`, `_ALT_02`, and so on. Give identical copies `_DUP_01`, `_DUP_02`, and so on, appended to their representative's stem. For example, a duplicate of `20260801_010203_IMG_0001_ALT_01.jpg` becomes `20260801_010203_IMG_0001_ALT_01_DUP_01.jpg`. Place suffixes before the original extension, use at least two digits, and restart duplicate numbering for each representative.

On later runs, preserve existing names and numbers. Recognize only terminal suffixes that exactly match the generated forms for the same parent, clean stem, and extension under the active options. Use existing clean and `_ALT_nn` regular files as representatives only if they are in scope and would otherwise be unchanged. Hidden or excluded entries, directories, and links reserve their names but must not be used as content representatives. A non-representative occupant of the clean target blocks the group.

- Match new files against existing representatives before allocating new names. For identical content, prefer the existing clean representative, then the lowest-numbered matching alternate. Use the lowest unused duplicate number for that representative. For different content, use the lowest unused alternate number if the clean name is already occupied.
- If the clean file is gone, keep the existing alternate and duplicate names. After matching existing alternates, assign the free clean name to the largest remaining unmatched group. If a duplicate's representative is missing, reserve the duplicate's existing name without promoting it. Never renumber existing files.
- Check every assigned name against existing entries and the whole batch, including other collision groups. Treat generated suffixes as reserved naming patterns; preview any ambiguity before applying. The same inputs and options must produce no changes on a repeat run.

### Apply-time safety and delivery

Recheck each destination immediately before finalizing it and use a rename operation that refuses to overwrite. A preflight or recheck alone does not guarantee that a destination stays free. If a destination appears, stop and report the path. Restore entries still at temporary names where possible; completed renames stay in place.

Implement and verify default rejection first. Add suffix allocation and later-arrival behavior as a second stage.

## Set up ExifTool on Windows 10

You only need this setup for the default ExifTool source on Windows 10. Skip it when using `-MetadataSource WindowsShell` or `-MetadataSource Filename`.

1. Download the standalone Windows Executable ZIP from the [official ExifTool download page](https://exiftool.sourceforge.net/). Choose the 64-bit ZIP for 64-bit Windows or the 32-bit ZIP for 32-bit Windows. Check **Settings > System > About > System type** if you are unsure. The standalone version does not require a separate Perl installation.
2. Extract the archive. In File Explorer, enable **View > File name extensions**, then rename `exiftool(-k).exe` to `exiftool.exe`. Put the executable and the entire `exiftool_files` folder together under a folder you own, such as `%LOCALAPPDATA%\Programs\ExifTool`. Keep them side by side, as described in the [ExifTool installation instructions](https://exiftool.sourceforge.net/install.html#Windows).
3. Open Windows PowerShell and verify the executable before editing PATH. If you chose a different folder, substitute its path:

   ```powershell
   & "$env:LOCALAPPDATA\Programs\ExifTool\exiftool.exe" -ver
   ```

   ExifTool should print its version number.

4. Press **Windows + R** to open **Run**, enter the following command, and press **Enter**:

   ```text
   rundll32.exe sysdm.cpl,EditEnvironmentVariables
   ```

   In **Environment Variables**, select the existing **Path** row under **User variables** and select **Edit**. In the Path editor that opens, select **New**. Do not select **New** in the main **Environment Variables** window; that creates a separate variable.

   Paste the folder path into the new row. For example, if you used the location from step 2 and your Windows username is `Alex`, paste:

   ```text
   C:\Users\Alex\AppData\Local\Programs\ExifTool
   ```

   Use your actual folder path. In File Explorer, open the folder that contains `exiftool.exe` and copy the path from the address bar. Do not include `exiftool.exe` at the end. Leave existing entries intact and select **OK** to save and close the dialogs. This changes only your [user environment](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables#use-the-system-control-panel).
5. Close the terminal and open a new Windows PowerShell window. Confirm that it finds the expected executable:

   ```powershell
   (Get-Command exiftool.exe -CommandType Application).Source
   exiftool.exe -ver
   ```

   If the full path worked in step 3 but the command isn't found here, check the new user PATH entry and restart the app that launched the shell.

## Regression test plan

These are acceptance cases for implementation, not test results. Use isolated temporary directories and non-sensitive image fixtures with independently verified metadata. Keep deterministic selection and error-path tests runnable without ExifTool or the Windows Shell by substituting the metadata reader. Run the real-reader tests separately and report any skipped coverage.

### Date selection and filename output

- **File type selection:** Use a mixed folder with images, videos, audio, and documents. Verify that each preset selects only matching original extensions, regardless of case, and that `Image` selects `.HEIC`. Verify that omitted `-FileType` and explicit `All` select the same files, including documents. Run both immediate and recursive scans, verify that filtered files are not read for metadata, and reject invalid preset names.
- **Date Taken wins:** Give a file a valid capture timestamp, an earlier IPTC date, and an even earlier filename date. Expect the capture timestamp in the prefix.
- **The earliest fallback wins:** With Date Taken missing or invalid, exercise both outcomes: IPTC earlier than every filename date, and one filename date earlier than IPTC. Include a filename with more than two date tokens. Invalid or incomplete IPTC dates must not compete.
- **Windows video dates compete:** Verify that DateEncoded wins when earlier than all filename dates, that an earlier filename date wins over DateEncoded, and that a missing or invalid property leaves only filename candidates. Check the winning property or filename label in the preview.
- **Precision is preserved:** A date-only winner produces `YYYYMMDD`. When a date-only candidate and timestamp share a day, expect the earliest timestamp on that day. Verify valid leap days, invalid dates and clock times, and a timestamp recognized as one token. Longer digit runs are not date tokens. Files with no valid date stay unchanged.
- **Remaining text is preserved:** Verify removal of recognized date tokens in the middle and at both ends, preservation of unrelated punctuation and extension case, an underscore or hyphen between the prefix and remaining stem, and no trailing separator for an all-date stem. A second run with identical options must propose no further changes.

### Real metadata readers and image formats

- **ExifTool:** Test real JPEG and TIFF files with and without capture metadata. Check a genuine iPhone `.heic` file against a known Date Taken value and use a second HEIC fixture without a usable capture date to exercise the fallback. Verify that the extension stays intact and compare file hashes before and after the rename. ExifTool HEIC support is an acceptance check, not a claim that the script already supports it.
- **ExifTool video and audio:** Test real MP4 and MOV files with both QuickTime tags, with only `CreateDate`, and with zero or epoch values. Cover a UTC timestamp, a re-encoded file whose later embedded date still wins, a full M4A timestamp, and an MP3 with a year-only tag that must use the filename.
- **Windows Shell:** On Windows 10 without ExifTool on PATH, verify that `-MetadataSource WindowsShell` reads Date Taken from JPEG or TIFF and DateEncoded from real MP4 and MOV fixtures. Include a known encoded timestamp, a missing property, and a UTC-versus-local case that verifies the script preserves the fields Shell actually reports. Check HEIC separately; do not claim Shell-mode HEIC support if Windows does not expose its capture date. Verify that Shell mode never invokes ExifTool even when present.
- **Preflight failures:** Missing ExifTool in default mode, failed Shell initialization, invalid `-MetadataSource` values, and `WindowsShell` off Windows must stop before scanning or renaming. A reader error must stop before any batch mutation; a successful read with no usable metadata must use the normal fallback. `-MetadataSource Filename` must work without either reader and must not attempt to initialize one.

### Rename safety and validation

- Exercise immediate-child and recursive runs, default directory exclusions, and preview output that identifies the winning date source without changing any paths. Verify that a declined confirmation leaves that item untouched.
- **Default collisions:** Test multiple duplicate target groups in one run, both identical copies and equal-size files with different content. Expect a complete report and no mutations. Cover different parent directories under `-Recurse`, case-only names on case-sensitive and case-insensitive targets, hidden or excluded occupants, directories, links, and rejected chains and swaps.
- **Suffix allocation:** Verify size ordering, ordinal ties, identical copies, distinct alternates, separate duplicate numbering for two alternate groups, and reservation of occupied suffixes. Check that filenames and content are unchanged in preview and that a second run is a no-op.
- **Later arrivals:** Test matching and distinct arrivals, an arrival larger than the clean file, and a missing clean file or representative. Existing files must not be renamed or renumbered. Verify that declining a confirmation does not change other planned targets.
- **Apply and recovery:** Create a destination after preflight and verify that it is not overwritten. Inject failures during staging and finalization; completed renames stay in place, staged files are restored where possible, and a blocked restoration reports the affected path.
- Run the PowerShell regression suites and `git diff --check` after implementation. Record the tested OS, PowerShell edition and version, available metadata readers, and separate HEIC results for ExifTool and Windows Shell.

An eight-digit identifier can still look like a valid date. Inspect the preview before applying changes, especially on mixed document collections.

### Run the real-media check

Put `exiftool` on PATH and download these fixtures:

- [ExifTool 13.50 source ZIP](https://github.com/exiftool/exiftool/archive/refs/tags/13.50.zip). Extract it and use its `t/images` directory. The Windows executable ZIP does not contain these fixtures.
- [MDN's `flower.mp4`](https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4).
- [`failure_magick.HEIC`](https://raw.githubusercontent.com/managingwp/heic-ios18-fix/main/samples/failure_magick.HEIC), a [GPS-redacted iPhone sample](https://managingwp.github.io/heic-ios18-fix/samples/) with an expected capture prefix of `20240616_060233`.

The check copies the fixtures to a temporary directory before adding test metadata or renaming files, then compares every file's SHA-256 before and after the rename.

**Windows 10, Windows PowerShell 5.1:** Run from the repository root. This example assumes you extracted the source ZIP and saved both media files in `Downloads`. Adjust the paths if you used a different location.

```powershell
$fixtures = Join-Path $env:USERPROFILE 'Downloads'

powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File '.\scripts\powershell\test\check-file-date-exiftool.ps1' `
  -SamplesPath (Join-Path $fixtures 'exiftool-13.50\t\images') `
  -Mp4Path (Join-Path $fixtures 'flower.mp4') `
  -IPhoneHeicPath (Join-Path $fixtures 'failure_magick.HEIC') `
  -IPhoneCapturePrefix '20240616_060233'

$LASTEXITCODE
```

On success, the script reports that all file hashes were preserved and `$LASTEXITCODE` prints `0`. This checks ExifTool, not Windows Shell metadata reads.

**macOS, PowerShell 7:** Run from the repository root, replacing the example paths with your fixture locations.

```powershell
pwsh -NoProfile -File ./scripts/powershell/test/check-file-date-exiftool.ps1 `
  -SamplesPath '<exiftool-source>/t/images' -Mp4Path '<fixtures>/flower.mp4' `
  -IPhoneHeicPath '<fixtures>/failure_magick.HEIC' -IPhoneCapturePrefix 20240616_060233
```

On Windows 10, preview a separate set of fixtures with `powershell.exe -NoProfile -File .\scripts\powershell\batch-prefix-file-dates.ps1 -Path '<fixtures>' -MetadataSource WindowsShell -WhatIf`. Compare the winning source and clock fields with the canonical Shell properties on that machine. Test a HEIC separately; the ExifTool result does not establish Windows Shell support.

### Validation record

- **macOS 12.7.6 (Intel), PowerShell 7.4.18:** All 11 PowerShell regression suites passed. The focused date-prefix suite passed on both case-insensitive and case-sensitive APFS and covers previews, confirmation without renumbering, collisions, late destinations, and restoration.
- **ExifTool 13.50 on macOS:** The real-media check passed for 17 files, including the iPhone HEIC with capture metadata and a HEIC without it. All file hashes matched after renaming. A malformed JPEG stopped the unfiltered batch before any rename.
- **Windows 10, Windows PowerShell 5.1:** All 11 PowerShell regression suites passed.
- **ExifTool 13.66 on Windows 10, Windows PowerShell 5.1:** The separate real-media check passed for all 16 files, with SHA-256 hashes preserved. ExifTool emitted a nonfatal filename encoding warning while preparing `café_20260802.jpg`; the rename preserved the accented filename.
- **Not run:** Real-media metadata reads through Windows Shell and Linux apply behavior. Windows Shell support for HEIC remains unverified.
