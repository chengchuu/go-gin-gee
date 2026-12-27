# Go dependency upgrade record

On December 26, 2026, the project raised its Go minimum to 1.26.0, replaced five
libraries with standard-library code, and separated six standalone tools from
the API. All six stages passed local checks. Container and live database
validation remained open.

Compared with commit `904fc66`, the [root module](../go.mod) went from 98
requirements to 66, including indirect dependencies. The module split alone
accounted for 17 of those removals. The [scripts module](../scripts/go/go.mod)
kept all 21 of its requirements at their pre-split versions.

## Stage 1: Upgrade Go, Docker, CI, and security dependencies

The baseline scan with Go 1.25.13 and `govulncheck` v1.4.0 reported 18 reachable
findings across the standard library and `golang.org/x/net`. These were static
call paths across the service and scripts, not 18 confirmed API exploits.

The upgrade aligned the [Docker builder](../Dockerfile) and
[CI workflow](../.github/workflows/docker-publish.yml) with the new Go minimum
required by `x/net`.

| Component                               | Before                    | After                    |
|:----------------------------------------|:--------------------------|:-------------------------|
| Minimum Go version                      | 1.25.0                    | 1.26.0                   |
| Suggested toolchain and database CI job | 1.25.13                   | 1.27.5                   |
| Docker builder                          | `golang:1.25.13-bookworm` | `golang:1.27.5-bookworm` |
| Go test matrix                          | 1.25.13, 1.26.8           | 1.26.12, 1.27.5          |
| `golang.org/x/net`                      | v0.58.0                   | v0.65.0                  |
| `golang.org/x/sys`                      | v0.47.0                   | v0.51.0                  |
| `filippo.io/edwards25519`               | v1.1.0                    | v1.1.1                   |

A follow-up scan flagged [GO-2026-4503](https://pkg.go.dev/vuln/GO-2026-4503)
in a package imported by the MySQL driver. Updating `edwards25519` addressed
the finding without changing the driver or database schema.

## Stage 2: Remove bitfield/script and samber/lo

The project removed `bitfield/script` v0.25.1 and `samber/lo` v1.53.0.

- [Batch Git pull](../scripts/go/batch-git-pull/main.go) uses `os.ReadDir` for
  discovery and `Cmd.Dir` to run commands without embedding paths in shell text.
- [ESLint file filtering](../scripts/go/eslint-files/main.go) uses a map for
  membership checks and preserves input order and duplicate entries.
- Health reports retain each failed site's URL even when site names repeat.

## Stage 3: Replace Viper and pflag

The [configuration loader](../internal/pkg/config/configuration.go) replaced
Viper v1.21.0 and pflag v1.0.10 with `flag`, `os`, and `encoding/json`.
The `--config-path` default remains `data/config.json`. A nonempty `BASE_URL`
overrides `Data.BaseURL`; an empty or unset variable leaves the JSON value intact.

Use the [example configuration's JSON types](../assets/data/config.json).
A missing file or malformed JSON triggers a warning and defaults. A field with
an incompatible type stops startup instead of applying a partial configuration.

## Stage 4: Replace Resty with net/http

[Site checks and Discord webhooks](../internal/pkg/persistence/robot-repository.go)
replaced Resty v2.17.2 with `net/http`. Both use a five-second timeout. Checks
that expect HTTP 301 inspect the first response. Other checks follow redirects
and retain cookies. Webhook transport and response-read errors omit the URL
because it contains the webhook token.

## Stage 5: Upgrade the remaining libraries independently

Each upgrade ran separately so a regression could be attributed to one change.

- **gocron/v2 v2.22.0 to v2.23.2:** Starting exactly at 10:00 Shanghai time
  on December 31 schedules the next check for 10:00 on January 1.
- **parse/v2 v2.8.16 to v2.25.0:** The link checker still treats an `@import`
  target as CSS without applying that classification to the next asset URL.
- **Gin v1.12.0 to v1.13.0:** The new default recovery handler exposed panic
  details in `api.log`. The [router](../internal/api/router/router.go) now keeps
  those details in Gin's recovery log and returns an empty HTTP 500 response.
  Gin's `Run` also introduced a 10-second request-header timeout.

**Deferred:** `go-sql-driver/mysql` stayed at v1.8.1. The
[v1.11.0 requirements](https://github.com/go-sql-driver/mysql/blob/v1.11.0/README.md#requirements)
list MySQL 8.0 or later. The deployment still needs MySQL 5.5.62, so a driver
change requires a separate compatibility test.

## Stage 6: Evaluate and separate the standalone Go tools

Only two tools imported application code, both for logging. Switching them
to `log` let all six tools share one independent module without a `go.work`
file or local `replace` directive. The API and `scripts/init` remain in the
root module. The [Docker build context](../.dockerignore) excludes `scripts/go/`.

Run [standalone commands](../scripts/README.md#go) from the repository root
with `go -C scripts/go run ./<tool>`. The tool resolves relative paths from
`scripts/go/`, so a repository-root input file needs the `../../` prefix:

```bash
go -C scripts/go run ./dedupe-decode -in ../../input.txt
```

The root test pattern skips nested modules. CI now runs both modules on each
Go version. To run both test suites locally without a workspace:

```bash
GOWORK=off go test ./...
GOWORK=off go -C scripts/go test ./...
```

## Verification and remaining work

The [recorded checks](DEPENDENCY_UPGRADE_STATUS.md#standalone-go-tools-2026-12-26)
ran on macOS 12.7.6 AMD64 with CGO enabled, temporary SQLite databases, local
HTTP fixtures, and stubbed Git commands. Both modules passed tests, race tests,
builds, vet, `go mod tidy -diff`, and `go mod verify` on Go 1.26.12 and 1.27.5.
All four final `govulncheck` v1.11.0 scans reported no vulnerabilities.

- Go 1.27.5 emitted a macOS deployment-target warning. Use Go 1.26.12 on Monterey.
- The tools cross-built for Windows AMD64. Native Windows execution was not tested.
- Docker was unavailable. Image builds, container smoke tests, live MySQL and
  PostgreSQL checks, and hosted CI results remain unverified for this revision.

For a rollback, revert the affected stage's code, module files, and related
build or workflow changes together. Reverting stage 1 would restore the earlier
security findings. Rerun the [maintenance checks](DEPENDENCY_MAINTENANCE.md#validate)
before considering deployment.
