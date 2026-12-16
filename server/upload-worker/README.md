# Proxy for world sharing

A small Cloudflare Worker through which the game sends encrypted worlds to the private repository `radimdvorak/vlacky-svety`. The game thus contains no token, only the public address of the worker; the GitHub token is only in the worker's secret settings.

## How it works

The game sends `POST /v1/worlds` with a body equal to the encrypted world envelope (JSON from `scripts/world_crypto.gd`: `v`, `alg`, `key`, `iv`, `data`, `mac`) and these headers:

| Header | Format |
|---|---|
| `Content-Type` | `application/json` |
| `X-Vlacky-Device` | random device ID, 16 lowercase hex characters |
| `X-Vlacky-Version` | game version, e.g. `0.26.1` |
| `X-Vlacky-Name` | file name from the queue: `<Unix time>-<reason>-<6 hex>.json`, e.g. `1764576000-reset-a1b2c3.json`; older queues without the suffix (`1764576000-reset.json`) are still accepted by the worker |

The worker checks the method, the Content-Type, the headers (strict regular expressions, no paths), the size and shape of the envelope (version, algorithm, field lengths; the content cannot be and is not decrypted), abuse limits, and writes the file through the GitHub Contents API to `worlds/<device>/<name>`. It does not store text from the client, only an envelope newly built from the verified fields. The structure is the same as before, so `tools/decrypt-worlds.ps1` works without changes.

When GitHub rejects the write (`422`), the worker reads the file at the same path. Only if the **same** envelope is already there does it answer `409` (a repeated send after a lost response). If a different world lies there (a collision with an old name without a suffix), it saves the new one under `<name>-<SHA-256 of the envelope, 64 hex>.json`. Only the same envelope can lie under such a name (the client cannot send such a name), so there too it returns `409` only after comparing the envelopes. Other causes of `422` are returned as `502`, so that the game retries.

| Response | Meaning | Game |
|---|---|---|
| `201` | saved | removes it from the queue |
| `409` `exists` | the file is already in the repository (a repeated send after a lost response) | removes it from the queue |
| `400`, `413` | invalid request or too large | discards it, does not retry |
| `429` + `Retry-After` | short-term limit (60 s) or daily cap (until midnight UTC) | keeps it in the queue; next attempt only after `Retry-After` (at most 1 h) |
| `5xx` | GitHub error or worker configuration error | keeps it in the queue, retries in 5 min |

The worker does not log or store the IP address or the content. The rate limit uses only the SHA-256 hash of `IP` and `IP|device`; debug logs in Cloudflare are disabled (`[observability] enabled = false`), so `wrangler tail` would show only the status code of a GitHub error.

## Deployment

You need Node.js 22.12+ and a Cloudflare account (the free plan is enough).

```powershell
cd server/upload-worker
npm install
npx wrangler login                     # na dálku místo toho: $env:CLOUDFLARE_API_TOKEN (šablona „Edit Cloudflare Workers“)
npx wrangler secret put GITHUB_TOKEN   # vlož token z kroku níže
npx wrangler deploy
```

`deploy` prints the address; the deployed worker runs at `https://vlacky-upload.vlacky-upload-worker.workers.dev`. Write this into `diagnostics/upload.json` in the game:

```json
{
    "endpoint": "https://vlacky-upload.vlacky-upload-worker.workers.dev/v1/worlds"
}
```

A quick check after deployment (expect `400 invalid_headers`; nothing is written):

```powershell
curl.exe -i -X POST -H "Content-Type: application/json" --data "{}" https://vlacky-upload.vlacky-upload-worker.workers.dev/v1/worlds
```

The whole path, including the write, is verified by the Android probe `tools/android.ps1 -UploadProbe` (it sends a small test world to the folder `worlds/00000000000000fe/`).

## GitHub token (fine-grained PAT)

1. GitHub → *Settings* → *Developer settings* → *Personal access tokens* → *Fine-grained tokens* → *Generate new token*.
2. *Resource owner*: your account; *Expiration*: e.g. 1 year (put the replacement in your calendar).
3. *Repository access*: **Only select repositories** → `vlacky-svety`.
4. *Permissions* → *Repository permissions* → **Contents: Read and write** (Metadata: Read-only is added automatically). Nothing else.
5. Copy the token straight into `npx wrangler secret put GITHUB_TOKEN`; do not store it anywhere else or commit it.

## Replacing the token

1. Create a new token following the steps above.
2. `npx wrangler secret put GITHUB_TOKEN` – overwrites the old one and takes effect immediately, without a new deployment.
3. Delete the old token on GitHub (*Fine-grained tokens* → *Delete*).

## Limits

In `wrangler.toml`:

- `MAX_BODY_BYTES` – the largest accepted envelope (default 2 MiB).
- `DAILY_LIMIT` – how many **write attempts** from all devices together pass per day (UTC, default 500). Every request that passed the checks and went to GitHub is counted, even if GitHub rejected it. It is counted by the Durable Object `DailyCounter`, each day under its own key.
- `[[ratelimits]]` `PER_DEVICE_LIMITER` (10 per minute per IP + device) and `PER_IP_LIMITER` (30 per minute per IP). The period can only be 10 or 60 s; Cloudflare counters are local to the data centre and approximate.
- `GITHUB_REPOSITORY` – the target repository `owner/name`.

After editing, run `npx wrangler deploy`. Variables can also be changed in the Cloudflare dashboard (*Workers* → `vlacky-upload` → *Settings* → *Variables*), but the next `deploy` overwrites them with the values from `wrangler.toml`.

## Accepted risk

The worker is public and does not authenticate the client. For a public game without accounts there is no other way: any key in it could be extracted from the installer, so it would hide nothing. The risk is limited by per-device and per-IP limits, a global daily cap, a size limit, the envelope shape check, and a private repository that no outsider reads. Worst case: unsolicited files appear in the repository (up to the daily cap, at most 2 MiB each) and the daily quota is used up, so real worlds wait in the device queue that day. The token on the worker can only read and write the contents of one repository, and the game never sees it.

Outside the encryption remain: the device ID (in the path `worlds/<device>/` and in the header), the time and reason of saving (in the file name), and the game version (in the header and in the commit message). The worker sees them in the request, and GitHub in the path, name and commit. The world itself stays encrypted.

## Development and tests

```powershell
npm test               # vitest ve skutečném runtime Workers (Miniflare)
npm run typecheck
npx wrangler dev       # místní server na http://localhost:8787
```

For a local trial with the game, set `VLACKY_UPLOAD_ENDPOINT=http://localhost:8787/v1/worlds` and put the token into `.dev.vars` (`GITHUB_TOKEN=…`; the file is not committed). The tests call GitHub only through a stubbed `fetch`; `test/fixtures/sealed-world.json` is an envelope sealed by the real `world_crypto.gd` with a test world.
