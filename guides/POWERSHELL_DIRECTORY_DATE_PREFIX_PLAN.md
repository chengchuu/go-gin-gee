# Directory date prefixes: Implementation plan

**Status: Implemented.** The examples below specify expected behavior, not
recorded archive runs. See the [CLI reference](../scripts/README.md#prefix-directories-with-their-dates).

## Goal

Add `scripts/powershell/batch-prefix-directory-dates.ps1` to move a date
already present in a directory name to the front. For example,
`TRAVEL_202305` becomes `202305_TRAVEL`. Use only the directory's own name.
Never infer a date from its parent, its contents, metadata, or filesystem times.

Keep the operations separate in the [standard workflow](../scripts/PLAYGROUND.read.md#new-directories-standard-normalization-workflow):

1. Normalize dates in files and directories with `batch-normalize-dates-in-names.ps1 -TargetType All`.
2. Prefix directory names with the new command.
3. Prefix filenames with `batch-prefix-file-dates.ps1`.
4. Verify content against the original directory manifest in strict mode.

For example, the normalizer turns `北京_2023年5月` into `北京_202305`. The
new command then produces `202305_北京`. It does not convert Chinese dates,
separated calendar dates, or Unix milliseconds itself.

## Command interface

Run from the repository root in Windows PowerShell 5.1 or PowerShell 7.
Set `$path` to the directory whose children should be renamed.

Preview:

```powershell
./scripts/powershell/batch-prefix-directory-dates.ps1 -Path $path -Recurse -WhatIf
```

Review the preview for identifiers that look like dates. For example,
`CASE20201231` becomes `20201231_CASE` even if the digits are a case number.
Narrow the selection with text filters or directory exclusions before applying:

```powershell
./scripts/powershell/batch-prefix-directory-dates.ps1 -Path $path -Recurse
```

| Parameter | Default | Behavior |
| --- | --- | --- |
| `-Path` | Required | Existing root directory. Never rename the root itself. |
| `-Recurse` | Off | Include descendants. Otherwise select immediate children only. |
| `-Separator` | `_` | Use `_` or `-` between the prefix and the remaining name. |
| `-IncludeText` | None | Match any supplied literal substring of the original directory name. |
| `-ExcludeText` | None | Exclude matching names even if included. |
| `-ExcludeNames` | None added | Add exact directory names to the shared exclusion list. |
| `-NoDefaultExclusions` | Off | Disable built-in exclusions, retaining explicit exclusions. |
| `-WhatIf` | Off | Validate and preview the complete plan without renaming. |
| `-Confirm` | Off | Ask once per logical rename after successful preflight. |

No file filters, metadata readers, date-source labels, filesystem fallback,
or collision suffix options. A period in a directory name is not an extension.

## Date selection

### Recognize and validate

Use ASCII digits and the [shared date policy](../scripts/powershell/lib/name-date-policy.ps1).
The minimum is **2005-01-01 inclusive**, or **200501** for a month. Do not
impose a new upper cutoff. Preserve invalid tokens and continue checking
other candidates. Include the original path and token in each warning.

| Form | Recognition |
| --- | --- |
| `YYYYMMDD_HHMMSS` | Match the whole timestamp before considering shorter forms. Validate both day and clock. |
| `YYYYMMDD` | Use the file prefixer's digit boundaries. Adjacent letters are allowed. |
| `YYYYMM` | Require the start or end of the name, an underscore, a hyphen, or a space on each side. Validate the month without inventing a day. |
| `YYYY` | Leave unchanged in v1. |

Reserve the entire span of a timestamp, even when invalid. For example,
`20230515_202306` means May 15 at 20:23:06, not a date and a month.
`20230515_250000` is invalid as a whole. Do not reuse its date or clock as
another candidate. Use a hyphen between a date and a separate month to
disambiguate them. Never extract dates from longer digit runs, including
runs containing non-ASCII decimal digits.

Unlike full dates, months cannot touch letters, periods, or brackets.
`TRAVEL_202305.v2`, `[202305]`, and `(202305)` stay unchanged. The earlier
text replacement step can turn parentheses into recognized separators.

### Limit six-digit warnings

Always warn for invalid full dates and timestamps. For a standalone six-digit
token, validate the month first. Only if invalid, warn when the first four
digits fall in **1800–2199 inclusive**. Otherwise leave the digits alone
without warning. This directory-only heuristic reduces noise from identifiers
and short dates; it does not restrict which valid months can win.

| Token | Interpretation | Warning |
| --- | --- | --- |
| `013711`, `123456`, `179912` | Invalid, outside the warning range | No |
| `180001`, `200412` | Before the minimum month | Yes |
| `200501`, `202305` | Valid months | No |
| `202400`, `202413`, `219913` | Invalid month number | Yes |
| `220013`, `230515` | Invalid, outside the warning range | No |
| `230512` | Valid December 2305, even if intended as a short date | No |

### Preserve month-led names

After validation and warnings, leave the **entire name unchanged** if a
valid `YYYYMM` starts at index zero and is followed by the end of the name,
`_`, `-`, or a space. Keep the original separator, duplicate tokens, and any
earlier or later dates, regardless of `-Separator`. This guard is always on.
It protects the name only: still visit eligible descendants with `-Recurse`.

This preserves `YYYYMM` and `YYYYMM_TOPIC` owners used by the
[monthly organizer](./POWERSHELL_ORGANIZE_FILES_BY_MONTH_PLAN.md#monthly-ownership-and-scan-depth).
The guard also protects space- and hyphen-led topics without making them
monthly owners. A leading day, timestamp, or invalid month does not trigger it.

### Choose and move the winner

For names not protected by the month-led guard:

1. Prefer complete dates over months, even when a month is earlier. Among
   complete dates choose the earliest day. On that day prefer a timestamp
   over a bare date, then choose the earliest time.
2. If only months qualify, choose the earliest month. With no valid candidate,
   leave the name alone.
3. Move the winning token to the front once. Remove only exact repetitions
   of that token. Preserve all other dates, including different precisions,
   in their original relative order. Unlike the file prefixer, do not discard
   the end of a date range.
4. Clean up separators only at the removal boundaries. Preserve unrelated
   punctuation, Unicode text, and internal separators. Join the prefix and
   remaining text with `-Separator`; omit the separator for an empty body.
   The underscore inside a timestamp never changes. Reject a proposed name
   ending in a space or period during preflight on every platform. Do not
   silently trim unrelated punctuation or whitespace to make a target legal.
5. Check that the result parses with the same winner and preserves the
   remaining tokens. If regrouping would create an ambiguous timestamp or
   change the winner, stop preflight with the original path and proposed
   name. Suggest `-Separator '-'` when it resolves the ambiguity. A second
   run with the same options must produce no further changes.

### Expected results

| Original directory | Expected result with default options |
| --- | --- |
| `TRAVEL_202305` | `202305_TRAVEL` |
| `TRAVEL 202305`, `TRAVEL-202305` | `202305_TRAVEL` (independent examples) |
| `202305_TRIP_20230520`, `202305_TRIP_20220401` | Unchanged: preserve the month owner |
| `202305_202305`, `202305-TRIP`, `202305 TRIP`, `202306_20230515` | Unchanged: keep separators and repetitions |
| `20230507_TRAVEL_20230501` | `20230501_TRAVEL_20230507` |
| `189912_TRAVEL_20230515` | Warn and stop: `189912` would become an invalid clock. With `-Separator '-'`: `20230515-189912_TRAVEL`. |
| `202313_TRAVEL_20230515` | Warn and stop: `202313` would become 20:23:13. With `-Separator '-'`: `20230515-202313_TRAVEL`. |
| `TRAVEL20230515` | `20230515_TRAVEL` |
| `北京_202305_旅行` | `202305_北京_旅行` |
| `PHOTO_20230515_123456` | `20230515_123456_PHOTO` |
| `TRAVEL_202305_202305` | `202305_TRAVEL` |
| `TRAVEL_20230507_20230501` | `20230501_TRAVEL_20230507` |
| `TRAVEL_202304_20230515` | `20230515_TRAVEL_202304` |
| `TRAVEL_20230515_20230515_123456` | `20230515_123456_TRAVEL_20230515` |
| `HISTORY_20041231_20050101` | `20050101_HISTORY_20041231`, with a warning |
| `ARCHIVE_200501` | `200501_ARCHIVE` |
| `ARCHIVE_200412`, `BAD_20050229`, `BAD_20250230` | Unchanged, with warnings |
| `PROJECT202305`, `ID_123202305456`, `TRAVEL_2023` | Unchanged |
| `202305`, `20230515`, `202305_TRAVEL`, `MUSIC` | Unchanged |

## Implementation and safety

Keep the entry point responsible for parameters, discovery, planning,
confirmation, execution, and elapsed time. Keep name transformation independent
of filesystem access so it can be tested directly.

| Component under `scripts/powershell/lib/` | Responsibility |
| --- | --- |
| `name-date-policy.ps1` | Reuse minimum-date and invariant calendar validation. |
| `name-date-tokens.ps1` (new) | Extract shared day and timestamp parsing, digit boundaries, earliest-day selection, and fragment joining from `file-date-names.ps1`. Preserve file behavior. |
| `directory-date-names.ps1` (new) | Recognize standalone months, apply the six-digit warning heuristic and month-led guard, select the prefix, preserve distinct dates, and check the result. |
| `directory-exclusions.ps1`, `filename-text-filter.ps1` | Reuse traversal, literal path checks, protected-descendant checks, and case-insensitive directory filters. |
| `rename-helpers.ps1`, `batch-output.ps1`, `elapsed-time.ps1` | Reuse collision checks, approval, temporary renames, recovery, display, and timing. |

Do not add month recognition to the file parser. Keep file-specific metadata,
labels, and collision suffix interpretation in the existing file utilities.

1. Reject an excluded or linked root. Prune excluded trees before traversal.
   Explicitly skip symbolic links and junctions as rename candidates as well
   as traversal targets. Apply text filters to each directory independently.
   Skip a parent rename if it would move a protected descendant, including a
   hidden one, even without `-Recurse`. For each otherwise eligible rename
   blocked this way, show the path and reason in both preview and execution:
   `[SKIPPED] PROJECT_20230515 (contains a protected descendant)`. Count
   these skips separately from unchanged names and declined confirmations.
2. Plan changed names only. Check all sibling targets using the shared
   filesystem comparison rules, including existing hidden files and directories.
   If two sources map to one target or a target is occupied, report the
   paths and fail the entire run before any rename, including in preview.
   For example, `TRAVEL_202305` cannot become `202305_TRAVEL` if the latter
   already exists. One conflict blocks unrelated subtrees too. Narrow the
   run with filters or exclusions and preview again. Filtering out an
   occupied target does not free its name. Never merge, overwrite, delete,
   or add numbered suffixes.
3. Process children before parents. Collect approvals with `Get-ApprovedRenames`
   and finalize each approved directory with `Invoke-ApprovedRenamePlan -FinalizeEach`
   before moving an ancestor. Declining a child keeps its basename; approving
   its parent can still change its path.
4. On failure, stop and attempt to restore unfinished temporary names. Report
   any failed restoration. Completed renames remain in place. Do not promise
   rollback after interruption or power loss.
5. Show the same root-relative mappings in preview and execution, differing
   only in status and color. Use paths at the time of each operation, not
   the final tree: both sides of a child mapping use the original parent
   path. Report rename and skip counts and elapsed time, including no-op
   runs. Return success for a clean preview, successful execution, or no-op;
   return nonzero for preflight and execution failures.

## Recursive example

Input:

```text
ExampleDirectory/
  TRAVEL_202305/
    BEIJING_20230515/
      PHOTO.JPG
    SHANGHAI_20230518/
  FAMILY_202306/
  DIARY_20230701_20230731/
  MUSIC/
  202308_PHOTO/
  HISTORY_18991231/
  .git/
```

Expected tree after `-Recurse`:

```text
ExampleDirectory/
  202305_TRAVEL/
    20230515_BEIJING/
      PHOTO.JPG
    20230518_SHANGHAI/
  202306_FAMILY/
  20230701_DIARY_20230731/
  MUSIC/
  202308_PHOTO/
  HISTORY_18991231/
  .git/
```

Expect five renames, one warning for `18991231`, and no filename or content
changes. Without `-Recurse`, only three immediate children are renamed.
The two nested directory names then remain unchanged under `202305_TRAVEL`.

Selected rows in operation order from separate preview and apply runs:

```text
[PREVIEW] TRAVEL_202305/BEIJING_20230515 -> TRAVEL_202305/20230515_BEIJING
[PREVIEW] TRAVEL_202305 -> 202305_TRAVEL
[RENAMED] TRAVEL_202305/BEIJING_20230515 -> TRAVEL_202305/20230515_BEIJING
[RENAMED] TRAVEL_202305 -> 202305_TRAVEL
```

## Regression and delivery checklist

Add `scripts/powershell/test/test-batch-prefix-directory-dates.ps1`. Use
isolated temporary trees only. No external metadata tools are required.

- Require `test-batch-prefix-file-dates.ps1` and
  `test-batch-normalize-dates-in-names.ps1` to pass **before and after**
  extracting the shared parser. Verify file prefixing still ignores months.
- Test every result row with a no-op rerun. With both separator options,
  preserve `202305_TRIP_20230520` while renaming an eligible child. Check
  that invalid leading months and full dates do not trigger the guard.
- Assert the warning table, including the edges 1799/1800 and 2199/2200.
  Test leap years, invalid clocks, adjacent dates, and IDs such as
  `CASE20201231`. Reject fullwidth and Arabic-Indic digits as date digits;
  do not extract an ASCII date embedded in a mixed digit run.
- Test space-separated names, periods and brackets around months, and
  generated names ending in a space or dot. Use in-memory transformation
  tests where the host filesystem cannot represent a fixture.
- Check that `123456_20230515` fails preflight with `_`: moving the day
  would turn the ID into a clock. With `-`, expect `20230515-123456`.
  Reserve valid and invalid timestamp spans without extra month warnings.
- Compare preview and execution rows and verify previews leave the tree
  unchanged. Exercise nested renames, partial confirmation, no-op runs,
  text filters, default and custom exclusions, hidden protected descendants,
  literal brackets, Unicode names, and links where supported.
- Assert child-before-parent row order and original parent paths in both
  modes. For `PROJECT_20230515/.git`, verify the skip reason, one skip,
  and an unchanged parent with and without recursion.
- Test duplicate targets, occupied file and directory targets, and a conflict
  in one subtree blocking changes elsewhere. Require nonzero status, both
  conflicting paths, and an unchanged tree in preview and execution.
  Inject a rename failure and
  verify recovery of temporary names and reporting of restoration failures.
- Compare file basenames, SHA-256 hashes, and copy counts before and after.
  Check the final tree separately: a content manifest cannot verify names
  or empty directories.
- Run the new suite, the existing file date-prefix and normalization suites,
  then all PowerShell regressions on available Windows PowerShell 5.1 and
  PowerShell 7 hosts. Run `git diff --check` and report unavailable platforms.
- At implementation time, add a parameter table and preview to the
  [CLI reference](../scripts/README.md), then update the standard workflow.
  Keep proposed examples separate from verified execution records.
