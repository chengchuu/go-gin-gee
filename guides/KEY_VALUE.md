# Key-value API

Use JSON requests to store strings or update integer counters. The two kinds of values share a key namespace but use different endpoints.

| Endpoint                     | Operation                        | API key              |
|:-----------------------------|:---------------------------------|:---------------------|
| `POST /api/gee/kv/get`       | Read a string entry              | Private entries only |
| `POST /api/gee/kv/set`       | Create or replace a string entry | Required             |
| `POST /api/gee/kv/increment` | Add to a counter                 | Required             |

## Requests

Send `Content-Type: application/json`. Put the storage key in the JSON body, not the URL or headers. The service trims surrounding whitespace and checks the key against `^[a-z0-9][a-z0-9._:-]{0,127}$`.

For authenticated requests, send a credential from `Data.KVAPIKeys` in `X-API-Key`. A missing or empty credential on a write returns HTTP `401`; an invalid one returns `403`. Reads follow the visibility rules below.

### Get an entry

```json
{
  "key": "site.title"
}
```

A successful read returns HTTP `200`. The `data` object includes `key`, `value`, `content_type`, `visibility`, `created_at`, and `updated_at`.

Public entries allow anonymous reads. Without a valid API key, a private entry returns the same `404` response as a missing key. This endpoint doesn't read counters.

### Create or replace an entry

```json
{
  "key": "site.title",
  "value": "Gee Service",
  "content_type": "text/plain",
  "visibility": "private"
}
```

This operation replaces the value and metadata together. To keep an entry public, include `"visibility": "public"` on every write.

- `value` is a string. Omitting it stores an empty string.
- `content_type` defaults to `text/plain` and accepts up to 64 bytes after trimming.
- `visibility` accepts `public` or `private` and defaults to `private`.

The service trims both metadata fields and applies the defaults to missing or blank fields. The response includes the four entry fields and `created`: HTTP `201` with `true` for a new entry, or HTTP `200` with `false` for a replacement.

### Increment a counter

```json
{
  "key": "page.views",
  "delta": 1
}
```

The service adds a signed 64-bit integer to the counter atomically in `kv_counters`. An omitted or null `delta` defaults to `1`. Negative values subtract. Use `"delta": 0` to return the current value without increasing it. **This still creates a counter if the key is missing.** New counters start at zero before the first addition.

A successful increment returns HTTP `200`, including the first increment. Trying to increment a string entry or replace a counter with a string returns HTTP `409`.

## Responses

Every KV response contains exactly `code`, `message`, and `data`. For example, adding `1` to a counter at `100` returns:

```json
{
  "code": 0,
  "message": "success",
  "data": {
    "key": "page.views",
    "value": 101,
    "delta": 1
  }
}
```

On failure, `data` is null. For example, an unknown key and an unauthorized private read both return HTTP `404`:

```json
{
  "code": 40401,
  "message": "key not found",
  "data": null
}
```

Use the HTTP status and application code to distinguish failures:

| Application code | Message                 | HTTP status    |
|:-----------------|:------------------------|:---------------|
| `0`              | success                 | `200` or `201` |
| `40001`          | invalid request         | `400`          |
| `40002`          | invalid key             | `400`          |
| `40003`          | invalid value           | `400`          |
| `40101`          | API key required        | `401`          |
| `40301`          | access denied           | `403`          |
| `40401`          | key not found           | `404`          |
| `40901`          | incompatible value type | `409`          |
| `50001`          | internal server error   | `500`          |
