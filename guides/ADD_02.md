`-MetadataSource` replaces both `-UseWindowsShellDateTaken` and `-FilenameOnly`. Here is replacement wording for the plan's metadata-modes section.

````markdown
### Metadata source

`-MetadataSource` selects where capture dates come from. It accepts `ExifTool` (default), `WindowsShell` or `Filename`. Select the source and check its prerequisites before enumerating files. A reader error stops preflight. The command never switches readers silently or renames from an incomplete plan.

- **`ExifTool` (default):**
  - Resolve [ExifTool](https://github.com/exiftool/exiftool/blob/master/html/exiftool_pod.html) as a native application on PATH before scanning.
  - Read structured results and match them by file path.
  - Images use EXIF `DateTimeOriginal`, with IPTC Date Created as a fallback candidate. Read the IPTC date with its associated time when present. Do not substitute EXIF `CreateDate` or filesystem timestamps.
  - Video uses `QuickTime:CreationDate`, then `QuickTime:CreateDate`. A valid value always wins.
  - `.m4a` audio uses `QuickTime:CreateDate`. A valid value always wins.
  - Other audio uses the filename rule.
  - Zero values and the 1904 epoch are invalid.
  - If ExifTool is missing, exit nonzero and point to the setup instructions and the other `-MetadataSource` values. Do not install it automatically.
- **`WindowsShell`:**
  - Windows only. Use the built-in [Windows Shell property API](https://learn.microsoft.com/en-us/windows/win32/shell/shellfolderitem-extendedproperty) with canonical property names, not localized Explorer column names.
  - Images use `System.Photo.DateTaken`. Video uses `System.Media.DateEncoded`. A valid value always wins. Audio uses the filename rule.
  - Do not look up or invoke ExifTool, and do not run a separate IPTC lookup. If the property has no valid value, only filename dates compete.
  - Reject the value on non-Windows systems, and stop before scanning if the Shell reader cannot initialize.
  - Use the value Shell reports. Do not infer or apply a time-zone offset.
- **`Filename`:** skip both metadata readers and their dependency checks. Every file uses the filename rule.

Invalid values stop at parameter validation. Selected files with no applicable metadata source use the filename rule in every mode.
````

**Other places the plan needs to change**
1. **Date selection, rule 1:** replace "Date Taken always wins" with "the capture date always wins when valid", and list the per-type sources above.
2. **Command and implementation, step 3:** replace "Select and check the metadata mode" with the metadata source, and delete "Selected non-images use the filename rule in all modes".
3. **Step 5 and the CLI reference text:** replace "all three modes" with "all `-MetadataSource` values".
4. **ExifTool setup heading:** change "Skip it when using `-UseWindowsShellDateTaken` or `-FilenameOnly`" to "Skip it when using `-MetadataSource WindowsShell` or `-MetadataSource Filename`".
5. **Windows Date Taken policy sentence:** keep the note that the Windows reader can choose a different date for the same file, and extend it to `DateEncoded`.
6. **Regression tests:**
   - Replace the switch-conflict case with an invalid-value case.
   - Keep missing ExifTool, failed Shell initialization, and `WindowsShell` off Windows.
   - Add `DateEncoded` checks on Windows 10 with real MP4 and MOV files: a known value, a missing value, and a UTC-versus-local check.
   - Add M4A `CreateDate` with a full timestamp, an MP3 with a year-only tag that must use the filename, and a re-encoded video whose embedded date is later than its filename date.
   - Verify that `-MetadataSource Filename` never initializes a reader.

One loose end: audio other than `.m4a` stays filename-only in both readers. Tell me if you want to test M4A `DateEncoded` in Shell mode too.

---

**Video: the embedded date always wins**
- In ExifTool mode, use `QuickTime:CreationDate` first. If it's absent, use `QuickTime:CreateDate`. Treat the first valid value as the video's capture date, and it wins over any filename date, as Date Taken does for images.
- Keep the reader's date and clock fields, omit fractional seconds, and apply no offset. This is the plan's existing rule.
- Zero values (`0000:00:00 00:00:00`) and the 1904 epoch count as invalid, so only filename dates compete.
- `CreateDate` is usually UTC, so its clock time can differ from local capture time. The plan should state that the filename prefix may reflect UTC for files that lack `CreationDate`, and that the preview shows which tag was used.
- Re-encoded or exported videos often have rewritten tags. Because the value always wins, a stale export date will beat an earlier filename date. This is the cost of your decision, so the preview's source column matters here.

**Audio: M4A `CreateDate`**
- Use `QuickTime:CreateDate` for `.m4a` files. Apply the same validity rules as for video: a full date and clock time, and zero values invalid.
- It wins over filename dates, like the other embedded dates.
- Other audio formats (MP3, FLAC, OGG and so on) use the filename rule until real fixtures are tested. Year-only tags such as ID3 `TDRC` never produce a prefix, since the plan forbids inventing a month or day.
- `.m4a` is the only audio extension with a documented source, so the plan should say the `Audio` preset selects more files than the reader supports, as it already does for HEIC.

**Where the wording changes in the plan**
1. **Date selection:** rule 1 becomes "Capture date always wins when valid", listing EXIF `DateTimeOriginal` for images, `QuickTime:CreationDate` then `CreateDate` for video, and `CreateDate` for M4A.
2. **Command and implementation, step 3:** replace "Selected non-images use the filename rule in all modes" with the per-type sources above. Other audio uses the filename rule.
3. **Windows Shell mode:** it reads only `System.Photo.DateTaken` today. Say that video and audio use the filename rule in that mode, unless you later add `System.Media.DateEncoded` after testing on a real Windows 10 installation.
4. **Preview:** the source column should name the tag used, such as `EXIF DateTimeOriginal`, `QuickTime CreationDate`, `QuickTime CreateDate`, or `filename`.
5. **Tests:** real MP4/MOV with and without `CreationDate`, a zeroed `CreateDate`, a UTC-only file, a re-encoded video whose embedded date is later than its filename date, an M4A with a full timestamp, and an MP3 with a year-only tag that must fall back to the filename.

One thing remains to decide: whether `-UseWindowsShellDateTaken` should also try `System.Media.DateEncoded` for video, or stay images-only as drafted. I'd keep it images-only until tested.
