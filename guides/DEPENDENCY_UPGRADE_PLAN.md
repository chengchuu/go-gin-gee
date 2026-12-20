# Dependency upgrade plan

## Status and confirmed scope

This document records the original Go 1.25 and GORM 2 migration plan. The repository has since adopted both. See the [upgrade status](DEPENDENCY_UPGRADE_STATUS.md) for validation evidence and open checks. Use the [maintenance checklist](DEPENDENCY_MAINTENANCE.md) for new upgrades.

The plan covered the API and all Go utilities in the root module. It allowed dependency API changes but required the service and commands to preserve their intended behavior. SQLite, PostgreSQL, and MySQL all remained in scope. The plan didn't authorize publication, deployment, or changes to external systems.

## Starting point

Before the upgrade, `go.mod` declared Go `1.23` and toolchain `go1.23.5`. The API used Gin `v1.8.1` and `github.com/jinzhu/gorm v1.9.16`. The Docker builder used `golang:1.23-bookworm` with CGO and native SQLite build dependencies.

The following stages describe how to evaluate the migration, not the current state of the module. Exact versions and validation environments are recorded in the [candidate inventory](DEPENDENCY_UPGRADE_STATUS.md#candidate-inventory) and subsequent results.

## Boundaries

- Preserve routes, HTTP statuses, response bodies, validation, authentication, configuration precedence, logging, CLI contracts, and the controller → repository → model structure.
- Keep the existing database engines, CGO support, runtime image design, and Linux AMD64 and ARM64 targets. Don't raise the Go minimum above 1.25 without approval.
- Keep unrelated refactors, new features, dependency bots, and automatic merging out of the upgrade. Don't change deployment mounts, credentials, external repositories, or publication triggers.
- Use disposable fixtures. Never assume a developer database or bundled example file is safe to overwrite.

## Stage 1: Inventory and establish validation evidence

1. Inventory direct and relevant indirect dependencies across the application, scripts, tests, and generators.
2. Record each module's purpose, affected packages, installed and proposed versions, Go requirement, upstream changes, maintenance status, and known security findings.
3. Distinguish routine updates from coordinated upgrades, migrations, and toolchain changes. Review pre-v1 and behavior-sensitive modules even when the major version stays the same.
4. Choose stable targets compatible with Go 1.25. Record why any newer versions must wait.
5. Capture baseline results and add missing behavioral tests before changing dependencies. Prepare an isolated database matrix for all three engines.

**Exit criteria:** A reviewed inventory, a reproducible baseline, and a database matrix. List blocked checks separately from failures.

## Stage 2: Align the Go baseline

1. Set the module minimum to Go 1.25 and choose a specific patch release for validation.
2. Align the Docker builder and CI with the selected patch. Keep a separate job for a newer development toolchain.
3. Verify the selected Go version with `GOTOOLCHAIN=local` so automatic switching can't hide a dependency that raises the minimum.

**Exit criteria:** The API, commands, and container builds pass the baseline checks without unrelated dependency migrations. Explain any required module-file changes.

## Stage 3: Migrate directly to GORM 2

GORM 2 uses `gorm.io/gorm`, even though its module versions start with `v1`. Updating `github.com/jinzhu/gorm` alone doesn't migrate the application.

1. Replace the old imports and select compatible versions of `gorm.io/driver/sqlite`, `gorm.io/driver/postgres`, and `gorm.io/driver/mysql`. Don't add a GORM v1 compatibility layer.
2. Adapt database opening, configuration, logging, connection pools, errors, and cleanup. Review hooks, model tags, column names, constraints, indexes, and generated IDs.
3. Audit transaction boundaries, not-found handling, expressions, affected-row counts, zero-value updates, and concurrent writes.
4. Update fixtures and tests. Remove the old direct requirement and investigate any remaining transitive use.
5. Compare schemas and stored values before and after migration on disposable databases. Test fresh initialization, representative existing schemas, and repeated startup on each engine.

**Exit criteria:** Application and test code no longer depend on GORM v1. All three engines preserve the intended behavior without unexplained schema changes or data loss. Verify:

- Key-value reads, missing keys, upserts, and concurrent atomic increments.
- Commit, rollback, errors, and affected-row counts where the application relies on them.
- Short-link creation, deduplication, generated keys, resolution, visit counts, one-time links, and configured special links.

## Stage 4: Upgrade remaining dependency groups

Review one module or a necessary group at a time. The proposed groups were:

- Gin, middleware, validators, and Swagger.
- Viper, flags, scheduling, and related indirect dependencies.
- Resty, crawlers, parsers, and command-specific utilities.
- Shared Go modules and remaining indirect dependencies.

Verify upstream changes, apply the smallest necessary adaptations, and inspect the module graph. Regenerate artifacts only from their source. Run the checks below and record results before moving to the next group.

**Exit criteria:** Every candidate has an upgrade or deferral decision. Each completed group has its own validation evidence and rollback instructions.

## Validation gates

Follow the [validation commands and database setup](DEPENDENCY_MAINTENANCE.md#validate). Record the toolchain, exact versions, focused regressions, repository-wide tests and builds, race tests, vet, module consistency, whitespace checks, and vulnerability scan. Compare findings with the baseline.

- **HTTP:** Verify routes, redirects, request binding, validation, response envelopes, authentication, CORS, recovery, and append-safe logging.
- **Commands:** Verify arguments, file handling, output, and exit statuses.
- **Infrastructure:** Check all three database engines and both container architectures. Distinguish a successful build from a runtime smoke test and local evidence from hosted CI.
- **External services:** Use controlled endpoints or mocks. Don't send real webhooks or run scheduled checks against unrelated services.

## Rollback and data safety

Keep each stage independently reviewable. For a code-only rollback, restore the previous module files, toolchain settings, and associated adaptations together, then repeat the checks. A dependency or image rollback doesn't reverse database migrations.

Never run test migrations against shared or production databases. Any separately approved operation on valuable data requires a backup and a tested restoration path. Database restoration, destructive changes, publishing, and deployment each require separate approval.

## Repeatable maintenance workflow

The [dependency maintenance guide](DEPENDENCY_MAINTENANCE.md) carries this process forward. Record scope, upstream evidence, version constraints, affected contracts, transitive changes, validation gaps, and rollback instructions for each upgrade.

## Completion criteria

Use these criteria to assess the [recorded results](DEPENDENCY_UPGRADE_STATUS.md#remaining-stage-gates). They are not a claim that every check passed.

- The module, CI, and development guide agree on the verified Go minimum.
- Both container targets have build and smoke-test evidence.
- GORM 2 and its three drivers replace GORM v1. Fresh and representative existing schemas pass the agreed checks on all engines.
- Each dependency has a documented decision. API, persistence, logging, and CLI behavior meet their regression tests.
- The record distinguishes successful checks, pre-existing failures, and unresolved blockers. It includes maintenance and rollback guidance.
- No unapproved publication, deployment, destructive migration, or unrelated refactoring occurred.

## References

- [Repository guidance](../AGENTS.md)
- [Module configuration](../go.mod)
- [Container build](../Dockerfile)
- [CI workflow](../.github/workflows/docker-publish.yml)
- [GORM 2 migration notes](https://gorm.io/docs/v2_release_note.html)
- [Go module version selection](https://go.dev/ref/mod#minimal-version-selection)
- [Go vulnerability management](https://go.dev/doc/security/vuln/)
