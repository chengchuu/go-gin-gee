## Collision handling

Stripping date tokens can make different source files map to the same final name. This section defines how the command detects and handles those collisions.

### Collision key

Compare planned and existing paths by this key:

> (parent directory, final filename)

- The parent directory is part of the key. Files with the same final name in different directories do not collide under `-Recurse`.
- The final filename is the whole new name, including the date prefix, any suffix, and the extension.
- Compare names case-insensitively on Windows and macOS. Compare them exactly on case-sensitive filesystems.

### Detection

Check every planned target against:

1. Other planned targets.
2. Every entry that exists in the target directory, including excluded items, hidden items, non-plan files, and directories.

A file whose target equals its current name is unchanged, but it still occupies that name.

Do not allow a target that is the current name of another planned file, even if that file is also being renamed. Never overwrite an existing path.

### Default behavior

Without `-OnCollision`, any collision fails preflight. Report every colliding group, not only the first one. Include all source paths, the shared target, the winning date source, and whether the group has identical or different content. Exit nonzero and change nothing.

### `-OnCollision SuffixBySize`

This opt-in resolves collisions between files that share a target key. It never deletes, overwrites, or merges files.

1. **Group by content.** Compare sizes first. Hash only files of equal size.
2. **Order the groups.** Sort groups by size descending, then by the ordinal original name of each group's first file. Sort files inside a group by ordinal original name.
3. **Assign names.**

| Role | Suffix | Example |
|---|---|---|
| First file of the largest group | none | `20260801_010203_IMG_0001.jpg` |
| Identical copies of that file | `_DUP_01`, `_DUP_02` | `20260801_010203_IMG_0001_DUP_01.jpg` |
| First file of each other group | `_ALT_01`, `_ALT_02` | `20260801_010203_IMG_0001_ALT_01.jpg` |
| Identical copies of an `_ALT` file | the ALT suffix plus `_DUP_01`, `_DUP_02` | `20260801_010203_IMG_0001_ALT_01_DUP_01.jpg` |

- Suffixes go before the extension and use two-digit numbers.
- `_DUP` numbering restarts for each group.
- Hash comparison runs only for colliding groups.

### Later runs

- Existing files keep their names. Never renumber them.
- A new file is compared with the existing file at the clean name and with existing `_ALT_nn` files.
  - If it is identical to one of them, it takes that name plus the next free `_DUP_nn`.
  - Otherwise, it takes the next free `_ALT_nn`.
- An occupant that is not a regular file, such as a directory, fails preflight.
- A second run with the same inputs and options must propose no changes.

### Example

All files below are in `photos/trip` and have Date Taken `2026-08-01 01:02:03`.

| File | Size | Content |
|---|---|---|
| `IMG_0001_20260802.jpg` | 1.0 MB | A |
| `IMG_0001_20260805.jpg` | 1.0 MB | identical to A |
| `IMG_0001_20260804.jpg` | 600 KB | B |
| `IMG_0001_20260807.jpg` | 600 KB | identical to B |
| `IMG_0001_20260808.jpg` | 600 KB | identical to B |
| `IMG_0001_20260803.jpg` | 200 KB | C |

Without the option, the command reports the colliding group and changes nothing.

With `-OnCollision SuffixBySize -WhatIf`, the preview is (illustrative, not an execution result):

```text
IMG_0001_20260802.jpg -> 20260801_010203_IMG_0001.jpg                (1.0 MB)
IMG_0001_20260805.jpg -> 20260801_010203_IMG_0001_DUP_01.jpg         (1.0 MB, duplicate of IMG_0001_20260802.jpg)
IMG_0001_20260804.jpg -> 20260801_010203_IMG_0001_ALT_01.jpg         (600 KB)
IMG_0001_20260807.jpg -> 20260801_010203_IMG_0001_ALT_01_DUP_01.jpg  (600 KB, duplicate of IMG_0001_20260804.jpg)
IMG_0001_20260808.jpg -> 20260801_010203_IMG_0001_ALT_01_DUP_02.jpg  (600 KB, duplicate of IMG_0001_20260804.jpg)
IMG_0001_20260803.jpg -> 20260801_010203_IMG_0001_ALT_02.jpg         (200 KB)
```

### Apply-time safety

- Re-check each destination immediately before renaming. If it appeared after preflight, stop and report the path.
- Pass only approved entries to the shared rename executor.
- Recovery remains best effort. Completed renames are not undone.

### Collision tests

Use isolated temporary directories and non-sensitive fixtures.

- **Default fail-closed:** Two files with the same target and different content, and two with identical content, each fail with no mutations and a full report.
- **Different content:** With the option, the largest file keeps the clean name and the others get `_ALT_01`, `_ALT_02`.
- **Identical content:** With the option, identical copies get `_DUP_01`, `_DUP_02`, and no file is deleted.
- **ALT duplicates:** A duplicate of an `_ALT` file gets `_ALT_01_DUP_01`. Test two ALT groups that each have duplicates.
- **Hash tiebreak:** Same-size files with different content form separate groups.
- **Ordering:** The order is size descending, then ordinal original name.
- **Directories:** The same stem in two subdirectories under `-Recurse` does not collide.
- **Case-only collision:** `.JPG` and `.jpg` targets collide on case-insensitive filesystems.
- **Occupied targets:** A target occupied by an unchanged, excluded, hidden, or directory entry is handled as specified above.
- **Chains and swaps:** A target that is another planned file's current name fails preflight.
- **Idempotency:** A second run after suffixing proposes no changes.
- **Later arrivals:** A new identical file takes the next free `_DUP_nn`, a new different file takes the next free `_ALT_nn`, and existing files are not renumbered.
- **Race:** A destination created between preflight and apply stops the run and reports the path.
