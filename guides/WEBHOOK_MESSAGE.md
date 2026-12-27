# Send a Discord webhook message

`POST /api/gee/webhook-message` sends a message to the Discord webhook configured on the Gee server. Call it from a trusted backend, server action, or private operations tool. **Never put the API key in browser code.** Anyone who can inspect the client can reuse the key.

## Configure the server

Merge these fields into `Data` in the server's JSON configuration (default: `data/config.json`). Replace the example credentials before use.

```json
{
  "Data": {
    "WebhookID": "your_discord_webhook_id",
    "WebhookToken": "your_discord_webhook_token",
    "EnableWebhookAPI": "on",
    "WebhookAPIKeys": [
      "gee_webhook_12345"
    ]
  }
}
```

- `EnableWebhookAPI` defaults to `"off"`. Only `"on"` enables this route.
- `WebhookAPIKeys` lists the nonempty keys accepted from callers. It is separate from `KVAPIKeys` and `CommonAPIKeys`.
- `WebhookID` and `WebhookToken` identify the Discord destination. Keep both on the Gee server. Callers need only a webhook API key.

## Request

Send these headers, replacing the example key with one from `Data.WebhookAPIKeys`:

```http
Content-Type: application/json
X-Webhook-API-Key: gee_webhook_12345
```

Provide a JSON string in `content`. The service trims surrounding whitespace and rejects empty or whitespace-only messages.

```json
{
  "content": "Hello from frontend service"
}
```

## Responses

### HTTP 200

After Discord returns a `2xx` status, the service echoes the trimmed message, not a Discord message ID:

```json
{
  "code": 0,
  "message": "success",
  "data": {
    "content": "Hello from frontend service"
  }
}
```

### Errors

This endpoint returns only `code` and `message` on failure. The code equals the HTTP status. For example:

```json
{
  "code": 401,
  "message": "invalid webhook api key"
}
```

The service checks whether the route is enabled and validates the API key before reading the body.

| HTTP status | Message                             | What to check                                              |
|:------------|:------------------------------------|:-----------------------------------------------------------|
| `404`       | `webhook api is disabled`           | Set `Data.EnableWebhookAPI` to `"on"` to enable the route. |
| `401`       | `invalid webhook api key`           | Check `X-Webhook-API-Key` against `Data.WebhookAPIKeys`.   |
| `400`       | `invalid json body`                 | Send a JSON object with a string for `content`.            |
| `400`       | `content is required`               | Include at least one non-whitespace character.             |
| `503`       | `discord webhook is not configured` | Check the server's webhook ID and token.                   |
| `502`       | `unable to send discord message`    | Check the connection to Discord and the webhook response.  |

## Server-side examples

Replace `BASE_URL` in both examples with the service URL, including the scheme and no trailing slash. A successful request **posts a real message**. Use a test webhook when validating the setup.

### TypeScript

Set `GEE_WEBHOOK_API_KEY` in the calling server's environment. This variable is for the example client, not the Gee server configuration.

```ts
export async function sendDiscordMessage(content: string) {
  const apiKey = process.env.GEE_WEBHOOK_API_KEY;
  if (!apiKey) {
    throw new Error("GEE_WEBHOOK_API_KEY is required");
  }

  const res = await fetch("BASE_URL/api/gee/webhook-message", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Webhook-API-Key": apiKey,
    },
    body: JSON.stringify({ content }),
  });

  const data = await res.json();

  if (!res.ok) {
    throw new Error(data?.message || "Failed to send Discord message");
  }

  return data;
}
```

### curl

Set the same variable in your shell before running this command:

```bash
curl -i -X POST "BASE_URL/api/gee/webhook-message" \
  -H "Content-Type: application/json" \
  -H "X-Webhook-API-Key: ${GEE_WEBHOOK_API_KEY:?Set GEE_WEBHOOK_API_KEY}" \
  -d '{"content":"Hello from API"}'
```
