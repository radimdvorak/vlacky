# Práce v repozitáři

Godot 4, GDScript, kresba světa přes `_draw()`.

Agent v roli vedoucího (nebo kdo rozhoduje o delegování) si **musí načíst [work/ai-workflow.md](work/ai-workflow.md) celý před volbou modelu, delegováním a prvním zásahem do kódu**; pracovní agent povinné části: §2 body 7–8, §3.7 Zadání/Výchozí revize/Izolace, §3.8 úvod + Praktické závěry (pracovník), §3.9 `message_lead`. Před zahájením etapy ověř vzdálenou revizi (`origin/main` ověřuje vedoucí; pracovník porovná svůj `HEAD` s přiděleným SHA — postup v §3.7 workflow). Pravidla pro reviewera předává vedoucí v zadání review.

## Povinné načtení podle úkolu

Před příslušnou akcí povinně načti tematickou příručku:

| Akce | Příručka |
|---|---|
| Vedení úkolu, delegování, první zásah do kódu | [work/ai-workflow.md](work/ai-workflow.md) |
| Subsystémy, nová stavba, vozidlo nebo uložené pole | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Testy, `TestSupport`, simulace | [docs/dev/testing.md](docs/dev/testing.md) |
| Měření na tabletu nebo telefonu (Family Link, Tailscale) | [docs/dev/android-perf.md](docs/dev/android-perf.md) |
| Nový vizuální objekt, `CHANGELOG.md`, vydání, úklid | [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md) |
| Starší studie a benchmarky | [work/INDEX.md](work/INDEX.md) |

## Směr hry

Klidná dětská hra (inspirace Pok Pok): volné stavění a objevování bez bodů, proher, časového tlaku a povinných úkolů; náklad nemá předepsané místo doručení. Stavění běží současně s jízdou vlaku. Pomalé animace, jemné zvuky, odezva na dotyk, ovládání objevitelné bez čtení. Rozvíjej po malých hratelných krocích, zkoušej na tabletu.

## Komunikace a předání

- Na začátku, při důležitém nálezu, změně postupu nebo překážce 1–2 věty. Závěr průzkumu s `soubor:řádek`; výpisy, kód a logy do chatu nekopíruj.
- Pomocný agent statusuje jen u důležitého nálezu, změny postupu nebo překážky. Závěrečný report: výsledek, soubory, větev a commit SHA (u práce bez změn ověřenou revizi), testy a měření, otevřená rizika a neověřené body.
- Vedoucí report shrnuje; uživatel nedostává stejný report od každého agenta. Na konci odpovědi stručně výsledek, ověření a otevřené riziko. Selhání a neprovedené ověření nezamlčuj.

## Delegování a izolace

- **Vždy deleguj** změny sdílené simulace (doprava, vlaky, postavičky, kolize, rezervace), architektury, ukládání a formátu světa a složitých algoritmů nebo geometrie. Vedoucí implementuje sám jen za podmínek výjimky v `work/ai-workflow.md`.
- **Výchozí sestava a review:** viz [work/ai-workflow.md](work/ai-workflow.md) §1 a §2 bod 3 (jeden zdroj pravdy).
- Zápis jen ve vlastním worktree (`worktree: true`), nikdy tichou změnou hlavního checkoutu. Jedna větev nebo worktree má v daný okamžik jednoho pisatele.
- **Výslovný souhlas uživatele** je nutný pro placené kredity nebo Extra Usage, změnu účtu či placené API, merge do `main`, změnu verze, tag a vydání. Zelené testy ani hotová dokumentace souhlas nejsou. Větší změna vzhledu nebo herních pravidel má nejdřív krátký plán (co, proč, jak se ověří) a schválení.

## Dokumentace

- `README.md` (česky, krátce anglicky): úvod, instalace, ukládání, vývojové příkazy; bez historie a počtů testů. `docs/hrani.md`: ovládání a herní prvky, bez odstavců „doplněk“.
- `PRIVACY.md` (česky i anglicky): při každé změně odesílaných dat nebo síťových funkcí. `PLAN.md`: jen připravované věci, hotový bod odstraň. `CHANGELOG.md`: viz níže.
- `ARCHITECTURE.md`: při změně hranic subsystémů, vstupních bodů nebo `world_store.VERSION` ve stejném commitu.
- Údržba AI instrukcí: viz [work/ai-workflow.md](work/ai-workflow.md) §4 (historie + konsolidace, metriky obou rolí v `work/maintenance-viii.md`).

## Ověřování

- GitHub CI při pushi do `main` vynechává vybrané čistě dokumentační změny (`paths-ignore` v `tests.yml`); agenti standardně nepoužívají `[skip ci]` ani jiné značky potlačující CI. Produkční změny, testy, nástroje a konfigurace musí projít odpovídajícím ověřením (ruční, vydávací a noční běhy zůstávají). U čistě dokumentačních změn bez funkčního dopadu lokální herní testy nejsou nutné.
- Po malé změně spusť jen profil dotčené oblasti přes `tests/run.ps1` (`UI`, `Astronomy`, `Navigation`, `Railway`, `Cargo`, `Saving`, `Play`, nebo `-Suite`). `Full` před předáním větší změny herního stavu, po úpravě společných pomocníků nebo kde cílená sada dopad nepokrývá; `Quick` před potřebným `Full` nespouštěj. `Performance` je jen pro časové limity závislé na hardwaru/sestavě a `view` už není sada (je rozdělená na `view_core`, `view_ui`, `astronomy`, `view_models`, `view_cache`).
- Úspěšný běh bez nové změny, selhání či pochybnosti neopakuj. Drobný vizuální detail ověř jedním renderem bez nové sady. Nové kontroly jen pro nové chování/opravenou regresi do existující tematické sady; pokrytí mezi sadami nekopíruj.
- Testy nikdy nenačítají ani nepřepisují `user://world.json`. Běžné sady mají `persistence_enabled = false`; test ukládání používá vlastní dočasný adresář.
- Po přidání `.gd` nebo assetu spusť `Godot --headless --path . --import`, zkontroluj `git status` a commitni `.uid` / `.import`.
- 3D render k posouzení vzhledu musí mít `view.model_lod_enabled = true`; testy vzhledu vozidel mají mít i variantu s LOD.
- `Simulation` a `Story` jsou průzkumné, mimo `Full`. Nenulový výsledek nebo replay není úspěch.
- Engine: parametr `-Godot`, `GODOT_CONSOLE`, nebo `godot` / `godot4` v PATH.

## Měření na tabletu a telefonu (Family Link)

- Každé spuštění `tools/performance_android.ps1` i `tools/experiment-3d-android.ps1` s **`-KeepInstalled`**, i při opakování přes `-Apk`. Benchmark `cz.vlacky.hra.benchmark` ponech nainstalovaný, bez výslovného pokynu uživatele neodinstalovávej. Při více zařízeních vždy `-Device <id>`.
- Oznámení Family Linku ponech zapnutá; potlačení při aktualizaci nepovažuj za ověřené, dokud se nepotvrdí na tabletu.
- Plynulost 3D = P95 celého snímku při skutečném provozu: **Galaxy Tab A7 ≤ 40 ms** (25 FPS), **Moto G73 a PC ≤ 33,3 ms** (30 FPS). Průměr a výjimky uváděj zvlášť. Pevný krok 1/60 s je jen diagnostika, jeho FPS není plynulost. Vozidla explicitně rozjeď a ověř ujetou vzdálenost.

## Nové objekty: roční období a LOD

U nové stavby, rostliny nebo vozidla uveď stav čtyř období (zima, jaro, léto, podzim) ve 2D i 3D a LOD ve 3D; chybějící variantu označ jako mezeru a ověř skutečným renderem všech čtyř období ve 2D i 3D. Zima má sněhovou variantu; jarní/podzimní barvy rostlin shodné ve 2D i 3D. Stromy a auta ze sdílených cest s LOD, ne ruční kvádry. Živý stav (vrata, závory) nepatří do podpisu přestavby 3D. Checklist: [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md).

## Úklid a temp

- Logy, screenshoty, exporty, APK a klony patří jen do `%TEMP%\vlacky-*`, nikdy do repozitáře ani worktree.
- Maž jen výstupy vlastní práce; položky mladší 30 minut a cokoli, co používá jiné vlákno nebo agent, nech být. `user://` a hlavní checkout se nemažou nikdy. Worktree přes `git worktree remove` a `git worktree prune`, jen čistý a sloučený nebo na výslovný pokyn.

## Novinky a vydání

- Změnu, kterou hráč pozná, zapiš do `CHANGELOG.md`, části `## [Nevydáno]`: krátce, česky, z pohledu hráče.
- Vydání `x.y.z` zahajuj jen na výslovný pokyn uživatele, **primárně přes GitHub Actions** (workflow `release.yml`; schválení nasazení provádí uživatel). Místní `tools/release.ps1` je jen záloha. Postup a limity (140 / 2000 znaků): [docs/dev/release-and-hygiene.md](docs/dev/release-and-hygiene.md).
