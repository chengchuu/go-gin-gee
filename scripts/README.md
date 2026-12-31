# Scripts

Use this CLI reference to choose a script and build a command for your shell. After you run the command and confirm it meets your goal, record the case in the [script playground](./PLAYGROUND.read.md).

Run commands from the repository root unless noted. Replace quoted placeholders such as `"<directory>"` with your own paths.

[PowerShell](#powershell) · [Go](#go) · [TypeScript](#typescript) · [Bash](#bash)

[Windows 10 tests](#run-powershell-regression-tests) · [PowerShell utilities](#correct-file-extensions) · [Date prefix](#prefix-files-with-their-dates) · [Exclusions](#exclude-directory-names)

**When generating a command:** identify the shell, target path or URL, desired result, and whether changes should be recursive. If a missing detail could change which files or repositories are affected, ask for it. Quote paths and literal replacement values for the user's shell. Show the command without running it. For renames or deletion, give the documented preview first; if the tool has no preview, say so. Do not invent a dry-run flag or silently choose a destructive alternative.

## PowerShell

Run these commands in PowerShell. Use `pwsh` for PowerShell 7 or `powershell.exe` for Windows PowerShell. The [playground](./PLAYGROUND.read.md) includes Windows 10 command lines. From outside a PowerShell session, invoke the script with `pwsh -NoProfile -File` or, on Windows 10, `powershell.exe -NoProfile -File`, followed by the script path and its arguments.

All 14 PowerShell utilities apply [default directory exclusions](#exclude-directory-names). Use `-NoDefaultExclusions` to turn off the built-in list. When copying the tools elsewhere, keep their `lib` directory alongside them.

Batch utilities show the same paths in previews and completed operations. Yellow `[PREVIEW]` rows describe proposed changes. Green `[RENAMED]`, `[COPIED]`, `[MOVED]`, `[CREATED]`, and `[DELETED]` rows report completed changes only. Recursive renames show paths relative to the selected root at each step, before any later parent rename. Transfers between roots show full paths. Use `-Confirm` for interactive approval.

Each utility reports elapsed time, for example `Elapsed: 420 ms` or `Elapsed: 2 min 14 s`. This includes preview, no-op, and failed runs after the script starts, plus time spent waiting for confirmation. The line is a console message, not a PowerShell pipeline result. Parameter-binding failures and forced termination can prevent it from appearing.

Supply switches by name to turn them on. To opt out of the default common-file filter in Windows PowerShell 5.1, call the script directly from a PowerShell session with `-SkipCommonFiles:$false`, as shown below; do not pass an explicit switch value through `powershell.exe -File`. Video numbering only processes immediate files; asset copying uses an explicit path list. To move a selected date to the front of a filename, see [Prefix files with their dates](#prefix-files-with-their-dates).

**PowerShell filters are case-insensitive.** For example, `-IncludeText 'photo' -ExcludeText 'draft'` selects `My_PHOTO.jpg` but skips `Photo_Draft.jpg` because exclusions take precedence.

| Parameter | What it matches |
|---|---|
| `-IncludeText` | Any literal substring you specify in the filename stem or directory name. |
| `-ExcludeText` | Any literal substring you specify in the filename stem or directory name, even if an inclusion also matches. |
| `-ExcludeNames` | Exact directory names. For example, `build` matches `BUILD` but not `build-old`. |
| `-SkipCommonFiles` | Exact filenames in the [common file list](#skip-common-files), including `icon.ico` and its case variants. |
| `-FileType` | Preset names and original file extensions. For example, `image` selects both `.jpg` and `.JPG`. |

Text filters ignore the final file extension but use the full directory name. Pass multiple values as a PowerShell array, such as `-IncludeText 'camera','phone'`, to match either substring. The `-Replace` rules themselves are **case-sensitive**.

Case conversion, text replacement, and date normalization check for collisions before making changes, including in previews. `-WhatIf` shows one original-to-final operation per item without renaming anything. `-Confirm` asks once per logical rename; declined items are not renamed.

For these three scripts, `-TargetType All` renames both files and directories in one batch. The root stays unchanged. Without `-Recurse`, only immediate children are candidates. With it, children are renamed before their parents. A file and a directory cannot share a destination.

```powershell
./scripts/powershell/batch-convert-name-case.ps1 -Path "./Photos" -TargetType All -Mode Lower -Recurse -WhatIf
./scripts/powershell/batch-replace-name-text.ps1 -Path "./Photos" -TargetType All -Replace " =_" -ExcludeExtension -Recurse -WhatIf
```

In mixed mode, `-FileType`, `-SkipCommonFiles`, and extension switches affect files only. For example, `-FileType Image` still allows directory renames, even in folders without images. Files skipped by the filters keep their names, but their paths change if a parent is renamed.

If a rename fails, the batch stops and attempts to restore items still at temporary names. Completed renames stay in place. If a restore fails, the script reports the temporary, original, and intended final paths. This is not a transaction and cannot recover from forced termination or power loss.

### Correct file extensions

Use `batch-correct-file-extensions.ps1` before filename normalization and metadata-based date prefixing. It corrects mismatched image and document extensions without rewriting files. [ExifTool](https://exiftool.org/) must be on your PATH, even for a preview; check with `exiftool -ver`.

```powershell
# Preview, then run without -WhatIf after reviewing the changes.
./scripts/powershell/batch-correct-file-extensions.ps1 -Path "<directory>" -Recurse -WhatIf
./scripts/powershell/batch-correct-file-extensions.ps1 -Path "<directory>" -Recurse
```

| Parameter              | Value           | Required / default | Description                                                               |
| ---------------------- | --------------- | ------------------ | ------------------------------------------------------------------------- |
| `-Path`                | Directory       | Required           | Root directory to scan; its name is not changed.                          |
| `-FileType`            | Preset list     | `All`              | [Filter by original extension](#filter-files-by-media-type), not content. |
| `-Recurse`             | Switch          | Off                | Include eligible subdirectories.                                         |
| `-OnCollision`         | Collision mode  | `Stop`             | Stop before any renames, or use `SuffixByNumber` to keep every copy.       |
| `-SkipCommonFiles`     | Switch          | On                 | Skip [common filenames](#skip-common-files).                              |
| `-ExcludeNames`        | Directory names | None               | Add [directory exclusions](#exclude-directory-names).                    |
| `-NoDefaultExclusions` | Switch          | Off                | Disable the built-in directory exclusions.                               |
| `-WhatIf`              | Switch          | Off                | Show planned renames without changing files.                             |
| `-Confirm`             | Switch          | Off                | Ask before approving each rename.                                        |

The file signature, ExifTool `FileType`, and ExifTool `MIMEType` must agree. A valid extension keeps its spelling and case. A correction uses the canonical lowercase extension and leaves the stem alone unless a suffix is needed.

`-FileType Document` selects files by their **current extensions**, not by what the detector might find. For example, it selects a PDF named `Report.doc` but skips the same PDF named `Scan.jpg`. Use `Image` or `All` for the latter. See the [document preview, apply, and strict verification example](./PLAYGROUND.read.md#document-extensions-correct-mismatches).

Extension correction and file date prefixing share a [warning classifier](./powershell/lib/exiftool-warnings.ps1),
but each reader decides when to continue. Both match warning text case-sensitively.
An optional repetition suffix such as `[x2]` requires a positive ASCII integer
without leading zeros. Counts such as `[x0]` and `[x01]` stop preflight.

These metadata warnings permit normal extension correction after an otherwise
successful read with complete, matching format evidence:

- `IPTCDigest is not current. XMP may be out of sync`
- `Invalid EXIF text encoding for UserComment`
- `Invalid EXIF text encoding for GPSProcessingMethod`
- `Malformed APP1 EXIF segment` (including `Malformed APP1 EXIF segment [x2]`)
- `[minor] Improper EXIF header` (extension correction only)
- `[Minor] Extracted only 1000 photoshop:DocumentAncestors items. Ignore minor errors to extract all`
- `Bad Photoshop IRB resource "BIM\x04"` (literal backslash, this resource only)
- `Bad length ICC_Profile (length N)`, where `N` is one or more ASCII digits
  (for example, `Bad length ICC_Profile (length 548) [x2]`)

The [DocumentAncestors warning](./PLAYGROUND.read.md#documentancestors-limit-png-regression)
limits how many Photoshop metadata entries ExifTool reads. Extension correction
reports it and still requires the signature, file type and MIME type to agree.
It does not suppress other warnings or modify the metadata.

For the [improper EXIF header warning](./PLAYGROUND.read.md#improper-exif-header-extended-webp-regression),
extension correction still requires agreement between the signature, file type
and MIME type. Identifying a WebP file does not validate or repair its EXIF
header or prove the file is undamaged. The ExifTool date reader still stops
on this warning.

Extension correction can continue after the [Photoshop IRB warning](./PLAYGROUND.read.md#photoshop-irb-warning-jpeg-regression)
when the format evidence agrees. [File date prefixing](./PLAYGROUND.read.md#jpeg-capture-dates-photoshop-irb-warning) checks date eligibility separately.
These warnings never override conflicting format evidence. Identifying a JPEG
does not establish that its EXIF dates, ICC profile, Photoshop resources, or
other contents are valid. Extension correction changes names only and leaves
all embedded metadata intact.

The structural warning [`Invalid xref table`](./PLAYGROUND.read.md#invalid-cross-reference-table-pdf-regression)
requires a skip, even for a mislabeled PDF. If the local PDF checks pass and
ExifTool returns `PDF`, `application/pdf` and exit code `0` without fatal diagnostics,
preview and execution report `[SKIPPED]` with the path and reason. The script
preserves the filename and contents and continues with other candidates.
It neither repairs the cross-reference table nor verifies the entire document.

Other warnings, explicit errors, nonempty stderr, nonzero exits, and incomplete
results still stop the batch before any rename.

| Detected format | Accepted extensions     | Canonical extension |
|:----------------|:------------------------|:--------------------|
| JPEG            | `.jpg`, `.jpeg`, `.jpe` | `.jpg`              |
| PNG             | `.png`                  | `.png`              |
| WebP            | `.webp`                 | `.webp`             |
| HEIC            | `.heic`                 | `.heic`             |
| PDF             | `.pdf`                  | `.pdf`              |
| Word            | `.docx`                 | `.docx`             |
| Excel           | `.xlsx`                 | `.xlsx`             |
| PowerPoint      | `.pptx`                 | `.pptx`             |

- **PDF:** Requires a PDF 1.0–1.7 or 2.0 header, an indirect object, and a final `startxref` pointing to a cross-reference table or stream. The trailer must include a plausible root reference and size, and the file must end with `%%EOF`. ExifTool must report `PDF` and `application/pdf`.
- **Office Open XML:** Requires exactly one supported main part: `word/document.xml`, `xl/workbook.xml`, or `ppt/presentation.xml`. The root must contain a direct child in the expected namespace: `body` for Word, `sheets` for Excel, or `notesSz` for PowerPoint. Content type overrides in `[Content_Types].xml` must reference existing parts. The main part's root, namespace, content type, and internal target in `_rels/.rels` must agree. ExifTool must report the matching `DOCX`, `XLSX`, or `PPTX` label and document MIME type.
- **WebP:** Checks the RIFF/WEBP header and its first chunk: `VP8 `, `VP8L`, or `VP8X`. The ExifTool labels `WEBP`, `WEBP (lossless)`, and `Extended WEBP` all require `image/webp`.
- **HEIC:** Requires a leading, bounded `ftyp` box with the `heic` major brand, an explicit compatible HEVC still-image brand (`heic` or `heix`), no unrecognized compatible brands, and a complete top-level `meta` box found within the next 32 ordinary boxes. ExifTool must report `HEIC` and `image/heic`. A generic `mif1` major brand, HEVC sequences, AVIF, MP4, and QuickTime do not qualify.

Office inspection is read-only. The script reads selected ZIP entries in memory, prohibits XML document type declarations, and never extracts files to disk, runs embedded code, or follows external relationships. ExifTool must also be able to read Office packages. If it reports `Install Archive::Zip to decode compressed ZIP information`, the batch stops before renaming.

The script accepts ordinary single-disk ZIPs without archive comments, with at most 4,096 entries and a 4 MiB central directory. Each package declaration is limited to 512 KiB, the main part to 16 MiB, and inspected document properties and thumbnails to 1 MiB each (4 MiB total). Valid files outside these limits or with unfamiliar layouts may be skipped.

Ordinary archives, encrypted packages, legacy Office files, macro-enabled documents, templates, slideshows, binary workbooks, OpenDocument files, RTF, and plain text (including Markdown, CSV, and TSV) are not correction targets. Selecting a file by one of these extensions does not imply support for its contents.

The script leaves extensionless files unchanged and skips hidden files, links, and special files. Warnings distinguish unknown signatures, recognized but unsupported formats, and incomplete or ambiguous evidence. If the signature and ExifTool disagree, the warning shows both identifications and the file is left unchanged. File access failures, ExifTool errors, unexpected diagnostics, or incomplete results stop the batch before renaming. Format identification does not validate, repair, convert, or rewrite a file or its metadata.

Collisions are checked without regard to case. With `-OnCollision SuffixByNumber`, a conflicting target gets the first available suffix starting at `_2`, skipping existing names and other planned destinations. The script never overwrites, merges, or deletes copies. See the [standard normalization workflow](./PLAYGROUND.read.md#new-directories-standard-normalization-workflow) for strict verification against the original manifest.

### Convert name case

previews changes to English letters in filenames. Extensions stay unchanged unless requested.

```powershell
./scripts/powershell/batch-convert-name-case.ps1 -Path "<directory>" -Mode Lower -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-Mode` | `Upper`, `Lower` | `Upper` | Change the case of English letters. |
| `-TargetType` | `File`, `Directory`, `All` | `File` | Select files, directories, or both. |
| `-FileType` | `All` or any combination of `Image`, `Video`, `Audio`, `Document` | `All` | Filter by [original extension](#filter-files-by-media-type) in file mode. |
| `-IncludeExtension` | Switch | Off | Convert extension case too. |
| `-Recurse` | Switch | Off | Include subdirectories. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-SkipCommonFiles` | Switch | On | Skip the [common filename preset](#skip-common-files) in file mode. Use `-SkipCommonFiles:$false` to include those files. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

### Replace text in names

Use `-Replace` for literal substitutions, `-FormatName` for formatting alone, or both. Supply at least one of them. Add `-FileType Video` to select files by their original extension, case-insensitively (including `.ts`). The default is `All`. Directory renames ignore this filter.

```powershell
./scripts/powershell/batch-replace-name-text.ps1 -Path "<directory>" -Replace "_=-" -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-Replace` | `"from=to"` | Required unless formatting | Repeat to apply literal, case-sensitive rules in order. An empty replacement removes the source text. |
| `-FormatName` | Switch | Off | Format the resulting file stem or entire directory name after all replacements. |
| `-OnCollision` | `Stop`, `SuffixBySize` | `Stop` | Block collisions or assign content-aware suffixes to eligible regular files. |
| `-TargetType` | `File`, `Directory`, `All` | `File` | Select files, directories, or both. |
| `-FileType` | `All` or any combination of `Image`, `Video`, `Audio`, `Document` | `All` | Filter by [original extension](#filter-files-by-media-type) in file mode. |
| `-ExcludeExtension` | Switch | Off | Preserve the last extension including its period and case. Ignored in directory mode. |
| `-Recurse` | Switch | Off | Include subdirectories. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-SkipCommonFiles` | Switch | On | Skip the [common filename preset](#skip-common-files) in file mode. Use `-SkipCommonFiles:$false` to include those files. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

The first `=` separates the nonempty source from the replacement. Example: `-Replace "_=-" -Replace " ="` changes underscores to hyphens, then removes spaces.

By default, rules apply to the entire filename, including its extension. Use `-ExcludeExtension` to apply rules only to the stem and preserve the last extension, including its period and case. Directory mode ignores the switch and applies rules to the whole directory name.

With `-FormatName`, the script inserts `_` between adjacent CJK and non-CJK letters or decimal digits in either direction, collapses underscore runs, then trims leading and trailing underscores. It preserves case and the final extension left by the replacement rules. For example, `HELLO___上海2026_.JPG` becomes `HELLO_上海_2026.JPG`. Formatting alone is idempotent. Literal replacements run once each and may produce different results if you rerun them.

The formatter treats letters in Han, Hiragana, Katakana, Hangul, and Bopomofo ranges as CJK. Other letters and decimal digits form one group. Punctuation, symbols, and emoji do not trigger separators. The script uses .NET text elements to keep combining sequences and surrogate pairs intact. Recognition of newer characters and complex emoji depends on the runtime's Unicode data.

Preview formatting alone:

```powershell
./scripts/powershell/batch-replace-name-text.ps1 `
    -Path "<directory>" -TargetType All -ExcludeExtension -FormatName -SkipCommonFiles -Recurse -WhatIf
```

In the [standard workflow](./PLAYGROUND.read.md#new-directories-standard-normalization-workflow), set `$path` to the target directory and uppercase names first. The eight rules replace hyphens, spaces and opening parentheses with underscores, remove closing parentheses, then replace both square brackets, semicolons and commas with underscores. Formatting runs last. Review the preview before applying.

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

Empty formatted stems or directory names and invalid names stop the batch before any rename. By default, collisions also stop the batch. For example, formatting `A__B.jpg` conflicts with an existing `A_B.jpg`. See the [verified formatting run](./PLAYGROUND.read.md#file-and-directory-names-format-underscores-and-cjk-boundaries).

Use `-OnCollision SuffixBySize` with replacements, formatting, or both to keep every copy. The script resolves regular file collisions per directory before preview or confirmation. The [date-prefix collision policy](../guides/POWERSHELL_FILE_DATE_PREFIX.md#collision-handling) supplies the ordering and numbering rules:

1. Keep the existing destination. Compare incoming files with unchanged, in-scope representatives of the same size using SHA-256. Prefer the unsuffixed file, then the lowest matching `_ALT_nn`.
2. Process unmatched content groups by descending byte size, breaking ties by ordinal original filename. If the destination is free, the first group takes it. Other distinct contents get `_ALT_01`, `_ALT_02`, and so on.
3. Give identical copies `_DUP_01`, `_DUP_02`, and so on per representative, for example `Report_ALT_02_DUP_01.JPG`. Numbers start at 01, grow past 99, and skip occupied and planned names case-insensitively. Suffixes precede the final extension, including any extension changed by a replacement.

In this mode, terminal uppercase suffixes in the generated forms are reserved, even if you typed them yourself. Rules can change the base name but leave these suffixes intact. Declining a rename with `-Confirm` does not renumber the others.

Directory and cross-type collisions, links or excluded files occupying the destination, moving destinations, and failed content reads block the batch. Directories never merge. Review the [preview, apply, and strict verification example](./PLAYGROUND.read.md#file-collisions-keep-alternatives-and-duplicates).

Preview extension-preserving normalization: `./scripts/powershell/batch-replace-name-text.ps1 -Path "<directory>" -FileType Video -Recurse -ExcludeExtension -Replace "-=_" -Replace ".=" -Replace " =_" -WhatIf`. For example, `EXAMPLE-VIDEO.TEST 1080P.MOV` would become `EXAMPLE_VIDEOTEST_1080P.MOV`.

### Normalize dates in names

**Shared date rule:** Date normalization, file and directory date prefixes, and monthly organization accept valid calendar dates from `2005-01-01` inclusive. Earlier tokens stay in names and warn (except for the [six-digit heuristic](#prefix-directories-with-their-dates)); other valid dates can still be used. For example, `2004年12月` stays unchanged and `2005年1月` becomes `200501`. The minimum applies after expanding two-digit years with `-Century`. It does not repair old names or change manifest timestamps.

By default, only immediate files are selected. The example uses `-WhatIf` to preview changes such as `25_0714.md` to `20250714.md`. Use `-TargetType All -Recurse` to normalize files and directories together throughout the tree.

```powershell
./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path "<directory>" -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-Century` | Integer | `2000` | Base added to two-digit years. |
| `-TargetType` | `File`, `Directory`, `All` | `File` | Select files, directories, or both. |
| `-FileType` | `All` or any combination of `Image`, `Video`, `Audio`, `Document` | `All` | Filter by [original extension](#filter-files-by-media-type) for files only. |
| `-ConvertUnixMilliseconds` | Switch | Off | Convert eligible 13-digit Unix millisecond timestamps to UTC. |
| `-OnCollision` | `Stop`, `SuffixByNumber` | `Stop` | Stop before renaming, or assign numeric suffixes to conflicting names. |
| `-SkipCommonFiles` | Switch | On | Skip the [common filename preset](#skip-common-files) for files only. Use `-SkipCommonFiles:$false` to include those files. |
| `-Recurse` | Switch | Off | Include subdirectories. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

`YY-MMDD` and `YY_MMDD` normalize in place to `YYYYMMDD` anywhere in a filename stem or directory name. `-Century` is added to the two-digit year: with the default `2000`, `26-0721.md` becomes `20260721.md`, `gee-26-0721.md` becomes `gee-20260721.md`, and `gee_26_0721` becomes `gee_20260721`. Surrounding text and the final file extension are preserved. Use [Prefix files with their dates](#prefix-files-with-their-dates) to move a date to the beginning instead.

`YYYY_MM_DD`, `YYYY_MMDD`, and `YYYYMM_DD` also normalize in place: `A2025_07_14_B.MD` becomes `A20250714_B.MD`. Date tokens can touch letters but cannot be part of a longer digit run. Invalid dates and dates before `2005-01-01` are left unchanged with a warning. A short date cannot start inside an earlier four-digit-year date candidate or at the two-digit counter following a valid clock. Preview first: a numeric identifier that looks like a valid date can be renamed.

Dotted dates follow the same rules by default: `YYYY.M.D`, `YYYY.MM.D`, `YYYY.M.DD`, and `YYYY.MM.DD`.
For example, `2023.12.2_婚礼` becomes `20231202_婚礼` and `PHOTO_2023.1.2.ORIGINAL.jpg` becomes `PHOTO_20230102.ORIGINAL.jpg`.
Dates such as `2004.12.31` and `2023.2.29` warn and stay unchanged. Preview version numbers and IDs carefully: `v2023.1.2` in a stem looks like a date.
For a file named literally `2023.1.2`, the final `.2` is the extension, so only a directory with that exact name becomes `20230102`.

Chinese `YYYY年M月` and `YYYY年MM月` year/month forms normalize anywhere in a filename stem or directory name to `YYYYMM`, padding a one-digit month to two digits. Remaining text is preserved. For example, `2025年07月_主题` becomes `202507_主题`, and `A2025年7月Topic.md` becomes `A202507Topic.md`. Invalid month values are left unchanged with a warning. File extensions are preserved.

Compact timestamps (runs of exactly 14 digits, `YYYYMMDDHHMMSS`) become `YYYYMMDD_HHMMSS`. Runs of exactly 17 digits are treated as having milliseconds and become `YYYYMMDD_HHMMSS_mmm`. The date and time must be valid and on or after `2005-01-01`. If a letter or combining mark, including CJK text, touches either side, the script inserts `_` on that side. For example, `QQ_图片_20141227204205AbC.jpg` becomes `QQ_图片_20141227_204205_AbC.jpg`, `IMG20141227204205.jpg` becomes `IMG_20141227_204205.jpg`, and `QQ_截图_20141010084845123.png` becomes `QQ_截图_20141010_084845_123.png`. Runs of 15, 16, or 18 or more digits are unchanged. Invalid timestamps stay unchanged; the script warns only when the first four digits form a year from 2005 through 2039. This conversion does not require `-ConvertUnixMilliseconds`. Preview first: a long ID can look like a timestamp.

Add `-ConvertUnixMilliseconds` to convert runs of exactly 13 ASCII digits to UTC `YYYYMMDD_HHMMSS`, dropping milliseconds. Only timestamps from `2005-01-01` through yesterday in UTC qualify. Out-of-range timestamps stay unchanged and produce a warning. For example, `A_1796630061100_B.md` becomes `A_20261207_075421_B.md` when run after December 7, 2026 UTC. Preview first: a 13-digit ID can look like a timestamp, and timestamps in the same second can produce the same destination name.

If a collision occurs, `-OnCollision Stop` stops the entire batch before applying any renames. Use `-OnCollision SuffixByNumber` to resolve collisions during planning. The first item gets the normalized name if it is free; other items take the next available `_2`, `_3`, and so on. The suffix goes before a file's final extension or at the end of a directory name. It does not preserve milliseconds. Within each group, items with converted Unix timestamps sort by their first converted timestamp, earliest first; the original path in ordinal order breaks ties and orders items without converted timestamps.

The allocator compares names case-insensitively within each directory. It skips occupied and reserved names, as well as suffixes that would create a new date to normalize. `-WhatIf` shows the names an apply run would use against the same unchanged tree. Renames do not overwrite existing items or change file contents. A repeat run leaves already normalized names and their suffixes unchanged. See the [worked timestamp-collision example](./PLAYGROUND.read.md#image-filenames-resolve-same-second-timestamp-collisions).


### Pad numeric prefixes

previews changes such as `1S_A.mp3` to `001S_A.mp3`. Operates on files only and checks for conflicting targets before renaming.

```powershell
./scripts/powershell/batch-pad-numeric-filename-prefixes.ps1 -Path "<directory>" -Separator S -Length 3 -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-Separator` | Nonempty text | Required | Literal, case-sensitive separator. |
| `-Length` | Positive integer | Required | Minimum prefix width; longer prefixes are not shortened. |
| `-PadChar` | One filename-safe character | `0` | Character used for padding. |
| `-SkipCommonFiles` | Switch | On | Skip the [common filename preset](#skip-common-files) in file mode. Use `-SkipCommonFiles:$false` to include those files. |
| `-FileType` | `All` or any combination of `Image`, `Video`, `Audio`, `Document` | `All` | Filter by [original extension](#filter-files-by-media-type) in file mode. |
| `-Recurse` | Switch | Off | Include subdirectories. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

Only ASCII digits before the first separator qualify. This script has no `-TargetType`.

### Append directory sizes and file counts

Preview the immediate child directories of a folder. The root stays unchanged.
There is no `-Recurse` option. A child with any subdirectory, even a hidden,
excluded, or linked one, is skipped rather than labeled with a partial size.

```powershell
./scripts/powershell/batch-add-directory-size-suffix.ps1 -Path "./Albums" -WhatIf
```

| Parameter | Value | Default | Behavior |
|:---|:---|:---|:---|
| `-Path` | Directory | Required | Use a physical parent path with no symbolic links or junctions in any component. |
| `-IncludeText`, `-ExcludeText` | String arrays | None | Match the full original child directory name, not the files inside it. Exclusions win. |
| `-ExcludeNames` | String array | None added | Skip additional exact directory names without scanning them. |
| `-NoDefaultExclusions` | Switch | Off | Disable only the [built-in directory list](#exclude-directory-names). |
| `-SkipCommonFiles` | Switch | On | Omit [common filenames](#skip-common-files) from both totals. Use `-SkipCommonFiles:$false` to count them. |
| `-WhatIf` | Switch | Off | Preview without renaming. |
| `-Confirm` | Switch | Off | Ask once per proposed directory rename. |

For example, two photos totaling 144,000 bytes plus a 6,000-byte `icon.ico`
produce `Photos_144K_2F` by default or `Photos_150K_3F` with common files
included. Hidden regular files count unless excluded. Links never count.
An empty folder or one containing only excluded files gets `_0B_0F`.

Sizes use decimal units (`B`, `K`, `M`, `G`, `T`, `P`) rounded to the nearest
whole unit, with halves rounded up. A matching suffix is replaced, even if
you originally typed it yourself. Check the preview before removing `-WhatIf`.
Scan errors and target collisions stop the batch before any rename. Keep
the tree stable during the run. If a rename fails, the script attempts to
restore temporary names but leaves completed renames in place.

### Find empty directories

By default, the script previews empty immediate child directories. It never deletes the root. Add `-Recurse -IncludeEmptySubtrees` to include parents that become empty.

```powershell
./scripts/powershell/batch-remove-empty-directories.ps1 -Path "<directory>"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-Recurse` | Switch | Off | Include subdirectories. |
| `-IncludeEmptySubtrees` | Switch | Off | Include parents that become empty. Requires `-Recurse`. |
| `-IncludePlaceholderFiles` | Switch | Off | Allow removing `.gitkeep` and `.DS_Store`. |
| `-Delete` | Switch | Off | Permanently delete candidates instead of listing them. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

Use `-Delete -WhatIf` to preview the deletion plan. Without `-IncludePlaceholderFiles`, every file keeps its directory nonempty. With that switch, only regular files named exactly `.gitkeep` or `.DS_Store` qualify for deletion. Other hidden files, links and excluded directories keep their ancestors in place. Deletion bypasses Trash and the Recycle Bin.

Preview and execution skip read-only candidates without changing attributes or permissions. On Windows, the script requests delete access without marking the item for deletion. On macOS and Linux, it checks write and search access on the parent. These checks cannot guarantee deletion. Permissions, locks and contents can change after preview.

After confirmation, the script rechecks the path, protection and contents, then removes directories nonrecursively. A skipped child keeps its ancestors in place. Access failures, sharing violations and late arrivals do not stop cleanup of independent directories. Completed deletions are not rolled back.

`[PREVIEW]` lists proposed changes, `[DELETED]` reports completed changes and `[SKIPPED]` gives the path and reason. The summary counts directories only. Failures are a subset of skips. Excluded and nonempty directories outside the plan do not count as skips. Read-only attributes and declined confirmations alone do not cause failure. Access and deletion failures return status `1` after processing. Invalid roots and unexpected errors stop the run with status `1`.

### Find orphan lyrics

previews LRC files with no matching audio filename in the same directory. **Without `-WhatIf`, it permanently deletes them.**

```powershell
./scripts/powershell/batch-remove-orphan-lrc-files.ps1 -Path "<directory>" -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-Recurse` | Switch | Off | Include subdirectories. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

Only `-Path`, optional `-Recurse`, and PowerShell preview/confirmation switches are needed; there is **no `-Delete` switch**. Basenames match case-insensitively in the same folder, not across descendants. Hidden entries are considered; directory links are not traversed. Supported audio extensions: mp3, ogg, oga, opus, flac, wav, wave, m4a, aac, wma, aif, aiff, aifc, ape, alac, wv, dsf, dff.

### Copy listed assets

Both roots must be existing, distinct directories; use physical paths without symlinks or junctions. Supply one relative path per UTF-8 line; a single leading slash is relative to the source root. Blank lines are ignored and missing files produce warnings.

```powershell
./scripts/powershell/batch-copy-listed-files.ps1 -SourceRoot "<source>" -DestinationRoot "<destination>" -FileList "<list>" -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-SourceRoot` | Directory | Required | Existing physical source root. |
| `-DestinationRoot` | Directory | Required | Existing physical destination root, distinct from the source. |
| `-FileList` | UTF-8 file path | Required | One relative asset path per line. |
| `-Force` | Switch | Off | Allow overwriting regular destination files, subject to the same safety checks. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

The entire list is checked before copying. An existing destination file blocks the batch unless you explicitly add `-Force` (including for previews). Both endpoints must be regular files when present; Unix pipes and devices are rejected, even in previews. `-Force` cannot overwrite a listed source through a different spelling of its path, or override directory, link, or traversal conflicts. Keep the trees stable while copying. Remove `-WhatIf` to create child directories and copy files; runtime failures do not undo completed copies.

### Number video files

previews immediate video files numbered from `VID0001` by modification time then name, preserving extension case. It selects mp4, mov, mkv, avi, wmv, flv, webm, m4v, mpeg, mpg, 3gp, and ts. No recursion.

```powershell
./scripts/powershell/batch-number-video-files.ps1 -Path "<directory>" -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-SkipCommonFiles` | Switch | On | Skip the [common filename preset](#skip-common-files) in file mode. Use `-SkipCommonFiles:$false` to include those files. |
| `-WhatIf` | Switch | Off | Preview without making changes. |
| `-Confirm` | Switch | Off | Ask before applying each planned operation. |

Video numbering and date formatting ask once per logical rename with `-Confirm`. Numbering can reuse a name another approved file will vacate. If a declined rename blocks an approved target, nothing moves. On failure both scripts attempt to restore still-staged items and report paths they cannot restore; finalized renames are not rolled back.

### Prefix directories with their dates

`batch-prefix-directory-dates.ps1` reads only the directory name. For example,
`TRAVEL_202305` becomes `202305_TRAVEL`. Run [date normalization](#normalize-dates-in-names)
first for separated dates, Chinese months, or Unix milliseconds.

```powershell
./scripts/powershell/batch-prefix-directory-dates.ps1 -Path "./Photos" -Recurse -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Scan children, never rename the root. |
| `-Recurse` | Switch | Off | Rename descendants before their parents. |
| `-Separator` | `_`, `-` | `_` | Separate the date from the body. |
| `-IncludeText` | String array | None | Match any literal substring of the full name, ignoring case. |
| `-ExcludeText` | String array | None | Exclude matches even if included. |
| `-ExcludeNames` | String array | None added | Prune additional exact directory names. |
| `-NoDefaultExclusions` | Switch | Off | Disable the [built-in exclusions](#exclude-directory-names). |
| `-WhatIf` | Switch | Off | Preview without renaming. |
| `-Confirm` | Switch | Off | Confirm each planned rename. |

- Preserve valid month-led names such as `202305_TRIP_20230520`, including
  their separators. Their children are still eligible. A standalone `YYYYMM`
  needs a name boundary, space, hyphen, or underscore on each side.
  `[202305]`, `TRAVEL_202305.v2`, and bare years do not qualify.
- Otherwise prefer the earliest complete day, then the earliest clock on that
  day, or the earliest month if no day qualifies. Keep distinct dates and
  remove exact repeats of the winner. For example, `TRIP_20230507_20230501`
  becomes `20230501_TRIP_20230507`.
- Preview identifiers carefully: `CASE20201231` contains a day and `230512`
  qualifies as December 2305. Invalid six-digit tokens warn only for years
  1800–2199. A full `YYYYMMDD_HHMMSS` reserves its clock even when invalid.
- A collision, unsafe target, or change in token interpretation stops the
  entire batch, even in preview. Try `-Separator '-'` if an underscore would
  turn a six-digit ID into a clock. Linked directories are not followed.
  Parents containing excluded descendants are reported as skipped.

### Prefix files with their dates

`batch-prefix-file-dates.ps1` renames files without changing their contents or metadata. It keeps the final extension, prefixes the winning date, and removes every valid `YYYYMMDD` or `YYYYMMDD_HHMMSS` token from the original stem. Dates before `2005-01-01` cannot win from names, metadata, or filesystem fallback. Invalid date tokens stay in the name and produce a warning. Preview first: an eight-digit identifier can look like a date.

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 -Path "./Photos" -FileType Image -Recurse -WhatIf
./scripts/powershell/batch-prefix-file-dates.ps1 -Path "./Notes" -MetadataSource Filename -DateSourceLabel -Separator '-' -WhatIf
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Path` | Directory | Required | Root to scan. |
| `-Recurse` | Switch | Off | Include subdirectories. |
| `-FileType` | `All` or any combination of `Image`, `Video`, `Audio`, `Document` | `All` | Filter by [original extension](#filter-files-by-media-type) in file mode. |
| `-MetadataSource` | `ExifTool`, `WindowsShell`, `Filename` | `ExifTool` | Select a metadata reader or use filenames only. |
| `-DateSourceLabel` | Switch | Off | Label metadata (`MET`), filename (`NAM`), or optional filesystem estimates (`CRE` or `MOD`). |
| `-UseFileSystemDates` | Switch | Off | Requires `-DateSourceLabel`. Only when no date wins, use the earlier valid creation or last-write time. |
| `-Separator` | `_`, `-` | `_` | Separate the prefix from the stem, not the date from the time. |
| `-OnCollision` | `Stop`, `SuffixBySize` | `Stop` | Stop on collisions or assign `_ALT_nn` and `_DUP_nn` without renumbering existing representatives. |
| `-SkipCommonFiles` | Switch | On | Skip the [common filename preset](#skip-common-files) in file mode. Use `-SkipCommonFiles:$false` to include those files. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-WhatIf` | Switch | Off | Show each target and its winning date source. |
| `-Confirm` | Switch | Off | Ask before each rename without renumbering other targets. |

Hidden files, links, and special files are not rename candidates. On macOS and Linux, directory paths cannot contain literal backslashes. If a date prefix would be ambiguous, try `-Separator '-'`.

- **`ExifTool`:** Requires `exiftool` on PATH before scanning. See the [Windows 10 setup](../guides/POWERSHELL_FILE_DATE_PREFIX.md#set-up-exiftool-on-windows-10). JPEG, TIFF, HEIC, and HEIF use EXIF `DateTimeOriginal` first; without it, IPTC Date Created competes with dates in the filename. MP4 and MOV use `QuickTime:CreationDate` first, then `QuickTime:CreateDate`; M4A uses `QuickTime:CreateDate` only. Valid priority timestamps win even if the filename is earlier.
- **`WindowsShell`:** Requires Windows, not ExifTool. Image Date Taken wins when available; MP4 and MOV DateEncoded competes with filename dates. HEIC metadata availability depends on whether Windows exposes Date Taken for the file. Audio uses filename dates.
- **`Filename`:** Uses filename dates without initializing either metadata reader.

Where metadata and filenames compete, the earliest date wins; on the same day, the earliest timestamp wins over a date without a time. The command preserves the clock fields the reader reports and does not convert them to UTC or infer a time zone.

ExifTool receives paths through a UTF-8 argument stream. On successful reads, the reader reports [exact allowlisted warnings](../guides/POWERSHELL_FILE_DATE_PREFIX.md#metadata-source), including the Photoshop DocumentAncestors list-limit warning and the warning about text or EXIF chunks after PNG IDAT. Repetition suffixes such as `[x4]` require positive ASCII integers without leading zeros. Normal date selection and filename fallback still apply; `.png` files do not gain metadata-date support.

The exact warning `[minor] Error reading MotionPhoto video/mp4 from trailer` does not disqualify a valid image `DateTimeOriginal`. Reading the capture date does not establish that the embedded video is intact. The script renames files without changing their contents.

For images, the date reader reports `Bad Photoshop IRB resource "BIM\x04"` (literal backslash, case-sensitive) and keeps a valid EXIF `DateTimeOriginal` on an otherwise successful read. The same rule applies with a valid count such as `[x2]`. Without eligible EXIF, an eligible IPTC or XMP creation date stops preflight. If no embedded date qualifies, normal filename and optional filesystem fallback still apply. The script neither validates nor repairs the Photoshop resource. Other IRB warnings and additional fatal diagnostics still block the batch.

On an otherwise successful read, `Bad length ICC_Profile (length N)` (one or more ASCII digits, optionally followed after the closing parenthesis by ` [x2]` or another positive repetition count) is also reported without discarding a valid capture date. This applies even alongside the approved `UserComment` warning. Reading a date does not validate or repair the ICC profile. Other ICC warnings, such as `Bad ICC_Profile table (0 entries)`, still stop preflight.

A malformed APP1 EXIF segment allows fallback only if no usable embedded date is returned; otherwise it stops preflight. Other warnings and diagnostics, read failures, and nonzero exits remain fatal. See [read-only file format checks](../guides/POWERSHELL_FILE_DATE_PREFIX.md#inspect-a-file-format-error) to investigate a reported file. The command never repairs or rewrites metadata.

For example, the second command previews `trip_20260702.md` as `20260702-NAM-trip.md`. When the date prefix is unchanged, an existing `MET` stays even on a filename-only run, and `NAM` upgrades to `MET` when metadata wins. A changed prefix gets a label from the new winner. Preview and confirmation still show the exact winning source.

With `-DateSourceLabel`, uppercase `MET` or `NAM` immediately after the date and configured separator is treated as a label, even if you wrote it as part of the stem. Lowercase variants are ordinary text. Turning the switch off does not remove labels. Labels affect filename sort order and collision grouping: otherwise identical names with different labels do not collide.

To preview [filesystem fallback](../guides/POWERSHELL_FILE_DATE_PREFIX.md#filesystem-fallback) without ExifTool:

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 -Path "./Notes" -MetadataSource Filename -UseFileSystemDates -DateSourceLabel -WhatIf
```

Creation (`CRE`) and last-write (`MOD`) times are estimates, not capture dates. Only runs with both switches recognize these labels. Keep using both switches on subsequent runs to avoid adding `NAM` before an existing filesystem label. Unsupported date-like names such as `2020-01-15_report.pdf` or `QQ_20141227204205.png` trigger a warning and are skipped when fallback would otherwise apply. Run [date normalization](#normalize-dates-in-names) first to make compact timestamps usable as filename dates.

Remove `-WhatIf` to apply. A missing dependency, metadata read failure, or unresolved collision stops the batch before any rename. Files cannot overwrite existing targets or use another moving file's current name. The destination filesystem must support exclusive renames; the command does not fall back to overwriting operations. Keep the directory stable during the operation. The command attempts to restore still-staged files after an apply failure; completed renames stay in place.

### Organize files by month

Preview a copy into an existing archive, a copy retry, or a correction within one archive:

```powershell
./scripts/powershell/batch-organize-files-by-month.ps1 -SourcePath './Inbox' -DestinationPath './Photos' -Recurse -WhatIf
./scripts/powershell/batch-organize-files-by-month.ps1 -SourcePath './Inbox' -DestinationPath './Photos' -Recurse -OnCollision SkipIdentical -WhatIf
./scripts/powershell/batch-organize-files-by-month.ps1 -SourcePath './Photos' -DestinationPath './Photos' -Mode Move -Recurse -WhatIf
```

Remove `-WhatIf` only after reviewing the plan. A valid leading `YYYYMMDD` followed by `_`, `-`, `.`, or the end of the name determines the month. For example, `20220301_photo.JPG` goes into `202203_TRAVEL` if that is the only March 2022 directory, otherwise into a new `202203` if no match exists. Invalid dates are skipped. Dates before `2005-01-01` are invalid. Months before `200501` cannot own files or serve as destinations. Future dates warn but stay eligible. Review eight-digit identifiers carefully.

| Parameter | Values | Default | Behavior |
|---|---|---|---|
| `-SourcePath` | Directory | Required | Scan immediate files for different roots. |
| `-DestinationPath` | Directory | Required | Existing root. Use immediate `YYYYMM` or `YYYYMM_TOPIC` children. Nested roots are invalid. |
| `-Mode` | `Copy`, `Move` | `Copy` | Copy between distinct roots on any volume. Moves must stay on one volume per file. Identical roots require explicit `Move`. |
| `-OnCollision` | `Stop`, `SkipIdentical` | `Stop` | Only Copy can skip existing regular files with identical size and SHA-256. |
| `-Recurse` | Switch | Off | Include nested source files. **Flatten** subfolders into the selected month. |
| `-IncludeUnassigned` | Switch | Off | Same root: include root files and, with recursion, ordinary subtrees. Warn and ignore for different roots. |
| `-FileType` | [Presets](#filter-files-by-media-type) | `All` | Select original extensions, for example `Image,Video`. |
| `-IncludeText` | String array | None | Require any literal substring in the filename stem. |
| `-ExcludeText` | String array | None | Exclude matching stems even when included. |
| `-SkipCommonFiles` | Switch | On | Skip [common filenames](#skip-common-files). |
| `-ExcludeNames` | String array | None added | Protect directories from scanning and writing. |
| `-NoDefaultExclusions` | Switch | Off | Disable only default directory exclusions. |
| `-WhatIf` | Switch | Off | Report the plan without creating directories or transferring files. |
| `-Confirm` | Switch | Off | Approve individual transfers before applying. Declined files alone never create a directory. |

**Same root:** scan direct files in top-level monthly directories. Move only to strictly earlier months. With recursion, `202305_DIARY/202201_HISTORY/20220301_A.jpg` belongs to May 2023 and moves to March 2022, leaving its curated subfolder behind. Empty directories remain. `-IncludeUnassigned` never relaxes the earlier-month rule.

**Protection:** hidden entries and links are not sources. Duplicate targets, occupied paths, and ambiguous or protected required months block the entire batch, including previews (nonzero exit). Never overwrite. Text filters are literal: `-ExcludeText '_CRE_', '_MOD_'` misses terminal labels; `'_CRE', '_MOD'` also matches words such as `_CREATIVE`.

**Copy integrity:** each copy uses a temporary `.__month_<32 hex digits>.tmp` file, SHA-256 read-back, and exclusive publication. Modification time is required at destination precision; creation time is best effort. Permissions, access times, alternate streams, and extended attributes are not guaranteed. Check these separately before manually deleting originals. Preview and apply independently hash equal-size resume candidates.

**Recovery:** avoid concurrent writers. Runtime failures stop further work but keep completed transfers. Preview copy retries with `-OnCollision SkipIdentical`. For moves, preview again and reconcile any occupied targets manually. Inspect stale temporary files after interruption; the tool never purges other runs' files.

### Create or verify a directory manifest

Use [directory-manifest.ps1](./powershell/directory-manifest.ps1) to record a directory before a move or backup, then compare a restored copy against the same baseline. Run from the repository root in PowerShell:

```powershell
./scripts/powershell/directory-manifest.ps1 -Mode Create -Path "./Photos" -ManifestPath "./Photos.manifest.json"
./scripts/powershell/directory-manifest.ps1 -Mode Verify -Path "./Restored/Photos" -ManifestPath "./Photos.manifest.json"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-Mode` | `Create`, `Verify` | Required | Create a baseline or verify against one. |
| `-Path` | Directory | Required | Root to scan. |
| `-ManifestPath` | File path | Required for `Verify` | In `Create`, defaults to a dated sibling manifest. |
| `-ExcludeNames` | String array | None added | Add [directory exclusions](#exclude-directory-names). |
| `-NoDefaultExclusions` | Switch | Off | Disable default directory exclusions. |
| `-Strict` | Switch | Off | In `Verify`, fail on extra copies as well as missing copies. |
| `-SkipCommonFiles` | Switch | On at creation | Skip the [common filename preset](#skip-common-files). Use `-SkipCommonFiles:$false` to include those files. Verification inherits the saved scope. |

- **Create:** Without `-ManifestPath`, creates a sibling named `<directory>-yyyyMMdd.manifest.json` using the local date. Keep the manifest in an existing, non-excluded directory outside the scanned tree. Existing baselines are never overwritten. A failed scan does not publish a partial manifest.
- **Contents:** Version 4 UTF-8 JSON records `excludeNames` for directories, `excludeFileNames` for files, and an ordinally sorted `files` array. Each entry has `path` (including filename, relative to the root, with a `./` prefix and `/` separators), `fullPath` (the original absolute path), `sizeBytes`, `modifiedUtc`, and `sha256` (the full-file SHA-256 hash). Paths and timestamps are informational; redact absolute paths before sharing a report. Scanning is always recursive and includes hidden regular files in scope. Links, junctions, and special files are reported as skipped, never followed or hashed. Empty directories, permissions, and file contents are not stored. Verification requires a version 4 baseline.
- **Total size:** New manifests include `totalSizeBytes`, the integer sum of the listed files’ logical sizes, not allocated disk space. An empty inventory totals zero; hard-linked files count once per listed path. A missing, invalid, or inconsistent total makes the baseline invalid (exit 2).
- **Verify:** Requires an explicit baseline; writes no files and performs no repairs. Matches by SHA-256 and byte size, counting identical copies. Renames, moves within the scanned scope, and timestamp changes do not fail verification. Modified content counts as a missing baseline copy and an unexpected current copy. Extra copies are reported but only fail with `-Strict`, which requires exact content counts. When copies are identical, the report lists candidate paths without guessing which copy went missing.
- **Exit codes:** `0` = baseline created or all required copies found; `1` = missing copies or extras with `-Strict`; `2` = incomplete operation (for example, invalid manifest, unreadable file, or a detected change during hashing). Read `$LASTEXITCODE` immediately after the command. `excludedDirectories` counts pruned subtree roots; `skipped` counts encountered links and special files.

By default, creation excludes the [common filename preset](#skip-common-files) before hashing. These files do not contribute to `totalSizeBytes` and are counted separately as `excludedFiles`. Use `-SkipCommonFiles:$false` to include these filenames.

Verification uses the baseline’s recorded directory and filename exclusions. You don’t need to repeat the exclusion switches. If you do supply one explicitly, the corresponding set must match the baseline or verification exits with `2`.

Both modes read every in-scope regular file in full. Scan a quiet tree: this is not a filesystem snapshot, disk-health test, or backup. Keep a trusted copy of the baseline separately if tampering is a concern.

### Run PowerShell regression tests

On Windows 10, open Windows PowerShell and run these commands from the repository root. The tests create their own temporary fixtures; do not pass a real data directory.

Run one suite, such as the directory manifest tests:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\scripts\powershell\test\test-directory-manifest.ps1"
$LASTEXITCODE
```

Run all `test-*.ps1` suites in name order. The loop stops at the first failure and reports its exit code:

```powershell
Get-ChildItem -LiteralPath '.\scripts\powershell\test' -Filter 'test-*.ps1' -File |
  Sort-Object Name |
  ForEach-Object {
    Write-Host "Running $($_.Name)"
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File $_.FullName
    if ($LASTEXITCODE -ne 0) {
      throw "$($_.Name) failed with exit code $LASTEXITCODE."
    }
  }
```

Each suite runs in a separate process. `-ExecutionPolicy Bypass` applies only to that process; it does not change the machine's execution policy. If PowerShell 7 is installed on Windows, replace `powershell.exe` with `pwsh`. On macOS or Linux, use `pwsh -NoProfile -File ./scripts/powershell/test/test-directory-manifest.ps1`.

The date-prefix regression suite (`test-batch-prefix-file-dates.ps1`) does not require a metadata reader. The extension-correction regression suite checks dependency errors without ExifTool and runs its embedded image fixtures when ExifTool is on PATH.

#### Check ExifTool with real media

Run the optional [real-media ExifTool check](../guides/POWERSHELL_FILE_DATE_PREFIX.md#run-the-real-media-check) separately. The guide provides fixture downloads and copyable commands for Windows PowerShell 5.1 and PowerShell 7.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-SamplesPath` | Directory | Required | ExifTool source archive's `t/images` directory. |
| `-Mp4Path` | File path | Required | MP4 sample. |
| `-IPhoneHeicPath` | File path | Required | HEIC sample with a known capture timestamp. |
| `-IPhoneCapturePrefix` | `YYYYMMDD_HHMMSS` | Required | Expected capture prefix for that HEIC. |

### Filter files by media type

Extension correction, case conversion, text replacement, date normalization, file date prefixing, monthly organization, and numeric prefix padding accept one or more `-FileType` presets. A file matches if its original extension belongs to any selected preset. Directory mode ignores the filter.

Use a native array (`-FileType Image,Video`) or a comma-separated string (`-FileType 'Image,Video'`). Matching is case-insensitive. Spaces around entries and duplicate selections are ignored. Empty entries, unknown presets, and combining `All` with another preset are invalid.

Use `Image,Video,Audio` for supported media only, `Document` for documents, or `Document,Image` for both documents and images. Omit `-FileType` or use `All` to include other extensions and extensionless files in the scan. Selection uses the original extension, not file contents. Extension correction still leaves extensionless files unchanged.

- **Document:** md, markdown, txt, rtf, pdf, doc, docx, docm, xls, xlsx, xlsm, xlsb, csv, tsv, ppt, pptx, pptm, pps, ppsx, odt, ods, odp.
- **Video:** mp4, mov, mkv, avi, wmv, flv, webm, m4v, mpeg, mpg, 3gp, ts, m2ts, mts, ogv.
- **Image:** jpg, jpeg, png, gif, webp, bmp, tif, tiff, heic, heif, svg, avif.
- **Audio:** mp3, ogg, oga, opus, flac, wav, wave, m4a, aac, wma, aif, aiff, aifc, ape, alac, wv, dsf, dff.

```powershell
./scripts/powershell/batch-convert-name-case.ps1 -Path "<directory>" -Mode Lower -FileType Image,Video -Recurse -WhatIf

# Windows PowerShell 5.1: pass one quoted string through -File.
powershell.exe -NoProfile -File ".\scripts\powershell\batch-convert-name-case.ps1" -Path "<directory>" -Mode Lower -FileType "Image,Video,Audio" -Recurse -WhatIf

./scripts/powershell/batch-convert-name-case.ps1 -Path "<directory>" -Mode Lower -FileType Audio -Recurse -WhatIf
./scripts/powershell/batch-replace-name-text.ps1 -Path "<directory>" -FileType Image -Recurse -ExcludeExtension -Replace " =_" -WhatIf
./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path "<directory>" -FileType Image -WhatIf
./scripts/powershell/batch-pad-numeric-filename-prefixes.ps1 -Path "<directory>" -FileType Audio -Separator S -Length 3 -WhatIf
```

### Skip common files

File renaming utilities, monthly organization, directory size and count calculations, and manifest creation skip these 16 filenames by default. Use `-SkipCommonFiles:$false` to opt out. Listed asset copying and cleanup tools do not use this preset.

- **Git metadata and conventions:** `.git` (file), `.gitignore`, `.gitattributes`, `.gitmodules`, `.mailmap`, `.git-blame-ignore-revs`, and `.gitkeep`.
- **Editor and build configuration:** `.editorconfig`, `.dockerignore`, and `.npmignore`.
- **Documentation:** `README.md`, including `readme.md` and `ReadMe.MD`. The preset does not match `README.txt`, `README_CN.md`, or `README_20261222.md`.
- **OS-generated files:** `.DS_Store`, `Thumbs.db`, and `desktop.ini`.
- **Folder icons:** `icon.ico` and the macOS Finder filename `` "Icon`r" `` (PowerShell notation for `Icon` followed by a carriage return). The preset does not match `Icon`, `Icon?`, `IconA`, or other `.ico` files.

The switch matches exact original filenames, case-insensitively, at every scanned depth. For renames, it does not change hidden-file handling or directory mode. A skipped file can still block a rename if it occupies the destination. For manifests, the exclusions apply to both visible and hidden regular files.

By default, `README.md` contributes neither bytes nor files to directory totals, and new manifests do not check its contents. To keep it in a new baseline, create the manifest with `-SkipCommonFiles:$false`. When verifying an existing manifest, omit the switch to reuse its recorded exclusions. Older baselines that included `README.md` still check it.

```powershell
./scripts/powershell/batch-convert-name-case.ps1 -Path './sample' -Recurse -WhatIf
./scripts/powershell/batch-convert-name-case.ps1 -Path './sample' -Recurse -SkipCommonFiles:$false -WhatIf
```

### Exclude directory names

Directory exclusions are on by default for all 14 PowerShell utilities. The built-in list is `.git`, `.svn`, `.hg`, `.bzr`, `.jj`, `.sl`, `.vscode`, `.idea`, `.vs`, `node_modules`, and `.photo-dates`. Pass `-NoDefaultExclusions` to disable that list. Any names you pass with `-ExcludeNames` still apply.

Manifest verification is the exception: it uses the baseline's saved exclusions. If you supply either exclusion option during verification, the resulting list must match the baseline.

| Arguments | Directories excluded |
|:---|:---|
| Neither | Defaults |
| `-ExcludeNames 'dist','build'` | Defaults plus `dist` and `build` |
| `-NoDefaultExclusions` | None |
| `-NoDefaultExclusions -ExcludeNames 'dist'` | Only `dist` |

Matching uses the exact original directory name, case-insensitively, at any depth. Hidden and visible directories are equally protected; wildcards are literal. A file with the same name remains eligible. Pass multiple names as a native PowerShell array, not a single comma-separated string. Use a PowerShell session or `-Command` for arrays. Duplicate names are ignored; empty lists, blank names, paths, `.`, and `..` are invalid.

Preview and execution both reject a root at or below an excluded directory. Neither enters an excluded subtree. Directory rename and cleanup preserve ancestors of protected directories, even when only immediate children are candidates. An occupied rename destination still blocks the operation. Copy rejects a protected source or destination root, or a listed path containing a protected directory component, before copying **any** files. Video numbering still processes immediate files only.

Previously, case conversion and text replacement accepted exclusions only in directory mode and could rename descendants of excluded directories. Exclusions now protect whole subtrees in both modes. To include both the default directories and common filenames in a new baseline, use `-NoDefaultExclusions -SkipCommonFiles:$false`. Verification reuses the saved scope.

```powershell
./scripts/powershell/batch-replace-name-text.ps1 -Path './sample' -Recurse -ExcludeNames 'dist','build' -Replace '-=_' -WhatIf
./scripts/powershell/directory-manifest.ps1 -Mode Create -Path './sample' -ManifestPath './sample.json' -NoDefaultExclusions
./scripts/powershell/directory-manifest.ps1 -Mode Verify -Path './sample' -ManifestPath './sample.json'
```

## Go

The six standalone tools share the [scripts module](./go/go.mod). Run the
examples from the repository root. `go -C scripts/go` changes the working
directory **before** running the tool. Use absolute paths or prefix repository-relative
paths with `../../` (for example, `-reportPath="../../log/links.txt"`).
Shell redirections and pipelines still use the shell's working directory.
The [initializer](#initialize-runtime-files) stays in the [root module](../go.mod).

### Pull child repositories

Runs `git pull` in immediate child repositories with an origin. Skips symbolic links to directories but includes Git worktrees with a `.git` file. This can update branches and working files. [Original guide](https://github.com/chengchuu/go-gin-gee/releases/tag/v1.1.0) · [简体中文](http://blog.mazey.net/3035.html).

```bash
go -C scripts/go run ./batch-git-pull -path="<absolute-parent-directory>"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-path` | Directory | Required | Parent of the clones, not a single clone. |
| `-commands` | Shell text | `git pull` | Runs once per eligible repository. Supply only trusted commands. Use `-commands="git status --short"` to inspect without pulling. |

### Check deployed links

Checks pages and assets under the given origin and path. See [scope, flags, and report format](./go/check-web-links/README.md). Output includes live results and a summary. Executable exit codes: `0` passed, `1` failed or incomplete, `2` invalid arguments; `go run` may report them differently.

```bash
go -C scripts/go run ./check-web-links -url="https://example.com/"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-url` | Absolute HTTP(S) URL | Required | Project root. |
| `-timeout` | Positive duration | `15s` | Per-request timeout. |
| `-concurrency` | Positive integer | `8` | Maximum simultaneous requests. |
| `-maxURLs` | Positive integer | `10000` | Maximum in-scope URLs. |
| `-showSkipped` | Switch | Off | List skipped URLs. |
| `-checkFragments` | Switch | Off | Validate HTML anchors. |
| `-reportPath` | File path | No report | Write or replace a text report. Its parent must exist. |
| `-reportTypes` | Comma-separated types | All | Requires `-reportPath`. Filters report details, not crawl scope, failures, or counts. Types: AUDIO, CSS, FONT, HTML, IMAGE, JAVASCRIPT, JSON, MANIFEST, OTHER, PDF, SITEMAP, TEXT, UNKNOWN, VIDEO, XML (case-insensitive). |

### Crawl pages for warnings

Crawls the configured domain and stops on bold text containing “warning.” See the [Colly background guide (Chinese)](./go/crawl-web-naruto/README.md).

```bash
go -C scripts/go run ./crawl-web-naruto -allowedDomain=example.com -firstURL=https://example.com/
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-allowedDomain` | Hostname | Empty | Restricts crawl scope. Supply the intended hostname. |
| `-firstURL` | URL | Empty | First seed; supply this, `-extraURLs`, or both. |
| `-extraURLs` | Comma-separated URLs | Empty | Additional seeds or an alternative to `-firstURL`. |
| `-isFoundURLs` | Boolean | `true` | Discover links. Use `-isFoundURLs=false` for seed pages only. |
| `-isBlogDev` | Boolean | `false` | Project-specific HTTP and `.html` URL rewrites. |

### Extract missing filesystem paths

Prints distinct paths from matching Nginx errors, one per line in first-seen order. See [input format and filtering](./go/extract-nginx-missing-files/README.md).

```bash
go -C scripts/go run ./extract-nginx-missing-files -in "<absolute-error-log-path>"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-in` | File path | stdin | Read this log file. |
| `-out` | File path | stdout | Create or replace a file. Input and output cannot be the same file. |
| `-sort` | Switch | Off | Sort paths naturally. |
| `-since` | `YYYY/MM/DD HH:MM:SS` | No time filter | Include entries from the given local time through command startup. Example: `-since="2026/09/09 09:00:00"`. |

### Decode and deduplicate URL paths

Prints decoded paths in first-seen order, skipping protocol-relative URLs and PHP/JSP paths. Input and output are one path per line. See [filtering rules](./go/dedupe-decode/README.md).

```bash
go -C scripts/go run ./dedupe-decode -in "<absolute-path-list-file>"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-in` | File path | stdin | Read this path list. |
| `-out` | File path | stdout | Opens the file for replacement. Choose a different path from the input. |

### Lint selected files

Invokes `npx eslint` through Bash. Use a project with ESLint configured and supply only trusted inputs: outer quoting does not protect paths containing shell metacharacters. `-esCom="--fix"` can rewrite files. [English guide](./go/eslint-files/README.md) · [简体中文](./go/eslint-files/README.zh-CN.md).

```bash
go -C scripts/go run ./eslint-files -root="/path/to/project/" -files="file1.js,file2.js"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-files` | Comma-separated paths | Empty | Select files; can be combined with `-folders`. |
| `-folders` | Comma-separated directories | Empty | Walk these directories for files. |
| `-ext` | Comma-separated extensions | `.js` | Match exact extensions, including their dots, during folder discovery. |
| `-root` | Directory or prefix | Empty | Prefixes inputs by concatenation and changes working directory. No separator is inserted. |
| `-esConf` | Config path | Empty | Select ESLint configuration. |
| `-esCom` | ESLint arguments | Empty | Append arguments to ESLint. |
| `-befCom` | Shell text | Empty | Run before linting. |
| `-aftCom` | Shell text | Empty | Run after linting. |
| `-filesRang` | Directory | Empty | Scan the range for the comparison count; does not select lint targets. |

### Initialize runtime files

Copies files from `assets/data/` to `data/` relative to the working directory. **Overwrites existing files.** Use a fresh destination, never an existing application database. There is no preview or skip-existing switch.

```bash
go run ./scripts/init -copyData=config.json
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-copyData` | Comma-separated filenames without spaces | `config.json,database.db,index.tmpl` | Select assets to copy. |

**Tests:** Run `go -C scripts/go test ./...` for the standalone tools.
The root `go test ./...` covers the application and initializer, not the nested module.

## TypeScript

See the [TypeScript setup and input formats](./typescript/README.md) for installation. Use Node.js 22.18+ in the 22.x series or 24.11+. The calculators and Excel reader require `npm --prefix scripts/typescript ci`; the Git and Duolingo CLIs use Node built-ins. Each CLI accepts `-h` or `--help`.

### Count elapsed days

Prints 30 days between UTC midnights in this example. It does not count both endpoints. Reversed dates give a notice and the absolute difference; equal dates give zero.

```bash
node scripts/typescript/src/calc-datediff.ts 2025-10-01 2025-10-31
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `<start> <end>` | Two `YYYY-MM-DD` dates | Required unless using flags | Pass both positional dates or both named options, never mix the forms. |
| `--start` | `YYYY-MM-DD` | Required with `--end` | Start date for the named form. |
| `--end` | `YYYY-MM-DD` | Required with `--start` | End date for the named form. |

### Calculate annualized return

Prints elapsed days, total return, and annualized return using a 365-day year.

```bash
node scripts/typescript/src/calc-annual-return.ts --start 2022-04-01 --end 2025-10-01 --return=20.20%
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `--start` | `YYYY-MM-DD` | Required | Start date. |
| `--end` | `YYYY-MM-DD` | Required | Must be later than the start date. |
| `--return` | Percentage greater than `-100%` | Required | `20` and `20%` both mean 20 percent. For a loss, use `--return=-15.5%`. |

### Compare Duolingo exports

Lists accounts you follow that do not follow you back, in following-file order. Each UTF-8 JSON array entry needs a safe integer `userId` and strings `username` and `displayName`. Neither input is modified.

```bash
node scripts/typescript/src/calc-mutuals.ts --following "<following-json>" --followers "<followers-json>"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `--following` | JSON file path | Required | Accounts you follow. |
| `--followers` | JSON file path | Required | Accounts that follow you. |

### Count URL parameters in Excel

Reports `exampleName` and `exampleId` counts to stderr without modifying the workbook. Skips empty URLs. There are no flags for arbitrary columns or query keys.

```bash
node scripts/typescript/src/parse-excel-xlsx.ts --file "<workbook.xlsx>" --sheet "<sheet-name>"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `--file` | XLSX file path | Required | Existing workbook. |
| `--sheet` | Worksheet name | Required | The first populated row must contain exactly one `url` header. |

### Fetch origin history with TypeScript

Requires Git 2.36+. This can download substantial history; avoid other Git operations in the clone while it runs. It updates remote refs, not the checked-out branch, and verifies objects before clearing partial-clone settings. Git LFS payloads and submodules are excluded. Rerun after interruption to reuse downloaded objects. See [fetch options](./typescript/README.md#fetch-complete-git-branch-history) or the [Bash alternative](#bash).

```bash
node scripts/typescript/src/fetch-complete-branches.ts --path "<clone>"
```

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `--path` | Directory | Required | Local clone with an `origin`. |
| `--batch-size` | Integer `1`–`10000` | `500` | Missing objects per batch. |
| `--retries` | Integer `0`–`10` | `3` | Retries for recognized network failures. |

**Tests:** After npm setup, run `npm --prefix scripts/typescript test` for the suite.

## Bash

### Set Finder folder icons

Use `batch-set-folder-icons.sh` on macOS with Bash 3.2 or later. It uses built-in
`osascript`, AppKit, ImageIO, `find` and `xattr`. No Homebrew packages are required.

Preview the selected folder and its descendants, then apply the reviewed changes:

```bash
bash scripts/bash/batch-set-folder-icons.sh --path "/Volumes/Photos"
bash scripts/bash/batch-set-folder-icons.sh --path "/Volumes/Photos" --apply
```

Each folder uses its own regular file named `icon.ico` (case-insensitive).
The image must decode as ICO. Renaming a PNG to `icon.ico` does not qualify.
Folders without one inherit nothing and do not count as candidates. The script
does not follow symlinks, parse `Desktop.ini`, convert images or edit source files.
It skips ambiguous case variants and protects unrecognized Finder icon resources
even with `--overwrite`.

- `--path <directory>` (required): Use a real directory path without symlink components.
- `--apply`: Set icons. Without this flag, the script only previews changes.
- `--overwrite`: Include folders with existing custom icons. Preview with this flag before adding `--apply`; replacing an icon does not back it up.
- `--exclude-name <name>`: Add an exact, case-insensitive directory name. Repeat for more names. Excluded trees are pruned; selecting a root inside one is an error. Use `--exclude-name=-archive` for a name starting with a hyphen.
- `--no-default-exclusions`: Disable the [built-in directory list](#exclude-directory-names). Explicit exclusions still apply.
- `-h`, `--help`: Show usage.

`[PREVIEW]` and `[UPDATED]` identify proposed and verified assignments.
`[SKIPPED]` explains protected or ambiguous candidates. `[FAILED]` indicates a
folder error; independent candidates continue. Exit status is `0` for success
including skips, `1` for operational errors or an incomplete scan, and `2` for
invalid arguments or targets. Completed changes are not rolled back.

Finder can create a hidden `Icon` file ending in a carriage return and set
`com.apple.FinderInfo` on the folder. Copies that strip resource forks or
extended attributes can lose the icon. The [PowerShell common-file preset](#skip-common-files)
excludes both icon files. Existing manifests use their recorded exclusions.
See the [tested migration](./PLAYGROUND.read.md#finder-apply-windows-folder-icons).

### Set local Git identity

`bash scripts/bash/batch-set-git-identity.sh --path "<parent-directory>" --username "<name>" --useremail "<email>"` sets Git author information in child repositories, not in global config. [Original guide](https://github.com/chengchuu/go-gin-gee/releases/tag/v1.0.0) · [简体中文](http://blog.mazey.net/2956.html).

Both `--option value` and `--option=value` work. It verifies each local setting; exit 1 means no repositories or at least one failure, 2 means invalid usage.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-path`, `--path` | Directory | Required | Parent directory containing repositories, not one clone. |
| `-username`, `--username` | Name | Required | Git author name, not a hosting account. |
| `-useremail`, `--useremail` | Email | Required | Git author email. |
| `-h`, `--help` | Switch | Off | Print usage and exit. |

### Convert GitHub remotes to SSH

`bash scripts/bash/batch-convert-https-to-ssh.sh` rewrites matching remote URLs in place. Review the hard-coded search root (by default `$HOME/web`) before running; there is no path argument.

No CLI options or preview mode. It searches recursively for `.git` directories under its configured root and rewrites matching `https://github.com/` remote URLs; it does not test SSH access.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| None | N/A | N/A | This script takes no CLI options. |

### Fetch complete origin branch history

`bash scripts/bash/fetch-complete-branches.sh --path "<clone>"` (Bash 3.2+). Requires Git 2.36+. This can download substantial history. Avoid other Git operations in the clone while it runs. It updates remote refs, not the checked-out branch, and verifies objects before clearing partial-clone settings. Git LFS payloads and submodule repositories are excluded. Use the [TypeScript alternative](#typescript) for `--batch-size` and `--retries`.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-path`, `--path` | Directory | Required | One local clone, not its parent. |
| `-h`, `--help` | Switch | Off | Print usage and exit. |

### Application and container helpers

These are maintenance tools, not general-purpose utilities.

#### Clean local assets

`bash scripts/bash/clean-assets.sh` permanently removes both `./data` and `./log` relative to the working directory. Use only in a disposable checkout.

No CLI options or preview. Supplying a path does not redirect the cleanup.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| None | N/A | N/A | This script takes no CLI options. |

#### Build an API image (Docker)

Inspect `bash scripts/bash/docker-build.sh --help` first. Both build modes stop and remove **all containers on the selected daemon**. The default builds and runs; `--build` builds **and pushes** a tagged image. Do not use this wrapper for an isolated, non-publishing build.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `-r`, `--run` | Switch | Default mode | Build and start the container on port 3000. |
| `-b`, `--build` | Switch | Off | Build and push the tagged image; not a local-only build. |
| `NAME=value` | Environment assignment | None | Additional container environment arguments in run mode. The wrapper prints these values; do not pass secrets. |
| `-h`, `--help` | Switch | Off | Print usage and exit. |

#### Run an API image (Docker)

`bash scripts/bash/docker-run.sh "<image-tag>"` stops and removes containers matching the `go-gin-gee` name filter, pulls the image, and starts a container on port 3000. Both Docker wrappers print extra environment arguments; do not pass secrets.

Host and container ports are fixed at 3000; there is no option for a different port or container name.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `<image-tag>` | Image tag | Required | Image to pull and run. |
| `NAME=value` | Environment assignment | None | Optional arguments after the image tag. The wrapper prints these values; do not pass secrets. |
| `-h`, `--help` | Switch | Off | Print usage and exit. |

#### Start the container process

The image invokes `scripts/bash/docker-entrypoint.sh` with the configured command. The entrypoint logs startup and replaces itself with that command; it is not a separate service to launch locally.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `<command> [args...]` | Executable and arguments | Supplied by the container | Passed through to `exec`; no API flags are parsed here. |

### Tests

- **Finder folder icons:** Run `bash scripts/bash/test/test-batch-set-folder-icons.sh` on macOS for the native AppKit checks and controlled traversal tests.
- **Git helpers:** Run `bash scripts/bash/test/test-batch-set-git-identity.sh` or `bash scripts/bash/test/test-fetch-complete-branches.sh` for the corresponding Git helper. [test.sh](./bash/test/test.sh) only prints a timestamp.

#### Container smoke test

With Docker and a local API image, run `bash scripts/bash/test/docker-smoke-test.sh "<image-tag>"`. It starts a disposable container with networking disabled and removes it afterward.

| Parameter | Value | Required / default | Description |
| --- | --- | --- | --- |
| `<image-tag>` | Local image tag | Required | Image to start in a disposable container. |
