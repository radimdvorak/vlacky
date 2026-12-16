# Mapa zachování pravidel (Maintenance VIII-B)

Každé závazné pravidlo z původních `AGENTS.md` a `work/ai-workflow.md` má níže nové závazné umístění v povinném dokumentu (`AGENTS.md`, `work/ai-workflow.md`) nebo v tématicky povinné příručce (`docs/dev/*.md`, načítané podle tabulky v `AGENTS.md`). **Žádné pravidlo neskončilo jen v historii** — [work/ai-workflow-history.md](ai-workflow-history.md) je nepovinná a nezávislá.

Původní umístění odkazují na revize `6057a3e` a `1e397f7d`: oba soubory jsou v obou revizích totožné (ověřeno `git diff` prázdný, velikosti AGENTS.md 7 734 B, CLAUDE.md 524 B, ai-workflow.md 23 465 B), proto stačí jeden odkaz. Role: **V** = vedoucí, **P** = pracovník, **O** = oba, **R** = reviewer (dostává pravidla zadáním vedoucího). „Auto“ = klient načte `AGENTS.md` (u Claude Code přes `CLAUDE.md` import) při startu; `ai-workflow.md` čte vedoucí povinně celý před volbou modelu, delegováním a prvním zásahem do kódu a pracovník před prací povinné části níže.

| # | Původní pravidlo (1e397f7d) | Nové závazné umístění | Role | Kdy načíst |
|---|---|---|---|---|
| R01 | Směr hry: bez bodů/proher/tlaku, stavění+hra souběžně, malé kroky, tablet | `AGENTS.md` „Směr hry“ | O | auto |
| R02 | Vedoucí čte ai-workflow celý před volbou modelu/delegováním/1. zásahem; pracovník povinné části vč. `message_lead` | `AGENTS.md` úvod (výčet částí); `work/ai-workflow.md` celý (V) / povinné části (P) | V, P | před volbou modelu / před prací |
| R03 | Povinné tematické příručky podle akce | `AGENTS.md` „Povinné načtení podle úkolu“ | O | před akcí |
| R04 | Komunikace 1–2 věty, závěr s `soubor:řádek`, logy do chatu ne | `AGENTS.md` „Komunikace a předání“ | O | auto |
| R05 | Report pracovníka; vedoucí shrnuje; selhání nezamlčuj | `AGENTS.md` „Komunikace a předání“ | O | P před reportem, V při převzetí |
| R06 | **Vždy deleguj:** sdílená simulace, architektura, ukládání/formát světa, složité algoritmy/geometrie | `AGENTS.md` „Delegování a izolace“ (jediný zdroj) | V | při delegování (auto) |
| R07 | Výjimka vedoucího: jen při splnění všech podmínek (příčina ověřená, kontext, lokální, nízké riziko, jednoduché ověření, režie) | `work/ai-workflow.md` §2.1 | V | před vlastním zásahem |
| R08 | Výslovný souhlas uživatele: merge, verze, tag, vydání, placené kredity/Extra Usage, změna účtu, placené API | `AGENTS.md` „Delegování a izolace“; `work/ai-workflow.md` §2.9, §3.6.3 | V | před akcí |
| R09 | Větší změna vzhledu/herních pravidel: krátký plán + schválení | `AGENTS.md` „Delegování a izolace“; `work/ai-workflow.md` §4 | V | před změnou |
| R10 | Zápis jen ve vlastním worktree, jeden pisatel na větev/worktree | `AGENTS.md` „Delegování a izolace“; `work/ai-workflow.md` §2.7, §3.7 „Izolace“ | O | před zápisem (auto) |
| R11 | Dokumentace: README/PRIVACY/PLAN/CHANGELOG; ARCHITECTURE při změně hranic/`VERSION` | `AGENTS.md` „Dokumentace“ | O | před změnou kódu/dokumentace |
| R12 | CI `paths-ignore` jen docs; bez `[skip ci]`; produkce musí projít ověřením; docs-only bez herních testů | `AGENTS.md` „Ověřování“ | O | auto / před push |
| R13 | Profil dotčené oblasti přes `run.ps1`; `Full` kdy; ne `Quick` před potřebným `Full` | `AGENTS.md` „Ověřování“; profily v `docs/dev/testing.md` | O | před testem |
| R14 | Úspěšný běh neopakuj bez změny/selhání/pochybnosti; nové kontroly jen nové chování/regrese do existující sady | `AGENTS.md` „Ověřování“ | O | před testem |
| R15 | Testy nikdy `user://world.json`; běžné sady `persistence_enabled = false` | `AGENTS.md` „Ověřování“ | O | před testem |
| R16 | Po přidání `.gd`/assetu `--headless --import`, kontrola `git status`, commit `.uid`/`.import` | `AGENTS.md` „Ověřování“; `work/ai-workflow.md` §2.7 | P | před předáním |
| R17 | Render vzhledu s `model_lod_enabled = true`; varianty s LOD u vozidel | `AGENTS.md` „Ověřování“; `docs/dev/testing.md` | P | před rendrem/testem |
| R18 | `Simulation`/`Story` průzkumné mimo `Full`; nenulový ≠ úspěch | `AGENTS.md` „Ověřování“; `docs/dev/testing.md` | O | před simulací |
| R19 | Engine: `-Godot`, `GODOT_CONSOLE`, PATH | `AGENTS.md` „Ověřování“ | P | před během |
| R20 | `-KeepInstalled` vždy; benchmark `cz.vlacky.hra.benchmark` neodinstalovávat; `-Device` při více zařízeních | `AGENTS.md` „Měření na tabletu a telefonu“; `docs/dev/android-perf.md` | P | před měřením |
| R21 | Oznámení Family Linku zapnutá; potlačení neověřené do potvrzení na tabletu | `AGENTS.md` „Měření na tabletu a telefonu“; `docs/dev/android-perf.md` | P | před měřením |
| R22 | P95: A7 ≤ 40 ms, G73 a PC ≤ 33,3 ms; průměr/výjimky zvlášť; pevný krok jen diagnostika; vozidla rozjeď | `AGENTS.md` „Měření na tabletu a telefonu“; `docs/dev/android-perf.md` | P | při měření |
| R23 | Nový objekt: 4 období 2D+3D, LOD, sníh, barvy rostlin, sdílené LOD cesty, živý stav mimo podpis | `AGENTS.md` „Nové objekty“; checklist `docs/dev/release-and-hygiene.md` | P | před přidáním objektu |
| R24 | Temp jen `%TEMP%\vlacky-*`; mazat jen vlastní, < 30 min nechat; `user://`/main nikdy; worktree `remove`+`prune` | `AGENTS.md` „Úklid a temp“; `docs/dev/release-and-hygiene.md` | O | před úklidem |
| R25 | `CHANGELOG.md` `[Nevydáno]` hráčsky; vydání jen na pokyn, primárně Actions, limity 140/2000 | `AGENTS.md` „Novinky a vydání“; `docs/dev/release-and-hygiene.md` | V | před vydáním |
| R26 | Volba modelu podle úlohy/dostupnosti/kvót; pořadí = preference, ne posloupnost | `work/ai-workflow.md` §1 úvod, §2.1 | V | při delegování |
| R27 | Výchozí sestava: Neon Medium vedoucí (High komplexnější), Ember Max pracovník, Sol Medium reviewer | `work/ai-workflow.md` §1, §3.1 (odkaz z `AGENTS.md`) | V | při volbě (auto přes povinné načtení) |
| R28 | Rezervy (Hydrogen, Terra, Haiku, Sonnet, Opus) × vhodnost a sdílené kapacity | `work/ai-workflow.md` §1 tabulka | V | při volbě |
| R29 | DeepSeek/OpenCode Go: po skončení předplatného (konec 17. 12. 2026) vynech automaticky | `work/ai-workflow.md` §1 (podmíněná věta); detail v historii | V | při volbě |
| R30 | Náročný návrh/diagnostika silným modelem (i když Medium nestačí → High); Sol High jen náročné (kvóta) | `work/ai-workflow.md` §2.2 | V | při potřebě |
| R31 | Review: Sol Medium primární; `readOnly`, čistý kontext + diff; reviewer neopravuje; po opravě závažných výslovně opakované nezávislé review; jiná rodina za Sol-implementátora; náhradník = neimplementátor s kapacitou do obnovy pro celý rozsah; triviální/docs vedoucím; vedoucí odpovídá za relevanci; pravidla reviewerovi předává v zadání | `work/ai-workflow.md` §2.3 | V, R | V před review; R v zadání |
| R32 | Vzhled/screenshoty posuzuje uživatel, agent neschvaluje | `work/ai-workflow.md` §2.4 | V, P | před hodnocením vzhledu |
| R33 | Benchmarky/ověření pracovníkem; čísla neupravovat odhadem | `work/ai-workflow.md` §2.5 | P | před měřením |
| R34 | PC v rozlišení zařízení před zařízením; náhled nenahrazuje zařízení | `docs/dev/android-perf.md` „Příprava snímku…“; odkaz `work/ai-workflow.md` §2.5 | P | před přípravou snímku |
| R35 | **Eskalace (jedna věta):** nejasná příčina / zásah do společné architektury / nelze ověřit / po 2 cílených iteracích přetrvává → změň postup nebo eskaluj; geometrie/matematika/rizika včas na Opus/Sol/Neon High (i když Medium nestačí) | `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“; spouštěče i §2.6 | V, P | při spouštěči |
| R36 | Pracovní model nezakládá refaktoring „na zkoušku“ | `work/ai-workflow.md` §2.6 | P, V | při neřešitelné chybě |
| R37 | Jedna větev = jeden agent bez paralelních zápisů | `AGENTS.md` „Delegování a izolace“ (auto, ř. 34); `work/ai-workflow.md` §2.7 | O | auto |
| R38 | Před předáním čistý/commitnutý strom vč. `.uid`/`.import` | `work/ai-workflow.md` §2.7 | P | před předáním |
| R39 | Předání: větev + SHA/revize, změny, testy/měření, rizika; bez toho se nepřebírá | `work/ai-workflow.md` §2.8 | P, V | P před reportem, V při převzetí |
| R40 | Merge/vydání jen na pokyn (testy ani dokumentace nejsou souhlas) | `work/ai-workflow.md` §2.9; `AGENTS.md` R08 | V | před merge |
| R41 | Výběr pracovníka vedoucím; volbu uživatele respektuj; přímé zadání pracovníkovi povoleno | `work/ai-workflow.md` §3.1 | V | při delegování |
| R42 | Deleguj Relay vlákny dle `list_agents` bez rutinního dotazu; jen aktivní předplatná, ne placené API; vlákna ≠ subagenti, schvalování Relay | `work/ai-workflow.md` §3.1 | V | při delegování |
| R43 | Jen nabízené reasoning; nezvyšuj bez důvodu; sleduj spotřebu na úkol | `work/ai-workflow.md` §3.2 | V | při delegování |
| R44 | Na začátku většího úkolu/při změně ověř `list_agents` + `usage_limits` | `work/ai-workflow.md` §3.3 | V | na začátku / při změně |
| R45 | Instalace/model/neznámá kvóta ≠ předplatné; jen předplacené účty bez auto-kreditů; neověřitelné → ověřený účet | `work/ai-workflow.md` §3.3 | V | při volbě modelu |
| R46 | Stav potvrď s uživatelem jednou při změně; neaktivní předplatné i nepřihlášeného agenta vynech; Claude nepovinný | `work/ai-workflow.md` §3.3 | V | při změně stavu |
| R47 | Rezerva tempa: vzorec, okno, pojistky krátkého okna (Muse 5h + týden) | `work/ai-workflow.md` §3.4 | V | při volbě |
| R48 | Preferuj vyšší rezervu z jiného předplatného; samostatné limity jednotlivých modelů; kvóty opakovaně nesleduj; review jinou rodinou | `work/ai-workflow.md` §3.4 | V | při volbě |
| R49 | Antigravity třetí strany: jen alternativní review/eskalace, ne rutina; Sonnet výchozí, Opus jen riziko | `work/ai-workflow.md` §3.5 | V | při volbě/review |
| R50 | Kvótu Antigravity nezjišťuj neoficiálně; neznámá ≠ nulová ani neomezená; u snímku čas pořízení + čas obnovy okna | `work/ai-workflow.md` §3.5, §3.6.1 | V | při volbě |
| R51 | Fallback: vyčerpání → předej s nálezy, neopakuj slepě; placené jen se souhlasem; bez modelu informuj; náhradní reviewer = neimplementátor s kapacitou do obnovy pro celý rozsah | `work/ai-workflow.md` §3.6 | V | při chybě limitu |
| R52 | Zadání: cíl, revize, soubory/hypotézy, omezení, ověření, výstup; bez celé historie; u klienta Muse (bez automatického načtení `AGENTS.md`) zadání začíná pokynem přečíst `AGENTS.md` a povinné části workflow | `work/ai-workflow.md` §3.7 „Zadání“ | V, P | V při delegování, P při startu |
| R53 | **Výchozí revize:** vedoucí `git fetch`+ověř `origin/main`, SHA ve zadání; pracovník porovná `HEAD` s přiděleným SHA; vedoucí ověří výsledný diff proti `merge-base`; bezpečná náprava | `work/ai-workflow.md` §3.7 „Výchozí revize“; krátce `AGENTS.md` úvod | V, P | V před etapou/při převzetí, P při startu |
| R54 | Podklady statického review (rozsah/SHA/diff/soubory); chybějící = neověřené | `work/ai-workflow.md` §3.7 „Podklady“ | V, R | V před review |
| R55 | Izolace zápisu ve worktree; před převzetím čistý strom + commit | `work/ai-workflow.md` §3.7 „Izolace“ | O | před zápisem/převzetím |
| R56 | Počet agentů zpravidla 1 (max 2), bez rekurze; advisor jen obtíže, běžně bez kódu | `work/ai-workflow.md` §3.7 „Počet agentů“ | V | při delegování |
| R57 | Spotřeba: šetři kontext/požadavky/tokeny; bez re-skenů, logů, rutinních reviewerů | `work/ai-workflow.md` §3.7 „Spotřeba“, §3.9 | V | průběžně |
| R58 | Převzetí: vyčkej, report, `read_thread` cíleně; ověř diff proti výchozí revizi | `work/ai-workflow.md` §3.8 úvod | V | při převzetí |
| R59 | Rizikovější změnu vedoucího reviewuje jiný; kosmetiku lze bez review | `work/ai-workflow.md` §3.8 úvod | V | před merge |
| R60 | Potvrzené nálezy opraví původní pracovník (nebo jiný dle kapacity) | `work/ai-workflow.md` §3.8 úvod | V | po review |
| R61 | Měřitelná akceptační kritéria (tolerance, testy/profily, hotovo) | `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“ | V, P | V v zadání, P při práci |
| R62 | Hotovo = commit + doběhlé testy; žádné sliby budoucích výsledků | `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“ | P, V | P před reportem, V při převzetí |
| R63 | Timeouty Full: rozhoduje sekvenční A/B `-Jobs 1` | `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“ | V, P | při timeoutu |
| R64 | Uvedené vizuální postupy (cull rendery, kontaktní tabule) bez `--headless`; headless testy/`--import` nedotčeny | `docs/dev/testing.md` (cull + b1 tabule); `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“ | P | před vizuálním postupem |
| R65 | Průběžné rendery a limit iterací u vizuálního ladění | `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“ | V, P | během ladění |
| R66 | Zjednodušit místo záplatování okrajových případů | `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“ | V, P | při opravách |
| R67 | Měření A7 rozložené v čase + A/B + snímky nad limitem | `docs/dev/android-perf.md` „Časování měření“ (rozložení v čase); `work/ai-workflow.md` §3.8 „Praktické závěry (pracovník)“ | P | při měření |
| R68 | Vedoucí ověřuje stav (`git status`/`log`, procesy, `results.json` + stáří vůči commitu a počet kontrol); blokující čekání | `work/ai-workflow.md` §3.8 „Praktické závěry (vedoucí)“ | V | při převzetí |
| R69 | Po pádu vlákna ověř diff, commit vedoucím, Full na integraci | `work/ai-workflow.md` §3.8 „Praktické závěry (vedoucí)“ | V | po pádu/akceptaci diffu |
| R70 | Review výkonových úprav hledá souběhy async načítání | `work/ai-workflow.md` §3.8 „Praktické závěry (vedoucí)“ | V, R | při review |
| R71 | Čekání `wait_for_threads` 600 s jen pokud to verze Relay umí; po timeoutu čekej dál bez reanalýzy/pollingu; report jen při nové relevantní informaci | `work/ai-workflow.md` §3.9 | V | během delegování |
| R72 | `message_lead` jen překážka; `read_thread` cíleně; po dokončení diff + review; testy neopakuj | `work/ai-workflow.md` §3.9 (povinná část i pro P, `AGENTS.md` úvod) | V, P | během spolupráce |
| R73 | Průběh: plán u vzhledu/pravidel, review, souhlas; měření do `work/`, novinky CHANGELOG, otevřené PLAN | `work/ai-workflow.md` §4 | V | průběžně |
| R74 | Údržba instrukcí: konsolidovat do pravidel + historie, metriky do `maintenance-viii.md` (nové VIII-B) | `work/ai-workflow.md` §4; odkaz `AGENTS.md` „Dokumentace“ | V, P | při změně instrukcí |
| R75 | Claude: deleguj Relay vlákny (`start_threads`, worktree), ne nativními subagenty | `CLAUDE.md` | Claude | auto |
| R76 | Claude: „udělej/deleguj“ neznamená volnost mimo pravidla | `CLAUDE.md` | Claude | auto |
| R77 | Claude: komunikace a texty hry česky | `CLAUDE.md` | Claude | auto |
| R78 | Jazyk (experiment VIII-E, ne A/B): s uživatelem česky; zadání, koordinace, stavové/předávací reporty, review zadání i výsledků anglicky; projektová dokumentace a texty hry česky; identifikátory/chyby/citace a české herní texty verbatim; AGENTS.md/CLAUDE.md/docs se nepřekládají | `work/ai-workflow.md` §3.7 „Jazyk“ | V, P, R | při komunikaci, reportu a review |

Poznámka k výřezům pracovníka: pracovník povinně čte kromě `AGENTS.md` §2 body 7–8 (R37–R39), odrážky §3.7 „Zadání“/„Výchozí revize“/„Izolace“ (R52, R53, R55), úvod §3.8 (R58–R60), „Praktické závěry — pro pracovníka i vedoucího“ (R35, R61–R67) a odrážku §3.9 `message_lead`/`read_thread` (R72); přesná definice řádků a bajtů je v sekci VIII-B výsledků v [work/maintenance-viii.md](maintenance-viii.md). Vedoucí čte `ai-workflow.md` celý před volbou modelu/delegováním, takže ostatní řádky načítá včas podle sloupce „Kdy načíst“.
