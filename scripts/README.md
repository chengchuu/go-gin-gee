# Scripts

Use this catalog to find a command. For worked examples, including workflows that combine tools, see [Examples and workflows](./PLAYGROUND.read.md).

Run commands from the repository root unless noted. Replace quoted placeholders such as `"<directory>"` with your own paths.

[Go](#go) · [TypeScript](#typescript) · [PowerShell](#powershell) · [Bash](#bash)

## Go

Use the repository’s [Go version](../go.mod).

- **Pull child repositories:** `go run ./scripts/batch-git-pull -path="<parent-directory>"` runs `git pull` in immediate child repositories with an origin. This can update branches and working files. [Original guide](https://github.com/chengchuu/go-gin-gee/releases/tag/v1.1.0) · [简体中文](http://blog.mazey.net/3035.html).
- **Check deployed links:** `go run ./scripts/check-web-links -url="https://example.com/"` checks pages and assets under the project URL. It writes a report only when requested. See [scope, flags, and report format](./check-web-links/README.md).
- **Crawl pages for warnings:** `go run ./scripts/crawl-web-naruto -allowedDomain=example.com -firstURL=https://example.com/` crawls the configured domain and stops on bold text containing “warning.” See the [Colly background guide (Chinese)](./crawl-web-naruto/README.md).
- **Extract missing filesystem paths:** `go run ./scripts/extract-nginx-missing-files -in "<error-log>"` prints distinct paths from matching Nginx errors. See [input format and filtering](./extract-nginx-missing-files/README.md).
- **Decode and deduplicate URL paths:** `go run ./scripts/dedupe-decode -in "<path-list>"` prints first-seen decoded paths, skipping protocol-relative URLs and PHP/JSP paths. See [filtering rules](./dedupe-decode/README.md).
- **Lint selected files:** `go run ./scripts/eslint-files -files="file1.js,file2.js"` invokes `npx eslint` through Bash; use a project with ESLint configured. Use only trusted inputs. Adding `-esCom="--fix"` can rewrite files. [English guide](./eslint-files/README.md) · [简体中文](./eslint-files/README.zh-CN.md).
- **Initialize runtime files:** `go run ./scripts/init -copyData=config.json` copies the named asset into `data/` and overwrites an existing file. Without that flag the list also includes the database and template. Use a fresh destination, never an existing application database.

**Tests:** Run `go test ./scripts/...` for Go utility tests.

## TypeScript

See the [TypeScript setup and input formats](./typescript/README.md) for Node.js versions and npm dependencies.

- **Count elapsed days:** `node scripts/typescript/src/calc-datediff.ts 2025-10-01 2025-10-31` prints 30 days between UTC midnights; it does not count both endpoints.
- **Calculate annualized return:** `node scripts/typescript/src/calc-annual-return.ts --start 2022-04-01 --end 2025-10-01 --return=20.20%` annualizes a total percentage return over the given dates.
- **Compare Duolingo exports:** `node scripts/typescript/src/calc-mutuals.ts --following "<following-json>" --followers "<followers-json>"` lists accounts you follow that do not follow you back.
- **Count URL parameters in Excel:** `node scripts/typescript/src/parse-excel-xlsx.ts --file "<workbook.xlsx>" --sheet "<sheet-name>"` reads the worksheet’s `url` column and reports counts for `exampleName` and `exampleId` without modifying the workbook.
- **Fetch complete origin branch history:** `node scripts/typescript/src/fetch-complete-branches.ts --path "<clone>"`. Requires Git 2.36+. This can download substantial history. Avoid other Git operations in the clone while it runs. It updates remote refs, not the checked-out branch, and verifies objects before clearing partial-clone settings. Git LFS payloads and submodule repositories are excluded. See the [fetch options](./typescript/README.md#fetch-complete-git-branch-history) or the [Bash alternative](#bash).

**Tests:** After npm setup, run `npm --prefix scripts/typescript test` for the suite.

## PowerShell

Run these commands in PowerShell. Use `pwsh` for PowerShell 7 or `powershell.exe` for Windows PowerShell. The [playground](./PLAYGROUND.read.md) includes Windows 10 command lines.

- **Convert name case:** `./scripts/powershell/batch-convert-filename-case.ps1 -Path "<directory>" -Mode Lower -WhatIf` previews changes to English letters in filenames. Extensions stay unchanged unless requested.
- **Replace text in names:** `./scripts/powershell/batch-replace-filename-text.ps1 -Path "<directory>" -Replace "_=-" -WhatIf` previews literal substitutions. Repeat `-Replace` to apply rules in order. Add `-FileType Video` to select files by their original extension, case-insensitively (including `.ts`); rules still apply to the entire filename. The default is `All`. Directory renames ignore this filter.
- **Normalize leading dates:** `./scripts/powershell/batch-format-date-filenames.ps1 -Path "<directory>" -WhatIf` previews changes such as `25_0714.md` to `20250714.md`. These three name helpers default to immediate files; use `-TargetType Directory` for directories or `-Recurse` for descendants.
- **Pad numeric prefixes:** `./scripts/powershell/batch-pad-filenames.ps1 -Path "<directory>" -Separator S -Length 3 -WhatIf` previews changes such as `1S_A.mp3` to `001S_A.mp3`. Operates on files only and checks for conflicting targets before renaming.
- **Find empty directories:** `./scripts/powershell/batch-remove-empty-directories.ps1 -Path "<directory>"` lists candidates without deleting them. Add `-Recurse -IncludeEmptySubtrees` to include parents that become empty. Only `-IncludePlaceholderFiles` permits removing `.gitkeep` and `.DS_Store`; only `-Delete` enables deletion. The root is preserved.
- **Find orphan lyrics:** `./scripts/powershell/batch-remove-orphan-lrc.ps1 -Path "<directory>" -WhatIf` previews LRC files with no matching audio filename in the same directory. **Without `-WhatIf`, it permanently deletes them.**
- **Copy a list of assets (Windows):** `.\scripts\powershell\batch-copy-files.ps1` reads a UTF-8 file list, creates target directories, and overwrites matching files. Review the three hard-coded paths and use only a trusted list of relative paths. There is no preview switch.
- **Number video files (Windows):** `.\scripts\powershell\batch-rename-files.ps1` immediately renames videos in the hard-coded `E:\VIDEO` folder to names such as `VID0001.mp4`, ordered by modification time then name. Review the settings and work on a copy; this script has no preview switch.

**Tests:** Select a matching `test-*.ps1` in the [test directory](./powershell/test/) and run it, for example `pwsh -NoProfile -File scripts/powershell/test/test-batch-pad-filenames.ps1`.

## Bash

- **Set local Git identity:** `bash scripts/bash/batch-set-git-identity.sh --path "<parent-directory>" --username "<name>" --useremail "<email>"` sets Git author information in child repositories, not in global config. [Original guide](https://github.com/chengchuu/go-gin-gee/releases/tag/v1.0.0) · [简体中文](http://blog.mazey.net/2956.html).
- **Convert GitHub remotes to SSH:** `bash scripts/bash/batch-convert-https-to-ssh.sh` rewrites matching remote URLs in place. Review the hard-coded search root (by default `$HOME/web`) before running; there is no path argument.
- **Fetch complete origin branch history:** `bash scripts/bash/fetch-complete-branches.sh --path "<clone>"` (Bash 3.2+). Requires Git 2.36+. This can download substantial history. Avoid other Git operations in the clone while it runs. It updates remote refs, not the checked-out branch, and verifies objects before clearing partial-clone settings. Git LFS payloads and submodule repositories are excluded. See also the [TypeScript alternative](#typescript).

### Application and container helpers

These are maintenance tools, not general-purpose utilities.

- **Clean local assets:** `bash scripts/bash/clean-assets.sh` permanently removes both `./data` and `./log` relative to the working directory. Use only in a disposable checkout.
- **Build an API image (Docker):** inspect `bash scripts/bash/docker-build.sh --help` first. Both build modes stop and remove **all containers on the selected daemon**. The default builds and runs; `--build` builds **and pushes** a tagged image.
- **Run an API image (Docker):** `bash scripts/bash/docker-run.sh "<image-tag>"` stops and removes containers matching the `go-gin-gee` name filter, pulls the image, and starts a container on port 3000. Both Docker wrappers print extra environment arguments; do not pass secrets.
- **Start the container process:** the image invokes `scripts/bash/docker-entrypoint.sh` with the configured command. The entrypoint logs startup and replaces itself with that command; it is not a separate service to launch locally.

### Tests

- **Git helpers:** Run `bash scripts/bash/test/test-batch-set-git-identity.sh` or `bash scripts/bash/test/test-fetch-complete-branches.sh` for the corresponding Git helper. [test.sh](./bash/test/test.sh) only prints a timestamp.
- **Container smoke test:** with Docker and a local API image, run `bash scripts/bash/test/docker-smoke-test.sh "<image-tag>"`. It starts a disposable container with networking disabled and removes it afterward.
