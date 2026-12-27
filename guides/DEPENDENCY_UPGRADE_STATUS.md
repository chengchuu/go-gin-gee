# Dependency upgrade status

The [planned migration](DEPENDENCY_UPGRADE_PLAN.md) moved the project to Go 1.25 and GORM 2. The recorded local checks passed for the final utility upgrades. **Still unverified in this record:** hosted CI and native ARM64 smoke tests for the final revision. The [remaining stage gates](#remaining-stage-gates) also include a review of deferred dependencies.

This is a historical validation record, not a scan of the current checkout. Use [go.mod](../go.mod) for current versions and the [maintenance guide](DEPENDENCY_MAINTENANCE.md) for new upgrades. For example, the spreadsheet checkpoint below covers `go-excel`; the [current spreadsheet command](../scripts/typescript/README.md#count-url-parameters-in-an-excel-worksheet) uses TypeScript, and the Go module no longer requires `go-excel`.

## Go security update (2026-12-26)

The pre-upgrade scan (`govulncheck v1.4.0 ./...`, Go 1.25.13) reported 18
reachable findings in the standard library and `golang.org/x/net`. These are
static call paths across the API and scripts, not 18 confirmed API exploits.
See [GO-2026-7051](https://pkg.go.dev/vuln/GO-2026-7051) and the
[Go security releases](https://go.dev/doc/devel/release).

- Raised the module minimum from 1.25.0 to 1.26.0, as required by
  [x/net v0.65.0](https://github.com/golang/net/blob/v0.65.0/go.mod).
  Updated the suggested toolchain, Bookworm builder and database CI job
  from 1.25.13 to 1.27.5. The test matrix moved from 1.25.13/1.26.8
  to 1.26.12/1.27.5.
- Updated `x/net` v0.58.0 → v0.65.0 and `x/sys` v0.47.0 → v0.51.0.
  The selected modules also require `x/crypto` v0.61.0, `x/text` v0.45.0,
  `x/tools` v0.53.0, `x/mod` v0.43.0 and `x/sync` v0.25.0.
- The first Go 1.27.5 scan found no reachable vulnerabilities but flagged
  [GO-2026-4503](https://pkg.go.dev/vuln/GO-2026-4503) in a package imported
  by the MySQL driver. Updated `filippo.io/edwards25519` v1.1.0 → v1.1.1
  without changing the driver, application or schema.

**Local checks:** macOS 12.7.6 AMD64, CGO enabled, `GOTOOLCHAIN=local`,
temporary SQLite fixtures. Baseline tests passed on Go 1.25.13.
Go 1.26.12 and 1.27.5 both passed `go test ./...`, `go test -race ./...`,
`go build ./...`, `go vet ./...` and `go mod tidy -diff`. On each toolchain,
`go run golang.org/x/vuln/cmd/govulncheck@v1.11.0 -show verbose ./...`
reported no vulnerabilities. `go mod verify` passed on Go 1.27.5.
The workflow YAML and version pins were checked locally, as was `git diff --check`.
The Go 1.27.5 linker warned about the macOS 12 deployment target;
[Go 1.27 requires macOS 13 or later](https://go.dev/doc/go1.27).
Use Go 1.26.12 on Monterey.

**Open checks:** Docker was unavailable, so neither architecture's image
build or smoke test ran locally. No live MySQL or PostgreSQL tests or
hosted workflow runs were verified for this update.

For rollback, revert the module files, builder and CI pins together and
rerun the [maintenance checks](DEPENDENCY_MAINTENANCE.md). This would
restore the previous security findings. Deployment requires separate approval.

## Standard library replacements (2026-12-26)

Removed `bitfield/script` v0.25.1 and `samber/lo` v1.53.0. The Git utility
now discovers repositories with `os.ReadDir` and sets `Cmd.Dir` instead of
embedding paths in shell commands. ESLint filtering preserves order and
duplicates. Health reports use each failed site's URL even when names repeat.
Tidying dropped `gojq`, `timefmt-go` and `mvdan.cc/sh/v3`; it made the existing
`go-internal` v1.11.0 requirement explicit for the `spf13/cast` test chain.

On the same Mac, both toolchains passed tests, race tests, builds, vet and
`go mod tidy -diff`. Go 1.26.12 also passed module verification and the
`govulncheck` v1.11.0 scan. Git tests used a stub. Both utilities cross-built
for Windows AMD64; Windows execution was not tested.

### Configuration

Replaced Viper v1.21.0 and pflag v1.0.10 with `flag`, `os` and `encoding/json`.
Tidying removed eight indirect requirements. The loader retains the default
path, switch and server defaults, and the nonempty `BASE_URL` override.
Use the [example JSON types](../assets/data/config.json); the decoder does
not coerce numbers to strings or strings to lists.

Configuration tests passed before and after replacement on Go 1.26.12.
Both toolchains passed the final tests, race tests, builds, vet and
`go mod tidy -diff`. Go 1.26.12 also passed `go mod verify` and the
`govulncheck` v1.11.0 scan.

### HTTP requests

Replaced Resty v2.17.2 with `net/http` for site checks and Discord webhooks.
Both use five-second timeouts. Site checks inspect the initial response for
expected 301s and otherwise follow redirects with cookies. Webhook transport
and response-read failures omit the token-bearing URL.

Focused tests passed before and after replacement on Go 1.26.12 using local
HTTP fixtures only. Go 1.26.12 and 1.27.5 passed the full tests, race tests,
builds, vet and `go mod tidy -diff`. Go 1.26.12 also passed `go mod verify`
and the `govulncheck` v1.11.0 scan. No live Discord webhook was called.

## Independent dependency updates (2026-12-26)

The direct dependency check identified four same-module updates. Three were
applied and tested separately without raising the Go 1.26.0 minimum:

1. [gocron/v2](https://github.com/go-co-op/gocron/releases/tag/v2.23.2)
   v2.22.0 → v2.23.2 (Go 1.22). The daily health check still schedules the
   next 10:00 Shanghai run when started exactly at that time on December 31.
   Only test dependency checksums changed alongside gocron, including
   `testify` v1.12.1 and `go.yaml.in/yaml/v3` v3.0.5.
2. [parse/v2](https://github.com/tdewolff/parse/compare/v2.8.16...v2.25.0)
   v2.8.16 → v2.25.0 (Go 1.19). The CSS lexer and input reader were unchanged.
   A regression checks that an `@import` hint does not carry over to the next
   asset URL. No transitive changes.
3. [Gin](https://github.com/gin-gonic/gin/releases/tag/v1.13.0)
   v1.12.0 → v1.13.0 (Go 1.26). The new default recovery handler exposed panic
   text in the access log. A custom recovery callback keeps Gin's separate
   recovery diagnostics and the empty HTTP 500 response without adding that
   text to `api.log`. Gin's `Run` now limits request header reads to 10 seconds.
   Required indirect updates: `mimetype` v1.4.13, `validator/v10` v10.30.3,
   `go-json` v0.10.6, `quic-go` v0.60.0, `x/arch` v0.25.0 and `protobuf`
   v1.36.11. Tidying added checksums for `go-ossfuzz-seeds` v0.1.0.

**Deferred:** Keep `go-sql-driver/mysql` at v1.8.1 pending isolated MySQL
5.5.62 validation. [v1.11.0 lists MySQL 8.0+](https://github.com/go-sql-driver/mysql/blob/v1.11.0/README.md#requirements).
The previous 5.5.62 test result is not an upstream support guarantee.

**Local checks:** Before the first change, the link checker's timeout test
failed once, then passed ten isolated reruns and the baseline suite. Each
stage passed focused regressions, `go test ./...`, `go test -race ./...`,
`go build ./...`, `go vet ./...` and `go mod tidy -diff` on Go 1.26.12 and
1.27.5 with CGO, `GOTOOLCHAIN=local` and isolated SQLite fixtures.
`git diff --check` passed. On Go 1.26.12, `go mod verify` passed and
`govulncheck` v1.11.0 found no vulnerabilities after each upgrade. Both
checks also passed on the final graph with Go 1.27.5, subject to the macOS
version caveat above.

**Open checks:** Docker was unavailable. Container smoke tests, live MySQL
and PostgreSQL tests, and hosted CI remain unverified. To roll back one
stage, revert its module and checksum changes together with its code and
tests, then rerun the [maintenance checks](DEPENDENCY_MAINTENANCE.md).
Publishing and deployment require separate approval.

## Standalone Go tools (2026-12-26)

The six commands under [scripts/go](../scripts/go/go.mod) now build independently
of the [API and initializer](../go.mod). The Git and crawler commands use
standard-library logging. No workspace or local replacement is required.
The root module dropped 17 requirements, including Colly, `gurl` and the CSS
parser. All 21 requirements in the scripts module kept their existing versions.
Both modules still require Go 1.26.0 and suggest Go 1.27.5.

From the repository root, use `go -C scripts/go run ./<tool>`. Relative file
arguments resolve from `scripts/go/`; see the [CLI examples](../scripts/README.md#go).
Docker excludes the standalone tools, not `scripts/init/`.

**Local checks:** On macOS AMD64, both modules passed uncached tests, race
tests, builds, vet, `go mod tidy -diff` and `go mod verify` with Go 1.26.12
and 1.27.5, `GOWORK=off` and `GOTOOLCHAIN=local`. All four `govulncheck`
v1.11.0 scans reported no vulnerabilities. Go 1.26.12 also cross-built the
tools for Windows AMD64. Offline CLI checks verified relative input/output
paths, the Git command's missing-path failure and the crawler's no-seed exit.
The macOS linker warning noted above remains. Windows execution, Docker,
hosted CI and live database servers were not tested for this split.

To roll back, revert both module graphs, logger changes, workflow, ignore
rules and command examples together, then validate the single module.

## Baseline and environment

The module started at Go `1.23` with toolchain `go1.23.5`. The macOS AMD64 host defaulted to Go `1.26.8`. Baseline validation used Go `1.25.12` with `GOTOOLCHAIN=local`.

- **Tests and build:** `go test ./...`, `go build ./...`, `go vet ./...`, and focused persistence tests passed after switching to a writable temporary cache and allowing loopback HTTP fixtures. The initial cache denial was an environment issue.
- **Race tests:** The baseline run hit the sandbox's loopback restriction. There was no clean baseline race result. The later passing runs below used the upgraded code.
- **Security scan:** `govulncheck v1.4.0` reported 16 reachable findings across the standard library, `golang.org/x/net`, and `github.com/antchfx/xpath`. The reported fixes required Go 1.25.13, an updated `x/net`, and XPath v1.3.6 or later.
- **Infrastructure:** The configured `goproxy.cn` proxy became reachable with network permission. Docker was initially unavailable. Later checks used Docker Desktop 20.10.14.

## Implementation checkpoint

### Toolchain and CI

The module minimum became Go 1.25.0. The module recommends Go 1.25.13, and the Docker builder uses that patch. CI targets Go 1.25.13 and 1.26.8. Both jobs disable automatic toolchain switching and run tests, builds, race tests, vet, module consistency checks, and whitespace checks. Hosted execution was not verified at this checkpoint.

### GORM 2

The migration replaced GORM v1 with GORM 2 and its SQLite, PostgreSQL, and MySQL drivers. Changes covered model tags, hooks, persistence calls, database opening, and test fixtures. Startup now propagates opening and migration errors. Module tidying removed GORM v1.

Focused persistence and KV controller tests on Go 1.25.12 caught a short-link visit update without a primary-key condition. The fix restricts the update to the loaded row, and a regression checks that unrelated rows stay unchanged.

An initial full run overlapped test fixture creation and failed to discover an import. With a stable worktree, the full tests, build, vet, and race suite passed on Go 1.25.13. Repeated migration of an isolated SQLite schema generated from GORM v1 models preserved IDs, values, indexes, and uniqueness. Server-backed results appear under [database validation](#live-database-validation-and-counter-fix).

### HTTP, configuration, and scheduling

Each group passed the full suite on Go 1.25.13:

- **Gin and Swagger:** Gin v1.12.0 and the selected Swagger modules passed. Regeneration with swag v1.16.6 changed only generated Go metadata. `swagger.json` and `swagger.yaml` stayed unchanged, and the README generator pin matched.
- **Configuration:** Viper v1.21.0 and pflag v1.0.10 passed before-and-after tests for flags, file settings, environment overrides, collections, and missing-file defaults.
- **Scheduling:** The direct migration to `github.com/go-co-op/gocron/v2 v2.22.0` preserved the daily 10:00 Shanghai schedule in winter and summer under a fake clock.

## Six-dependency validation checkpoint

The networking, crawling, HTTP client, and shared helper group selected these versions:

| Module                         | Version   |
|:-------------------------------|:----------|
| `golang.org/x/net`             | `v0.58.0` |
| `github.com/antchfx/xpath`     | `v1.3.8`  |
| `github.com/go-resty/resty/v2` | `v2.17.2` |
| `github.com/gocolly/colly/v2`  | `v2.3.0`  |
| `github.com/chengchuu/gurl`    | `v1.2.0`  |
| `github.com/chengchuu/asiatz`  | `v1.2.0`  |

The module retained Go 1.25 minimum support. Related transitive updates include Colly's parsing dependencies and the required `golang.org/x/*` modules; unrelated direct dependencies were not upgraded in this group.

The full test suite, full race suite, repository build, vet, `go mod tidy -diff`, and `git diff --check` passed on Go 1.25.13. The Windows amd64 link-checker cross-build passed; this is compile coverage, not Windows runtime validation. Added regressions cover local crawling, duplicate-link handling, missing pages, excluded links, and short-link hash compatibility. Existing redirect, webhook, and Shanghai scheduling tests also passed.

The initial post-upgrade `govulncheck v1.4.0` run reported one reachable finding: `GO-2026-5676` in `github.com/quic-go/quic-go v0.59.0`. The subsequent review upgraded this indirect dependency to the fixed `v0.59.1`. The follow-up scan on Go 1.25.13 reported zero reachable vulnerabilities, with one finding in imported packages and five in required modules without identified calls to the vulnerable symbols. This result does not establish that the entire dependency graph is vulnerability-free.

## Candidate inventory

The inventory used Go module metadata at selection time. The Go column shows each target module's declared requirement, not the minimum for the full graph. See the validation checkpoints for tested combinations.

| Module                          | Previous                             | Target    | Go     |
|:--------------------------------|:-------------------------------------|:----------|:-------|
| `gorm.io/gorm`                  | `github.com/jinzhu/gorm v1.9.16`     | `v1.31.2` | 1.18   |
| `gorm.io/driver/sqlite`         | New driver module                    | `v1.6.0`  | 1.20   |
| `gorm.io/driver/mysql`          | New driver module                    | `v1.6.0`  | 1.18   |
| `gorm.io/driver/postgres`       | New driver module                    | `v1.6.3`  | 1.25.0 |
| `github.com/gin-gonic/gin`      | `v1.8.1`                             | `v1.12.0` | 1.25.0 |
| `github.com/swaggo/files`       | `v0.0.0-20220728132757-551d4a08d97a` | `v1.0.1`  | 1.16   |
| `github.com/swaggo/gin-swagger` | `v1.5.3`                             | `v1.6.1`  | 1.23.0 |
| `github.com/swaggo/swag`        | `v1.8.1`                             | `v1.16.6` | 1.18   |
| `github.com/spf13/viper`        | `v1.13.0`                            | `v1.21.0` | 1.23.0 |
| `github.com/spf13/pflag`        | `v1.0.5`                             | `v1.0.10` | 1.12   |
| `github.com/go-co-op/gocron/v2` | `github.com/go-co-op/gocron v1.17.0` | `v2.22.0` | 1.22   |
| `github.com/go-resty/resty/v2`  | `v2.7.0`                             | `v2.17.2` | 1.23.0 |
| `github.com/gocolly/colly/v2`   | `v2.1.0`                             | `v2.3.0`  | 1.24.0 |
| `github.com/bitfield/script`    | `v0.20.2`                            | `v0.25.1` | 1.25.0 |
| `github.com/samber/lo`          | `v1.33.0`                            | `v1.53.0` | 1.18   |
| `github.com/chengchuu/asiatz`   | `v1.1.4`                             | `v1.2.0`  | 1.19   |
| `github.com/chengchuu/gurl`     | `v1.1.2`                             | `v1.2.0`  | 1.19   |
| `github.com/szyhf/go-excel`     | `v1.5.3`                             | `v1.6.1`  | 1.24   |
| `github.com/takuoki/clmconv`    | `v1.1.0`                             | `v1.2.0`  | 1.24   |
| `golang.org/x/net`              | `v0.34.0`                            | `v0.58.0` | 1.25.0 |
| `golang.org/x/sys`              | `v0.29.0`                            | `v0.47.0` | 1.25.0 |

### Deferrals at selection time

- `resty.dev/v3`: The available `v3.0.0-rc.4` was a release candidate. The upgrade stayed on stable Resty v2.
- `golang.org/x/net v0.59.0` and `golang.org/x/sys v0.48.0`: Both required Go 1.26.0.
- `github.com/tdewolff/parse/v2`: The same-module query found no newer release than `v2.8.16`. Retention was provisional pending maintenance and security review.

Reassess indirect dependencies after each group, especially database drivers, validators, serialization libraries, `golang.org/x/crypto`, and `golang.org/x/text`.

## Regression coverage added before migration

[Persistence regressions](../internal/pkg/persistence/database_regression_test.go) added disposable SQLite coverage for:

- Generated IDs and timestamps.
- Repeated migrations preserving rows and unique keys.
- Transaction rollback and empty-value updates.
- Short-link deduplication, stored keys, visits, one-time expiration, and special-link precedence.

These tests passed against GORM v1 before migration and GORM 2 after adaptation. The GORM 2 suites also passed on PostgreSQL 17.6 and MySQL 8.4.6, including the representative legacy-schema fixtures for the key-value tables. Existing controller tests cover additional key-value concurrency and API behavior.

## Live database validation and counter fix

The first MySQL run exposed a reproducible failure in `TestIncrementKVConcurrentDistinctCounters`. InnoDB's deadlock report showed conflicting gap locks caused by updating missing counter rows before inserting them. The focused test reproduced the failure twice.

Counter increments now use a single database upsert with atomic arithmetic, retaining the existing transaction and key-type checks. The obsolete counter-insert retry was removed. The concurrency regression also checks that all 40 counters are persisted with value `1`.

After the fix, three consecutive race-enabled persistence/controller suite runs passed on each of MySQL 8.4.6 and PostgreSQL 17.6. The full SQLite-default normal and race suites, repository build, vet, module consistency, and whitespace checks passed on Go 1.25.13. Both disposable server containers and their temporary storage were removed after validation; no shared database was used.

The Linux AMD64 image at this checkpoint built successfully as `gee-validation:amd64` (image ID `510c66438f8d`). Its isolated smoke checks passed: API health, Swagger HTTP 200, SQLite-backed short-link creation, and successful lookup after a container restart. Access-log lines increased from 3 to 5 across the restart rather than being truncated. The test container and its disposable database/log data were removed.

The emulated ARM64 build stalled during API compilation after downloading dependencies and preparing runtime assets. It was canceled after more than four hours without progress. Broader VM process inspection wasn't authorized, so the cause remains unknown. This run produced neither an ARM64 image nor a smoke-test result. It didn't establish a compilation failure. No image was published.

## Four utility upgrade checkpoint

Each stage used Go 1.25.13 with `GOTOOLCHAIN=local`. The exact upstream sources were reviewed before selection. Focused tests passed before and after each upgrade. All four stages passed the full tests, race tests, build, vet, module consistency, and whitespace checks. None required application code, public API, CLI, or schema changes.

1. **`github.com/samber/lo v1.33.0` → `v1.53.0`.** Tests confirmed that Docker tag selection, file exclusion order, and health report content stayed the same. The library's internal constraints removed the need for `golang.org/x/exp`. The [Docker tag lookup](RETIRE_DOCKER_TAG_LOOKUP_PLAN.md) was retired separately.
2. **`github.com/takuoki/clmconv v1.1.0` → `v1.2.0`.** Despite an upstream algorithm rewrite, one-based lowercase mappings around `z`, `zz`, and `zzz` and short-link persistence tests passed unchanged. No transitive changes were needed.
3. **`github.com/szyhf/go-excel v1.5.3` → `v1.6.1`.** Temporary workbook fixtures covered headers, URL values, omitted cells, aggregate output, missing sheets and files, and invalid archives. New reader capabilities and absolute worksheet relationship handling preserved the tested behavior. No transitive changes were needed.
4. **`github.com/bitfield/script v0.20.2` → `v0.25.1`.** Tests covered file selection, Markdown conversion, replacement, append output, and repository discovery. A stub Git executable prevented real pulls. The graph replaced `bitbucket.org/creachadair/shell` with `mvdan.cc/sh/v3 v3.7.0` and updated `gojq` to `v0.12.13` and `timefmt-go` to `v0.1.5`. The module's development toolchain directive didn't change the project's pin.

The affected commands cross-built for Windows AMD64 with CGO disabled. The Git test exercised the Unix branch, not native Windows PowerShell. To roll back one of these stages, restore its previous dependency version and associated graph changes, tidy the module, and rerun the same checks. These stages require no schema rollback.

### Final validation for the four upgrades

Final race-enabled persistence/controller suites passed with uncached runs on
SQLite, MySQL 5.5.62, MySQL 8.4.6, and PostgreSQL 17.6. Server fixtures used
loopback-only ports, temporary storage, and randomly named test databases. All
three server containers and their disposable storage were removed afterward.

The final `govulncheck v1.4.0` scan on Go 1.25.13 reported zero reachable
vulnerabilities. It also reported one finding in imported packages and five in
required modules without detected calls to the vulnerable symbols, matching
the earlier checkpoint's counts. This is not a vulnerability-free graph claim.

The final AMD64 image built as `gee-four-upgrades:amd64` (image ID
`b975b9404e98`). Its no-network smoke test passed health, Swagger, SQLite-backed
short-link persistence across restart, and append-safe access logging. The smoke
container and its disposable storage were removed. The local image was retained;
no image was published. Native ARM64 CI was not verified for that revision.

## Remaining stage gates

1. Check the [hosted Go and database jobs](../.github/workflows/docker-publish.yml) and [native ARM64 smoke test](../.github/workflows/arm64-smoke.yml) for the exact revision under review. Record the results separately from the AMD64 run.
2. Revisit the [deferred dependencies](#deferrals-at-selection-time) and audit the broader plan's [completion criteria](DEPENDENCY_UPGRADE_PLAN.md#completion-criteria). The final checkpoint covered only the four utility upgrades.

The recorded work did not publish images, deploy the service, or migrate a shared database.
