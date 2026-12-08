## Date source label plan

**Status:** Approved and implemented. See the [CLI reference](../scripts/README.md#prefix-files-with-their-dates) for usage.

### Goal

Let the command record, in the filename itself, whether the winning date came from embedded metadata or from the original filename. The label is a fixed 3-character uppercase code placed between the date prefix and the remaining stem. The exact winning tag or property stays in the `-WhatIf` and `-Confirm` text.

Non-goals:

- No change to date selection or to the default output.
- No metadata writes, report file, or per-standard codes (`EXF`, `IPT`, and so on).
- No label for files that have no valid date. They stay unchanged.

### Parameter

- Add `-DateSourceLabel` as a switch. It is off by default, so output without the switch is identical to today.
- Use "label" in documentation and messages. The project already uses "tag" for EXIF tags.
- Enabling the switch on a library that is already prefixed renames each file once. Disabling it later does not remove existing labels: they become ordinary stem text.

### Vocabulary

The vocabulary is a closed list of two codes, defined in one place so code, tests, and docs share it.

| Code | Meaning | Winning sources |
| --- | --- | --- |
| `MET` | Embedded metadata | EXIF `DateTimeOriginal`, `QuickTime:CreationDate`, `QuickTime:CreateDate`, IPTC Date Created, XMP `DateCreated`, `System.Photo.DateTaken`, `System.Media.DateEncoded` |
| `NAM` | Original filename | A `YYYYMMDD` or `YYYYMMDD_HHMMSS` token in the stem |

- The code is `NAM` when the winning source is `filename`. Every other winner maps to `MET`.
- Both codes avoid common camera prefixes (`IMG`, `DSC`, `VID`, `MOV`, `PXL`, `MVI`, `PIC`, `SDC`) and the collision words `ALT` and `DUP`.
- Adding a code later needs a plan update, a test, and a documentation change.

### Name format

`<prefix><separator><LABEL><separator><remaining stem><collision suffix><extension>`

- Use the configured `-Separator` on both sides of the label. If no stem remains, omit the second separator.
- The collision suffix (`_ALT_nn`, `_DUP_nn`) stays terminal, so `20260801_010203_MET_IMG_0001_ALT_01.jpg` is valid.

Expected examples (illustrative, not execution results):

- `IMG_0001.jpg`, Date Taken `2026-08-01 01:02:03` → `20260801_010203_MET_IMG_0001.jpg`
- `project_topic_20260702.md`, no metadata → `20260702_NAM_project_topic.md`
- `20260801.md` (stem is only a date) → `20260801_NAM.md`
- With `-Separator '-'`, `trip_20260702.mp4` → `20260702-NAM-trip.mp4`

### Recognition and idempotency

- Recognize a label only when the switch is on. Without it, a labeled name is treated as ordinary stem text.
- A label is recognized only in this position: after any generated collision suffix is stripped, the first valid date token at index 0, then the separator, then exactly `MET` or `NAM`, then a separator or the end of the stem. Matching is ordinal and case-sensitive.
- **Sticky rule:** if a label exists and the computed prefix is unchanged, keep the label, with one exception: `NAM` may be replaced by `MET`. If the prefix changes, derive the label from the new winner. A rerun with `-MetadataSource Filename` therefore cannot downgrade `MET` to `NAM`.
- A second run with identical inputs and options must propose no changes. Add the label to that guarantee.
- A stem that already begins with `MET` or `NAM` after the date (for example `20260801_MET_notes`) is read as a label when the switch is on. Document this and test it.

### Implementation outline

Files and responsibilities, with no code:

1. **`lib/file-date-names.ps1`**
   - Add a switch to `Get-DatePrefixedName`.
   - Order of work: strip the generated collision suffix, detect and strip an existing label, compute the winner as today, derive or keep the label, build the new stem, apply the guards, and return a `Label` property.
   - `CleanName` includes the label so the collision code keeps a stable family key.
   - Add a helper that maps a source to a label and one that recognizes an existing label.
   - Keep the existing ambiguity guard (`-Separator '-'` hint) and the look-alike generated-suffix guard. Add a guard that the new name re-parses to the same label and stem.
2. **`batch-prefix-file-dates.ps1`**
   - Add `[switch]$DateSourceLabel`, pass it through, and carry `Label` on each plan entry.
   - The `ShouldProcess` text keeps the exact source and notes when a label is kept by the sticky rule.
3. **`lib/file-date-collisions.ps1`**
   - Expect no logic change, because it works from `NewName` and `CleanName`. Confirm during implementation that representative families and `Set-DateSuffixTarget` behave correctly with a label in the stem.
4. **`lib/file-date-metadata.ps1`**: no change.
5. **Docs:** update the plan's name-construction and idempotency sections, the README option table and examples, and a note on the limitations below.

### Collision behavior

- The label is part of the name, so it is part of the collision key. Two files with the same date and stem but different labels do not collide.
- Accepted consequence: identical copies with different labels are not detected as duplicates and never trigger `SuffixBySize`.
- Within one label, collisions, `_ALT_nn`, `_DUP_nn`, and later-arrival matching work as specified in [collision handling](#collision-handling).

### Limitations to document

- Case conversion or text replacement scripts can change the label. A lowercased `met` is not recognized, so a later run with the switch adds a new label.
- User-authored stems that start with `MET` or `NAM` are misread as labels.
- Labeled names sort by date, then label, then name, so files with the same timestamp but different sources sort apart.

### Regression test plan

Keep deterministic cases independent of ExifTool and Windows Shell by substituting the metadata reader.

- **Switch off:** the existing date-prefix suite passes unchanged.
- **Mapping:** each of the eight winning sources yields `MET`. A filename winner yields `NAM`. A file with no valid date stays unchanged and gets no label.
- **Format:** timestamp and date-only prefixes, both separators, an all-date stem, and punctuation in the stem.
- **Idempotency:** a second run is a no-op for both labels and both separators.
- **Sticky rule:**
  - A `-MetadataSource Filename` run after an ExifTool run keeps `MET`.
  - `NAM` is upgraded to `MET` when metadata later wins with the same prefix.
  - A changed prefix recomputes the label.
- **Recognition strictness:** `met`, `Met`, `MET1`, and a label not directly after the date are not labels. A terminal label is valid when no stem remains, as in `20260801_NAM.md`. A camera stem such as `20260801_IMG_0001.jpg` is not misread.
- **Misread stems:** a stem beginning with `MET_` or `NAM_` is read as a label, as documented.
- **Collision interaction:** `_ALT_nn` and `_DUP_nn` with labels, later arrivals, a folder mixing labeled and unlabeled files, and same-date files with different labels.
- **Guards:** ambiguous-prefix and generated-name look-alike cases still throw with the documented hints.
- **Preview and confirmation:** declining one item does not change other targets or labels.
- **Real media:** extend the real-media check with expected labels for JPEG, TIFF, HEIC, MP4, MOV, M4A, and a filename-only file. On Windows 10, check labels for Shell `DateTaken` and `DateEncoded` winners.
- **Platforms:** run on case-sensitive and case-insensitive filesystems and record OS, PowerShell version, and available readers.

### Delivery stages

1. Confirm this plan and the vocabulary.
2. Implement name construction, recognition, and the sticky rule, with deterministic tests.
3. Wire the parameter and preview text, then update the README.
4. Update the real-media check and run it.

### Confirmed decisions

1. Opt-in `-DateSourceLabel`, off by default.
2. The label sits directly after the date prefix.
3. The sticky rule, including the `NAM`-to-`MET` upgrade.
4. Case-sensitive recognition of `MET` and `NAM` only.
