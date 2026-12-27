# Scoped deployed-site link checker plan

**Status: implemented.** The [link checker](../scripts/go/check-web-links/README.md) checks one deployed project per run. It follows static references within the project's origin and path. It doesn't replace [the warning crawler](../scripts/go/crawl-web-naruto/main.go).

The original plan called for sorted console output only. The implementation streams checked URLs and can also write a sorted report. Fragment checks are optional.

## Command interface

Run from the repository root:

```bash
go -C scripts/go run ./check-web-links -url="https://chengchuu.github.io/mazey/"
```

The required `-url` must be an absolute HTTP or HTTPS URL without embedded credentials. The checker normalizes the root path to end in `/` and matches whole path segments. For example, `/mazey/` includes `/mazey/api/` but excludes `/mazey-other/`.

The defaults are `-timeout=15s` per request, `-concurrency=8` simultaneous requests, and `-maxURLs=10000` distinct in-scope URLs. All three limits must be positive. Discovering another distinct URL beyond the cap marks coverage incomplete.

The compiled command returns these exit statuses:

- `0`: All enabled checks passed and coverage is complete.
- `1`: A check failed, coverage is incomplete, or the report could not be written.
- `2`: Invalid arguments.

`go run` can return a different shell status. Use the compiled command if automation needs to distinguish invalid arguments from check failures.

## Discovery and validation

1. Skip external origins, paths outside the root, and non-fetchable schemes such as `mailto:`, `tel:`, `javascript:`, `data:`, and `blob:`.
2. Deduplicate in-scope URLs, preserving query strings but ignoring fragments. Keep the first referrer for diagnostics. Fetch each URL with HTTP GET. A redirect that leaves scope is a **failure**, not a skipped link.
3. Accept final HTTP `2xx` responses. Resolve relative references against the final response URL, taking the first HTML `<base href>` into account. The checker doesn't retry failed checks.
4. With `-checkFragments`, validate discovered HTML fragments against `id` attributes and legacy named anchors after the crawl. Ignore fragments on non-HTML resources, including CSS and JavaScript.

The [parsers](../scripts/go/check-web-links/parsers.go) discover references in:

- **HTML:** Page links, stylesheets, scripts, images, `srcset`, media sources, posters, icons, manifests, sitemaps, iframes, embedded resources, and image metadata.
- **CSS:** `url(...)` and `@import` in stylesheets, `<style>` elements, and `style` attributes, using `github.com/tdewolff/parse/v2`.
- **Web manifests:** `start_url`, icons, screenshots, shortcut URLs, and shortcut icons.
- **Sitemaps:** `<loc>` entries in sitemap indexes and URL sets. Generic XML isn't a sitemap.

The checker fetches JavaScript files but doesn't execute them or scan them for imports, `fetch` calls, or dynamically generated URLs.

## Reporting and documentation

- **Console:** `Checked URLs:` lists requests as they finish, so order can vary. Sorted failures appear only when present. Use `-showSkipped` to include individual skipped URLs. Resource counts and the checked, passed, failed, skipped, and discovered totals appear at the end.
- **File:** Set `-reportPath` to write a UTF-8 report after the crawl. The parent directory must exist. The checker groups checked URLs by resource type, sorts groups and URLs alphabetically, and replaces the file atomically. It creates no report by default.
- **Filtering:** `-reportTypes` requires `-reportPath` and filters only checked-URL groups in the file. It doesn't change the crawl, console, failures, counts, or exit status. `-showSkipped` controls skipped details in both outputs.

See the [CLI reference](../scripts/go/check-web-links/README.md#flags) for supported resource types. Failure details include the referring URL and the reason, such as an HTTP status, network error, or parser error.

## Implementation structure

[main.go](../scripts/go/check-web-links/main.go) delegates to `run`, which accepts arguments and output streams and returns an exit status. The [crawler](../scripts/go/check-web-links/checker.go) uses `net/http`, an in-memory queue, and synchronized URL sets. The [report writer](../scripts/go/check-web-links/report.go) renders the final snapshot separately from the live stream.

## Test plan

Use [local HTTP fixtures](../scripts/go/check-web-links/checker_test.go) to verify discovery, URL normalization, query handling, deduplication, redirects, and scope boundaries. Cover malformed input, non-`2xx` responses, timeouts, network failures, the URL limit, and fragment checks both on and off.

Verify live console output separately from sorted report content. Test filtering, skipped sections, exit statuses, atomic replacement, and cleanup after write failures.

Run these validation commands:

```bash
go -C scripts/go test ./check-web-links
go -C scripts/go test ./...
go -C scripts/go vet ./check-web-links
git diff --check
```

Optional: These smoke tests send real requests. Run them only with permission to crawl both deployments:

```bash
go -C scripts/go run ./check-web-links -url="https://chengchuu.github.io/mazey/"
go -C scripts/go run ./check-web-links -url="https://chengchuu.github.io/gurl/"
```
