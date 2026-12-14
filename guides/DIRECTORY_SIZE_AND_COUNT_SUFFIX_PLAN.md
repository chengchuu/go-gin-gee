# Directory Size and Count Suffix Plan

## Objective

Append a size and file count to the names of immediate child directories that
contain no subdirectories. Leave the selected root unchanged. Version 1 does
not support `-Recurse`.

This is a proposal. The utility, tests, and CLI documentation are not yet
implemented.

## Version 1 scope

List the root's immediate child directories. Inspect only the direct entries
of each eligible child. Never enter a grandchild directory.

| Example under the selected root | Proposed result |
|:---|:---|
| `Photos` contains two files of 100,000 and 44,000 bytes | Rename to `Photos_144K_2F`. |
| `Empty` contains no entries | Rename to `Empty_0B_0F`. |
| `Music` contains a file and an `Albums` directory | Skip `Music` and report the nested directory. Do not inspect `Albums`. |
| `Project` contains a hidden `.git` directory | Skip `Project`. Do not enter or move `.git`. |
| `notes.txt` is directly in the root | Leave it unchanged and exclude it from all totals. |

**Why skip folders with subdirectories?** Counting only direct files could
label a large collection `0B_0F`. Renaming its parent could also move a
protected directory deeper in the tree. Skipping the parent avoids both
problems without a recursive safety scan. To process the albums inside
`Music`, select `Music` as the root of a separate run.

## Shared PowerShell features

Use the existing [PowerShell utility conventions](../scripts/README.md#powershell).
Both exclusion presets are **on by default**. They serve different purposes:
directory exclusions protect paths from renaming, while common filenames
are omitted from the numbers in the suffix.

| Parameter | Default | Effect |
|:---|:---|:---|
| `-Path` | Required | Select the root. Reject a root at or below an excluded directory. |
| `-ExcludeNames` | No additional names | Add exact [directory names](../scripts/README.md#exclude-directory-names) to skip, such as `'Cache','Build'`. Do not inspect their contents. |
| `-NoDefaultExclusions` | Off | Disable only the built-in directory list. Custom exclusions and the one-level limit still apply. |
| `-SkipCommonFiles` | On | Omit [common filenames](../scripts/README.md#skip-common-files) such as `icon.ico`, `desktop.ini`, and `Thumbs.db` from both size and count. Use `-SkipCommonFiles:$false` to count them. |
| `-IncludeText`, `-ExcludeText` | No text filter | Match literal substrings in the full original child directory name, not the files inside it. Match any supplied value. Exclusions win. |
| `-WhatIf` | Off | Preview each original and proposed directory name without changing the filesystem. |
| `-Confirm` | Off | Ask once per proposed directory rename. Leave declined directories unchanged. |

Name matching is case-insensitive. A folder containing only common files
receives `_0B_0F` by default. Those files remain inside the renamed folder.
The suffix describes included files, not necessarily all bytes on disk.

## Naming and safety

- Sum the logical byte sizes of included direct regular files and count those
  same files. Include hidden files unless excluded. Never count links or directories.
- Use base-1000 units (`B`, `K`, `M`, `G`, `T`, `P`) rounded to the nearest
  whole unit. Append `_<size>_<count>F`, replacing a recognized suffix from
  a previous run. Write the file count without thousands separators, followed
  by uppercase `F`. For example, `Music_2G_1200F` contains 1,200 included
  files. Leave an already correct name unchanged.
- Apply the shared directory exclusions. Skip excluded children and directory
  links. Never follow reparse points. A nested directory, including a hidden,
  excluded, or linked directory, makes its parent ineligible.
- Check all proposed names before renaming anything. Stop on a scan failure,
  an occupied destination, or multiple sources targeting the same name.
  Never use partial totals.
- Apply by default through `SupportsShouldProcess`. Report skipped folders
  separately from errors. On failure, attempt to restore directories still
  at temporary names and report failed restores. Completed renames stay in place.
- Report `Elapsed:` once on previews, successful runs, no-op runs, and failures
  after startup. Keep timing out of pipeline results.

## Worked example: preview, apply, and repeat

These are **expected results**, not output from an implemented script. The
messages illustrate what to check, not the exact console wording or order.
Use a disposable test directory for `$root` and run from the repository root.

**Before:** File sizes are in bytes. The dot-prefixed file is marked hidden
on Windows. The contents of nested and excluded directories are irrelevant.

```text
Sample/
|-- Empty/
|-- Notes_1K_1F/
|   |-- draft.md          1,200
|   `-- .index              400
|-- Photos/
|   |-- beach.jpg       100,000
|   |-- icon.ico          6,000
|   `-- sunset.jpg       44,000
|-- Video_2M_1F/
|   `-- clip.mp4      2,000,000
|-- Music/
|   |-- track.mp3       800,000
|   `-- Albums/
|-- Project/
|   `-- .git/
|-- node_modules/
`-- notes.txt             5,000
```

**Preview:** Set `$root` to the temporary `Sample` directory. Verify that
the entire tree stays unchanged after this command.

```powershell
./scripts/powershell/batch-add-directory-size-suffix.ps1 -Path $root -WhatIf
```

```text
Would rename: Empty -> Empty_0B_0F
Would rename: Notes_1K_1F -> Notes_2K_2F
Would rename: Photos -> Photos_144K_2F
Unchanged: Video_2M_1F
Skipped: Music (contains directory Albums)
Skipped: Project (contains directory .git)
Skipped: node_modules (excluded by default)
Preview: 3 would rename, 1 unchanged, 3 skipped
Elapsed: 42 ms
```

For `Notes`, 1,200 + 400 = 1,600 bytes, which rounds to `2K`. The hidden
file counts toward `2F`. The new suffix replaces `_1K_1F` instead of
producing `Notes_1K_1F_2K_2F`.

**Compare the filters:** Before applying anything, run these additional
previews directly in PowerShell. The first counts the folder icon. The
second skips `Photos` entirely, even though it matches the inclusion filter.

```powershell
./scripts/powershell/batch-add-directory-size-suffix.ps1 -Path $root -IncludeText 'photo' -SkipCommonFiles:$false -WhatIf
./scripts/powershell/batch-add-directory-size-suffix.ps1 -Path $root -IncludeText 'photo' -ExcludeNames 'PHOTOS' -WhatIf
```

| Preview | Expected result for `Photos` |
|:---|:---|
| Default | `Photos_144K_2F` (two JPEGs) |
| Count common files | `Photos_150K_3F` (two JPEGs plus the 6,000-byte icon) |
| Exclude the directory | No rename or file scan for `Photos` |

**Apply:** After checking the preview, run this only on the test fixture.

```powershell
./scripts/powershell/batch-add-directory-size-suffix.ps1 -Path $root
```

```text
Renamed: Empty -> Empty_0B_0F
Renamed: Notes_1K_1F -> Notes_2K_2F
Renamed: Photos -> Photos_144K_2F
Summary: 3 renamed, 1 unchanged, 3 skipped
```

**After:** Compare the immediate entries with this list. All files should
retain their original names and contents inside their respective directories.

```text
Sample/
|-- Empty_0B_0F/
|-- Notes_2K_2F/
|-- Photos_144K_2F/
|-- Video_2M_1F/
|-- Music/
|-- Project/
|-- node_modules/
`-- notes.txt
```

**Repeat:** Run the preview again without changing any files. Expect
`0 would rename, 4 unchanged, 3 skipped`. No name should gain a second suffix.

## Collision example: no partial renames

Use a separate temporary root with three empty directories. Both `Photos`
names would resolve to `Photos_0B_0F`. Preview and apply must both report
the conflict and leave all three names unchanged.

```text
Before and after:
CollisionTest/
|-- Empty/
|-- Photos/
`-- Photos_1K_1F/

Expected diagnostic:
Target collision: Photos_0B_0F
  Source: Photos
  Source: Photos_1K_1F
Stopped before renaming. 0 directories renamed.
```

Check `Empty` in particular: even though its own destination is available,
it must not become `Empty_0B_0F`.

## Implementation plan

1. Add `scripts/powershell/batch-add-directory-size-suffix.ps1`. Reuse the
   helpers in [scripts/powershell/lib](../scripts/powershell/lib/) instead of
   copying presets or implementing separate filtering and rename logic:
   - `directory-exclusions.ps1`: build the exclusion set and validate the root.
     Check immediate children before inspecting their contents. Do not run a
     recursive descendant check; any nested directory already blocks its parent.
   - `filename-text-filter.ps1`: use directory mode for candidate names.
   - `common-file-names.ps1`: check the shared set before adding a regular
     file's bytes or incrementing the count.
   - `rename-helpers.ps1` and `elapsed-time.ps1`: reuse collision checks,
     approved renames, recovery, and elapsed-time formatting.
2. Add `scripts/powershell/test/test-batch-add-directory-size-suffix.ps1`
   using isolated temporary directories only.
3. Document the command in `scripts/README.md`. Show a preview first and
   explain why directories with nested folders are skipped.
4. Run the focused test, relevant PowerShell regression suites, and
   `git diff --check`. Report the shell and platform used.

## Regression coverage

- Verify the examples above, including a mixed batch where eligible siblings
  are renamed and skipped directories keep their original paths.
- Verify that nested directories are never enumerated, even when default
  exclusions are disabled. Reject `-Recurse`.
- Check default and custom exclusions, hidden files and directories, and
  reparse points. Never follow links or move protected descendants.
- Compare omitted switches with explicit opt-outs. Test mixed-case `Icon.ico`,
  a nonmatching `other.ico`, and a folder containing only common files.
  Verify that `-NoDefaultExclusions` keeps custom exclusions and does not
  change which regular files count.
- Check that text filters select directories, not individual files, and
  that exclusions override inclusions. Verify timing on every exit path
  after startup and recovery after a simulated rename failure.
- Test decimal unit boundaries, rounding, suffix replacement after a size or
  count change, and a repeat run with no changes.
- Verify that previews and declined renames leave the fixture unchanged.
- Confirm that collisions and enumeration errors stop the entire batch before
  any rename. Use temporary fixtures, never personal directories.
