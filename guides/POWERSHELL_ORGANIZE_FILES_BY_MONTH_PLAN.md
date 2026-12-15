# Organize Files by Month: Implementation Plan

## Objective

Proposed utility: `scripts/powershell/batch-organize-files-by-month.ps1`.
This is a plan only. The command examples describe the intended interface.

Copy or move dated files into monthly directories without changing their
filenames. Reuse existing topic directories and create missing months as
`YYYYMM`. The relationship between the two roots determines the selection rule:

- **Different roots:** organize every eligible file by its filename month.
- **Same root:** correct files filed too late. Transfer an assigned file only
  when its filename month is **strictly earlier** than its top-level monthly
  directory. Leave same-month and later files alone. Include unassigned files
  only with `-IncludeUnassigned`.

Never compare a file with today's date. Do not consult embedded metadata,
filesystem dates, or dates elsewhere in the filename. Do not rename or delete
directories, remove duplicates, or modify manifests.

## Proposed interface

Run from the repository root in Windows PowerShell 5.1 or PowerShell 7.
Use the existing [PowerShell conventions](../scripts/README.md#powershell).

| Parameter | Default | Behavior |
|:---|:---|:---|
| `-SourcePath` | Required | Existing directory containing the source files. |
| `-DestinationPath` | Required | Existing root of the monthly directories. May equal the source. |
| `-Mode` | `Copy` | `Copy` retains originals. `Move` removes a source only after a successful transfer. |
| `-Recurse` | Off | Extend the source scan as described below. Never search deeper for destination directories. |
| `-IncludeUnassigned` | Off | In same-root mode, include eligible files without a monthly owner. Ignored for different roots. |
| `-FileType` | `All` | Use the shared `Image`, `Video`, `Audio`, and `Document` presets, including arrays and comma-separated selections. |
| `-SkipCommonFiles` | On | Skip [common filenames](../scripts/README.md#skip-common-files). Use `-SkipCommonFiles:$false` to opt out. |
| `-ExcludeNames` | None added | Add exact directory names to exclude from reading and writing. |
| `-NoDefaultExclusions` | Off | Disable only the [built-in directory exclusions](../scripts/README.md#exclude-directory-names). |
| `-WhatIf` | Off | Validate and show the complete plan. Create nothing and transfer nothing. |
| `-Confirm` | Off | Ask per file, showing the action, source, destination, and any required directory creation. |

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

Place each file directly in the selected directory. Do not reproduce the
source hierarchy. Flattening makes collisions possible even across unrelated
source folders.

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
five originals and adds four copies. A repeated copy must report occupied
targets, even when the bytes match. Without `-Recurse`, only the two dated
root files qualify on the initial tree.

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
4. **Preflight the entire batch.** Detect duplicate planned destinations and
   existing items, including hidden files, directories, and links. Respect
   destination filesystem case sensitivity. Report conflicting sources and
   targets. Never overwrite, merge, deduplicate, or invent suffixes. Even if
   an occupant is scheduled to move away, treat it as occupied. A conflict
   anywhere prevents all transfers and directory creation, including in preview.
5. **Preview or confirm.** Use `SupportsShouldProcess`. Show planned folders
   once and each source-to-target mapping. Collect approvals before applying.
   Create a folder only for an approved transfer; declining every transfer for
   a month must not leave an empty folder. Recheck destinations at use time
   and use no-overwrite operations rather than relying on preflight alone.
6. **Transfer safely.** Use an exclusive same-volume move where supported.
   For copies and cross-volume moves, stage into a unique temporary file in
   the destination directory. Verify a cross-volume copy against the source
   using SHA-256 before publishing and removing the original. Never delete
   the source on a mismatch, source change, failed copy, or failed publication.
   Do not treat an arbitrary move error as a cross-volume signal.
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
| Reporting | Check skip reasons, preview versus actual totals, nonzero failures, and a single elapsed-time report. Do not depend on localized confirmation prompt text. |

Exercise cross-volume failure paths with controlled test doubles. Report a
real cross-volume transfer as unverified unless two isolated temporary volumes
are available. Never use personal archives or existing backup directories.

## Delivery checklist

- Implement the utility and its regression suite, then add a parameter table,
  preview examples, and collision warnings to `scripts/README.md`.
- Run the new suite and existing PowerShell regressions on available runtimes.
  Record Windows PowerShell 5.1 and PowerShell 7 results separately, including
  skipped filesystem-specific checks. Run `git diff --check`.
- Add a playground record only after a confirmed run, distinguishing preview
  from actual transfers. No validation or execution is claimed by this plan.
