# Evidence AI workflow

## Maintenance VII – spotřeba vedoucího Solu

Odečet po závěrečném měření 12. 12. 2026 na schválené revizi `0aa472b`. Zdroj tokenů je místní `token_count` vedoucího vlákna `gpt-6.2-sol`. Rozpis etap je v [závěrečném předání Maintenance VII](maintenance-vii-summary.md#spotřeba-solu).

| Metrika | Naměřená hodnota |
|---|---:|
| Vstup mimo cache | 835 010 tokenů |
| Vstup z cache | 145,65 milionu tokenů |
| Výstup celkem | 239 960 tokenů |
| Reasoning zahrnutý ve výstupu | 84 295 tokenů |
| Týdenní čerpání účtu Codex | 29 → 33 → 37 % |

Relay ukázal 29 % na začátku VII-D, 33 % na začátku závěrečného ověření a 37 % po jeho měření. Údaj je za sdílený účet Codex (Sol a Terra). **Změnu týdenní kvóty nelze připsat pouze tomuto vláknu.** Kumulativní tokeny místního vlákna a procenta sjednocené kvóty jsou dvě samostatné metriky.

## Character Art VI – spotřeba agentů při závěrečné integraci

12. 12. 2026, od zadání „závěrečná integrace před 0.36.0“ po předání rozlišení A7. Dřívější
etapy VI (implementace, měření a škálování) v číslech nejsou.

| Agent a role | Tokeny | Kvóta na začátku → na konci |
|---|---|---|
| Claude Sonnet 5.5, vedoucí (137+ požadavků) | vstup z cache 31,2 mil., zápis do cache 0,88 mil., výstup 124 tis. | Claude týdně 79 → 84 % |
| Muse Ember 1.1 Max, pracovník | nezjištěno | Muse týdně 20 → 28 % |
| Claude Sonnet 5.5 přes Antigravity, review produkčního diffu | nezjištěno | Claude a GPT týdně 9 → 36 % |
| Codex Sol 6.2 Medium, cílené review | vstup 643 tis. (z toho 569 tis. z cache), výstup 3,9 tis. (reasoning 0,7 tis.) | Codex týdně 39 → 40 % |

Meze údajů:

- Procenta patří **celým účtům**, ne tomuto úkolu. Kvótu Codexu sdílejí Sol, Terra i další
  modely a vlákna; kvótu Claude vedoucí i cokoli dalšího na účtu; kvótu modelů třetích
  stran v Antigravity všechna jejich vlákna. Rozdíl nelze přičíst jednomu agentovi.
- Relay uvádí celá procenta a krátká okna se mezitím obnovovala, proto porovnávám jen
  týdenní okna.
- Tokeny vedoucího jsou z místního záznamu vlákna k okamžiku odečtu (závěr v nich chybí),
  tokeny Sola z místního záznamu jeho vlákna. Nejsou to údaje o fakturaci.
- Týdenní kvóta Gemini byla 100 % mimo tento úkol; Gemini se tu nepoužilo.
- Placené čerpání se nezapínalo.

Poznámky k běhu: Muse dvakrát skončil chybou obsahového filtru (pomohlo až nové vlákno) a
dvě jeho tvrzení o vzhledu na G73 neobstála při ověření vedoucím. Malou změnu rozlišení
implementoval vedoucí sám (výjimka v `ai-workflow.md`), proto ji reviewoval jiný model.

## Benchmark vedoucích agentů (plán, po vydání 0.36.0)

Zapsáno 12. 12. 2026. Jde jen o plán: benchmark se nespouští a pravidla v [ai-workflow.md](ai-workflow.md) se nemění.

### Porovnávané konfigurace vedoucího

- Codex Sol 6.2 Medium.
- Claude Sonnet 5.5 High.
- Gemini 4 Neon Medium přes Antigravity.

Sonnet přes Antigravity se nepovažuje automaticky za totožnou konfiguraci se Sonnetem v Claude Code.

### Shodné podmínky

- Stejný pracovní subagent Muse Ember 1.1 Max.
- Identické zadání a výchozí commit.
- Pro každý běh samostatné čisté vlákno a worktree.
- Běhy jdou postupně, nikdy souběžně.
- Stejné akceptační testy a nezávislé review výsledku.
- První benchmark se provede existujícími funkcemi Relay. Funkci Agent Benchmark přímo v Relay zvážíme později.

### Hodnocení

| Metrika | Váha |
|---|---:|
| Správnost a kvalita výsledku | 35 % |
| Efektivita delegování | 20 % |
| Spotřeba tokenů a kvót | 20 % |
| Celková doba řešení | 15 % |
| Samostatnost a dodržení zadání | 10 % |

### Co se eviduje u každého běhu

- Spotřeba zvlášť za vedoucího, pracovníka a reviewera: tokeny včetně cache a reasoningu a počet požadavků.
- Počet delegací a opravných kol a závažnost nálezů.
- Čerpání krátkodobých i týdenních kvót před během a po něm.
- Rozdíly v účtování poskytovatelů a sdílení kvót mezi vlákny. Změnu sdílené kvóty nelze bez dalšího připsat jednomu vláknu.

### Úlohy a postup

- **A.** Menší herní funkce.
- **B.** Oprava složitější chyby.
- **C.** Výkonnostní optimalizace.

Nejprve proběhne jen benchmark A; o B a C se rozhodne podle jeho výsledků. Pokud by předplatné Claude skončilo dřív, zvážíme první benchmark ještě před jeho vypršením.

### Výchozí předpoklad k rozdělení rolí

Preferovaným kandidátem na běžné vedení je Neon Medium, protože Google AI Pro je předplacené na rok. Sol Medium je alternativa a Sol High zůstává pro náročnou diagnostiku.

### Doplnit před spuštěním

- Přesné zadání úlohy A a její akceptační testy.
- Model nezávislého reviewera, stejný pro všechny běhy.
- Bodovací stupnici pro jednotlivé metriky, stanovenou předem.

## Maintenance VIII-D – DeepSeek V4.1 Flash 1214 jako pracovník (experiment)

Úloha: Testing Productivity (manifest kontrol, provenance, dělení monolitu `view` na šest sad, profily `Astronomy`/`Performance`, LPT, měření, timeouty); 2026-12-15, 1 vlákno, 6 zadání. **Jediná etapa není A/B benchmark** – výchozí strategie se nemění; srovnání s Muse Ember 1.1 Max (C0, jiná úloha) není kontrolované.

| Kritérium | Zjištění |
|---|---|
| Model a reasoning | Relay `list_agents`: `opencode-go/deepseek-v4.1-flash`, název „DeepSeek V4.1 Flash 1214“, efforty low/high/max; použit `max`. **Verzi „1214“ nelze nezávisle ověřit** – ověřitelné je jen ID a název z Relay; poskytovatel build nevystavuje. Předplatné OpenCode Go (ne placené `opencode/…`/Zen); končí 17. 12. 2026 22:25 |
| Dodržení instrukcí | Dobré: správný `HEAD`/větev (přejmenování na požadovanou), opt-in manifest, žádné zásahy do `scripts/`, soubory `.uid`, anonymizovaná data bez osobních cest, výslovné vypsání neúspěchů (cíle Full −15–25 % nenaplněny, uvedeno poctivě). Slabiny: přesun kontrol vyřadil z Full dvě funkční podmínky (zachytilo až review), zbylé dynamické labely |
| Samostatnost | Vysoká u návrhu manifestu a nástroje (fáze 1 bez zásahu); průzkum, hranice sad podle naměřených časů, měřicí skript, kroky ověření řešil sám |
| Předčasná ukončení | **3×:** (a) tah skončil rozbitým voláním nástroje (v textu značky DSML) bez výsledku, (b) tah skončil prázdnou zprávou bez commitu i testů, (c) opravné kolo skončilo příslibem „finální ověření běží na pozadí“, výsledky přišly až později samostatnou zprávou. (a)–(b) vyžadovaly pokyn vedoucího (2 zásahy) |
| Počet zásahů vedoucího | 2 pokyny kvůli ukončení + 1 opravné kolo po review (nálezy), + zadání fází; vedoucí neopravoval kód |
| Doba práce | Fáze 1 ~2 h, fáze 2 ~2,5 h vč. ukončení, fáze 3 ~2 h (83 min jen měření), opravy review ~1,5 h; celkem ~6,5 h wall, většina čekání na testy na pomalém PC |
| Tokeny a kvóta | Tokeny nedostupné (Relay). OpenCode Go po etapě: session 1 %, týden 3 %, měsíc 83 % (výchozí hodnota neměřena, měsíc končí s předplatným) |
| Kvalita podle Sol review | 2 kola. Kolo 1: 3 důležité (funkční podmínky přesunuty z Full; ukončení procesového stromu a timeout; provenance z jiného adresáře/`DiffHash`) + 2 drobné. Kolo 2: 2 důležité (hrany ukončení potomků; složený manifest popsat jako inventář) + 2 drobné. Žádný kritický nález; metodika manifestu a měření označeny jako věrohodné, pokrytí labelů ověřeno nezávisle; klíčová slabina = chybějící kontrola obsahu přesunutých podmínek |
| Zátěž vedoucího | Nízká–střední: čekání, kontrola diffu proti revizi, 2 pokyny po ukončení, review a zpracování nálezů |

Praktický závěr (předběžný, jedna úloha): vhodný na dobře vymezenou testovací/nástrojovou práci s dlouhými ověřovacími běhy; ve zpětné vazbě je třeba hlídat předčasná ukončení tahu (zadání s explicitním „neukončuj bez commitu a reportu“ a kontrola po každém tahu) a obsahové (ne jen počtové) pokrytí při přesunech testů. Výchozí strategii neměnit.

## Maintenance VIII-E – DeepSeek, anglická komunikace a spotřeba (experiment)

2026-12-15/16. Vedoucí Claude Sonnet 5.5 (Claude Code), pracovník DeepSeek V4.1 Flash 1214 `max` (OpenCode Go), druhý pracovník pro část oprav Claude Sonnet 5.5 `medium` (vlákno Relay, na návrh uživatele), reviewer GPT-6.2 Sol `medium` (`readOnly`). **Jedna etapa, ne A/B** – výchozí strategie Neon + Ember + Sol se nemění.

### DeepSeek

- **Samostatnost:** vysoká. Šest částí (uzavření VIII-D, E1+E2, E3, E4, E5, E6) dodal s commity a testy; jediný dotaz byl oprávněný (větev obsazená jiným worktree). **Předčasná ukončení tahu a přísliby: žádné** (ve VIII-D tři).
- **Zásahy vedoucího:** 1 odpověď na dotaz, 1 zúžení rozsahu při souběhu; kód vedoucí neopravoval.
- **Kvalita prvního dodání:** testy zelené, ale review našlo skutečné díry: cesty k falešnému `PASS`/`verified` (ověřovač draftu, provenance), samostatný `character-variants-android.ps1` padal na nenačteném pomocníkovi a do dokumentace se dostalo sériové číslo tabletu. Vlastní testy pracovníka je nezachytily.
- **Review a opravy VIII-D:** 3 kola (3×P2 + P3 → 2×P2 + P3 → bez P1/P2).
- **Review a opravy VIII-E:** 3 kola Sol (2×P1, 8×P2, 2×P3 → 1×P1 a několik P2 → 2×P2 + P3); poslední tři drobné opravy zkontroloval jen vedoucí.
- **Sonnet `medium`:** šest nálezů asi za 8 minut; u dvou zůstaly mezery, které našlo další kolo (přiřazení jobů k běhu workflow, regulární výraz na názvy modelů) a jedna nová P2 (`run_attempt`). Rozdělení po souborech proběhlo bez konfliktů.

### Anglická komunikace mezi agenty

Zadání, statusy, reporty a review anglicky, uživatel a dokumenty česky. Nepozorováno žádné ztracené nebo špatně pochopené zadání; identifikátory a české texty zůstaly v originále a dokumentaci psali pracovníci dál česky. Opravná kola vznikala z chyb v kódu, ne z nepochopení. Vliv na tokeny a počet požadavků **nelze z této etapy určit**: chybí srovnatelná česká úloha se stejným modelem.

**Hypotéza pro VIII-F:** anglická zadání a reporty sníží vstupní a výstupní tokeny koordinace proti českým o ≥ 10 % bez zvýšení počtu opravných kol. **Pokus:** úlohy T1 a T2 z protokolu VIII-A, stejný model, effort a výchozí revize, obě jazykové varianty zadání i reportu, nejméně 3 běhy na variantu ve střídaném pořadí; měřit sběračem `tools/agent-metrics/` (zvlášť vedoucí a pracovník), hodnotit medián a rozsah, review naslepo vůči variantě.

### Spotřeba (lokální záznamy, od 2026-12-15 20:00 UTC, stav před závěrečnou dokumentací)

Přiřazení relací k rolím je odvozené z modelu a počtu delegací. Metriky různých klientů nelze mezi sebou srovnávat ani sčítat do ceny.

| Role | Požadavky | Vstup bez cache | Cache read | Cache write | Výstup | Reasoning | Nástroje |
|---|---:|---:|---:|---:|---:|---:|---:|
| DeepSeek, uzavření VIII-D | 159 | 620 214 | 58 888 576 | 1 796 | 105 068 | 172 217 | 248 |
| DeepSeek, VIII-E | 436 | 3 108 772 | 194 320 304 | 1 830 | 399 063 | 525 602 | 1 048 |
| Sol, 4 vlákna review | 79 | 430 077 | 8 099 824 | 0 | 35 870 | 8 222 | 73 |
| Claude, 3 relace (vedoucí, Sonnet pracovník, další) | 232 | 149 561 | 35 717 319 | 865 581 | 200 440 | částečně | 222 |

Kvóty (`usage_limits`, sdílené účty): Codex týden 72 → 76 %, Claude týden 38 → 41 %, Muse 22 → 22 % (nepoužit). OpenCode Go týden 3 % a **měsíc 83 % beze změny po celou etapu**, takže tento údaj zřejmě neodráží průběžnou spotřebu. Placené kredity ani Extra Usage se nepoužily.
