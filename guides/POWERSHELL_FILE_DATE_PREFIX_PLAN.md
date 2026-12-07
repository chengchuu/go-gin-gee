# PowerShell file date prefix plan

**Status:** Proposed. This plan does not authorize implementation or renaming files.

## Goal

Add `scripts/powershell/batch-prefix-file-dates.ps1` to select one date per file, put it at the start of the filename, and remove the other recognized date tokens from the stem. Keep the existing [date normalizer](../scripts/powershell/batch-normalize-dates-in-names.ps1) unchanged: it formats dates where they already appear.

The new command renames files only. It does not rename directories, rewrite metadata or contents, or use filesystem creation or modification times as a fallback.

## Date selection

1. **Date Taken always wins when valid.** Use the capture timestamp from the selected reader even if an IPTC or filename date is earlier. In ExifTool mode, this is EXIF `DateTimeOriginal`. Keep the date and clock fields reported by the reader, omit fractional seconds, and do not infer or apply a time-zone offset.
2. **If Date Taken is missing or invalid, choose the earliest valid fallback.** Compare all valid dates in the original filename stem with [IPTC Date Created](https://www.iptc.org/std/photometadata/specification/IPTC-PhotoMetadata-2023.1.html#date-created) in ExifTool mode. An earlier filename date can beat IPTC, and an earlier IPTC date can beat every filename date. Initially recognize `YYYYMMDD` and `YYYYMMDD_HHMMSS` in stems, using digit boundaries and strict calendar and clock validation. Treat a full timestamp as one token. Compare calendar days first; for candidates on the same day, use the earliest valid timestamp if there is one. Otherwise use `YYYYMMDD`. Do not invent midnight for date-only IPTC metadata or fill in an unknown month or day.
3. If no source yields a valid date, leave the file unchanged. Report invalid tokens without removing them. Distinguish missing metadata from a failed metadata read; fail preflight on a read error instead of silently changing the source of truth.

`DateTimeOriginal` is a capture-time signal, not proof that the camera clock was correct. The [ExifTool EXIF tag reference](https://exiftool.org/TagNames.pdf#page=12) lists the original timestamp and its separate offset tag. The [Windows Date Taken metadata policy](https://learn.microsoft.com/en-us/windows/win32/wic/-wic-photoprop-system-photo-datetaken) can also use other metadata fields, so the Windows reader may choose a different date for the same file.

## Name construction

- Preserve the final extension exactly. Remove all recognized valid date tokens from the stem, including the winner at its old position. For a removed token between two text fragments, keep one adjacent separator when present; insert the configured separator if two words would otherwise run together. Trim only separators exposed by removing a date, not unrelated punctuation.
- Prefix the winning date with no preceding text. Use `-Separator` between the date and remaining stem. Default to `_`; initially support `_` and `-`. The separator never changes the underscore inside `YYYYMMDD_HHMMSS`. If no stem remains, omit the suffix separator.
- A second run with the same inputs and options must propose no further changes.

Expected examples (illustrative, not execution results):

- `project_topic_20260802.jpg`, captured at `2026-08-01 01:02:03` → `20260801_010203_project_topic.jpg`.
- `project_topic_20260802.md`, no image metadata → `20260802_project_topic.md`.
- `project_20260702_topic_20260802.md`, no image metadata → `20260702_project_topic.md`.
- `project_topic_20260702.jpg`, no Date Taken and IPTC Date Created is `2026-08-01` → `20260702_project_topic.jpg`.
- `project_topic_20260802.jpg`, no Date Taken and IPTC Date Created is `2026-08-01` → `20260801_project_topic.jpg`.

## Command and implementation

1. Keep the PowerShell entry point independent. Use `-Path` and optional `-Recurse` with the existing [directory exclusion helpers](../scripts/powershell/lib/directory-exclusions.ps1). Apply the existing traversal and hidden-item policy.
2. Support `-FileType` with `[ValidateSet('All', 'Video', 'Image', 'Audio')]`. Default to `All` so non-media files remain eligible. Apply the [shared media presets](../scripts/powershell/lib/media-extensions.ps1) to original file extensions, case-insensitively, before reading metadata or planning renames. This filters candidates only; it does not choose a metadata reader or imply that a reader supports every image format in the preset.
3. Select and check the [metadata mode](#metadata-modes) before enumerating files. Validate JPEG and TIFF first; document additional formats only after testing them. Selected non-images use the filename rule in all modes.
4. Build the full rename plan and run [collision preflight](#collision-handling) before applying it. Show original and final names plus the winning date source in `-WhatIf`. Fix destination names before prompting with `-Confirm`; declining an item must not renumber the remaining items. Pass only approved entries to the [shared rename executor](../scripts/powershell/lib/rename-helpers.ps1).
5. Document the command, `-FileType`, and all three modes in the [script CLI reference](../scripts/README.md) when implementation is approved. Do not present these examples as successful playground runs.

### Metadata modes

- **Default (ExifTool):** Resolve [ExifTool](https://github.com/exiftool/exiftool/blob/master/html/exiftool_pod.html) as a native application on PATH before scanning. Read structured EXIF and IPTC results and match them by file path. Read the IPTC date with its associated time when present; do not substitute EXIF `CreateDate` or filesystem timestamps. If ExifTool is missing, exit nonzero and point to the setup instructions and the applicable opt-in alternatives. Do not install it automatically or switch readers silently.
- **`-UseWindowsShellDateTaken`:** On Windows 10, use the built-in [Windows Shell property API](https://learn.microsoft.com/en-us/windows/win32/shell/shellfolderitem-extendedproperty) to read the canonical `System.Photo.DateTaken` property. Do not depend on the localized Explorer column name. This mode does not look up or invoke ExifTool and does not require a third-party PowerShell module. Reject the switch on non-Windows systems and stop before scanning if the Shell reader cannot initialize.
- **`-FilenameOnly`:** Skip both metadata readers and their dependency checks.

Reject combining `-UseWindowsShellDateTaken` and `-FilenameOnly`. Windows Shell mode uses only the value returned by `System.Photo.DateTaken`; it does not run a separate IPTC lookup. If the Shell property has no valid value, only filename dates compete. A reader error stops preflight rather than switching readers or renaming from an incomplete plan.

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

You only need this setup if you plan to use the default ExifTool mode on Windows 10. Skip it when using `-UseWindowsShellDateTaken` or `-FilenameOnly`.

1. Download the standalone Windows Executable ZIP from the [official ExifTool download page](https://exiftool.sourceforge.net/). Choose the 64-bit ZIP for 64-bit Windows or the 32-bit ZIP for 32-bit Windows. Check **Settings > System > About > System type** if you are unsure. The standalone version does not require a separate Perl installation.
2. Extract the archive. In File Explorer, enable **View > File name extensions**, then rename `exiftool(-k).exe` to `exiftool.exe`. Put the executable and the entire `exiftool_files` folder together under a folder you own, such as `%LOCALAPPDATA%\Programs\ExifTool`. Keep them side by side, as described in the [ExifTool installation instructions](https://exiftool.sourceforge.net/install.html#Windows).
3. Open Windows PowerShell and verify the executable before editing PATH. If you chose a different folder, substitute its path:

   ```powershell
   & "$env:LOCALAPPDATA\Programs\ExifTool\exiftool.exe" -ver
   ```

   ExifTool should print its version number.

4. To make the command available by name, search Start for **Edit environment variables for your account**. Under **User variables**, edit **Path**, select **New**, and add the full folder path that contains `exiftool.exe`. Add the folder, not the executable, and leave existing entries intact. This changes only your [user environment](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables#use-the-system-control-panel).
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
- **Precision is preserved:** A date-only winner produces `YYYYMMDD`. When a date-only candidate and timestamp share a day, expect the earliest timestamp on that day. Verify valid leap days, invalid dates and clock times, and a timestamp recognized as one token. Longer digit runs are not date tokens. Files with no valid date stay unchanged.
- **Remaining text is preserved:** Verify removal of recognized date tokens in the middle and at both ends, preservation of unrelated punctuation and extension case, an underscore or hyphen between the prefix and remaining stem, and no trailing separator for an all-date stem. A second run with identical options must propose no further changes.

### Real metadata readers and image formats

- **ExifTool:** Test real JPEG and TIFF files with and without capture metadata. Check a genuine iPhone `.heic` file against a known Date Taken value and use a second HEIC fixture without a usable capture date to exercise the fallback. Verify that the extension stays intact and compare file hashes before and after the rename. ExifTool HEIC support is an acceptance check, not a claim that the script already supports it.
- **Windows Shell:** On Windows 10 without ExifTool on PATH, verify that `-UseWindowsShellDateTaken` reads `System.Photo.DateTaken` from a known JPEG or TIFF and uses the filename when the property is absent. Check a real HEIC separately and record whether the tested Windows installation exposes its capture date. If it does not, do not claim Shell-mode HEIC metadata support. Verify that Shell mode never invokes ExifTool even when it is present.
- **Preflight failures:** Missing ExifTool in default mode, failed Shell initialization, conflicting switches, and use of the Shell switch off Windows must stop before scanning or renaming. A reader error must stop before any batch mutation; a successful read with no usable metadata must use the normal fallback. `-FilenameOnly` must work without either reader and must not attempt to initialize one.

### Rename safety and validation

- Exercise immediate-child and recursive runs, default directory exclusions, and preview output that identifies the winning date source without changing any paths. Verify that a declined confirmation leaves that item untouched.
- **Default collisions:** Test multiple duplicate target groups in one run, both identical copies and equal-size files with different content. Expect a complete report and no mutations. Cover different parent directories under `-Recurse`, case-only names on case-sensitive and case-insensitive targets, hidden or excluded occupants, directories, links, and rejected chains and swaps.
- **Suffix allocation:** Verify size ordering, ordinal ties, identical copies, distinct alternates, separate duplicate numbering for two alternate groups, and reservation of occupied suffixes. Check that filenames and content are unchanged in preview and that a second run is a no-op.
- **Later arrivals:** Test matching and distinct arrivals, an arrival larger than the clean file, and a missing clean file or representative. Existing files must not be renamed or renumbered. Verify that declining a confirmation does not change other planned targets.
- **Apply and recovery:** Create a destination after preflight and verify that it is not overwritten. Inject failures during staging and finalization; completed renames stay in place, staged files are restored where possible, and a blocked restoration reports the affected path.
- Run the PowerShell regression suites and `git diff --check` after implementation. Record the tested OS, PowerShell edition and version, available metadata readers, and separate HEIC results for ExifTool and Windows Shell.

An eight-digit identifier can still look like a valid date. Inspect the preview before applying changes, especially on mixed document collections.
