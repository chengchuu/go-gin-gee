# Dependency upgrade status

The [planned migration](DEPENDENCY_UPGRADE_PLAN.md) moved the project to Go 1.25 and GORM 2. The recorded local checks passed for the final utility upgrades. **Still unverified in this record:** hosted CI and native ARM64 smoke tests for the final revision. The [remaining stage gates](#remaining-stage-gates) also include a review of deferred dependencies.

This is a historical validation record, not a scan of the current checkout. Use [go.mod](../go.mod) for current versions and the [maintenance guide](DEPENDENCY_MAINTENANCE.md) for new upgrades. For example, the spreadsheet checkpoint below covers `go-excel`; the [current spreadsheet command](../scripts/typescript/README.md#count-url-parameters-in-an-excel-worksheet) uses TypeScript, and the Go module no longer requires `go-excel`.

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
