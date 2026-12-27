# File date prefixes: optional filesystem fallback

**Status: Implemented.** See [the date-prefix guide](./POWERSHELL_FILE_DATE_PREFIX.md#filesystem-fallback).
The examples below describe expected behavior, not completed test runs.

## Goal

Give undated files a useful prefix without replacing a known capture date or
a date already present in the filename. A filesystem timestamp is an estimate:
copying, restoring, or editing a file can change it.

| Parameter | Default | Effect |
|:---|:---|:---|
| `-UseFileSystemDates` | Off | Requires `-DateSourceLabel`. Use the earlier valid creation or last-write timestamp only if the existing selection produces no date. |

Keep all existing parameters and defaults. The switch works with every file
type and all three metadata modes. It does not select or replace a reader.

**Before scanning or initializing a reader**, reject `-UseFileSystemDates`
if `-DateSourceLabel` is omitted or explicitly false, including in previews.
Return a nonzero exit code with this message:

```text
-UseFileSystemDates requires -DateSourceLabel.
```

When fallback is off, preserve the existing selection, filename parsing,
labels, diagnostics, and output. Do not evaluate filesystem dates or apply
the new date-pattern checks.

## Selection order

1. Run the existing selection unchanged. Priority metadata wins first.
   Otherwise, compare valid filename dates and eligible fallback metadata
   under the existing rules. Any winner ends selection, even a date without
   a time. Never fill in a missing clock time from the filesystem.
2. If there is no winner and the switch is off, leave the file unchanged.
3. Only when fallback is enabled and no date won, check the filename stem
   for unsupported date-like text such as `2020-01-15`, `2020_01_15`, or
   `2020年01月15日`. Warn and skip the file rather than adding a potentially
   conflicting date. Do not parse these patterns as new date candidates.
4. Otherwise, validate and compare the file's
   creation and last-write timestamps. Use the only valid timestamp if one
   is unavailable. If neither is usable, warn and leave the name unchanged.
5. Feed the winner into the existing naming, collision, and approval steps.
   Preserve invalid filename tokens and their warnings.

**A failed read is not a missing date.** A missing required reader, fatal
metadata diagnostic, inaccessible file, or filesystem read error must stop
preflight before any rename. Do not retry with a different reader.

## Timestamp and label rules

- Compare `CreationTimeUtc` and `LastWriteTimeUtc` as instants at full precision.
  If identical, prefer creation time. Format only the winner in the machine's
  local time as `YYYYMMDD_HHMMSS`, dropping fractional seconds. Do not change
  how embedded timestamps or filename dates are interpreted.
- For filesystem candidates only, reject unavailable values, exact UTC
  midnight on `0001-01-01`, `1601-01-01`, or `1970-01-01`, and timestamps
  later than a single UTC cutoff captured at startup. Treat the exact Unix
  epoch as a possible placeholder, not the entire day. Reject a candidate
  before 2005-01-01 in UTC or local time before choosing the earlier timestamp.
  Some filesystems do not record birth time; the
  runtime may report a substitute. Neither timestamp proves when a photo
  was taken.
- Use `CRE` for creation time and `MOD` for last write. Keep `MET` and `NAM`
  unchanged. Show the winning field in previews and confirmation prompts.
- On a later run with both switches, keep an existing `CRE` or `MOD` if
  the same prefix wins from the filename. Do not recheck
  filesystem dates once a valid filename date exists. If metadata wins,
  use `MET`. If the prefix changes, label the new winner.
- Recognize uppercase `CRE` and `MOD` only with fallback enabled and only
  in the existing label position with the configured separator. Otherwise
  they remain ordinary text. For example, a filename-only run with just
  `-DateSourceLabel` can turn `20240101_MOD_report.pdf` into
  `20240101_NAM_MOD_report.pdf`. Use both switches consistently to retain
  filesystem labels.

## Preview examples

Run from the repository root in PowerShell. Set
`$Path` to a temporary test directory. This first preview requires no
metadata reader and considers filename dates before filesystem dates.

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 `
    -Path $Path `
    -MetadataSource Filename `
    -UseFileSystemDates `
    -DateSourceLabel `
    -WhatIf
```

Expected results below use local clock times. With the fallback disabled,
the first three files stay unchanged.

| Original | Created | Modified | Expected with fallback |
|:---|:---|:---|:---|
| `notes.pdf` | 2022-06-01 09:15:00 | 2023-01-02 12:00:00 | `20220601_091500_CRE_notes.pdf` |
| `copy.JPG` | 2024-03-01 08:00:00 | 2021-07-16 09:15:32 | `20210716_091532_MOD_copy.JPG` |
| `scan.png` | 2020-05-01 12:00:00 | 2020-05-01 12:00:00 | `20200501_120000_CRE_scan.png` |
| `trip_20230415.jpg` | 2019-01-01 10:00:00 | 2020-01-01 10:00:00 | `20230415_NAM_trip.jpg` |

For a recursive media preview with ExifTool installed:

```powershell
./scripts/powershell/batch-prefix-file-dates.ps1 `
    -Path $Path `
    -FileType Image,Video `
    -MetadataSource ExifTool `
    -UseFileSystemDates `
    -DateSourceLabel `
    -Recurse `
    -WhatIf
```

If `copy.JPG` has EXIF `DateTimeOriginal` equal to `2022:08:02 14:30:00`,
expect `20220802_143000_MET_copy.JPG` instead. The earlier 2021 last-write
time does not compete with EXIF.

## Implementation and validation

1. Add the switch to `scripts/powershell/batch-prefix-file-dates.ps1` and
   pass it to `Get-DatePrefixedName` in `lib/file-date-names.ps1`. Insert the
   fallback immediately before the current no-winner return. Reuse the date
   candidate and naming helpers. Extend label recognition and retention.
2. Preserve filters, exclusions, both separators, extension case, collision
   policies, preview, confirmation, recovery, and elapsed-time reporting.
   Rename only. Never write file contents, metadata, or timestamps.
3. Extend `test-batch-prefix-file-dates.ps1` with temporary fixtures. Use
   controlled timestamp inputs for ties, unavailable values, subsecond
   ordering, and local day boundaries. Do not assume that every filesystem
   allows setting creation time independently.
4. Keep existing test expectations unchanged. Test missing or disabled
   labels, literal `CRE` and `MOD` with fallback off, unsupported patterns,
   sentinel and future timestamps, repeated runs, and metadata priority.
   Verify that fatal reads and unresolved collisions prevent all renames,
   previews leave names unchanged, and successful runs preserve SHA-256 hashes.
5. Update the CLI reference and date-prefix guide when implemented. Run
   the focused and full PowerShell suites using temporary directories only,
   plus `git diff --check`. Report Windows PowerShell 5.1 and PowerShell 7
   results separately, noting any untested platforms.
