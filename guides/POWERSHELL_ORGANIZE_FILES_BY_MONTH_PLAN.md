# Organize Files by Month: Implementation Plan

## Objective

Proposed utility: `scripts/powershell/batch-organize-files-by-month.ps1`.
This is a plan only. The command examples describe the intended interface.

Copy or move dated files into monthly directories without changing their
filenames. Reuse existing topic directories and create missing months as
`YYYYMM`. The relationship between the two roots determines the selection rule:

- **Different roots:** organize every eligible file by its filename month.
- **Same root:** require explicit `-Mode Move` to correct files filed too late.
  Move an assigned file only
  when its filename month is **strictly earlier** than its top-level monthly
  directory. Leave same-month and later files alone. Include unassigned files
  only with `-IncludeUnassigned`.

Today's date is for warnings only. Never select a month from embedded metadata,
filesystem dates, or dates elsewhere in the filename. Do not rename or delete
directories, remove duplicates, or modify manifests.

## Proposed interface

Run from the repository root in Windows PowerShell 5.1 or PowerShell 7.
Use the existing [PowerShell conventions](../scripts/README.md#powershell).

| Parameter | Default | Behavior |
|:---|:---|:---|
| `-SourcePath` | Required | Existing directory containing the source files. |
| `-DestinationPath` | Required | Existing root of the monthly directories. May equal the source. |
| `-Mode` | `Copy` | `Copy` retains originals and requires different roots. `Move` supports both layouts. |
| `-OnCollision` | `Stop` | Reject occupied targets. Only `Copy` supports `SkipIdentical` to resume a previous copy. |
| `-Recurse` | Off | Extend the source scan as described below. Never search deeper for destination directories. |
| `-IncludeUnassigned` | Off | Include files without a monthly owner in same-root mode. With different roots, warn once and ignore the switch. |
| `-FileType` | `All` | Use the shared `Image`, `Video`, `Audio`, and `Document` presets, including arrays and comma-separated selections. |
| `-IncludeText` | None | Select filename stems containing any supplied literal substring. |
| `-ExcludeText` | None | Skip stems containing any supplied literal substring, even if included. |
| `-SkipCommonFiles` | On | Skip [common filenames](../scripts/README.md#skip-common-files). Use `-SkipCommonFiles:$false` to opt out. |
| `-ExcludeNames` | None added | Add exact directory names to exclude from reading and writing. |
| `-NoDefaultExclusions` | Off | Disable only the [built-in directory exclusions](../scripts/README.md#exclude-directory-names). |
| `-WhatIf` | Off | Validate and show the complete plan. Create nothing and transfer nothing. |
| `-Confirm` | Off | Ask per file, showing the action, source, destination, and any required directory creation. |

Reject same-root copies even when `-Mode` is omitted: a copy would leave the
misplaced original eligible on every run. Never silently switch to a move.
Reject `-Mode Move -OnCollision SkipIdentical` for either layout. Validate
these combinations before scanning, including in previews.

## Selection rules

### Monthly ownership and scan depth

Only an **immediate child of the root** can establish ownership. Carry its
month unchanged into every nested directory. Do not search for the nearest
date-like parent. The root's own name never establishes ownership.

| Scope | Without `-Recurse` | With `-Recurse` |
|:---|:---|:---|
| Different roots | Files directly in the source root | Root files and all eligible descendants |
| Same root | Direct files of each top-level monthly directory | All eligible files in those monthly trees |
| Same root with `-IncludeUnassigned` | Also include files directly in the root | Also include root files and ordinary directory trees |

For example, `202305_DIARY/202201_HISTORY/20220301_A.jpg` belongs to
`202305`, so it can move to March 2022. In contrast,
`UNSORTED/202305_DIARY/20220301_A.jpg` is unassigned. Only
`-IncludeUnassigned -Recurse` selects the latter in same-root mode.
Neither switch relaxes the comparison for assigned files.

### Recognized names

Use ASCII digits and strict, culture-independent calendar validation. Compare
validated six-digit months, including the year. Preserve the entire original
filename, including casing, extension, timestamps, and source labels.

| Input | Interpretation |
|:---|:---|
| `202203`, `202203_TRAVEL`, `202203_FAMILY_TRIP` | March 2022 directory. A topic after the underscore must be nonempty. |
| `202213`, `202200_A`, `202203_`, `202203-TRAVEL`, `20220301` | Ordinary directory, never a monthly destination. |
| `20220301_A.jpg`, `20220301-photo.jpg`, `20220301.jpg`, `20220301` | Valid leading date followed by underscore, hyphen, dot, or end of name. |
| `20240229_123456_MET_photo.JPG`, `20240229_NAM_B.md` | February 2024. No interpretation of the suffix. |
| `20230229_bad.jpg`, `20220431.jpg` | Invalid calendar date. Warn and skip. |
| `photo_20220301.jpg`, `2022-03-01_A.jpg`, `20220301123.jpg`, `20220301topic.jpg` | No supported date prefix. Skip. |

Warn for valid dates before 1900 or later than the local calendar day captured
at startup. Keep them eligible under the normal rules. For example, the ID in
`10001010_scan.pdf` also parses as a date and could create `100010/`. Review
the preview before applying. There is no hard year range or current-month cutoff.

Use `lib/filename-text-filter.ps1` for case-insensitive literal matches against
the original name without its last extension, not the directory path. For
example, `-ExcludeText '_CRE_', '_MOD_'` excludes those exact markers in
underscore-separated names. Supply hyphen variants separately as needed.
These are text filters, not a parser for date-source labels.

### Destination lookup

Index immediate destination children by month, retaining all matches. For
each **required** month:

1. Reuse the sole eligible directory, keeping its exact name.
2. With no match, plan one new `YYYYMM` directory for all files in that month.
3. With multiple matches, stop and list them. Never prefer a bare month over a
   topic or infer a topic from a source path. An unused duplicate month does
   not block unrelated transfers.
4. Treat excluded, hidden, or linked matching directories as blocked, not
   missing. Do not enter them or create an alternative to bypass protection.
   A file or link occupying a required new directory path also blocks the plan.

One blocked or ambiguous **required** month stops the entire batch. For
example, excluding `202203_TRAVEL` protects it but also prevents filing March
2022 there. Narrow the source selection with text or file-type filters instead
of bypassing the exclusion. Honor exclusions on planned bare month names too.

Place each file directly in the selected directory. **Recursive moves remove
files from curated subfolders** such as `202201_HISTORY`; the destination
does not retain that hierarchy. Unrelated folders can supply the same name.

## Worked examples

### Different roots: archive a collection

Initial tree:

```text
ExampleDirectory1/
  202203_TRAVEL/
  202204_SKY/
  202304_DIARY/
ExampleDirectory2/
  20220301_FILENAME.jpg
  20220510_PHOTO.jpg
  README.md
  DIR_SKY/
    20220315_FILENAME.jpg
    20220512_CLIP.MP4
```

Proposed preview:

```powershell
./scripts/powershell/batch-organize-files-by-month.ps1 `
  -SourcePath './ExampleDirectory2' -DestinationPath './ExampleDirectory1' `
  -Recurse -WhatIf
```

Expected plan (paths relative to their respective roots):

```text
CREATE 202205/
COPY   20220301_FILENAME.jpg         -> 202203_TRAVEL/20220301_FILENAME.jpg
COPY   DIR_SKY/20220315_FILENAME.jpg -> 202203_TRAVEL/20220315_FILENAME.jpg
COPY   20220510_PHOTO.jpg            -> 202205/20220510_PHOTO.jpg
COPY   DIR_SKY/20220512_CLIP.MP4     -> 202205/20220512_CLIP.MP4
SKIP   README.md                     (no leading date)
Preview: 4 copies, 1 new directory, 1 skipped file.
```

Preview leaves both trees unchanged. Applying without `-WhatIf` retains all
five originals and adds four copies. By default a repeated copy reports occupied
targets, even when the bytes match. Without `-Recurse`, only the two dated
root files qualify on the initial tree.

### Different roots: resume an interrupted copy

Suppose both March copies succeeded but neither May copy was published.
Preview the retry with the same roots and filters:

```powershell
./scripts/powershell/batch-organize-files-by-month.ps1 `
  -SourcePath './ExampleDirectory2' -DestinationPath './ExampleDirectory1' `
  -Mode Copy -OnCollision SkipIdentical -Recurse -WhatIf
```

Expect two verified skips, two proposed copies, and one undated file skipped.
Plan `202205/` only if it is still missing. If either March copy differs,
print the conflict and the proposed May transfers, exit nonzero, and apply
nothing. A fully completed identical retry reports four verified skips and
zero copies. No progress file or automatic retry is required.

### Same root: correct misplaced files

Initial tree:

```text
Photos/
  20220101_A.jpg
  UNSORTED/
    20220201_B.jpg
  202203_TRAVEL/
    20220315_C.jpg
    20220501_D.jpg
  202305_DIARY/
    20220401_E.jpg
    202201_HISTORY/
      20220301_F.jpg
```

```powershell
./scripts/powershell/batch-organize-files-by-month.ps1 `
  -SourcePath './Photos' -DestinationPath './Photos' `
  -Mode Move -Recurse -WhatIf
```

Compare these previews on the **same initial tree**:

| File | Owner | Default selection | With `-IncludeUnassigned` |
|:---|:---|:---|:---|
| `20220101_A.jpg` | None | Skip | Move to new `202201/` |
| `20220201_B.jpg` | None | Skip | Move to new `202202/` |
| `20220315_C.jpg` | `202203` | Skip: equal | Skip |
| `20220501_D.jpg` | `202203` | Skip: later | Skip |
| `20220401_E.jpg` | `202305` | Move to new `202204/` | Same |
| `20220301_F.jpg` | `202305` | Move to `202203_TRAVEL/` | Same |

Expected totals: two moves and one new directory by default; four moves and
three new directories with the switch. Without recursion, only E qualifies
by default, or A and E with the switch.

Expected tree after applying the recursive move **with** `-IncludeUnassigned`:

```text
Photos/
  202201/20220101_A.jpg
  202202/20220201_B.jpg
  202203_TRAVEL/
    20220301_F.jpg
    20220315_C.jpg
    20220501_D.jpg
  202204/20220401_E.jpg
  202305_DIARY/
    202201_HISTORY/
  UNSORTED/
```

Empty folders remain. A second identical move is a no-op.

## Implementation sequence and safety

1. **Resolve both roots.** Require existing filesystem directories. Normalize
   relative paths, trailing separators, and case according to the filesystem.
   Determine identity before testing ancestry. Reject either direction of
   nesting using path components, not string prefixes (`Photos` and
   `Photos2` are siblings). Reject ambiguous link aliases and paths that
   PowerShell cannot address literally. Never follow directory links or
   junctions into another tree.
2. **Apply shared policies.** Reuse `lib/directory-exclusions.ps1` for both
   roots, ancestors, and pruning before traversal; `lib/common-file-names.ps1`
   for common files; and `lib/media-extensions.ps1` for preset validation.
   Match exclusions and extensions case-insensitively. Skip hidden entries,
   links, and nonregular files as sources. Use literal paths throughout.
3. **Snapshot and plan.** Index destinations, then enumerate sources once
   with their top-level owner. Apply filters and date rules before destination
   lookup. Record source, owner, target month, final path, and action. Group
   required directory creations and sort transfers deterministically. Never
   enumerate newly transferred files. Stop on an incomplete scan.
4. **Preflight the entire batch.** Apply the checks below before creating
   directories, staging files, or prompting. Collect conflicts across the
   plan. Print proposed actions and conflicting paths even under `-WhatIf`.
   Any unresolved conflict means a nonzero exit and zero mutations.
5. **Preview or confirm.** Use `SupportsShouldProcess`. Show planned folders
   once and each source-to-target mapping. Collect approvals before applying.
   Create a folder only for an approved transfer; declining every transfer for
   a month must not leave an empty folder. Recheck destinations at use time
   and use no-overwrite operations rather than relying on preflight alone.
6. **Transfer safely.** Follow the transfer and verification rules below.
   Never overwrite, merge, deduplicate, or invent suffixes.
7. **Report partial failures.** Stop on the first transfer error. Clean up
   only temporary files created by this run. Leave completed transfers and
   created directories in place. If source removal fails after publication,
   report both paths and the retained copy. Report completed, skipped,
   declined, failed, and pending transfers separately. This is not a
   transaction; avoid concurrent writers and inspect partial results before
   retrying.
8. **Finish consistently.** Return success for a valid preview, no-op, or
   completed run. Return nonzero for invalid inputs, scan or planning errors,
   and transfer failures. Use `lib/elapsed-time.ps1` to print elapsed time once
   on previews, no-ops, successful runs, and runtime failures.

## Collision and preflight checks

- Group all planned targets **before** considering identical skips. Two
  sources mapping to one target are always a conflict, even with equal bytes.
  Use destination case sensitivity. Extract reusable comparison and lookup
  logic from `Get-DateDirectoryComparer` and `Find-DateTarget` in
  `lib/file-date-collisions.ps1` into a shared helper where applicable. Keep
  date-prefix naming policies separate. Do not create case probes in preview.
- Under `Stop`, every occupied final path blocks the batch, even if scheduled
  to move away. Under `SkipIdentical`, only an accessible, unprotected regular
  destination file with matching size and SHA-256 qualifies. Compare both
  files, even in preview. Different bytes, unreadable or changing files,
  hidden items, directories, and links remain conflicts. A verified skip
  changes neither file nor its timestamps; report it separately.
- On Windows PowerShell 5.1, validate absolute directory, final file, and
  reserved staging paths against supported path and component limits before
  applying. Include the full temporary name even if the final name is short.
  Report the offending path. Do not depend on long-path support being enabled.
- Check source readability and required deletion permissions where detectable.
  Reject a read-only source where removal requires clearing its attribute,
  particularly a Windows cross-volume move. Never clear attributes. A lock or
  access failure discovered during planning blocks the batch; a later one is
  a runtime failure. No preflight can guarantee future access or free space.

## Transfer integrity and recovery

### Choose the operation

| Operation | Required behavior |
|:---|:---|
| Same-volume move | Rename exclusively without replacing an occupant. No byte copy or source deletion step. |
| Copy on any volume | Stage, verify, preserve timestamps, and publish. Retain the original. |
| Cross-volume move | Perform the verified copy, then remove the unchanged source only after successful publication. |

Determine volume identity per source and destination directory, using the
existing parent for a planned folder. Compare volume identities on Windows
and filesystem device IDs on macOS/Linux, not drive letters or path prefixes.
Recheck before applying. If identity cannot be established safely, stop the
move. Do not rely on `File.Move` throwing across volumes: it can copy and
delete instead. Require a rename-only, no-replace primitive, such as Windows
`MoveFileEx` without copy or replace flags, or the existing exclusive Unix
rename primitive. Never reinterpret an arbitrary rename failure as permission
to copy and delete.

### Verify every byte copy

1. Capture source identity, size, and UTC timestamps. Stage in the target
   directory using exclusive creation and a unique `.__month_<32 hex digits>.tmp`
   name. Other tools may see these files. Ignore this exact pattern as source
   candidates and when grouping planned transfers, never as permission to
   overwrite an occupied path. Do not reuse or delete another run's files.
2. Hash the source with SHA-256 and independently read back the completed
   staging file to compare size and SHA-256. This applies even to same-volume
   copies. Hashing during the source read can save a pass, but verification
   still reads the entire staged file and requires space for it. Resuming
   also reads matching-size source and destination files to verify skips.
3. Preserve `LastWriteTimeUtc` to destination precision and `CreationTimeUtc`
   where supported. Report unavailable creation time rather than promising
   the original birth time. Fail on a required timestamp error before
   publication. These dates can influence subsequent filesystem fallback.
4. Publish the verified file by exclusive rename in its destination directory.
   Check source identity and stability before publication and again before
   removal for a move. Never remove a changed, replaced, or uncertain source.
   If a new occupant appears, stop without replacing it.

SHA-256 covers the primary file contents, including embedded media metadata.
Never rewrite those contents. Copies do not guarantee permission, extended
attribute, resource fork, or alternate data stream preservation. Limit
cross-volume moves to ordinary files: reject unsupported additional data or
metadata that would be lost, and fail closed if safe transfer cannot be
established. Use a dedicated archival tool when exact metadata is required.

### Recover from interruptions

| Failure point | Result and next step |
|:---|:---|
| Before publication | Keep the source. Remove only this run's unfinished stage when possible; report cleanup failures with the exact path. |
| After publication, before successful source removal | Retain both files, report both paths, and stop. Inspect and reconcile manually; a move retry must not silently delete or skip either file. |
| After earlier transfers succeeded | Keep completed work. Preview a new plan; use `SkipIdentical` for copy retries. Completed moves normally drop out of selection. |
| Forced termination | Cleanup may not run. Report discovered stale stages for manual inspection; never infer completion from a stage or automatically purge it. |

## Regression plan

Add `scripts/powershell/test/test-batch-organize-files-by-month.ps1` during
implementation. Use unique temporary directories and synthetic contents only.
Start each scenario from a fresh tree unless testing a rerun. Snapshot relative
paths, empty directories, and file SHA-256 hashes before and after each run.
Clean up only the test-owned root in a final cleanup step.

| Test group | Required assertions |
|:---|:---|
| Worked examples | Reproduce both trees and all scan depths. Check preview counts, exact final paths, original filename case, hashes, and retained empty folders. |
| Ownership | Verify earlier, equal, later, and December-to-January comparisons. Nested month names never override top-level ownership. An ordinary top-level folder remains unassigned even with a dated descendant. |
| Root identity | Equivalent relative and absolute paths select same-root mode. Test trailing separators, platform-appropriate case behavior, sibling prefixes, nesting in both directions, and missing roots. |
| Dates | Exercise every recognized and rejected form above, leap years, invalid days and months, extensionless files, and a valid future month with different roots. |
| Destination index | Reuse bare and topic months. Create one folder for many files. Block ambiguous required months, protected destinations, and occupied directory paths. Allow unused duplicate months. |
| Exclusions and presets | Test default and custom exclusions, disabled defaults with custom exclusions retained, excluded roots, common-file filtering, and array versus comma-separated media presets. |
| Literal paths | Include Unicode, spaces, apostrophes, and square brackets. Check links and junctions where supported. Ensure excluded contents are never read or written. |
| Collisions | Flatten two identical basenames from different folders. Test existing files, hidden occupants, directory blockers, and case variants. Include an unrelated valid transfer and prove zero mutations on any conflict. |
| Confirmation and preview | Verify no directory creation in preview or when all transfers are declined. Approve one of two files for a shared month and verify only that file transfers. |
| Copy and move | Check unchanged source hashes on copy, successful source removal on move, repeated copy conflicts, and repeated same-root move no-ops. |
| Failure injection | Simulate scan failure, a newly occupied target, copy failure, hash mismatch, changed source, and source-removal failure. Check exit status, retained originals, completed transfers, pending counts, and temporary cleanup. |
| Mode validation | Reject implicit and explicit same-root copies, including root aliases. Reject `SkipIdentical` with moves. Warn once for different-root `-IncludeUnassigned` without changing selection. |
| Date warnings and filters | Warn but keep otherwise eligible pre-1900 and future dates. Test 1900, today, and tomorrow with a fixed clock. Check case-insensitive stem matching, multiple terms, exclusion priority, and estimated-date markers. |
| Resume | Interrupt after two copies. Verify strict retry fails; identical-skip retry completes only the remaining files. Reject same-size different bytes, failed hashing, and duplicate planned sources even with identical content. |
| Windows limits | Test final and staging path boundaries independently, including a short final name with an overlong staging path. Check zero mutations on preflight failure. |
| Volume routing | Exercise same, different, and unknown volumes. Verify native rename errors never trigger copy/delete. Test read-only and locked sources, unchanged attributes, and access loss during transfer. |
| Integrity | Verify SHA-256 on every copy path, modification time at destination precision, supported creation time, and unsupported metadata rejection for cross-volume moves. |
| Recovery | Simulate publication races, stale stages, failed cleanup, and failed deletion after publication. Check both retained paths, no overwrites, and no deletion of unrelated temporary files. |
| Conflict preview | Show proposed actions and all detected conflicts, return nonzero, and leave both trees untouched. Test ambiguous and excluded months alongside a valid transfer. |
| Reporting | Check skip reasons, preview versus actual totals, nonzero failures, and a single elapsed-time report. Do not depend on localized confirmation prompt text. |

Exercise cross-volume failure paths with controlled test doubles. Report a
real cross-volume transfer as unverified unless two isolated temporary volumes
are available. Never use personal archives or existing backup directories.

## Delivery checklist

- Implement the utility and its regression suite, then add a parameter table,
  preview examples, flattening and integrity warnings, and retry instructions
  to `scripts/README.md`. Update both utility counts from 11 to 12 on delivery.
- Run the new suite and existing PowerShell regressions on available runtimes.
  Record Windows PowerShell 5.1 and PowerShell 7 results separately, including
  skipped filesystem-specific checks. Run `git diff --check`.
- Add a playground record only after a confirmed run, distinguishing preview
  from actual transfers. No validation or execution is claimed by this plan.
