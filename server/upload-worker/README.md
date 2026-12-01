# Prostředník pro Posílání světů

Malý Cloudflare Worker, přes který hra posílá zašifrované světy do soukromého repozitáře `radimdvorak/vlacky-svety`. Hra tak neobsahuje žádný token, jen veřejnou adresu workeru; GitHub token je jen v tajném nastavení workeru.

## Jak to funguje

Hra pošle `POST /v1/worlds` s tělem = zašifrovaná obálka světa (JSON z `scripts/world_crypto.gd`: `v`, `alg`, `key`, `iv`, `data`, `mac`) a hlavičkami:

| Hlavička | Tvar |
|---|---|
| `Content-Type` | `application/json` |
| `X-Vlacky-Device` | náhodné ID zařízení, 16 malých hex znaků |
| `X-Vlacky-Version` | verze hry, např. `0.26.1` |
| `X-Vlacky-Name` | název souboru z fronty: `<unixový čas>-<důvod>-<6 hex>.json`, např. `1764576000-reset-a1b2c3.json`; starší fronty bez přípony (`1764576000-reset.json`) worker přijímá dál |

Worker zkontroluje metodu, Content-Type, hlavičky (striktní regulární výrazy, žádné cesty), velikost a tvar obálky (verze, algoritmus, délky polí; obsah rozšifrovat nejde a nemá), omezení zneužití a zapíše soubor přes GitHub Contents API do `worlds/<zařízení>/<název>`. Neukládá text od klienta, ale nově sestavenou obálku jen z ověřených polí. Struktura je stejná jako dřív, takže `tools/decrypt-worlds.ps1` funguje beze změny.

Když GitHub zápis odmítne (`422`), worker si soubor na stejné cestě přečte. Jen když tam už je **stejná** obálka, odpoví `409` (opakované odeslání po ztracené odpovědi). Leží-li tam jiný svět (kolize starého názvu bez přípony), uloží nový pod `<název>-<SHA-256 obálky, 64 hex>.json`. Na tomto názvu může ležet jen tatáž obálka (klient takový název poslat nemůže), takže i tam vrací `409` až po porovnání obálky. Jiné příčiny `422` vrací jako `502`, aby to hra zkusila znovu.

| Odpověď | Význam | Hra |
|---|---|---|
| `201` | uloženo | smaže z fronty |
| `409` `exists` | soubor už v repozitáři je (opakované odeslání po ztracené odpovědi) | smaže z fronty |
| `400`, `413` | neplatný požadavek nebo příliš velký | zahodí, neopakuje |
| `429` + `Retry-After` | krátkodobý limit (60 s) nebo denní strop (do půlnoci UTC) | nechá ve frontě, další pokus až po `Retry-After` (nejvýš 1 h) |
| `5xx` | chyba GitHubu nebo nastavení workeru | nechá ve frontě, zkusí za 5 min |

Worker neloguje IP adresu ani obsah a nic z nich neukládá. Rate limit používá jen SHA-256 otisk `IP` a `IP|zařízení`; ladicí logy v Cloudflare jsou vypnuté (`[observability] enabled = false`), `wrangler tail` by ukázal jen stavový kód chyby GitHubu.

## Nasazení

Potřebuješ Node.js 22.12+ a účet Cloudflare (stačí bezplatný tarif).

```powershell
cd server/upload-worker
npm install
npx wrangler login                     # na dálku místo toho: $env:CLOUDFLARE_API_TOKEN (šablona „Edit Cloudflare Workers“)
npx wrangler secret put GITHUB_TOKEN   # vlož token z kroku níže
npx wrangler deploy
```

`deploy` vypíše adresu; nasazený worker běží na `https://vlacky-upload.vlacky-upload-worker.workers.dev`. Do `diagnostics/upload.json` ve hře zapiš:

```json
{
    "endpoint": "https://vlacky-upload.vlacky-upload-worker.workers.dev/v1/worlds"
}
```

Rychlá kontrola po nasazení (čekej `400 invalid_headers`, nic se nezapíše):

```powershell
curl.exe -i -X POST -H "Content-Type: application/json" --data "{}" https://vlacky-upload.vlacky-upload-worker.workers.dev/v1/worlds
```

Celou cestu včetně zápisu ověří Android sonda `tools/android.ps1 -UploadProbe` (pošle malý testový svět do složky `worlds/00000000000000fe/`).

## GitHub token (fine-grained PAT)

1. GitHub → *Settings* → *Developer settings* → *Personal access tokens* → *Fine-grained tokens* → *Generate new token*.
2. *Resource owner*: tvůj účet, *Expiration*: např. 1 rok (do kalendáře si dej výměnu).
3. *Repository access*: **Only select repositories** → `vlacky-svety`.
4. *Permissions* → *Repository permissions* → **Contents: Read and write** (Metadata: Read-only se přidá samo). Nic dalšího.
5. Token zkopíruj rovnou do `npx wrangler secret put GITHUB_TOKEN`; nikam ho neukládej ani necommituj.

## Výměna tokenu

1. Vytvoř nový token podle postupu výše.
2. `npx wrangler secret put GITHUB_TOKEN` – přepíše starý, platí okamžitě bez nového nasazení.
3. Starý token na GitHubu smaž (*Fine-grained tokens* → *Delete*).

## Limity

V `wrangler.toml`:

- `MAX_BODY_BYTES` – největší přijatá obálka (výchozí 2 MiB).
- `DAILY_LIMIT` – kolik **pokusů o zápis** ze všech zařízení dohromady projde za den (UTC, výchozí 500). Počítá se každý požadavek, který prošel kontrolami a šel na GitHub, i když ho GitHub odmítl. Počítá Durable Object `DailyCounter`, každý den pod vlastním klíčem.
- `[[ratelimits]]` `PER_DEVICE_LIMITER` (10 za minutu na IP + zařízení) a `PER_IP_LIMITER` (30 za minutu na IP). Období může být jen 10 nebo 60 s; počítadla Cloudflare jsou místní pro datové centrum a přibližná.
- `GITHUB_REPOSITORY` – cílový repozitář `vlastník/název`.

Po úpravě `npx wrangler deploy`. Proměnné lze měnit i v Cloudflare dashboardu (*Workers* → `vlacky-upload` → *Settings* → *Variables*), ale příští `deploy` je přepíše hodnotami z `wrangler.toml`.

## Přijaté riziko

Worker je veřejný a neověřuje klienta. U veřejné hry bez účtů to jinak nejde: jakýkoli klíč v ní by šel z instalačky vytáhnout, takže by nic neutajil. Riziko omezují limity na zařízení a IP, globální denní strop, limit velikosti, kontrola tvaru obálky a soukromý repozitář, ze kterého nikdo cizí nečte. Nejhorší případ: v repozitáři přibudou nevyžádané soubory (do denního stropu, nejvýš 2 MiB každý) a vyčerpá se denní kvóta, takže skutečné světy ten den počkají ve frontě zařízení. Token na workeru umí jen číst a zapisovat obsah jednoho repozitáře a hra ho nikdy nevidí.

Mimo šifrování zůstává: ID zařízení (v cestě `worlds/<zařízení>/` i v hlavičce), čas a důvod uložení (v názvu souboru) a verze hry (v hlavičce a ve zprávě commitu). Worker je vidí v požadavku, GitHub v cestě, názvu a commitu. Samotný svět je zašifrovaný.

## Vývoj a testy

```powershell
npm test               # vitest ve skutečném runtime Workers (Miniflare)
npm run typecheck
npx wrangler dev       # místní server na http://localhost:8787
```

Pro místní zkoušku se hrou nastav `VLACKY_UPLOAD_ENDPOINT=http://localhost:8787/v1/worlds` a token do `.dev.vars` (`GITHUB_TOKEN=…`, soubor se necommituje). Testy volají GitHub jen přes podvrženou `fetch`; `test/fixtures/sealed-world.json` je obálka zapečetěná skutečným `world_crypto.gd` s testovacím světem.
