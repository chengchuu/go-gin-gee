# Scripts

Use this CLI reference to choose a script and build a command for your shell. After you run the command and confirm it meets your goal, record the case in the [script playground](./PLAYGROUND.read.md).

Run commands from the repository root unless noted. Replace quoted placeholders such as `"<directory>"` with your own paths.

[Go](#go) · [TypeScript](#typescript) · [PowerShell](#powershell) · [Bash](#bash)

**When generating a command:** identify the shell, target path or URL, desired result, and whether changes should be recursive. If a missing detail could change which files or repositories are affected, ask for it. Quote paths and literal replacement values for the user's shell. Show the command without running it. For renames or deletion, give the documented preview first; if the tool has no preview, say so. Do not invent a dry-run flag or silently choose a destructive alternative.

## Go

Use the repository’s [Go version](../go.mod).

- **Pull child repositories:** `go run ./scripts/batch-git-pull -path="<parent-directory>"` runs `git pull` in immediate child repositories with an origin. This can update branches and working files. [Original guide](https://github.com/chengchuu/go-gin-gee/releases/tag/v1.1.0) · [简体中文](http://blog.mazey.net/3035.html).
  - Required: `-path` is the parent of the clones, not a single clone. Optional: `-commands` replaces `git pull` with shell text executed once per eligible repository. Supply only trusted commands. For inspection, `-commands="git status --short"` reports working-tree changes without pulling.
- **Check deployed links:** `go run ./scripts/check-web-links -url="https://example.com/"` checks pages and assets under the project URL. It writes a report only when requested. See [scope, flags, and report format](./check-web-links/README.md).
  - Required: `-url` is an absolute HTTP(S) project root. Only URLs within that origin and path are requested. Set a positive per-request `-timeout` (default `15s`), `-concurrency` (default `8`), or `-maxURLs` (default `10000`).
  - Optional switches: `-showSkipped` lists skipped URLs; `-checkFragments` validates HTML anchors. Both are off by default.
  - `-reportPath` writes or replaces a text report; its parent must exist. Only with that flag, use `-reportTypes="HTML,CSS"` to limit checked-URL details in the file, not the crawl, failures, or counts. Omitted or empty means all. Allowed: AUDIO, CSS, FONT, HTML, IMAGE, JAVASCRIPT, JSON, MANIFEST, OTHER, PDF, SITEMAP, TEXT, UNKNOWN, VIDEO, XML (case-insensitive).
  - Output: live results and a final summary. Checker exit codes: 0 passed, 1 failed or incomplete, 2 invalid arguments (these are the executable's codes, not necessarily those of the `go run` launcher).
- **Crawl pages for warnings:** `go run ./scripts/crawl-web-naruto -allowedDomain=example.com -firstURL=https://example.com/` crawls the configured domain and stops on bold text containing “warning.” See the [Colly background guide (Chinese)](./crawl-web-naruto/README.md).
  - Supply `-allowedDomain` as a hostname and at least one seed: `-firstURL` or comma-separated `-extraURLs`. `-isFoundURLs` defaults to true; use `-isFoundURLs=false` for seed pages only. Leave `-isBlogDev` off unless you want its project-specific HTTP and `.html` URL rewrites.
- **Extract missing filesystem paths:** `go run ./scripts/extract-nginx-missing-files -in "<error-log>"` prints distinct paths from matching Nginx errors. See [input format and filtering](./extract-nginx-missing-files/README.md).
  - `-in` and `-out` are optional: stdin and stdout by default. `-out` creates or replaces a file; input and output cannot be the same file. Output is one path per line in first-seen order. Add `-sort` for natural sorting or `-since="2026/09/09 09:00:00"` for an inclusive local start time through command startup.
- **Decode and deduplicate URL paths:** `go run ./scripts/dedupe-decode -in "<path-list>"` prints first-seen decoded paths, skipping protocol-relative URLs and PHP/JSP paths. See [filtering rules](./dedupe-decode/README.md).
  - Both `-in` and `-out` are optional; omitted means stdin and stdout respectively. Input and output are one path per line. If writing with `-out`, choose a different path from the input: it opens the output for replacement.
- **Lint selected files:** `go run ./scripts/eslint-files -files="file1.js,file2.js"` invokes `npx eslint` through Bash; use a project with ESLint configured. Use only trusted inputs. Adding `-esCom="--fix"` can rewrite files. [English guide](./eslint-files/README.md) · [简体中文](./eslint-files/README.zh-CN.md).
  - Select inputs with `-files` (comma-separated paths), `-folders` (comma-separated directories to walk), or both. `-ext` filters folder discovery by exact comma-separated extensions, including the dots (default `.js`). `-root` prefixes input paths by string concatenation and changes the command working directory; do not assume a separator is inserted.
  - `-esConf` selects an ESLint config; `-esCom` appends ESLint arguments. `-befCom` and `-aftCom` execute shell commands before and after linting. `-filesRang` (spelled exactly so) scans a directory for the comparison count; it does not select lint targets. These string options default to empty except `-ext`. Paths and commands are interpolated into Bash: do not use untrusted input or assume outer quoting will protect paths containing shell metacharacters.
- **Initialize runtime files:** `go run ./scripts/init -copyData=config.json` copies the named asset into `data/` and overwrites an existing file. Without that flag the list also includes the database and template. Use a fresh destination, never an existing application database.
  - `-copyData` takes one comma-separated list of asset filenames (no spaces after commas). The default is `config.json,database.db,index.tmpl`. Source: `assets/data/`; destination: `data/` relative to the working directory. There is no preview or skip-existing switch.

**Tests:** Run `go test ./scripts/...` for Go utility tests.

## TypeScript

See the [TypeScript setup and input formats](./typescript/README.md) for installation. Use Node.js 22.18+ in the 22.x series or 24.11+. The calculators and Excel reader require `npm --prefix scripts/typescript ci`; the Git and Duolingo CLIs use Node built-ins. Each CLI accepts `-h` or `--help`.

- **Count elapsed days:** `node scripts/typescript/src/calc-datediff.ts 2025-10-01 2025-10-31` prints 30 days between UTC midnights; it does not count both endpoints.
  - Pass exactly two positional dates **or** `--start YYYY-MM-DD --end YYYY-MM-DD`, not both. Dates must be valid UTC calendar dates. Equal dates yield zero; reversed dates give a notice and the absolute difference.
- **Calculate annualized return:** `node scripts/typescript/src/calc-annual-return.ts --start 2022-04-01 --end 2025-10-01 --return=20.20%` annualizes a total percentage return over the given dates.
  - Required: `--start` and `--end` in `YYYY-MM-DD` format (end strictly later), and `--return` as a total percentage greater than `-100%`. `20` and `20%` both mean 20 percent; for a loss use `--return=-15.5%`. Prints elapsed days, total return, and annualized return using a 365-day year.
- **Compare Duolingo exports:** `node scripts/typescript/src/calc-mutuals.ts --following "<following-json>" --followers "<followers-json>"` lists accounts you follow that do not follow you back.
  - Required: `--following` and `--followers`, each a UTF-8 JSON array. Each record needs a safe integer `userId` and strings `username` and `displayName`. Compares IDs, prints totals and non-mutual accounts in following-file order; writes neither file.
- **Count URL parameters in Excel:** `node scripts/typescript/src/parse-excel-xlsx.ts --file "<workbook.xlsx>" --sheet "<sheet-name>"` reads the worksheet’s `url` column and reports counts for `exampleName` and `exampleId` without modifying the workbook.
  - Required: `--file` is an existing XLSX workbook and `--sheet` is the worksheet name. The first populated row must contain exactly one `url` header. Reads cell text, skips empty URLs, and writes values and counts to stderr, not stdout. There are no flags for arbitrary columns or query keys.
- **Fetch complete origin branch history:** `node scripts/typescript/src/fetch-complete-branches.ts --path "<clone>"`. Requires Git 2.36+. This can download substantial history. Avoid other Git operations in the clone while it runs. It updates remote refs, not the checked-out branch, and verifies objects before clearing partial-clone settings. Git LFS payloads and submodule repositories are excluded. See the [fetch options](./typescript/README.md#fetch-complete-git-branch-history) or the [Bash alternative](#bash).
  - Required: `--path` is a local clone with an `origin`. Optional: `--batch-size` is the number of missing objects per batch (1–10000; default 500); `--retries` is the retry count for recognized network failures (0–10; default 3). Rerun the same command after interruption to use already downloaded objects.

**Tests:** After npm setup, run `npm --prefix scripts/typescript test` for the suite.

## PowerShell

Run these commands in PowerShell. Use `pwsh` for PowerShell 7 or `powershell.exe` for Windows PowerShell. The [playground](./PLAYGROUND.read.md) includes Windows 10 command lines. From outside a PowerShell session, invoke the script with `pwsh -NoProfile -File` or, on Windows 10, `powershell.exe -NoProfile -File`, followed by the script path and its arguments.

The utilities protect [excluded directory names](#exclude-directory-names) by default. When copying the tools elsewhere, keep their `lib` directory alongside them.

For case conversion, text replacement, date formatting, prefix padding, and both cleanup tools, `-Path` is a required directory and `-Recurse` is optional (off by default). Supply switches by name, without a value. Video numbering only processes immediate files; asset copying uses an explicit path list.

Case conversion and text replacement check for collisions before making changes, including in previews. `-WhatIf` shows one original-to-final operation per item without renaming anything. `-Confirm` asks once per logical rename; declined items are not renamed.

If a rename fails, the batch stops and attempts to restore items still at temporary names. Completed renames stay in place. If a restore fails, the script reports the temporary, original, and intended final paths. This is not a transaction and cannot recover from forced termination or power loss.

- **Convert name case:** `./scripts/powershell/batch-convert-name-case.ps1 -Path "<directory>" -Mode Lower -WhatIf` previews changes to English letters in filenames. Extensions stay unchanged unless requested.
  - `-Mode Upper|Lower` defaults to `Upper`; `-TargetType File|Directory` defaults to `File`. Add `-IncludeExtension` to convert extension case too. `-WhatIf` previews; without it the script renames.
- **Replace text in names:** `./scripts/powershell/batch-replace-name-text.ps1 -Path "<directory>" -Replace "_=-" -WhatIf` previews literal substitutions. Repeat `-Replace` to apply rules in order. Add `-FileType Video` to select files by their original extension, case-insensitively (including `.ts`). The default is `All`. Directory renames ignore this filter.
  - Required: at least one `-Replace "from=to"`. Matching is literal and case-sensitive, not a regex. The first `=` separates the nonempty source from its replacement; an empty replacement deletes the matched text. Repeat the flag (not a comma-separated list). For example, `-Replace "_=-" -Replace " ="` changes underscores to hyphens, then removes spaces.
  - By default, rules apply to the entire filename, including its extension. Use `-ExcludeExtension` to apply rules only to the stem and preserve the last extension, including its period and case. Directory mode ignores the switch and applies rules to the whole directory name.
  - Preview extension-preserving normalization: `./scripts/powershell/batch-replace-name-text.ps1 -Path "<directory>" -FileType Video -Recurse -ExcludeExtension -Replace "-=_" -Replace ".=" -Replace " =_" -WhatIf`. For example, `EXAMPLE-VIDEO.TEST 1080P.MOV` would become `EXAMPLE_VIDEOTEST_1080P.MOV`.
  - `-TargetType File|Directory` defaults to `File`.
- **Normalize dates in names:** `./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path "<directory>" -WhatIf` previews changes such as `25_0714.md` to `20250714.md`. These three name helpers default to immediate files; use `-TargetType Directory` for directories or `-Recurse` for descendants.
  - Leading `YY-MMDD` and `YY_MMDD` keep their existing behavior. `-Century` is an integer base added to the two-digit year (default `2000`).
  - `YYYY_MM_DD`, `YYYY_MMDD`, and `YYYYMM_DD` normalize to `YYYYMMDD` anywhere in a filename stem or directory name. The date can touch letters but cannot be part of a longer digit run. For example, `A2025_07_14_B.MD` becomes `A20250714_B.MD`. Invalid calendar dates are left unchanged with a warning. File extensions are preserved.
  - Add `-ConvertUnixMilliseconds` to convert runs of exactly 13 ASCII digits to UTC `YYYYMMDD_HHMMSS`, dropping milliseconds. Only timestamps strictly before the start of the current UTC day qualify; today's and future timestamps are left unchanged with a warning. For example, `A_1796630061100_B.md` becomes `A_20261207_075421_B.md` when run after December 7, 2026 UTC. Preview first: a 13-digit ID can look like a timestamp, and timestamps in the same second can produce the same destination name.
- **Prefix files with their dates:** Use [the date prefix command](#prefix-files-with-their-dates) to move the selected capture or filename date to the front and remove other valid date tokens from the name.
- **Pad numeric prefixes:** `./scripts/powershell/batch-pad-numeric-filename-prefixes.ps1 -Path "<directory>" -Separator S -Length 3 -WhatIf` previews changes such as `1S_A.mp3` to `001S_A.mp3`. Operates on files only and checks for conflicting targets before renaming.
  - Required: `-Separator` is nonempty literal text (case-sensitive); `-Length` is the desired minimum width, a positive integer. `-PadChar` defaults to `0` and must be one filename-safe character. Only ASCII digits before the first separator qualify; existing longer prefixes are not shortened. No `-TargetType` parameter.
- **Find empty directories:** `./scripts/powershell/batch-remove-empty-directories.ps1 -Path "<directory>"` lists candidates without deleting them. Add `-Recurse -IncludeEmptySubtrees` to include parents that become empty. Only `-IncludePlaceholderFiles` permits removing `.gitkeep` and `.DS_Store`; only `-Delete` enables deletion. The root is preserved.
  - `-IncludeEmptySubtrees` requires `-Recurse`. Other hidden files and directory links count as contents. To preview the exact deletion invocation use `-Delete -WhatIf`. Actual deletion bypasses Trash/Recycle Bin.
- **Find orphan lyrics:** `./scripts/powershell/batch-remove-orphan-lrc-files.ps1 -Path "<directory>" -WhatIf` previews LRC files with no matching audio filename in the same directory. **Without `-WhatIf`, it permanently deletes them.**
  - Only `-Path`, optional `-Recurse`, and PowerShell preview/confirmation switches are needed; there is **no `-Delete` switch**. Basenames match case-insensitively in the same folder, not across descendants. Hidden entries are considered; directory links are not traversed. Supported audio extensions: mp3, ogg, oga, opus, flac, wav, wave, m4a, aac, wma, aif, aiff, aifc, ape, alac, wv, dsf, dff.
- **Copy listed assets:** `./scripts/powershell/batch-copy-listed-files.ps1 -SourceRoot "<source>" -DestinationRoot "<destination>" -FileList "<list>" -WhatIf`. Both roots must be existing, distinct directories; use physical paths without symlinks or junctions. Supply one relative path per UTF-8 line; a single leading slash is relative to the source root. Blank lines are ignored and missing files produce warnings.
  - The entire list is checked before copying. An existing destination file blocks the batch unless you explicitly add `-Force` (including for previews). Both endpoints must be regular files when present; Unix pipes and devices are rejected, even in previews. `-Force` cannot overwrite a listed source through a different spelling of its path, or override directory, link, or traversal conflicts. Keep the trees stable while copying. Remove `-WhatIf` to create child directories and copy files; runtime failures do not undo completed copies.
- **Number video files:** `./scripts/powershell/batch-number-video-files.ps1 -Path "<directory>" -WhatIf` previews immediate video files numbered from `VID0001` by modification time then name, preserving extension case. It selects mp4, mov, mkv, avi, wmv, flv, webm, m4v, mpeg, mpg, 3gp, and ts. No recursion.
  - Video numbering and date formatting ask once per logical rename with `-Confirm`. Numbering can reuse a name another approved file will vacate. If a declined rename blocks an approved target, nothing moves. On failure both scripts attempt to restore still-staged items and report paths they cannot restore; finalized renames are not rolled back.

### Prefix files with their dates

`batch-prefix-file-dates.ps1` renames files without changing their contents or metadata. It keeps the final extension, prefixes the winning date, and removes every valid `YYYYMMDD` or `YYYYMMDD_HHMMSS` token from the original stem. Invalid dates stay in the name and produce a warning. Preview first: an eight-digit identifier can look like a date.

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 -Path "./Photos" -FileType Image -Recurse -WhatIf
./scripts/powershell/batch-prefix-file-dates.ps1 -Path "./Notes" -MetadataSource Filename -DateSourceLabel -Separator '-' -WhatIf
```

| Option | Behavior |
| --- | --- |
| `-Path <directory>` | Required. Scans immediate files. Add `-Recurse` to scan subdirectories. Hidden files, links, and special files are not rename candidates. On macOS and Linux, the command rejects directory names containing literal backslashes because PowerShell resolves them as path separators. |
| `-FileType All\|Video\|Image\|Audio` | Defaults to `All`. Filters by [original extension](#filter-files-by-media-type) before reading metadata. |
| `-MetadataSource ExifTool\|WindowsShell\|Filename` | Defaults to `ExifTool`. See the reader rules below. |
| `-DateSourceLabel` | Off by default. Inserts `MET` for metadata or `NAM` for a filename date immediately after the date prefix. |
| `-Separator '_'\|'-'` | Defaults to `_`. Separates the prefix from the remaining stem, not the date from the time. If prefixing would create an ambiguous date token, the command stops; try `'-'`. |
| `-OnCollision Stop\|SuffixBySize` | Defaults to `Stop`. `SuffixBySize` keeps the largest distinct group at the free clean name, numbers other distinct versions `_ALT_01`, and numbers identical copies `_DUP_01` per representative. It reuses eligible existing representatives without renumbering them. |
| `-ExcludeNames <string[]>`, `-NoDefaultExclusions` | Control [directory exclusions](#exclude-directory-names). |
| `-WhatIf`, `-Confirm` | Preview old and new names and the winning metadata tag or `filename`, or ask before each rename. Declining does not renumber the remaining targets. |

- **`ExifTool`:** Requires `exiftool` on PATH before scanning. See the [Windows 10 setup](../guides/POWERSHELL_FILE_DATE_PREFIX_PLAN.md#set-up-exiftool-on-windows-10). JPEG, TIFF, HEIC, and HEIF use EXIF `DateTimeOriginal` first; without it, IPTC Date Created competes with dates in the filename. MP4 and MOV use `QuickTime:CreationDate` first, then `QuickTime:CreateDate`; M4A uses `QuickTime:CreateDate` only. Valid priority timestamps win even if the filename is earlier.
- **`WindowsShell`:** Requires Windows, not ExifTool. Image Date Taken wins when available; MP4 and MOV DateEncoded competes with filename dates. HEIC metadata availability depends on whether Windows exposes Date Taken for the file. Audio uses filename dates.
- **`Filename`:** Reads only names and requires neither reader. Where metadata and filenames compete, the earliest date wins; on the same day, the earliest timestamp wins over a date without a time. The command preserves the clock fields the reader reports and does not convert them to UTC or infer a time zone.

For example, the second command previews `trip_20260702.md` as `20260702-NAM-trip.md`. When the date prefix is unchanged, an existing `MET` stays even on a filename-only run, and `NAM` upgrades to `MET` when metadata wins. A changed prefix gets a label from the new winner. Preview and confirmation still show the exact winning source.

With the switch on, uppercase `MET` or `NAM` immediately after the date and configured separator is treated as a label, even if you wrote it as part of the stem. Lowercase variants are ordinary text. Turning the switch off does not remove labels. Labels affect filename sort order and collision grouping: otherwise identical names with different labels do not collide.

Remove `-WhatIf` to apply. A missing dependency, metadata read failure, or unresolved collision stops the batch before any rename. Files cannot overwrite existing targets or use another moving file's current name. The destination filesystem must support exclusive renames; the command does not fall back to overwriting operations. Keep the directory stable during the operation. The command attempts to restore still-staged files after an apply failure; completed renames stay in place.

### Create or verify a directory manifest

Use [directory-manifest.ps1](./powershell/directory-manifest.ps1) to record a directory before a move or backup, then compare a restored copy against the same baseline. Run from the repository root in PowerShell:

```powershell
./scripts/powershell/directory-manifest.ps1 -Mode Create -Path "./Photos" -ManifestPath "./Photos.manifest.json"
./scripts/powershell/directory-manifest.ps1 -Mode Verify -Path "./Restored/Photos" -ManifestPath "./Photos.manifest.json"
```

- **Create:** Without `-ManifestPath`, creates a sibling named `<directory>-yyyyMMdd.manifest.json` using the local date. Keep the manifest in an existing, non-excluded directory outside the scanned tree. Existing baselines are never overwritten. A failed scan does not publish a partial manifest.
- **Contents:** Version 4 UTF-8 JSON records `excludeNames` for directories, `excludeFileNames` for files, and an ordinally sorted `files` array. Each entry has `path` (including filename, relative to the root, with a `./` prefix and `/` separators), `fullPath` (the original absolute path), `sizeBytes`, `modifiedUtc`, and `sha256` (the full-file SHA-256 hash). Paths and timestamps are informational; redact absolute paths before sharing a report. Scanning is always recursive and includes hidden regular files in scope. Links, junctions, and special files are reported as skipped, never followed or hashed. Empty directories, permissions, and file contents are not stored. Verification requires a version 4 baseline.
- **Total size:** New manifests include `totalSizeBytes`, the integer sum of the listed files’ logical sizes, not allocated disk space. An empty inventory totals zero; hard-linked files count once per listed path. A missing, invalid, or inconsistent total makes the baseline invalid (exit 2).
- **Verify:** Requires an explicit baseline; writes no files and performs no repairs. Matches by SHA-256 and byte size, counting identical copies. Renames, moves within the scanned scope, and timestamp changes do not fail verification. Modified content counts as a missing baseline copy and an unexpected current copy. Extra copies are reported but only fail with `-Strict`, which requires exact content counts. When copies are identical, the report lists candidate paths without guessing which copy went missing.
- **Exit codes:** `0` = baseline created or all required copies found; `1` = missing copies or extras with `-Strict`; `2` = incomplete operation (for example, invalid manifest, unreadable file, or a detected change during hashing). Read `$LASTEXITCODE` immediately after the command. `excludedDirectories` counts pruned subtree roots; `skipped` counts encountered links and special files.

Add `-SkipCommonFiles` at creation to exclude the [common filename preset](#skip-common-files) before hashing. These files do not contribute to `totalSizeBytes` and are counted separately as `excludedFiles`. Without the switch, no filenames are excluded.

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

The date-prefix regression suite (`test-batch-prefix-file-dates.ps1`) does not require a metadata reader. Run the optional [real-media ExifTool check](../guides/POWERSHELL_FILE_DATE_PREFIX_PLAN.md#run-the-real-media-check) separately.

### Filter files by media type

Case conversion, text replacement, date normalization, date prefixing, and numeric prefix padding accept `-FileType All|Video|Image|Audio`. The default, `All`, also considers non-media files. Presets match the original extension case-insensitively, without inspecting file contents. Directory mode ignores the preset.

- **Video:** mp4, mov, mkv, avi, wmv, flv, webm, m4v, mpeg, mpg, 3gp, ts, m2ts, mts, ogv.
- **Image:** jpg, jpeg, png, gif, webp, bmp, tif, tiff, heic, heif, svg, avif.
- **Audio:** mp3, ogg, oga, opus, flac, wav, wave, m4a, aac, wma, aif, aiff, aifc, ape, alac, wv, dsf, dff.

```powershell
./scripts/powershell/batch-convert-name-case.ps1 -Path "<directory>" -Mode Lower -FileType Audio -Recurse -WhatIf
./scripts/powershell/batch-replace-name-text.ps1 -Path "<directory>" -FileType Image -Recurse -ExcludeExtension -Replace " =_" -WhatIf
./scripts/powershell/batch-normalize-dates-in-names.ps1 -Path "<directory>" -FileType Image -WhatIf
./scripts/powershell/batch-pad-numeric-filename-prefixes.ps1 -Path "<directory>" -FileType Audio -Separator S -Length 3 -WhatIf
```

### Skip common files

Add `-SkipCommonFiles` to case conversion, text replacement, or manifest creation to skip these filenames:

- **Git metadata and conventions:** `.git` (file), `.gitignore`, `.gitattributes`, `.gitmodules`, `.mailmap`, `.git-blame-ignore-revs`, and `.gitkeep`.
- **Editor and build configuration:** `.editorconfig`, `.dockerignore`, and `.npmignore`.
- **OS-generated files:** `.DS_Store`, `Thumbs.db`, and `desktop.ini`.

The switch matches exact original filenames, case-insensitively, at every scanned depth. For renames, it does not change hidden-file handling or directory mode. A skipped file can still block a rename if it occupies the destination. For manifests, the exclusions apply to both visible and hidden regular files.

```powershell
./scripts/powershell/batch-convert-name-case.ps1 -Path './sample' -Recurse -SkipCommonFiles -WhatIf
```

### Exclude directory names

All nine PowerShell utilities above share these defaults: `.git`, `.svn`, `.hg`, `.bzr`, `.jj`, `.sl`, `.vscode`, `.idea`, `.vs`, and `node_modules`.

| Arguments | Directories excluded |
|:---|:---|
| Neither | Defaults |
| `-ExcludeNames 'dist','build'` | Defaults plus `dist` and `build` |
| `-NoDefaultExclusions` | None |
| `-NoDefaultExclusions -ExcludeNames 'dist'` | Only `dist` |

Matching uses the exact original directory name, case-insensitively, at any depth. Hidden and visible directories are equally protected; wildcards are literal. A file with the same name remains eligible. Pass multiple names as a native PowerShell array, not a single comma-separated string. Use a PowerShell session or `-Command` for arrays. Duplicate names are ignored; empty lists, blank names, paths, `.`, and `..` are invalid.

Preview and execution both reject a root at or below an excluded directory. Neither enters an excluded subtree. Directory rename and cleanup preserve ancestors of protected directories, even when only immediate children are candidates. An occupied rename destination still blocks the operation. Copy rejects a protected source or destination root, or a listed path containing a protected directory component, before copying **any** files. Video numbering still processes immediate files only.

Previously, case conversion and text replacement accepted exclusions only in directory mode and could rename descendants of excluded directories. Exclusions now protect whole subtrees in both modes. To inventory everything for a new baseline, explicitly disable the defaults; verification reuses that decision.

```powershell
./scripts/powershell/batch-replace-name-text.ps1 -Path './sample' -Recurse -ExcludeNames 'dist','build' -Replace '-=_' -WhatIf
./scripts/powershell/directory-manifest.ps1 -Mode Create -Path './sample' -ManifestPath './sample.json' -NoDefaultExclusions
./scripts/powershell/directory-manifest.ps1 -Mode Verify -Path './sample' -ManifestPath './sample.json'
```

## Bash

- **Set local Git identity:** `bash scripts/bash/batch-set-git-identity.sh --path "<parent-directory>" --username "<name>" --useremail "<email>"` sets Git author information in child repositories, not in global config. [Original guide](https://github.com/chengchuu/go-gin-gee/releases/tag/v1.0.0) · [简体中文](http://blog.mazey.net/2956.html).
  - All three options are required. `--path` means the parent directory, not the repo itself. `--username` is the Git author name (not a hosting-service login). Both `--option value` and `--option=value` work. It verifies each local setting; exit 1 means no repositories or at least one failure, 2 means invalid usage. `-h`/`--help` prints usage.
- **Convert GitHub remotes to SSH:** `bash scripts/bash/batch-convert-https-to-ssh.sh` rewrites matching remote URLs in place. Review the hard-coded search root (by default `$HOME/web`) before running; there is no path argument.
  - No CLI options or preview mode. It searches recursively for `.git` directories under its configured root and rewrites matching `https://github.com/` remote URLs; it does not test SSH access.
- **Fetch complete origin branch history:** `bash scripts/bash/fetch-complete-branches.sh --path "<clone>"` (Bash 3.2+). Requires Git 2.36+. This can download substantial history. Avoid other Git operations in the clone while it runs. It updates remote refs, not the checked-out branch, and verifies objects before clearing partial-clone settings. Git LFS payloads and submodule repositories are excluded. `--path` is required and names one local clone, not its parent; `-h`/`--help` displays usage. This Bash script has no `--batch-size` or `--retries` options. Use the [TypeScript alternative](#typescript) for those controls.

### Application and container helpers

These are maintenance tools, not general-purpose utilities.

- **Clean local assets:** `bash scripts/bash/clean-assets.sh` permanently removes both `./data` and `./log` relative to the working directory. Use only in a disposable checkout.
  - No CLI options or preview. Supplying a path does not redirect the cleanup.
- **Build an API image (Docker):** inspect `bash scripts/bash/docker-build.sh --help` first. Both build modes stop and remove **all containers on the selected daemon**. The default builds and runs; `--build` builds **and pushes** a tagged image.
  - `-r`/`--run` (default) builds and starts the container on port 3000. `-b`/`--build` selects the publishing branch, **not** a local-only build. Other arguments are treated as environment assignments for the run. Use `-h`/`--help` only to inspect usage; do not propose this wrapper for an isolated, non-publishing build.
- **Run an API image (Docker):** `bash scripts/bash/docker-run.sh "<image-tag>"` stops and removes containers matching the `go-gin-gee` name filter, pulls the image, and starts a container on port 3000. Both Docker wrappers print extra environment arguments; do not pass secrets.
  - Required: one image tag, followed optionally by `NAME=value` arguments for the container. Host and container ports are fixed at 3000; there is no option for a different port or container name. `-h`/`--help` prints usage.
- **Start the container process:** the image invokes `scripts/bash/docker-entrypoint.sh` with the configured command. The entrypoint logs startup and replaces itself with that command; it is not a separate service to launch locally.
  - Arguments are the executable followed by its arguments. The entrypoint passes them through with `exec`; it does not parse API options or choose the server binary itself.

### Tests

- **Git helpers:** Run `bash scripts/bash/test/test-batch-set-git-identity.sh` or `bash scripts/bash/test/test-fetch-complete-branches.sh` for the corresponding Git helper. [test.sh](./bash/test/test.sh) only prints a timestamp.
- **Container smoke test:** with Docker and a local API image, run `bash scripts/bash/test/docker-smoke-test.sh "<image-tag>"`. It starts a disposable container with networking disabled and removes it afterward.
