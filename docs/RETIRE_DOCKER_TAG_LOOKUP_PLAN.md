# Docker tag lookup retirement plan

**Status: implemented.** `GET /api/gee/get-tag-name` no longer looks up Docker tags or returns `tagName`. The route stays registered so callers can distinguish a retired endpoint from an unknown route.

## Response

The handler returns HTTP `410 Gone` with `Cache-Control: no-store` and `Content-Type: application/json; charset=utf-8`. Query parameters don't change the response.

```json
{
  "code": 41001,
  "message": "This API has been retired.",
  "data": null
}
```

The [shared handler](../internal/api/controllers/retired-controller.go) calls `c.Abort()` to stop subsequent handlers. It uses `http_err.Failure` with `CodeAPIRetired` (`41001`) and the existing `http_err.APIResponse` envelope. It needs neither a database connection nor a Docker Hub request.

## Retire another route

1. In the [router](../internal/api/router/router.go), map the existing HTTP method and path directly to `controllers.RetiredAPI`. Don't add a route-specific wrapper, a registry, or catch-all middleware.
2. Remove the unused controller, repository code, models, and behavior-specific tests. Keep shared dependencies: for example, other features still use `resty` and `lo` after the Docker tag lookup removal.
3. Document the retired route in the [README](../README.md) and [repository guidance](../AGENTS.md). Don't add a compatibility payload.
4. Extend the [route tests](../internal/api/router/retired_test.go) to cover the exact response and verify that unrelated routes still work.

## Validation

Run the focused regression from the repository root:

```bash
go test ./internal/api/router -run '^TestRetiredAPIRoutes$'
```

The test exercises the real route with and without query parameters, rejects outbound HTTP requests, and checks that a second handler on a test-only route never runs. Both `POST /api/gee/get-tag-name` and an unknown API path still return `404`, not `410`.

Before accepting a retirement, search for stale implementation references. Run the repository tests, affected-package race tests, build, vet, and `git diff --check` with Go 1.25.

## Boundaries

The Docker tag retirement requires no dependency, database, workflow, or unrelated API changes. Publishing and deployment are separate operations.
