# Dependency maintenance

The [root module](../go.mod) owns the API, shared packages and `scripts/init/`.
The [standalone Go tools](../scripts/go/go.mod) use a separate dependency graph.
Update and tidy each module independently. Neither should require the other
or a local workspace. For the previous migration, see the [upgrade plan](DEPENDENCY_UPGRADE_PLAN.md) and [recorded results](DEPENDENCY_UPGRADE_STATUS.md).

## Toolchain policy

Both modules require Go 1.26.0. The [Docker builder](../Dockerfile) and database tests use Go 1.27.5. The [Go workflow](../.github/workflows/docker-publish.yml) tests each module on Go 1.26.12 and 1.27.5 with CGO enabled and automatic toolchain switching disabled.

Check both toolchains. Passing on a newer version alone doesn't establish Go 1.26 compatibility. If a dependency requires a newer Go version than the module minimum, choose an earlier compatible release or request approval to raise the minimum. Keep the module, builder, CI, and development instructions in sync.

## Prepare an upgrade

1. Record the worktree state and baseline test results. Preserve unrelated changes and distinguish existing failures from regressions.
2. Find all uses in application code, scripts, tests, and generators. Identify the contracts at risk and add focused tests before upgrading.
3. Review upstream releases, migration notes, Go requirements, maintenance status, and known vulnerabilities. Check for successor modules separately: a same-module version query can miss a major-version replacement.
4. Choose an exact stable version. Decide whether to update one module, a related group, the toolchain, or a library that requires migration. Prioritize confirmed vulnerabilities over version age.

## Implement one coherent group

Pin the selected versions and adapt only the affected code. Review the full `go.mod` and `go.sum` diff, including indirect dependencies. Regenerate artifacts from their source only when required.

Preserve API responses, validation, configuration precedence, logging, persistence, and CLI behavior unless a change has separate approval. Record why you deferred any update, especially one that would raise the Go minimum.

## Validate

Select each Go toolchain on `PATH` in turn. Run the affected packages' tests,
then run these checks **twice**: once at the repository root and once in
`scripts/go/`. The root `./...` pattern skips nested modules.

```bash
export GOTOOLCHAIN=local GOWORK=off CGO_ENABLED=1
go version
go test ./...
go build ./...
go test -race ./...
go vet ./...
go mod tidy -diff
go mod verify
git diff --check
```

`go mod tidy` can modify the module files. Inspect their diff, then run `go mod tidy -diff` to check that no further changes are needed.

Run `govulncheck ./...` separately in each module with a pinned, compatible scanner. Record the scanner and Go versions, findings, and triage. Distinguish reachable calls from findings in imported packages or required modules.

For application or container changes, build images for `linux/amd64` and `linux/arm64` without publishing them. The build context excludes `scripts/go/` but includes `scripts/init/`. Use the [container smoke test](../scripts/bash/test/docker-smoke-test.sh) to check startup and persistence across a restart with disposable storage. Record local results separately from the [native ARM64 workflow](../.github/workflows/arm64-smoke.yml). A workflow definition isn't evidence of a successful run.

### Database test selection

For ORM or driver changes, run the persistence and controller suites against all three engines. Use only disposable databases, controlled HTTP endpoints, and test credentials. Never point a loopback port at a shared database through a tunnel or port forward.

The [database fixture](../internal/testutil/database.go) selects an engine through `GEE_TEST_DB_ENGINE`:

| Value             | Test database                     | Account    |
|:------------------|:----------------------------------|:-----------|
| `sqlite` or unset | Temporary file per test           | None       |
| `mysql`           | Dedicated local MySQL server      | `root`     |
| `postgres`        | Dedicated local PostgreSQL server | `postgres` |

For either server, set `GEE_TEST_DB_PORT` to its port on `127.0.0.1` and `GEE_TEST_DB_PASSWORD` to its test-only password. The account must be able to create and drop databases. The fixture creates a random `gee_test_...` database per test and drops only that database during cleanup. It doesn't read application configuration or accept a database name. Missing settings or an unreachable server fail the test.

Run once per engine. Disable test caching so each run exercises the selected server:

```bash
go test -count=1 -race -v ./internal/pkg/persistence ./internal/api/controllers
```

Check the engine and version in the verbose output. CI provisions PostgreSQL 17.6 and MySQL 8.4.6. Validate MySQL 5.5.62 separately when required. SQLite alone doesn't establish server compatibility.

Check fresh and repeated migrations, IDs, timestamps, unique indexes, transactions, upserts, zero values, and concurrency. The [GORM v1 schema fixture](../internal/pkg/persistence/legacy_schema_test.go) covers key-value tables only. Server variants adapt the SQLite fixture to each dialect. The [link schema test](../internal/pkg/persistence/link_schema_test.go) covers fresh and repeated migrations, not conversion from an old link schema.

## Record acceptance evidence

Each upgrade record must include:

- Scope, old and new versions, target rationale, and upstream references.
- Go requirements and the resulting transitive dependency changes.
- Any intended behavior changes and their approval.
- Tests, builds, race checks, vet, vulnerability results, and container/database evidence.
- Pre-existing failures, skipped checks, unresolved blockers, and deferral reasons.
- Rollback instructions and any separately required publication or deployment approval.

Report unavailable infrastructure as blocked. Leave the upgrade open until every required check has evidence.

## Roll back safely

Revert a coherent code-only upgrade as a unit, including its module files, adaptations, and relevant generated artifacts, then rerun validation. Preserve unrelated work.

Use disposable fixtures for tests. Before any separately approved schema change on valuable data, back up the database and verify restoration. Reverting an ORM dependency or container image does not undo automatic schema migrations. Database restoration, publishing, and deployment require separate authorization.

## Review periodically

Review dependencies periodically and triage confirmed security findings promptly. Automation may propose updates after a separate decision, but must not bypass review, validation, or migration approval. Preserve the existing non-publishing pull-request checks and publication controls.
