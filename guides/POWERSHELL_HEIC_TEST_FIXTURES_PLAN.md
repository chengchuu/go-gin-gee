# PowerShell HEIC Test Fixtures Plan

## Objective

Keep a small set of authorized HEIC samples in the repository so PowerShell
metadata tests do not require downloading them for each run.

## Confirmed decisions

- Check the fixtures into the repository under
  `scripts/powershell/test/fixtures/heic/`.
- Use sanitized samples the user is authorized to redistribute.
- Include a sample with a known capture date and a sample with no eligible
  metadata date to exercise filename-date fallback.
- Run any preview or rename operations on temporary copies, not on the
  checked-in fixtures.

## Planned changes

1. Inspect the supplied files and record their expected metadata and attribution.
2. Add the samples under `scripts/powershell/test/fixtures/heic/`.
3. Add an optional HEIC-focused ExifTool integration check that reads the
   checked-in fixtures, verifies capture-date selection and filename fallback,
   and confirms the fixture bytes remain unchanged.
4. Update `scripts/README.md` and
   `guides/POWERSHELL_FILE_DATE_PREFIX.md` with the fixture location and
   instructions for running the check without downloading HEIC samples.
5. Run the focused check when the samples and ExifTool are available, run
   relevant PowerShell regressions, and run `git diff --check`.

## Scope and risks

- The existing broader ExifTool integration check still requires its MP4 and
  ExifTool sample-directory inputs.
- ExifTool is required for the optional HEIC metadata check. Ordinary
  PowerShell regression tests should remain independent of it.
- Include only the provided authorized samples needed for the planned cases.
  Avoid personal files and files with unreviewed private metadata.
- Windows Shell HEIC behavior is separate from this ExifTool integration work.

## Current blocker

The user has not yet supplied the HEIC files. Do not add or fabricate fixtures
until the authorized samples are available.
