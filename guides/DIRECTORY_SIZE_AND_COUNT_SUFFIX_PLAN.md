# Directory Size and Count Suffix Plan

## Objective

Add a PowerShell utility that appends a directory's aggregate file size and
regular-file count to its name. For example, a directory could become
`Example_144K_T320`.

This file describes proposed work only. It does not indicate that the utility,
tests, or CLI documentation have been implemented.

## Confirmed behavior

- Accept a selected directory as the root and leave that root unchanged.
- Recursively process descendant directories.
- For each descendant, sum regular-file sizes and count regular files throughout
  that directory's included subtree. Do not count directories.
- Format sizes with base-1000 units (`B`, `K`, `M`, `G`, `T`, `P`), rounded to
  the nearest whole unit. Use the compact suffix format `_<size>_T<count>`.
- Replace a recognized suffix from a previous run rather than appending another.
- Apply changes during normal invocation and support `-WhatIf` previews.

## Implementation plan

1. Add `scripts/powershell/batch-add-directory-size-suffix.ps1`.
   - Follow existing PowerShell utility conventions for parameters and
     `SupportsShouldProcess`.
   - Traverse descendant directories bottom-up and calculate each subtree's
     included regular-file count and total byte size.
   - Build the complete rename plan and detect destination collisions before
     applying any rename.
   - Reuse the shared directory-exclusion and rename helpers where applicable.
     Do not traverse reparse points or move protected descendants.
   - Keep filesystem errors visible; do not silently substitute partial totals.
2. Add
   `scripts/powershell/test/test-batch-add-directory-size-suffix.ps1` with
   isolated temporary fixtures.
3. Document the command, behavior, safety, and examples in `scripts/README.md`.
4. Run the focused regression test, relevant PowerShell regression suites, and
   `git diff --check`. Report the shell and platform used.

## Regression coverage

- A directory with nested files receives the correct subtree size and file count.
- Nested directories receive their own suffixes, and ancestors include the
  nested files in their totals.
- Decimal unit formatting and nearest-whole-unit rounding work at unit
  boundaries, including an empty directory.
- A recognized existing suffix is replaced and a repeated run is idempotent.
- `-WhatIf` reports proposed names without changing the fixture.
- Existing destination names and collisions stop the batch before changes.
- Default and configured directory exclusions remain protected.
- Reparse points are not traversed.
- Filesystem and enumeration failures do not produce success-shaped partial
  totals.

All apply-mode checks must use temporary test directories, never personal
directories.
