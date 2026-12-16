# Sběr metrik agentů (E6)

Jednoduchý read-only sběrač metrik z nativních lokálních záznamů klientů pro přípravu měření VIII-F. Není to analytický systém: čte jen lokálně dostupné soubory/SQLite, nikdy neodesílá data, nečte přihlašovací údaje, tokeny, klíčenky ani `auth.json` a nikdy nedotazuje kvóty. Kvóta zůstává ručně zapisovaná z Relay `usage_limits`; volitelný `--quota <snapshot.json>` jen přečte místní snapshot a vloží do výstupu pouze povolená typovaná pole: čísla `used`, `limit`, `remaining`, `used_percent`, `remaining_percent`, `window_minutes`, `window_hours`, `window_days`; časy `resets_at`, `captured_at`; `client` (jeden z pěti klientů); `window` (`session`, `5h`, `daily`, `weekly`, `monthly`); vnořené seznamy `quotas`, `limits`, `windows`. Ostatní klíče i hodnoty se zahodí bez náhrady.

## Nástroje a použití

- `tools/agent-metrics/agent_metrics.py` – CLI, agregace, sanitizace a zápis JSON.
- `tools/agent-metrics/clients.py` – malé adaptéry pro Claude Code, Codex, OpenCode, Muse Code a Antigravity (jen Python 3 standardní knihovna).
- `tools/agent-metrics/test_agent_metrics.py` – offline testy se syntetickými fixtures (žádné skutečné přepisy). Spuštění: `python -B tools/agent-metrics/test_agent_metrics.py`.

```powershell
# všechny klienty, jen relace odpovídající repozitáři "vlacky" od daného času
python -B tools/agent-metrics/agent_metrics.py --client all --repo vlacky --since 2026-12-15T00:00:00Z --output "$env:TEMP\vlacky-agent-metrics.json"

# vlastní aktuální relace OpenCode (raw id se použije jen pro výběr, do výstupu jde jen hash)
python -B tools/agent-metrics/agent_metrics.py --client opencode --session $env:OPENCODE_SESSION_ID --output "$env:TEMP\vlacky-agent-metrics-own.json"

# konkrétní soubor/složka, worktree cesta nebo časové okno
python -B tools/agent-metrics/agent_metrics.py --client claude --file <soubor.jsonl> --cwd <worktree> --since 2026-12-15T00:00:00Z --until 2026-12-16T00:00:00Z
```

Výstup se výchozně zapisuje do `%TEMP%\vlacky-agent-metrics-<UTC-čas>-<pid>.json` (lze přepsat `--output`). `--file` umí přímý soubor nebo složku; bez `--client` se klient pozná podle schématu/souboru, neznámý formát skončí řádkem `status: "unsupported"` a všemi metrikami `"unavailable"` (ne výjimkou). Volby výběru: `--session <id nebo prefix>`, `--file`, `--since`, `--until` (ISO 8601, překryv s časovým rozsahem relace), `--cwd <worktree>` (shoda cesty nebo jejích potomků) a `--repo <název>` (shoda komponenty cesty, např. `vlacky`). Z `--repo` se do výstupu zapisuje jen `selection.repo_filter` (ano/ne). Názvy modelů se vypisují jen při přesné shodě s katalogem veřejných označení (`MODEL_CATALOG` v `clients.py`); cokoli jiného, i neznámá přípona známé rodiny, je `unrecognized` (nový model doplň do katalogu). Výstupem jsou jen čísla, ověřené názvy modelů, časová razítka, krátký SHA-256 hash session id (`session`, 12 hex znaků), druh zdroje a počty přeskočených poškozených řádků; nikdy prompt, obsah souboru, cesta, uživatelské jméno, e-mail ani token.

Každá metrika relace je číslo nebo řetězec `"unavailable"`; chybějící pole se nikdy nepočítá jako 0. Agregace (`aggregates.all` a `aggregates.by_client`) vrací u každé metriky `status` (`available`, `partial`, `unavailable`), `sum` (u `partial` jen součet dostupných relací), `available_sessions` a `unavailable_sessions`. Poškozené/zkrácené JSON řádky se přeskočí a počítají v `skipped_invalid_lines`.

## Dostupnost podle klienta (matice klient × metrika)

| Klient | Zdroj (druh souboru) | model | čas/span | requesty | input (non-cache) | cache read | cache write | output | reasoning | tool calls | delegace |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Claude Code | `~/.claude/projects/**/*.jsonl` (JSONL) | available | available | available | available | available | available | available | partial | available | available |
| Codex | `~/.codex/sessions/**/*.jsonl` (JSONL `rollout`) | available | available | available | available | available | available | available | available | available | available |
| OpenCode | `~/.local/share/opencode/opencode.db` (SQLite `session_v2`, `session_message`, `session_part`) | available | available | available | available | available | available | available | available | available | available |
| Muse Code | `~/.local/share/muse/session-index.db` (metadata) + `sessions/**/session.jsonl` (JSONL eventy) | available | available | available | available | available | available | available | available | available | available |
| Antigravity | `~/.gemini/antigravity*/conversation_summaries.db` (SQLite metadata; `conversations/*.db` jsou neprůhledné binární bloby) | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable | unavailable |

Poznámky k řádkům matice:

- **Claude Code:** dedup assistant zpráv podle `message.id` (duplicitní řádky stejné zprávy se počítají jednou); requesty = unikátní assistant zprávy; tokeny z `message.usage` (`input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`, `output_tokens`); reasoning z `usage.output_tokens_details.thinking_tokens` – proto `partial`: v reálném vzorku byly `thinking_tokens` jen u části relací, chybějící pole = `unavailable`; tool calls = bloky `tool_use`, delegace = názvy `Task`/`Agent` a Relay `mcp__relay__start_threads`/`mcp__relay__send_to_thread`. Při chybějícím `usage` nebo jeho části je daná metrika `unavailable`.
- **Codex:** requesty = události `event_msg.token_count` (fallback `token_usage_record`); tokeny z posledního kumulativního `payload.info.total_token_usage` (fallback součet `token_usage_record.usage`); non-cache input = `input_tokens - cached_input_tokens`; cache read = `cached_input_tokens`; cache write = `cache_write_input_tokens`; reasoning = `reasoning_output_tokens`; tool calls = `response_item` typu `function_call`/`custom_tool_call`/`tool_call`; delegace podle názvu nástroje (`Task`/`Agent`/`spawn_agent` apod.).
- **OpenCode:** requesty = počet `session_message` typu `assistant` + `compaction`; tokeny z uložených sloupců `session_v2` (`tokens_input`, `tokens_output`, `tokens_reasoning`, `tokens_cache_read`, `tokens_cache_write`); `NULL` = `unavailable`; tool calls = `session_part` typu `tool`, delegace podle názvu (`subagent`/`task`/`agent` apod.); časový rozsah je min/max `session_message` nebo `session_v2` časů. Čtou se jen tabulky `session_v2`, `session_message`, `session_part`; tabulky `account`, `credential`, `env_secret` se nikdy nečtou.
- **Muse Code:** dřívější poznámka „tokeny Muse nejsou dostupné“ platí jen pro `session-index.db` a snapshoty; ověřeno, že `sessions/**/session.jsonl` obsahuje eventy `payload_type=runtime.session` s `payload.event.kind=model_completed`, kde je `model` a `usage` (`input_tokens`, `cached_tokens`, `cache_read_tokens`, `cache_write_tokens`, `output_tokens`, `reasoning_tokens`). Requesty = unikátní `model_completed` eventy (dedup podle top-level `id`); non-cache input = `input_tokens - cached_tokens`; tool calls = `tool_batch.effect.started` eventy s `tool_name`; delegace podle názvu nástroje; čas/span z `recorded_at` v mikrosekundách (fallback čas index DB). Index DB dává `workspace_root` pro výběr `--cwd/--repo`, `model_id` jako fallback modelu a metadata; `session.jsonl` se čte po řádcích. `~/.config/muse/auth.json`, `.settings.json.lock`, `model-catalog/*.credential` ani jiné credential soubory se nečtou.
- **Antigravity:** lokální `~/.gemini/antigravity/conversations/<uuid>.db` obsahuje tabulky `steps`, `trajectory_meta`, `gen_metadata`, `executor_metadata` s binárními/protobuf-like bloby (`step_payload`, `metadata`), bez dokumentovaných/plaintextových polí tokenů či modelu; `conversation_summaries.db` (i `antigravity-acp/conversation_summaries.db`) obsahuje jen metadata (např. `conversation_id`, `workspace_uris`, `step_count`, `last_modified_time`). Sběrač proto hlásí `model`, requesty, všechny tokeny, tool calls, delegace, wall span i první čas jako `unavailable` (poslední známý čas jen pokud je v summaries); binární bloby se nepokouší dekódovat a žádné kvóty se nedotazují.
- **Pravidla pro všechny klienty:** poškozené/zkrácené JSON řádky se přeskočí a započítají; neznámý formát = `status: "unsupported"`; žádné síťové volání, žádné čtení přihlašovacích souborů, žádné ukládání promptů/odpovědí/cest do JSON výstupu.

## Ověření na místních datech (jen agregáty)

Syntetické testy: `python -B tools/agent-metrics/test_agent_metrics.py` (11 případů: dedup `message.id`, chybějící pole => `unavailable` nikoli 0, poškozené řádky, neznámý formát => `unsupported`, partial agregace s počty, výběr session/file/čas/cwd/repo, allowlist kvóty, neprozrazení `--repo` a surových názvů modelů, privacy test bez promptů/cest/session id). Reálný read-only běh na repo `vlacky` od `2026-12-15T00:00:00Z` (2026-12-16) našel 32 relací (Claude 6, Codex 8, OpenCode 3, Muse 13, Antigravity 2), všechny `status=ok`, 0 přeskočených řádků; Antigravity nad celou historií repo `vlacky` měla 89 relací, všechny s tokenovými metrikami `unavailable`. Čísla po klientech a vlastní relace jsou v `work/maintenance-viii.md` (E6).
