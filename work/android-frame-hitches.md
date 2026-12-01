# Nepravidelné záseky na Androidu — diagnostika

**2026-11-22**, větev `experiment/android-frame-hitches` z `main` (`c37bfab`). Měřeno **pouze na Galaxy Tab A7** (Moto G73 byl během práce odpojen, neměřeno). Svět: uživatelova velká kopie (`large-3d.world.json`), dynamická pojistka zapnutá (skončí na úrovni 2, viewport 896×538 / 1120×672), 60 s na scénář. Po dokončení dělení `force` se běhy opakovaly: krátký profil `t4` a plný `hitch_world` `t5`.

## Nástroj
`experiments/view3d/hitch_recorder.gd` + profily `hitch_world`, `hitch_world_b`, `hitch_world_short` (`tablet_entry.gd`, `tools/experiment-3d-android.ps1`). Kruhový buffer 600 snímků v pevných sloupcích (bez alokací), při snímku ≥ 100 ms se uloží 40 snímků před a 30 po, snímky 66,7–100 ms jako jednotlivé řádky; výsledek se zapíše až po měření do `hitch-<scénář>.json` (`/sdcard/Android/data/cz.vlacky.hra.benchmark/files/`). Vlastní režie ≈ 60–95 µs na snímek (< 0,3 % snímku). Sloupce: délka snímku, CPU update, render, před krokem, camera/LOD/sync/traffic/train, změny LOD, rebuildy, pojistka, viewport.

Opakování: `tools/experiment-3d-android.ps1 -Device R9TR30LB53J -KeepInstalled -Fixture stress -WorldFile <svět> -Profile hitch_world` a poté `adb pull` souborů `hitch-*.json`.

## Hlavní nález: periodický skok `model_lod.update`
Kategorizace (CPU update > 55 % snímku, největší sonda `lod_ms`) ukázala, že snímky ≥ 66,7 ms jsou z velké části **jedna práce: `ModelLOD.update`** (každých ≈ 0,26 s, 48 ms medián, max 82 ms), a to **i když se žádná úroveň LOD nezměnila** (`lod_changes = 0` u většiny skoků). Příčina: GDScript smyčka přes všechny položky všech hájů s voláním `level()` v jednom snímku.

| Scénář (60 s, baseline `t1`) | snímky ≥ 100 ms | snímky ≥ 66,7 ms | z toho skoky LOD (> 20 ms) | P95 / P99 / max (ms) |
|---|---|---|---|---|
| wide_static | 57 | 286 | 234 | 99,5 / 131,9 / 144,3 |
| zoom_slow | 23 | 199 | 230 | 80,9 / 110,9 / 130,2 |
| zoom_fast | 25 | 181 | 218 | 80,7 / 108,8 / 133,2 |
| pan_orbit | 21 | 186 | 236 | 78,7 / 105,1 / 137,5 |

Zbytek (běžný snímek 35–45 ms; `before_step` 20–37 ms, render ≈ 10–12 ms, update ≈ 7 ms) je trvalá zátěž, ne záseky: v `before_step` se skrývá čekání na GPU/v-sync; `render_phase_ms` samo GPU příčinu neprokazuje. Rebuildy (`builds`) a materiálová kompilace se v záznamech neobjevily; pojistka mění viewport jen na začátku (záseky nekorelují s jejími změnami).

## Oprava (jednoznačná, malá) a A/B
`ModelLOD.update` nyní projde háje po částech, nejvýš `slice_us = 4000` µs na snímek (kurzor `_cursor`, `levels` se publikují až po celém průchodu). `force` (skok kamery) už neprovádí celý průchod najednou: jen zruší čekání a začne nový průchod, který dál běží po částech. Příznak `_forced` drží přepis všech hájů po celou dobu průchodu, takže se neztratí háje za místem přerušení; přerušený průchod se začne znovu od prvního háje a počítadla se nemíchají ze dvou průchodů. Počty instancí, rozhodování `level()` a hystereze se nemění.

`_snap` ve `view_mode.gd` se nastavuje při `set_mode()` (přepnutí 2D/3D, nadhled/kabina) a v `apply_chase()` (pohled zpoza vozidla); `_update_camera()` ho předá jako `force` a hned po prvním snímku vynuluje. Běžné posouvání a zoom ho nevyvolávají. Dřív každé takové přepnutí znamenalo jeden synchronní průchod ≈ 48 ms; nyní se práce rozloží do několika snímků a kamera se přepne hned.

| Scénář (60 s, A7) | ≥ 100 ms (před → po → po s děleným force) | ≥ 66,7 ms | P95 (ms) | P99 (ms) | max (ms) | průměr (ms) |
|---|---|---|---|---|---|---|
| wide_static | 57 → **0** → **0** | 286 → 113 → 108 | 99,5 → 68,9 → 69,4 | 131,9 → 84,0 → 83,0 | 144,3 → 93,9 → 93,0 | 50,5 → 46,0 → 45,9 |
| zoom_slow | 23 → **0** → **0** | 199 → 36 → 36 | 80,9 → 61,9 → 63,0 | 110,9 → 69,6 → 72,2 | 130,2 → 82,6 → 90,7 | 42,7 → 38,9 → 38,7 |
| zoom_fast | 25 → **0** → **0** | 181 → 32 → 30 | 80,7 → 61,0 → 61,0 | 108,8 → 72,2 → 71,2 | 133,2 → 86,5 → 85,1 | 42,9 → 38,7 → 38,4 |
| pan_orbit | 21 → **0** → **0** | 186 → 17 → 12 | 78,7 → 53,4 → 53,8 | 105,1 → 67,1 → 64,4 | 137,5 → 85,4 → 84,1 | 39,5 → 36,7 → 36,4 |

Prostřední sloupec je první oprava se synchronním `force` (t3), poslední dnešní stav s děleným `force` (t5). Dělení `force` zlepšení zachovalo: v žádném scénáři nejsou snímky ≥ 100 ms, LOD špičky nad 20 ms se v záznamech t5 neobjevily a výsledky jsou v rozptylu jednoho běhu shodné s t3. Zbývající snímky 66–93 ms jsou `before_step`/smíšená trvalá zátěž, ne LOD.

## Ověření opravy
- `tests/run.ps1 -Suite view`: 399 kontrol, 0 selhání. Nové kontroly v `tests/painted_view_checks.gd` ověřují, že `force` projde každý háj právě jednou a po částech, že se počítadla a viditelné instance rovnají počtu stromů, že přerušení uprostřed průchodu začne průchod znovu a `_forced` přepíše i poslední háj, zoom přesune úrovně bez ztráty stromu a přestavba světa začne od prvního háje.
- Krátký profil `hitch_world_short` (4 × 12 s, t4): 0 snímků ≥ 100 ms a 0 LOD špiček. Absolutní čísla nejsou férové A/B: dvanáctisekundový `wide_static` obsahuje start aplikace a pojistka v něm skončila na jiné úrovni než ve starším zkušebním běhu; slouží jen jako kouřová kontrola, že se oprava nerozbila.
- Plný profil `hitch_world` (4 × 60 s, t5) je v tabulce výše; vozidla se skutečně rozjela (`train_distance_world` ≈ 5 467, `car_distance_world` ≈ 5 453 jednotek za 60 s).
- Moto G73 nebyl připojen, takže se na něm žádný scénář neopakoval.

## Pořadí hypotéz
1. **(potvrzeno, opraveno)** jednorázový průchod všech hájů v `ModelLOD.update`.
2. Trvalá zátěž GPU ve velkém světě (fill listnatých korun) — hlavní důvod 35–45 ms snímků, řeší pojistka/ztenčení, ne záseky.
3. Zbylé snímky 66–95 ms: kandidáti `sync`/`traffic` špičky (6–9 ms) a čekání před krokem; potřebují scénáře `cab`/`play` a A/B s dopravou.
